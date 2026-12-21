package dev.nextfit.nextfit

import android.app.Activity
import android.app.AlarmManager
import android.app.Application
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.drawable.AdaptiveIconDrawable
import android.graphics.drawable.Drawable
import android.os.Looper
import android.view.View
import android.widget.FrameLayout
import android.widget.TextView
import dev.nextfit.brand.Brand
import dev.nextfit.brand.BrandReceiver
import dev.nextfit.brand.DayWidget
import dev.nextfit.brand.Screen
import java.io.File
import java.time.Duration
import java.time.LocalDateTime
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Runs against the app's real manifest and pictures on several Android versions. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [26, 33, 35], qualifiers = "xxhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class BrandTest {
    private val app: Application get() = RuntimeEnvironment.getApplication()
    private val week = """"2026-12-26":["classic","Today · Classic: blue shirt","Tomorrow · Day off"],
        "2026-12-27":["dayoff","Day off","Tomorrow · Casual: navy hoodie, black jeans, white sneakers"],
        "2026-12-28":["casual","Today · Casual: navy hoodie, black jeans, white sneakers","Tomorrow · Classic: navy shirt, beige cotton, black sneakers"],
        "2026-12-29":["classic","Today · Classic: navy shirt, beige cotton, black sneakers","Tomorrow · Casual: tee"]"""

    private fun days(icon: Boolean = true) = """{"icon":$icon,"days":{$week}}"""
    private fun at(day: Int, hour: Int, minute: Int = 0) {
        Brand.clock = { LocalDateTime.of(2026, 12, day, hour, minute) }
    }

    /** What a launcher would list. */
    private fun icons() = app.packageManager.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setPackage(app.packageName), 0)
        .map { it.activityInfo.name.substringAfterLast('.') }

    @Before
    fun start() {
        at(28, 9)
        Screen.watch(app)
    }

    @Test
    fun `exactly one icon, and it follows the day at midnight`() {
        assertEquals(listOf("LauncherClassic"), icons())
        Brand.save(app, days())
        assertEquals(listOf("LauncherCasual"), icons())
        at(28, 23, 59)
        Brand.refresh(app)
        assertEquals("the evening text shows tomorrow, the icon does not", listOf("LauncherCasual"), icons())
        at(29, 0)
        app.sendBroadcast(Intent(app, BrandReceiver::class.java))
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(listOf("LauncherClassic"), icons())
        at(27, 12)
        Brand.refresh(app)
        assertEquals(listOf("LauncherDayoff"), icons())
    }

    @Test
    fun `with the switch off the icon stays classic`() {
        Brand.save(app, days())
        Brand.save(app, days(icon = false))
        assertEquals(listOf("LauncherClassic"), icons())
        at(27, 12)
        Brand.refresh(app)
        assertEquals(listOf("LauncherClassic"), icons())
        assertEquals("the widget still follows the day", "dayoff", Brand.now(app).variant)
    }

    @Test
    fun `the icon waits until the app is left`() {
        val screen = Robolectric.buildActivity(Activity::class.java).create().start().resume()
        Brand.save(app, days())
        assertEquals(listOf("LauncherClassic"), icons())
        screen.pause().stop()
        assertEquals(listOf("LauncherClassic"), icons())
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(3))
        assertEquals(listOf("LauncherCasual"), icons())
    }

    @Test
    fun `notifications and the widget open the app whatever the icon is`() {
        for (day in 26..29) {
            at(day, 9)
            Brand.save(app, days())
            assertEquals("dev.nextfit.nextfit.MainActivity", app.packageManager.getLaunchIntentForPackage(app.packageName)!!.component!!.className)
        }
        assertNotNull(app.packageManager.getActivityInfo(ComponentName(app, "dev.nextfit.nextfit.MainActivity"), 0))
    }

    @Test
    fun `the alarm is at 7 PM, then at midnight, and comes back after a restart`() {
        val alarms = shadowOf(app.getSystemService(AlarmManager::class.java))
        fun next() = LocalDateTime.ofInstant(java.time.Instant.ofEpochMilli(alarms.scheduledAlarms.single().triggerAtMs), ZoneId.systemDefault())
        Brand.save(app, days())
        assertEquals(LocalDateTime.of(2026, 12, 28, 19, 0), next())
        at(28, 19)
        Brand.refresh(app)
        assertEquals(LocalDateTime.of(2026, 12, 29, 0, 0), next())
        assertEquals(LocalDateTime.of(2027, 1, 1, 0, 0), Brand.next(LocalDateTime.of(2026, 12, 31, 23, 59)))
        for (what in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_TIME_CHANGED)) {
            val heard = app.packageManager.queryBroadcastReceivers(Intent(what).setPackage(app.packageName), 0).map { it.activityInfo.name }
            assertTrue("$what: $heard", BrandReceiver::class.java.name in heard)
            alarms.scheduledAlarms.toList().forEach { a -> app.getSystemService(AlarmManager::class.java).cancel(a.operation!!) }
            BrandReceiver().onReceive(app, Intent(what))
            assertEquals(LocalDateTime.of(2026, 12, 29, 0, 0), next())
        }
    }

    @Test
    fun `the widget shows the day, and tomorrow from 7 PM on`() {
        val m = AppWidgetManager.getInstance(app)
        val id = shadowOf(m).createWidget(DayWidget::class.java, dev.nextfit.brand.R.layout.day_widget)
        fun line() = shadowOf(m).getViewFor(id).findViewById<TextView>(dev.nextfit.brand.R.id.line)
        assertEquals("Open NextFit to plan your week", line().text)
        Brand.save(app, days())
        assertEquals("Today · Casual: navy hoodie, black jeans, white sneakers", line().text)
        assertEquals(Color.parseColor("#C9A227"), line().currentTextColor)
        at(28, 19)
        Brand.refresh(app)
        assertEquals("Tomorrow · Classic: navy shirt, beige cotton, black sneakers", line().text)
        assertEquals("the logo stays on today", Color.parseColor("#C9A227"), line().currentTextColor)
        at(27, 12)
        Brand.refresh(app)
        assertEquals("Day off", line().text)
    }

    @Test
    fun `days that ran out or cannot be read do not break anything`() {
        Brand.save(app, days())
        Brand.clock = { LocalDateTime.of(2027, 6, 1, 9, 0) }
        Brand.refresh(app)
        assertEquals(listOf("LauncherClassic"), icons())
        app.getSharedPreferences("nextfit_brand", 0).edit().putString("days", "broken").commit()
        Brand.refresh(app)
        assertEquals("classic", Brand.now(app).variant)
    }

    /** SHOTS=folder saves pictures drawn by Android's own code. */
    @Test
    fun `icons and widget can be drawn`() {
        for ((day, hour, v) in listOf(Triple(29, 9, "classic"), Triple(28, 19, "casual"), Triple(27, 9, "dayoff"))) {
            at(day, hour)
            Brand.save(app, days())
            val icon = app.packageManager.getActivityIcon(ComponentName(app.packageName, "dev.nextfit.nextfit.Launcher" + v.replaceFirstChar { it.uppercase() }))
            assertTrue(icon is AdaptiveIconDrawable)
            save("icon_$v", icon, 288, 288)
            if (android.os.Build.VERSION.SDK_INT >= 33) {
                val mono = (icon as AdaptiveIconDrawable).monochrome!!
                mono.setTint(Color.parseColor("#223A66"))
                save("themed_$v", mono, 432, 432)
            }
            for ((name, w, h) in listOf(Triple("widget", 320, 150), Triple("widget_low", 300, 110), Triple("widget_small", 190, 60))) {
                val view = DayWidget.views(app, h).apply(app, FrameLayout(app))
                val d = app.resources.displayMetrics.density
                view.measure(View.MeasureSpec.makeMeasureSpec((w * d).toInt(), View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec((h * d).toInt(), View.MeasureSpec.EXACTLY))
                view.layout(0, 0, view.measuredWidth, view.measuredHeight)
                val b = Bitmap.createBitmap(view.measuredWidth, view.measuredHeight, Bitmap.Config.ARGB_8888)
                view.draw(Canvas(b))
                write("${name}_$v", b)
                val line = view.findViewById<TextView>(dev.nextfit.brand.R.id.line)
                val logo = view.findViewById<View>(dev.nextfit.brand.R.id.logo)
                assertTrue("$name: whole lines only", line.height >= line.layout.height && line.bottom <= view.height && line.top >= 0)
                assertTrue("$name: the logo has its place", logo.height == (40 * d).toInt() && logo.top >= 0 && (logo.bottom <= line.top || logo.right <= line.left))
            }
        }
        save("splash", app.getDrawable(R.drawable.launch_background)!!, 1080, 1920)
    }

    private fun save(name: String, d: Drawable, w: Int, h: Int) {
        val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, w, h)
        d.draw(Canvas(b))
        write(name, b)
    }

    private fun write(name: String, b: Bitmap) {
        assertTrue(name, (0 until b.width step 7).any { x -> (0 until b.height step 7).any { y -> b.getPixel(x, y) != b.getPixel(b.width / 2, 1) } })
        val dir = System.getProperty("shots").orEmpty()
        if (dir.isNotEmpty() && android.os.Build.VERSION.SDK_INT == 35) File(dir, "$name.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }
}
