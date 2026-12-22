package dev.nextfit.nextfit

import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.core.content.IntentCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/** Hands a picture or a shop link that was shared from another app to the Dart side, once. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        updates(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nextfit/share").setMethodCallHandler { call, result ->
            if (call.method != "take") return@setMethodCallHandler result.notImplemented()
            when (val got = shared()) {
                is Uri -> thread {
                    val answer = runCatching { copy(got) }
                    Handler(Looper.getMainLooper()).post {
                        answer.fold({ result.success(mapOf("path" to it)) }, { result.error("share", "The shared picture could not be read.", null) })
                    }
                }
                is String -> result.success(mapOf("text" to got))
                else -> result.success(null)
            }
        }
    }

    private fun updates(engine: FlutterEngine) = MethodChannel(engine.dartExecutor.binaryMessenger, "nextfit/update").setMethodCallHandler { call, result ->
        when (call.method) {
            "version" -> result.success(Update.version(this))
            "allowed" -> result.success(Update.allowed(this))
            "askToAllow" -> result.success(Update.askToAllow(this).let { null })
            "install" -> thread {
                val answer = runCatching { Update.install(applicationContext, call.argument<String>("path")!!) }
                Handler(Looper.getMainLooper()).post {
                    answer.fold({ result.success(null) }, { result.error("install", "The update could not be started: ${it.message}", null) })
                }
            }
            else -> result.notImplemented()
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    /** A picture (Uri), the text of a shared link (String), or nothing. */
    private fun shared(): Any? {
        val i = intent ?: return null
        if (i.action != Intent.ACTION_SEND || i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        val uri = IntentCompat.getParcelableExtra(i, Intent.EXTRA_STREAM, Uri::class.java)
        val text = listOfNotNull(i.getStringExtra(Intent.EXTRA_SUBJECT), i.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()).joinToString("\n").take(2000)
        setIntent(Intent(this, javaClass)) // taken: turning the phone must not add it twice
        if (uri == null) return text.ifBlank { null }
        // Only content from other apps. A file path could point into this app's own private folder.
        return uri?.takeIf { it.scheme == "content" && it.authority?.startsWith(packageName) != true }
    }

    private fun copy(uri: Uri): String {
        val end = when (contentResolver.getType(uri)) { "image/png" -> "png"; "image/webp" -> "webp"; "image/heic", "image/heif" -> "heic"; else -> "jpg" }
        val out = File(cacheDir, "shared-${System.currentTimeMillis()}.$end")
        contentResolver.openInputStream(uri)!!.use { from -> out.outputStream().use { from.copyTo(it) } }
        return out.path
    }
}
