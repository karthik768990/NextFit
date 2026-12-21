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

/** Hands a picture that was shared from another app to the Dart side, once. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nextfit/share").setMethodCallHandler { call, result ->
            if (call.method != "take") return@setMethodCallHandler result.notImplemented()
            val uri = shared() ?: return@setMethodCallHandler result.success(null)
            thread {
                val answer = runCatching { copy(uri) }
                Handler(Looper.getMainLooper()).post {
                    answer.fold({ result.success(it) }, { result.error("share", "The shared picture could not be read.", null) })
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    private fun shared(): Uri? {
        val i = intent ?: return null
        if (i.action != Intent.ACTION_SEND || i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        val uri = IntentCompat.getParcelableExtra(i, Intent.EXTRA_STREAM, Uri::class.java)
        setIntent(Intent(this, javaClass)) // taken: turning the phone must not add it twice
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
