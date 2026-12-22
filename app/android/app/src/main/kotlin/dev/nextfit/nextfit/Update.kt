package dev.nextfit.nextfit

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import android.widget.Toast
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.IntentCompat
import androidx.core.content.pm.PackageInfoCompat
import dev.nextfit.brand.Screen
import java.io.File

/**
 * Installs a new NextFit that the app downloaded from the user's own server. Android's package installer does the work and
 * asks the user to confirm; from Android 12 on, an update to an app that NextFit installed itself may go through without asking.
 */
object Update {
    private const val CHANNEL = "updates"

    fun version(c: Context): Map<String, Any> {
        val info = c.packageManager.getPackageInfo(c.packageName, 0)
        return mapOf("name" to (info.versionName ?: ""), "build" to PackageInfoCompat.getLongVersionCode(info))
    }

    /** "Install unknown apps" for NextFit. Always allowed before Android 8; the app needs Android 8 anyway. */
    fun allowed(c: Context) = c.packageManager.canRequestPackageInstalls()

    fun askToAllow(c: Context) = c.startActivity(
        Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${c.packageName}")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))

    fun install(c: Context, path: String) {
        val apk = File(path)
        val installer = c.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(c.packageName)
            setSize(apk.length())
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }
        val id = installer.createSession(params)
        try {
            installer.openSession(id).use { s ->
                apk.inputStream().use { from -> s.openWrite("nextfit.apk", 0, apk.length()).use { to -> from.copyTo(to); s.fsync(to) } }
                // Mutable: the installer adds the result to it.
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0)
                s.commit(PendingIntent.getBroadcast(c, id, Intent(c, UpdateStatus::class.java).setPackage(c.packageName), flags).intentSender)
            }
        } catch (e: Exception) {
            installer.abandonSession(id)
            throw e
        }
    }

    fun channel(c: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            c.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "App updates", NotificationManager.IMPORTANCE_DEFAULT).apply { description = "When a new NextFit is ready or installed" })
    }

    fun notify(c: Context, id: Int, title: String, text: String, tap: PendingIntent) {
        if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        channel(c)
        NotificationManagerCompat.from(c).notify(id, NotificationCompat.Builder(c, CHANNEL)
            .setSmallIcon(dev.nextfit.brand.R.drawable.ic_stat_classic).setContentTitle(title).setContentText(text)
            .setContentIntent(tap).setAutoCancel(true).build())
    }
}

/** The answer of Android's package installer. */
class UpdateStatus : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        when (val status = i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirm = IntentCompat.getParcelableExtra(i, Intent.EXTRA_INTENT, Intent::class.java) ?: return
                confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                if (Screen.inUse(c)) c.startActivity(confirm)
                else Update.notify(c, 41, "Finish the NextFit update", "Tap to install it.",
                    PendingIntent.getActivity(c, 41, confirm, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            }
            PackageInstaller.STATUS_SUCCESS -> Unit // Android restarts the app; UpdateDone says so
            PackageInstaller.STATUS_FAILURE_ABORTED -> Toast.makeText(c, "The update was cancelled.", Toast.LENGTH_LONG).show()
            else -> {
                val why = i.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
                Log.w("NextFit", "update failed: $status $why")
                Toast.makeText(c, "The update could not be installed ($status). Try again in Settings → App updates.", Toast.LENGTH_LONG).show()
            }
        }
    }
}

/** After any update: says so, because the app was closed for it. */
class UpdateDone : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        if (i.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        val open = PendingIntent.getActivity(c, 40, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE)
        Update.notify(c, 40, "NextFit is updated", "Version ${Update.version(c)["name"]}. Tap to open it.", open)
    }
}
