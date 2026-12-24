package com.echominutes.android.services

import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.MediaRecorder
import com.echominutes.android.core.AcousticFeatureExtractor
import com.echominutes.android.core.OnlineSpeakerDiarizer
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.io.File
import kotlin.math.log10
import kotlin.math.sqrt

/**
 * 录音引擎：AudioRecord 采集 16kHz 单声道 PCM，实时计算电平、提取声学特征做说话人在线聚类，
 * 同时用 MediaCodec 编码为 AAC 并通过 MediaMuxer 封装为 m4a 文件。
 * 与 iOS MeetingRecorder 职责对齐。
 */
class AudioRecorder(private val scope: CoroutineScope) {
    sealed class Event {
        data class Level(val value: Float) : Event()
        data class Pause(val atSeconds: Double, val speakerId: String, val feature: DoubleArray) : Event()
        data class Notice(val text: String) : Event()
        data class Stopped(val duration: Double) : Event()
    }

    private var audioRecord: AudioRecord? = null
    private var codec: MediaCodec? = null
    private var muxer: MediaMuxer? = null
    private var trackIndex = -1
    private var job: Job? = null
    @Volatile private var stopRequested = false
    private var startTimeNanos = 0L
    private var ptsUs = 0L
    private var sampleCount = 0L
    private val diarizer = OnlineSpeakerDiarizer()

    var onEvent: (Event) -> Unit = {}
    val isRecording: Boolean get() = job?.isActive == true
    val elapsedSeconds: Double
        get() = if (startTimeNanos == 0L) 0.0 else (System.nanoTime() - startTimeNanos) / 1e9

