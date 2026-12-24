package com.echominutes.android.services

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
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
        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}
        override fun onError(error: Int) {
            if (!running) return
            // 静音(5) 与 无匹配(7) 属正常停顿，重启监听
            if (error == SpeechRecognizer.ERROR_NO_MATCH || error == SpeechRecognizer.ERROR_SPEECH_TIMEOUT) {
                startListening()
            } else if (error == SpeechRecognizer.ERROR_RECOGNIZER_BUSY) {
                startListening()
            } else {
                onError("语音识别中断（错误码 $error）")
            }
        }
        override fun onResults(results: Bundle?) {
            val text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
            if (!text.isNullOrBlank()) onFinal(text.trim())
            if (running) startListening()
        }
        override fun onPartialResults(partialResults: Bundle?) {
            val text = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
            if (!text.isNullOrBlank()) onPartial(text.trim())
        }
        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    fun stop() {
        running = false
        release()
    }

    private fun release() {
        recognizer?.cancel()
        recognizer?.destroy()
        recognizer = null
    }

    companion object {
        fun detect(text: String) = LanguageDetector.detect(text)
    }
}
