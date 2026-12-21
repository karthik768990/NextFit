package dev.nextfit.brand

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.RemoteViews

/** Today's logo and outfit on the home screen. */
class DayWidget : AppWidgetProvider() {
    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) = Brand.refresh(c.applicationContext)

    override fun onAppWidgetOptionsChanged(c: Context, m: AppWidgetManager, id: Int, o: Bundle) = m.updateAppWidget(id, views(c, height(o)))

    companion object {
        const val HOME = "dev.nextfit.nextfit.HOME"

        fun updateAll(c: Context) {
            val m = AppWidgetManager.getInstance(c) ?: return // a few devices have no widgets
            val ids = m.getAppWidgetIds(ComponentName(c, DayWidget::class.java))
            for (id in ids) m.updateAppWidget(id, views(c, height(m.getAppWidgetOptions(id))))
        }

        /** In dp, with the phone upright. Launchers that do not tell get the normal size. */
        private fun height(o: Bundle?) = o?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)?.takeIf { it > 0 } ?: 140

        fun views(c: Context, height: Int): RemoteViews {
            val small = height < 100
            val look = Brand.now(c)
            val (card, logo, line) = when (look.variant) {
                "casual" -> Triple(R.drawable.brand_card_casual, if (small) R.drawable.brand_mark_casual else R.drawable.brand_lockup_casual, R.color.brand_line_casual)
                "dayoff" -> Triple(R.drawable.brand_card_dayoff, if (small) R.drawable.brand_mark_dayoff else R.drawable.brand_lockup_dayoff, R.color.brand_line_dayoff)
                else -> Triple(R.drawable.brand_card_classic, if (small) R.drawable.brand_mark_classic else R.drawable.brand_lockup_classic, R.color.brand_line_classic)
            }
            // MainActivity itself and not an icon's alias, which may be switched off by the time it is pressed.
            val open = Intent(HOME).setClassName(c.packageName, "dev.nextfit.nextfit.MainActivity").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            return RemoteViews(c.packageName, if (small) R.layout.day_widget_small else R.layout.day_widget).apply {
                // As many whole lines as there is room for next to or below the logo, also with a large font.
                val scale = c.resources.configuration.fontScale
                setInt(R.id.line, "setMaxLines", ((if (small) height / 17f else (height - 70) / 20f) / scale).toInt().coerceIn(1, 3))
                setInt(R.id.card, "setBackgroundResource", card)
                setImageViewResource(R.id.logo, logo)
                setTextViewText(R.id.line, look.line ?: c.getString(R.string.widget_empty))
                setTextColor(R.id.line, c.getColor(line))
                setOnClickPendingIntent(R.id.card, PendingIntent.getActivity(c, 0, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            }
        }
    }
}
