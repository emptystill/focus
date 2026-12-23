package com.focusapp.focus_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/** Widget de pantalla de inicio: días de racha y estado de la protección. */
class StreakWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { render(context, manager, it) }
    }

    companion object {
        const val KEY_STREAK_START = "widget_streak_start"
        private const val DAY_MS = 24 * 60 * 60 * 1000L

        fun updateAll(context: Context) {
            try {
                val manager = AppWidgetManager.getInstance(context) ?: return
                val ids = manager.getAppWidgetIds(ComponentName(context, StreakWidget::class.java))
                ids.forEach { render(context, manager, it) }
            } catch (_: Exception) {
            }
        }

        private fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val prefs = context.getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)
            val start = prefs.getLong(KEY_STREAK_START, 0L)
            val days = if (start > 0) maxOf(0L, (System.currentTimeMillis() - start) / DAY_MS) else 0L

            val views = RemoteViews(context.packageName, R.layout.streak_widget)
            views.setTextViewText(R.id.widget_days, days.toString())
            views.setTextViewText(R.id.widget_label, if (days == 1L) "día limpio" else "días limpios")
            views.setTextViewText(
                R.id.widget_status,
                if (BlockerVpnService.isRunning) "🛡 Protegido" else "⚠ Sin protección",
            )
            val open = PendingIntent.getActivity(
                context,
                2,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, open)
            manager.updateAppWidget(id, views)
        }
    }
}
