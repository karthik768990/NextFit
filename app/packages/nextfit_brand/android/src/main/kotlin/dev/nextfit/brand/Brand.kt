package dev.nextfit.brand

import android.app.Activity
import android.app.ActivityManager
import android.app.AlarmManager
import android.app.Application
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import org.json.JSONException
import org.json.JSONObject

/** Which of the three looks a day has, and what the widget says. */
data class Look(val variant: String, val line: String?)

/**
 * Dart works out the coming weeks with the app's own planning rules and stores them here. From then on Android can change
 * the icon and the widget on time without starting the app.
 */
object Brand {
    val variants = listOf("classic", "casual", "dayoff")
    private val evening = LocalTime.of(19, 0)

    /** Tests put another time here. */
    var clock: () -> LocalDateTime = { LocalDateTime.now() }

    private fun store(c: Context) = c.getSharedPreferences("nextfit_brand", Context.MODE_PRIVATE)

    fun save(c: Context, json: String) {
        JSONObject(json) // never keep something that cannot be read back
        store(c).edit().putString("days", json).commit() // now: Android may stop the process right after this
        refresh(c)
    }

    fun refresh(c: Context) {
        schedule(c)
        DayWidget.updateAll(c)
        switchIcon(c)
    }

    private fun saved(c: Context) = try {
        store(c).getString("days", null)?.let { JSONObject(it) }
    } catch (e: JSONException) {
        null
    }

    fun now(c: Context): Look {
        val t = clock()
        val day = saved(c)?.optJSONObject("days")?.optJSONArray(t.toLocalDate().toString()) ?: return Look("classic", null)
        return Look(day.getString(0).takeIf { it in variants } ?: "classic", day.getString(if (t.toLocalTime() < evening) 1 else 2))
    }

    // ------------------------------------------------------------ alarm
    /** The next moment at which something looks different: midnight or 7 PM. */
    fun next(t: LocalDateTime): LocalDateTime = if (t.toLocalTime() < evening) t.toLocalDate().atTime(evening) else t.toLocalDate().plusDays(1).atStartOfDay()

    private fun schedule(c: Context) {
        val alarms = c.getSystemService(AlarmManager::class.java)
        val at = next(clock()).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        val wake = PendingIntent.getBroadcast(c, 0, Intent(c, BrandReceiver::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, wake)
        else alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, wake)
    }

    // ------------------------------------------------------------ launcher icon
    private fun alias(c: Context, variant: String) = ComponentName(c.packageName, "dev.nextfit.nextfit.Launcher" + variant.replaceFirstChar { it.uppercase() })

    private fun shown(c: Context, variant: String) = when (c.packageManager.getComponentEnabledSetting(alias(c, variant))) {
        PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> variant == "classic" // as in the manifest
        PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
        else -> false
    }

    /**
     * Android takes the app off the screen when the icon it was opened with is switched off. So this waits while NextFit is on
     * the screen, and while it has only stepped aside for the camera or the photo picker. The next try is when it is left.
     */
    fun switchIcon(c: Context) {
        val want = if (saved(c)?.optBoolean("icon", true) != false) now(c).variant else "classic"
        if (variants.all { shown(c, it) == (it == want) } || Screen.inUse(c)) return
        fun set(v: String, on: Boolean) = c.packageManager.setComponentEnabledSetting(
            alias(c, v), if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        try {
            set(want, true) // first, so that the app never has no icon at all
            for (v in variants) if (v != want && shown(c, v)) set(v, false)
        } catch (e: IllegalArgumentException) {
            Log.w("NextFit", "The launcher icon could not be changed", e)
        }
    }
}

/** Knows whether the app is on the screen, whichever part of it asks. */
object Screen : Application.ActivityLifecycleCallbacks {
    private var app: Application? = null
    private var started = 0
    private val main = Handler(Looper.getMainLooper())

    fun watch(c: Context) {
        val a = c.applicationContext as? Application ?: return
        if (app === a) return
        app = a
        started = 0
        a.registerActivityLifecycleCallbacks(this)
    }

    fun inUse(c: Context) = started > 0 || c.getSystemService(ActivityManager::class.java).appTasks.any {
        try {
            (it.taskInfo?.numActivities ?: 0) > 1 // the camera or the photo picker is open on top
        } catch (e: IllegalArgumentException) {
            false // the task has just been closed
        }
    }

    override fun onActivityStarted(a: Activity) {
        started++
    }

    override fun onActivityStopped(a: Activity) {
        started = maxOf(0, started - 1)
        if (started == 0 && !a.isChangingConfigurations) main.postDelayed({ if (started == 0) app?.let(Brand::switchIcon) }, 2000)
    }

    override fun onActivityCreated(a: Activity, b: Bundle?) = Unit
    override fun onActivityResumed(a: Activity) = Unit
    override fun onActivityPaused(a: Activity) = Unit
    override fun onActivitySaveInstanceState(a: Activity, b: Bundle) = Unit
    override fun onActivityDestroyed(a: Activity) = Unit
}

/** Midnight, 7 PM, and everything that makes Android forget alarms or move the clock. */
class BrandReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) = Brand.refresh(c.applicationContext)
}
