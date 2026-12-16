package com.ashraf.workTime

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import androidx.core.app.NotificationCompat

class AttendanceAlarmReceiver : BroadcastReceiver() {

    companion object {
        const val CHANNEL_ID = "attendance_reminder_channel_v2"
        private const val CHANNEL_NAME = "تنبيهات التمام اليومي"
        private const val CHANNEL_DESC = "تذكير يومي لتسجيل حضور وانصراف العمال"

        fun showNotification(
            context: Context,
            id: Int,
            title: String,
            body: String
        ) {
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val existing = manager.getNotificationChannel(CHANNEL_ID)
                if (existing == null) {
                    val channel = NotificationChannel(
                        CHANNEL_ID,
                        CHANNEL_NAME,
                        NotificationManager.IMPORTANCE_HIGH
                    ).apply {
                        description = CHANNEL_DESC
                        enableVibration(true)
                        enableLights(true)
                        lightColor = Color.parseColor("#EA580C")
                    }
                    manager.createNotificationChannel(channel)
                }
            }

            val launchIntent = context.packageManager
                .getLaunchIntentForPackage(context.packageName)
                ?.apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                }
                ?: Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                }

            val contentIntent = PendingIntent.getActivity(
                context,
                id,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val smallIconRes = context.resources.getIdentifier(
                "ic_stat_notification",
                "drawable",
                context.packageName
            ).let { resId -> if (resId != 0) resId else context.applicationInfo.icon }

            val notification = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(smallIconRes)
                .setColor(Color.parseColor("#EA580C"))
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setDefaults(NotificationCompat.DEFAULT_ALL)
                .setAutoCancel(true)
                .setContentIntent(contentIntent)
                .build()

            manager.notify(id, notification)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(AttendanceAlarmScheduler.EXTRA_ID, 1001)
        val title = intent.getStringExtra(AttendanceAlarmScheduler.EXTRA_TITLE)
            ?: "تذكير التمام اليومي 📋"
        val body = intent.getStringExtra(AttendanceAlarmScheduler.EXTRA_BODY)
            ?: "حان وقت تسجيل حضور وانصراف العمال لليوم."
        val hour = intent.getIntExtra(AttendanceAlarmScheduler.EXTRA_HOUR, -1)
        val minute = intent.getIntExtra(AttendanceAlarmScheduler.EXTRA_MINUTE, -1)

        showNotification(context, id, title, body)

        // Immediately schedule tomorrow's exact alarm so it repeats reliably in Doze mode
        if (hour in 0..23 && minute in 0..59) {
            AttendanceAlarmScheduler.schedule(
                context = context,
                id = id,
                title = title,
                body = body,
                hour = hour,
                minute = minute,
                forceNextDay = true
            )
        }
    }
}