    fun start(outputFile: File) {
        if (isRecording) return
        val sampleRate = 16000
        val minBuf = AudioRecord.getMinBufferSize(sampleRate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val bufferSize = maxOf(minBuf, sampleRate * 2)
        val record = try {
            AudioRecord(
                MediaRecorder.AudioSource.MIC, sampleRate,
                AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, bufferSize
            )
        } catch (e: SecurityException) {
            onEvent(Event.Notice("麦克风权限被系统拒绝，请允许「录音」权限后重试。"))
            onEvent(Event.Stopped(0.0))
            return
        } catch (e: Exception) {
            onEvent(Event.Notice("麦克风初始化异常：${e.message ?: "未知错误"}"))
            onEvent(Event.Stopped(0.0))
            return
        }
        if (record.state != AudioRecord.STATE_INITIALIZED) {
            try { record.release() } catch (_: Exception) {}
            onEvent(Event.Notice("麦克风初始化失败，可能被其他应用占用。请关闭其他录音/语音应用后重试。"))
            onEvent(Event.Stopped(0.0))
            return
        }
        audioRecord = record

        // AAC 编码 + M4A 封装
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, 1).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, 64000)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, bufferSize)
        }
        val encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        encoder.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        encoder.start()
        codec = encoder
        val m = MediaMuxer(outputFile.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        muxer = m

        record.startRecording()
        startTimeNanos = System.nanoTime()
        ptsUs = 0L
        sampleCount = 0L
        diarizer.reset()

        stopRequested = false
        job = scope.launch(Dispatchers.IO) {
            val chunkSamples = sampleRate / 10 // 每次读取 100ms，保证电平与停顿检测实时
            val pcm = ShortArray(chunkSamples)
            val floatBuf = FloatArray(chunkSamples)
            val byteBuf = ByteArray(chunkSamples * 2)
            var noiseFloorDb = -50.0
            var segmentSpeechSec = 0.0
            var segmentSilenceSec = 0.0
            var segmentActive = false
            val speakerVotes = HashMap<Int, Int>()
            var lastFeature: DoubleArray = DoubleArray(15)
            val startedAt = startTimeNanos

            while (isActive && !stopRequested) {
                val read = try { record.read(pcm, 0, chunkSamples) } catch (_: Exception) { -1 }
                if (read <= 0) {
                    if (stopRequested || !isActive) break
                    continue
                }
                for (i in 0 until read) {
                    val v = pcm[i] / 32768f
                    floatBuf[i] = v
                    byteBuf[i * 2] = (pcm[i].toInt() and 0xff).toByte()
                    byteBuf[i * 2 + 1] = (pcm[i].toInt() ushr 8 and 0xff).toByte()
                }
                sampleCount += read
                val elapsedSec = (System.nanoTime() - startedAt) / 1e9

                var sum = 0f
                for (i in 0 until read) sum += floatBuf[i] * floatBuf[i]
                val rms = sqrt(sum / read)
                val db = if (rms > 1e-6) 20 * log10(rms.toDouble()) else -120.0
                val level = ((db + 55.0) / 55.0).coerceIn(0.0, 1.0).toFloat()
                launch(Dispatchers.Main) { onEvent(Event.Level(level)) }

                // 自适应噪声底 + 静音累计 VAD（静音满 1.2s 才切句，且每段发言只触发一次）
                val threshold = maxOf(-45.0, noiseFloorDb + 8.0)
                val isLoud = db > threshold
                if (isLoud) {
                    segmentSilenceSec = 0.0
                    segmentSpeechSec += read.toDouble() / sampleRate
                    segmentActive = true
                    val f = AcousticFeatureExtractor.extract(floatBuf.copyOfRange(0, read), sampleRate.toDouble())
                    if (f != null) {
                        lastFeature = f
                        val sp = diarizer.assign(f)
                        speakerVotes[sp] = (speakerVotes[sp] ?: 0) + 1
                    }
                } else {
                    noiseFloorDb = maxOf(-65.0, minOf(-35.0, noiseFloorDb * 0.97 + db * 0.03))
                    if (segmentActive) segmentSilenceSec += read.toDouble() / sampleRate
                }

                if (segmentActive && segmentSilenceSec >= 1.2) {
                    val spIdx = speakerVotes.entries.maxByOrNull { it.value }?.key ?: 0
                    speakerVotes.clear()
                    segmentSpeechSec = 0.0
                    segmentSilenceSec = 0.0
                    segmentActive = false
                    val spId = if (spIdx >= 1) "S$spIdx" else "S1"
                    launch(Dispatchers.Main) {
                        onEvent(Event.Pause(maxOf(0.0, elapsedSec), spId, lastFeature))
                    }
                }

                encodeAac(byteBuf, read * 2, ptsUs)
                ptsUs += (read * 1_000_000L) / sampleRate
            }

            // 正常收尾：发送 END_OF_STREAM 并尽量排空编码器剩余帧，保证 m4a 文件完整可读
            val duration = (System.nanoTime() - startedAt) / 1e9
            finishEncoder(outputFile)
            try { record.stop() } catch (_: Exception) {}
            try { record.release() } catch (_: Exception) {}
            audioRecord = null
            // 使用独立 scope 派发停止事件，避免协程取消导致事件丢失、界面卡在「正在保存…」
            scope.launch(Dispatchers.Main) { onEvent(Event.Stopped(duration)) }
        }
    }

    private fun finishEncoder(@Suppress("UNUSED_PARAMETER") file: File) {
        try {
            codec?.let { enc ->
                val idx = enc.dequeueInputBuffer(200_000)
                if (idx >= 0) {
                    enc.queueInputBuffer(idx, 0, 0, ptsUs, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                }
            }
        } catch (_: Exception) { /* ignore */ }
        try {
            codec?.let { drainEncoder(it, timeoutUs = 100_000) }
        } catch (_: Exception) { /* ignore */ }
        try {
            if (muxerStarted && trackIndex >= 0) muxer?.stop()
        } catch (_: Exception) { /* ignore */ }
        try { muxer?.release() } catch (_: Exception) {}
        try { codec?.stop() } catch (_: Exception) {}
        try { codec?.release() } catch (_: Exception) {}
        codec = null
        muxer = null
        trackIndex = -1
        muxerStarted = false
    }

    @Volatile private var muxerStarted = false

    private fun encodeAac(bytes: ByteArray, length: Int, presentationTimeUs: Long) {
        val encoder = codec ?: return
        try {
            val inputIndex = encoder.dequeueInputBuffer(5_000)
            if (inputIndex >= 0) {
                encoder.getInputBuffer(inputIndex)?.let { buf ->
                    buf.clear()
                    buf.put(bytes, 0, length)
                    encoder.queueInputBuffer(inputIndex, 0, length, presentationTimeUs, 0)
                }
            }
            drainEncoder(encoder, timeoutUs = 0)
        } catch (_: Exception) { /* 编码异常不中断录音 */ }
    }

    private fun drainEncoder(encoder: MediaCodec, timeoutUs: Long) {
        val info = MediaCodec.BufferInfo()
        var outIndex = encoder.dequeueOutputBuffer(info, timeoutUs)
        while (outIndex != MediaCodec.INFO_TRY_AGAIN_LATER && outIndex != -1) {
            if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                if (!muxerStarted) {
                    trackIndex = muxer?.addTrack(encoder.outputFormat) ?: -1
                    muxer?.start()
                    muxerStarted = true
                }
                outIndex = encoder.dequeueOutputBuffer(info, 0)
                continue
            }
            if (outIndex < 0) break
            if ((info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
                info.size = 0
            }
            if (info.size > 0 && trackIndex >= 0 && muxerStarted) {
                encoder.getOutputBuffer(outIndex)?.let { buf ->
                    buf.position(info.offset)
                    buf.limit(info.offset + info.size)
                    muxer?.writeSampleData(trackIndex, buf, info)
                }
            }
            val eos = (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0
            encoder.releaseOutputBuffer(outIndex, false)
            if (eos) break
            outIndex = encoder.dequeueOutputBuffer(info, 0)
        }
    }

    fun stop() {
        if (job == null) {
            cleanupImmediate()
            return
        }
        stopRequested = true
        job = null
    }

    /** 强制释放资源（仅用于异常兜底；正常停止由工作协程收尾保证 m4a 完整）。 */
    fun cleanupImmediate() {
        stopRequested = true
        job?.cancel()
        job = null
        try { audioRecord?.stop(); audioRecord?.release() } catch (_: Exception) {}
        try { if (muxerStarted) muxer?.stop() } catch (_: Exception) {}
        try { muxer?.release() } catch (_: Exception) {}
        try { codec?.stop(); codec?.release() } catch (_: Exception) {}
        audioRecord = null; muxer = null; codec = null; trackIndex = -1; muxerStarted = false
    }
}
