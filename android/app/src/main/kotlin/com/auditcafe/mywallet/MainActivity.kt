package com.auditcafe.mywallet
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.view.WindowManager
import android.content.Intent
import android.provider.Settings
import android.speech.tts.TextToSpeech
import java.util.Locale
class MainActivity: FlutterFragmentActivity() {
    private var speaker: TextToSpeech? = null
    private var pendingSpeech: Pair<String, String>? = null
    private var speechReady = false
    private fun speak(text: String, language: String) {
        val engine = speaker ?: return
        engine.language = Locale.forLanguageTag(language)
        engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "wallet-answer")
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mywallet/platform").setMethodCallHandler { call, result ->
            when(call.method) {
                "secure" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                "speak" -> {
                    val text = call.argument<String>("text") ?: ""
                    val lang = call.argument<String>("lang") ?: "ar-EG"
                    if (speechReady) speak(text, lang)
                    else {
                        pendingSpeech = Pair(text, lang)
                        if (speaker == null) speaker = TextToSpeech(this) { status ->
                            speechReady = status == TextToSpeech.SUCCESS
                            if (speechReady) pendingSpeech?.let { speak(it.first, it.second) }
                            pendingSpeech = null
                        }
                    }
                    result.success(null)
                }
                "stopSpeaking" -> {pendingSpeech = null; speaker?.stop(); result.success(null)}
                "voiceSettings" -> {
                    try { startActivity(Intent(Settings.ACTION_VOICE_INPUT_SETTINGS)) }
                    catch (e: Exception) { startActivity(Intent(Settings.ACTION_SETTINGS)) }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onDestroy() {speaker?.stop(); speaker?.shutdown(); super.onDestroy()}
}
