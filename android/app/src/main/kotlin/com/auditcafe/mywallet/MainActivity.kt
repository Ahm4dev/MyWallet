package com.auditcafe.mywallet
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.view.WindowManager
import android.graphics.drawable.ColorDrawable
import android.os.Bundle
import android.os.Build
import android.view.View
import io.flutter.embedding.android.RenderMode
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import androidx.activity.result.contract.ActivityResultContracts
import android.content.Context
import android.app.UiModeManager
import android.content.Intent
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.speech.tts.TextToSpeech
import android.util.Base64
import java.security.KeyStore
import java.security.SecureRandom
import java.util.Locale
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
class MainActivity: FlutterFragmentActivity() {
    // The window behind Flutter uses the app's own background colour (light or
    // dark as chosen in the app, not by the phone), so returning to the app
    // never flashes a different colour before the first frame is drawn.
    private fun applyWindowColor(color: Int) {
        window.setBackgroundDrawable(ColorDrawable(color))
        window.decorView.setBackgroundColor(color)
    }

    /** Status and navigation bars in the app's colours (not the phone's). */
    @Suppress("DEPRECATION")
    private fun applyBars(status: Int, nav: Int, dark: Boolean) {
        window.statusBarColor = status
        window.navigationBarColor = nav
        var flags = window.decorView.systemUiVisibility
        flags = if (dark) flags and View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR.inv()
                else flags or View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            flags = if (dark) flags and View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR.inv()
                    else flags or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        }
        window.decorView.systemUiVisibility = flags
    }

    /**
     * Tells Android the app's own light/dark choice (Android 12 and later).
     * Android remembers it, so the window it shows while the app is starting
     * is already dark (or light) as chosen in the app, not as set on the
     * phone. "auto" follows the phone.
     */
    private fun applyAppNightMode(mode: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        try {
            val ui = getSystemService(UiModeManager::class.java) ?: return
            ui.setApplicationNightMode(when (mode) {
                "dark" -> UiModeManager.MODE_NIGHT_YES
                "light" -> UiModeManager.MODE_NIGHT_NO
                else -> UiModeManager.MODE_NIGHT_AUTO
            })
        } catch (_: Exception) {}
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // The saved colours are applied before the first frame is drawn.
        super.onCreate(savedInstanceState)
        val prefs = getSharedPreferences("mywallet_ui", Context.MODE_PRIVATE)
        if (prefs.contains("windowColor")) applyWindowColor(prefs.getInt("windowColor", 0))
        if (prefs.contains("statusColor")) applyBars(
            prefs.getInt("statusColor", 0), prefs.getInt("navColor", 0), prefs.getBoolean("dark", false))
    }

    // Draw through a texture instead of a SurfaceView: a SurfaceView is torn
    // down while the app is in the background and shows an empty frame on
    // return; the texture keeps the last frame until the next one is ready.
    override fun getRenderMode(): RenderMode = RenderMode.texture

    private var folderResult: MethodChannel.Result? = null
    /** Lets the user choose a folder for automatic backups and keeps write access to it. */
    private val folderPicker = registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
        val pending = folderResult
        folderResult = null
        if (uri == null) { pending?.success(null); return@registerForActivityResult }
        try {
            contentResolver.takePersistableUriPermission(uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            pending?.success(mapOf("uri" to uri.toString(), "name" to folderName(uri)))
        } catch (e: Exception) { pending?.error("FOLDER", e.toString(), null) }
    }

    private fun folderName(tree: Uri): String {
        val id = DocumentsContract.getTreeDocumentId(tree)
        val doc = DocumentsContract.buildDocumentUriUsingTree(tree, id)
        contentResolver.query(doc, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) return it.getString(0) ?: id
        }
        return id.substringAfterLast(':').ifEmpty { id }
    }

    private fun canWrite(tree: Uri) = contentResolver.persistedUriPermissions.any { it.uri == tree && it.isWritePermission }

    /** Writes one backup file into the chosen folder, then keeps only the newest [keep] automatic backups. */
    private fun writeBackup(tree: Uri, name: String, bytes: ByteArray, keep: Int) {
        if (!canWrite(tree)) throw IllegalStateException("NO_ACCESS")
        val treeId = DocumentsContract.getTreeDocumentId(tree)
        val parent = DocumentsContract.buildDocumentUriUsingTree(tree, treeId)
        val file = DocumentsContract.createDocument(contentResolver, parent, "application/json", name)
            ?: throw IllegalStateException("CREATE_FAILED")
        contentResolver.openOutputStream(file, "w")?.use { it.write(bytes) } ?: throw IllegalStateException("WRITE_FAILED")
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, treeId)
        val autos = mutableListOf<Pair<String, String>>()
        contentResolver.query(children, arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)?.use {
            while (it.moveToNext()) {
                val display = it.getString(1) ?: continue
                if (display.startsWith("MyWallet-auto-") && display.endsWith(".json")) autos.add(Pair(it.getString(0), display))
            }
        }
        autos.sortByDescending { it.second }
        for (old in autos.drop(maxOf(1, keep))) {
            try { DocumentsContract.deleteDocument(contentResolver, DocumentsContract.buildDocumentUriUsingTree(tree, old.first)) }
            catch (_: Exception) {}
        }
    }
    private var speaker: TextToSpeech? = null
    private var pendingSpeech: Pair<String, String>? = null
    private var speechReady = false
    private fun speak(text: String, language: String) {
        val engine = speaker ?: return
        engine.language = Locale.forLanguageTag(language)
        engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "wallet-answer")
    }

    /** Keystore-held AES key that wraps the wallet data key. It never leaves the Keystore. */
    private fun masterKey(): SecretKey {
        val alias = "mywallet_master_v1"
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getEntry(alias, null) as? KeyStore.SecretKeyEntry)?.let { return it.secretKey }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build())
        return generator.generateKey()
    }

    /** 32-byte data key, stored only in wrapped (encrypted) form. Never regenerated once created. */
    @Synchronized
    private fun walletKey(): ByteArray {
        val prefs = getSharedPreferences("mywallet_keys", Context.MODE_PRIVATE)
        val master = masterKey()
        val stored = prefs.getString("dataKey", null)
        if (stored != null) {
            val raw = Base64.decode(stored, Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, master, GCMParameterSpec(128, raw.copyOfRange(0, 12)))
            return cipher.doFinal(raw.copyOfRange(12, raw.size))
        }
        val key = ByteArray(32).also { SecureRandom().nextBytes(it) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, master)
        val wrapped = cipher.iv + cipher.doFinal(key)
        if (!prefs.edit().putString("dataKey", Base64.encodeToString(wrapped, Base64.NO_WRAP)).commit())
            throw IllegalStateException("Unable to store the wallet key")
        return key
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mywallet/platform").setMethodCallHandler { call, result ->
            when(call.method) {
                "windowColor" -> {
                    val args = call.arguments as Map<*, *>
                    val color = (args["background"] as Number).toLong().toInt()
                    val status = (args["status"] as Number).toLong().toInt()
                    val nav = (args["nav"] as Number).toLong().toInt()
                    val dark = args["dark"] == true
                    val mode = args["mode"] as? String ?: "auto"
                    val pal = args["pal"] as? String ?: ""
                    applyWindowColor(color)
                    val ui = getSharedPreferences("mywallet_ui", Context.MODE_PRIVATE)
                    val modeChanged = ui.getString("mode", null) != mode
                    ui.edit()
                        .putInt("windowColor", color).putInt("statusColor", status)
                        .putInt("navColor", nav).putBoolean("dark", dark)
                        .putString("mode", mode).putString("pal", pal).apply()
                    if (modeChanged) applyAppNightMode(mode)
                    result.success(null)
                }
                "bootTheme" -> {
                    val ui = getSharedPreferences("mywallet_ui", Context.MODE_PRIVATE)
                    if (!ui.contains("mode")) result.success(null)
                    else result.success(mapOf(
                        "mode" to ui.getString("mode", "auto"),
                        "pal" to ui.getString("pal", "")))
                }
                "secure" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                "pickBackupFolder" -> {
                    folderResult?.success(null)
                    folderResult = result
                    try { folderPicker.launch(null) }
                    catch (e: Exception) { folderResult = null; result.error("FOLDER", e.toString(), null) }
                }
                "backupFolderOk" -> {
                    try { result.success(canWrite(Uri.parse(call.argument<String>("uri") ?: ""))) }
                    catch (e: Exception) { result.success(false) }
                }
                "writeBackup" -> {
                    val uri = call.argument<String>("uri") ?: ""
                    val name = call.argument<String>("name") ?: "MyWallet-auto.json"
                    val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
                    val keep = call.argument<Int>("keep") ?: 5
                    val main = Handler(Looper.getMainLooper())
                    Thread {
                        try {
                            writeBackup(Uri.parse(uri), name, bytes, keep)
                            main.post { result.success(true) }
                        } catch (e: Throwable) {
                            main.post { result.error("BACKUP", e.message ?: e.toString(), null) }
                        }
                    }.start()
                }
                "walletKey" -> {
                    try { result.success(walletKey()) }
                    catch (e: Exception) { result.error("KEY", e.toString(), null) }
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
                            else { speaker?.shutdown(); speaker = null }
                            pendingSpeech = null
                        }
                    }
                    result.success(null)
                }
                "stopSpeaking" -> {pendingSpeech = null; speaker?.stop(); result.success(null)}
                "voiceSettings" -> {
                    try { startActivity(Intent(Settings.ACTION_VOICE_INPUT_SETTINGS)) }
                    catch (e: Exception) {
                        // Some phones have no voice-input settings screen; never crash here.
                        try { startActivity(Intent(Settings.ACTION_SETTINGS)) } catch (_: Exception) {}
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onDestroy() {speaker?.stop(); speaker?.shutdown(); super.onDestroy()}
}
