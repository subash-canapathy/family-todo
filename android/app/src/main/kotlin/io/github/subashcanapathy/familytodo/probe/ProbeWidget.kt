package io.github.subashcanapathy.familytodo.probe

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import io.github.subashcanapathy.familytodo.MainActivity
import io.github.subashcanapathy.familytodo.R

/** A widget with one made-up task. A tap opens the app. */
class ProbeWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val views = RemoteViews(context.packageName, R.layout.probe_widget)
        views.setTextViewText(R.id.probe_widget_task, "Made-up task: oat milk")
        views.setOnClickPendingIntent(R.id.probe_widget, open)
        manager.updateAppWidget(ids, views)
    }
}
