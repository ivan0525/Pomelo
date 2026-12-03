package com.pomelo.pomelo

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/**
 * Pomelo home-screen widget displaying live VPN status and providing a one-tap toggle.
 */
class PomeloAppWidgetProvider : AppWidgetProvider() {
    companion object {
        const val ACTION_TOGGLE = "com.pomelo.pomelo.widget.ACTION_TOGGLE"

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, PomeloAppWidgetProvider::class.java)
            )
            if (ids.isEmpty()) return
            for (id in ids) {
                updateWidget(context, manager, id)
            }
        }

        private fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val state = VpnStateHolder.current
            val views = RemoteViews(context.packageName, R.layout.pomelo_widget)

            val (statusText, actionText) = when (state.status) {
                "connected" -> {
                    context.getString(R.string.widget_status_connected) to
                        context.getString(R.string.widget_action_disconnect)
                }
                "connecting" -> {
                    context.getString(R.string.widget_status_connecting) to
                        context.getString(R.string.widget_action_stop)
                }
                else -> {
                    context.getString(R.string.widget_status_disconnected) to
                        context.getString(R.string.widget_action_connect)
                }
            }

            views.setTextViewText(R.id.widget_status, statusText)
            views.setTextViewText(R.id.widget_action, actionText)

            val openIntent = Intent(context, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val openPending = PendingIntent.getActivity(
                context,
                3001,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, openPending)

            val toggleIntent = Intent(context, PomeloAppWidgetProvider::class.java).apply {
                action = ACTION_TOGGLE
            }
            val togglePending = PendingIntent.getBroadcast(
                context,
                3002,
                toggleIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_action, togglePending)

            manager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (id in appWidgetIds) {
            updateWidget(context, appWidgetManager, id)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_TOGGLE) {
            val current = VpnStateHolder.current
            if (current.status == "connected" || current.status == "connecting") {
                val stopIntent = Intent(context, PomeloVpnService::class.java).apply {
                    action = PomeloVpnService.ACTION_STOP
                }
                context.startService(stopIntent)
            } else {
                if (PomeloVpnService.tryStartLastConfigFromBackground(context)) {
                    return
                }
                val launchIntent = Intent(context, MainActivity::class.java).apply {
                    action = MainActivity.ACTION_SHORTCUT_TOGGLE_VPN
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(launchIntent)
            }
        }
    }
}
