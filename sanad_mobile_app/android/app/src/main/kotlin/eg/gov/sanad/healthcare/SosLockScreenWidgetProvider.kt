package eg.gov.sanad.healthcare

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/**
 * One-Tap Elderly SOS Lock-Screen / Home-Screen Widget (`SANAD Master 02 & Master 04 Section 1.3`).
 */
class SosLockScreenWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (widgetId in appWidgetIds) {
            val sosIntent = Intent(context, MainActivity::class.java).apply {
                action = "eg.gov.sanad.healthcare.OPEN_SOS_HUB"
                putExtra("sanad_initial_route", "/sos/hub")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                widgetId,
                sosIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val views = RemoteViews(context.packageName, R.layout.sos_lock_screen_widget).apply {
                setOnClickPendingIntent(R.id.sanad_sos_widget_root, pendingIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
