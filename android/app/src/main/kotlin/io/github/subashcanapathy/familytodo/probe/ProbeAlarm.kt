package io.github.subashcanapathy.familytodo.probe

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import io.github.subashcanapathy.familytodo.R

/** Shows a notification when the alarm goes off. Android starts it without the app or Flutter. */
class ProbeAlarm : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val late = System.currentTimeMillis() - intent.getLongExtra(DUE, 0)
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Test reminders", NotificationManager.IMPORTANCE_HIGH),
        )
        val notification = Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Family ToDo test")
            .setContentText("Made-up reminder: buy oat milk")
            .build()
        manager.notify(1, notification)
        prefs(context).edit().putLong(LATE, late).apply()
    }

    companion object {
        const val DUE = "due"
        private const val LATE = "late"
        private const val CHANNEL = "probe"

        private fun prefs(context: Context) = context.getSharedPreferences("probe", Context.MODE_PRIVATE)

        fun forget(context: Context) {
            context.getSystemService(NotificationManager::class.java).cancel(1)
            prefs(context).edit().clear().apply()
        }

        fun last(context: Context): String {
            val late = prefs(context).getLong(LATE, -1)
            return if (late < 0) "No alarm yet" else "The last alarm came $late ms late"
        }
    }
}
