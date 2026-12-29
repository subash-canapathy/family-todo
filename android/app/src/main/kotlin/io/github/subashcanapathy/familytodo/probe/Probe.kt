package io.github.subashcanapathy.familytodo.probe

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Android's part of the throwaway probe (issue #79, task 1.2d). Goes away with lib/probe. */
class Probe(private val activity: Activity) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setAlarm" -> result.success(setAlarm(call.arguments as Int))
            "openAlarmSettings" -> result.success(openAlarmSettings())
            "lastAlarm" -> result.success(ProbeAlarm.last(activity))
            "addWidget" -> result.success(addWidget())
            else -> result.notImplemented()
        }
    }

    private val alarms get() = activity.getSystemService(AlarmManager::class.java)

    private fun mayBeExact() = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()

    private fun setAlarm(seconds: Int): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
            return "Allow notifications, then press the button again"
        }
        if (!mayBeExact()) return "Exact alarms are not allowed yet"
        ProbeAlarm.forget(activity)
        val due = System.currentTimeMillis() + seconds * 1000L
        val intent = Intent(activity, ProbeAlarm::class.java).putExtra(ProbeAlarm.DUE, due)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        alarms.setExactAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP, due, PendingIntent.getBroadcast(activity, 0, intent, flags),
        )
        return "Alarm set, close the app now"
    }

    private fun openAlarmSettings(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return "This Android version needs no permission"
        val app = Uri.fromParts("package", activity.packageName, null)
        activity.startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, app))
        return "Exact alarms allowed before: ${mayBeExact()}"
    }

    private fun addWidget(): String {
        val asked = activity.getSystemService(AppWidgetManager::class.java)
            .requestPinAppWidget(ComponentName(activity, ProbeWidget::class.java), null, null)
        return if (asked) "Android asks where to put the widget" else "This home screen can't add widgets from an app"
    }
}
