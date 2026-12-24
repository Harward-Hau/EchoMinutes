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
        val record = AudioRecord(
            MediaRecorder.AudioSource.MIC, sampleRate,
            AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, bufferSize
        )
        if (record.state != AudioRecord.STATE_INITIALIZED) {
            onEvent(Event.Notice("麦克风初始化失败，请检查录音权限。"))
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

        job = scope.launch(Dispatchers.IO) {
            val pcm = ShortArray(bufferSize / 2)
            val floatBuf = FloatArray(pcm.size)
            val byteBuf = ByteArray(pcm.size * 2)
            while (isActive) {
                val read = record.read(pcm, 0, pcm.size)
                if (read <= 0) break
                for (i in 0 until read) {
                    floatBuf[i] = pcm[i] / 32768f
                    byteBuf[i * 2] = (pcm[i].toInt() and 0xff).toByte()
                    byteBuf[i * 2 + 1] = (pcm[i].toInt() ushr 8 and 0xff).toByte()
                }
                sampleCount += read
                ptsUs = (sampleCount * 1_000_000L) / sampleRate

                // 电平 + 声学特征
                var sum = 0f
                for (i in 0 until read) sum += floatBuf[i] * floatBuf[i]
                val rms = sqrt(sum / read)
                val db = if (rms > 1e-6) 20 * log10(rms.toDouble()) else -120.0
                val level = ((db + 60.0) / 60.0).coerceIn(0.0, 1.0).toFloat()
                launch(Dispatchers.Main) { onEvent(Event.Level(level)) }

                val feature = AcousticFeatureExtractor.extract(floatBuf.copyOfRange(0, read), sampleRate.toDouble())
                if (feature != null) {
                    val speaker = diarizer.assign(feature)
                    // 停顿切句：VAD 检测静音段，回调给上层分发识别文本
                    if (level < 0.08f && read > 2400) {
                        val elapsed = (System.nanoTime() - startTimeNanos) / 1e9
                        launch(Dispatchers.Main) {
                            onEvent(Event.Pause(maxOf(0.0, elapsed), "S$speaker", feature))
                        }
                    }
                }
                encodeAac(byteBuf, read * 2)
            }
            val duration = (System.nanoTime() - startTimeNanos) / 1e9
            launch(Dispatchers.Main) { onEvent(Event.Stopped(duration)) }
        }
    }

    private fun encodeAac(bytes: ByteArray, length: Int) {
        val encoder = codec ?: return
        try {
            val inputIndex = encoder.dequeueInputBuffer(0)
            if (inputIndex >= 0) {
                encoder.getInputBuffer(inputIndex)?.let { buf ->
                    buf.clear()
                    buf.put(bytes, 0, length)
                    encoder.queueInputBuffer(inputIndex, 0, length, ptsUs, 0)
                }
            }
            val info = MediaCodec.BufferInfo()
            var outIndex = encoder.dequeueOutputBuffer(info, 0)
            while (outIndex >= 0) {
                if ((info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
                    encoder.releaseOutputBuffer(outIndex, false)
                    outIndex = encoder.dequeueOutputBuffer(info, 0)
                    continue
                }
                if (info.size > 0 && trackIndex >= 0) {
                    encoder.getOutputBuffer(outIndex)?.let { buf ->
                        buf.position(info.offset)
                        buf.limit(info.offset + info.size)
                        muxer?.writeSampleData(trackIndex, buf, info)
                    }
                }
                encoder.releaseOutputBuffer(outIndex, false)
                outIndex = encoder.dequeueOutputBuffer(info, 0)
            }
            if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                trackIndex = muxer?.addTrack(encoder.outputFormat) ?: -1
                muxer?.start()
            }
        } catch (_: Exception) { /* 编码异常不中断录音 */ }
    }

    fun stop() {
        job?.cancel()
        job = null
        try {
            codec?.stop(); codec?.release()
            if (trackIndex >= 0) muxer?.stop()
            muxer?.release()
        } catch (_: Exception) { /* ignore */ }
        try {
            audioRecord?.stop(); audioRecord?.release()
        } catch (_: Exception) { /* ignore */ }
        codec = null; muxer = null; audioRecord = null; trackIndex = -1
    }
}
