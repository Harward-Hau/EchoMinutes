package com.echominutes.android.services

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.os.Handler
import android.os.Looper
import com.echominutes.android.data.model.LanguageDetector
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Locale

/**
 * 端侧实时语音识别（Android SpeechRecognizer），与 iOS SFSpeechRecognizer 职责对齐。
 * 必须在主线程创建；识别结果交给上层结合说话人聚类生成 TranscriptUtterance。
 * 注意：部分设备上 SpeechRecognizer 与 AudioRecord 同时占用麦克风可能冲突，
 * 设置中可关闭实时识别，仅保留音频留档与事后导入转写。
 */
class SpeechRecognizerTranscriber(private val context: Context) {
    var onPartial: (String) -> Unit = {}
    var onFinal: (String) -> Unit = {}
    var onError: (String) -> Unit = {}

    private var recognizer: SpeechRecognizer? = null
    private var running = false
    private var locale: Locale = Locale.CHINA
    private val mainHandler = Handler(Looper.getMainLooper())
    private var consecutiveErrors = 0
    private var restartRunnable: Runnable? = null

    suspend fun start(languageMode: com.echominutes.android.data.model.RecognitionMode) = withContext(Dispatchers.Main) {
        locale = when (languageMode) {
            com.echominutes.android.data.model.RecognitionMode.english -> Locale.US
            else -> Locale.CHINA
        }
        if (!SpeechRecognizer.isRecognitionAvailable(context)) {
            onError("当前设备不提供端侧语音识别，可使用「导入本地录音」走云端转写。")
            return@withContext
        }
        release()
        recognizer = SpeechRecognizer.createSpeechRecognizer(context).apply {
            setRecognitionListener(listener)
        }
        running = true
        startListening()
    }

    private fun startListening() {
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, context.packageName)
        }
        recognizer?.startListening(intent)
    }

    private val listener = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) { consecutiveErrors = 0 }
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}
        override fun onError(error: Int) {
            if (!running) return
            when (error) {
                SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> {
                    // 正常停顿/未听清：短暂延迟后重启监听，避免立即 start 触发 busy
                    scheduleRestart(delayMs = 350L, errorCode = error)
                }
                SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> {
                    // 先 cancel 释放当前会话，再延迟重启
                    try { recognizer?.cancel() } catch (_: Exception) {}
                    scheduleRestart(delayMs = 600L, errorCode = error)
                }
                SpeechRecognizer.ERROR_AUDIO, SpeechRecognizer.ERROR_CLIENT -> {
                    // 常见于与 AudioRecord 同时占用麦克风：先退避重试，多次失败后给出可操作提示并停止重启
                    consecutiveErrors += 1
                    if (consecutiveErrors <= 3) {
                        try { recognizer?.cancel() } catch (_: Exception) {}
                        scheduleRestart(delayMs = 600L * consecutiveErrors, errorCode = error)
                    } else {
                        running = false
                        onError("实时语音识别与麦克风录音存在冲突（错误码 $error）。录音会继续保存；可稍后用「导入本地录音」走云端转写，或在设置中关闭实时识别后重试。")
                    }
                }
                SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> {
                    running = false
                    onError("语音识别未获得麦克风权限，实时转写已停止；录音文件仍会保存。")
                }
                SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> {
                    consecutiveErrors += 1
                    if (consecutiveErrors <= 4) {
                        scheduleRestart(delayMs = 1200L * consecutiveErrors, errorCode = error)
                    } else {
                        running = false
                        onError("语音识别网络连接异常，实时转写已暂停。录音会继续保存，可在网络恢复后重试。")
                    }
                }
                else -> {
                    consecutiveErrors += 1
                    if (consecutiveErrors <= 3) {
                        scheduleRestart(delayMs = 1000L, errorCode = error)
                    } else {
                        running = false
                        onError("语音识别中断（错误码 $error），实时转写已停止；录音仍会继续保存。")
                    }
                }
            }
        }
        override fun onResults(results: Bundle?) {
            val text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
            if (!text.isNullOrBlank()) {
                consecutiveErrors = 0
                onFinal(text.trim())
            }
            scheduleRestart(delayMs = 250L, errorCode = -1)
        }
        override fun onPartialResults(partialResults: Bundle?) {
            val text = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
            if (!text.isNullOrBlank()) onPartial(text.trim())
        }
        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    private fun scheduleRestart(delayMs: Long, errorCode: Int) {
        if (!running) return
        restartRunnable?.let { mainHandler.removeCallbacks(it) }
        val r = Runnable {
            if (!running) return@Runnable
            try {
                recognizer?.cancel()
            } catch (_: Exception) {}
            mainHandler.postDelayed({ if (running) startListening() }, 150L)
        }
        restartRunnable = r
        mainHandler.postDelayed(r, delayMs)
    }

    fun stop() {
        running = false
        release()
    }

    private fun release() {
        restartRunnable?.let { mainHandler.removeCallbacks(it) }
        restartRunnable = null
        recognizer?.cancel()
        recognizer?.destroy()
        recognizer = null
    }

    companion object {
        fun detect(text: String) = LanguageDetector.detect(text)
    }
}
