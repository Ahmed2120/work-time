package com.ashraf.workTime

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import androidx.core.app.NotificationCompat

object BackupNotificationHelper {
    private const val PROGRESS_CHANNEL_ID = "backup_progress_channel"
    private const val PROGRESS_CHANNEL_NAME = "تقدم النسخ الاحتياطي"
    private const val STATUS_CHANNEL_ID = "backup_status_channel"
    private const val STATUS_CHANNEL_NAME = "حالة النسخ الاحتياطي"
    private const val NOTIFICATION_ID = 2002

    private fun ensureChannels(context: Context, manager: NotificationManager) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            if (manager.getNotificationChannel(PROGRESS_CHANNEL_ID) == null) {
                val progressChannel = NotificationChannel(
                    PROGRESS_CHANNEL_ID,
                    PROGRESS_CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    description = "يعرض نسبة التقدم أثناء رفع النسخة الاحتياطية"
                    setSound(null, null)
                    enableVibration(false)
                }
                manager.createNotificationChannel(progressChannel)
            }

            if (manager.getNotificationChannel(STATUS_CHANNEL_ID) == null) {
                val statusChannel = NotificationChannel(
                    STATUS_CHANNEL_ID,
                    STATUS_CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "إشعارات اكتمال أو تعذر النسخ الاحتياطي"
                    enableLights(true)
                    lightColor = Color.parseColor("#EA580C")
                }
                manager.createNotificationChannel(statusChannel)
            }
        }
    }

    private fun buildContentIntent(context: Context): PendingIntent {
        val launchIntent = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            ?: Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }

        return PendingIntent.getActivity(
            context,
            NOTIFICATION_ID,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun smallIcon(context: Context): Int {
        val resId = context.resources.getIdentifier(
            "ic_stat_notification",
            "drawable",
            context.packageName
        )
        return if (resId != 0) resId else context.applicationInfo.icon
    }

    fun showProgress(
        context: Context,
        title: String,
        body: String,
        progress: Int,
        max: Int
    ) {
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        ensureChannels(context, manager)

        val indeterminate = progress < 0 || max <= 0
        val notification = NotificationCompat.Builder(context, PROGRESS_CHANNEL_ID)
            .setSmallIcon(smallIcon(context))
            .setColor(Color.parseColor("#EA580C"))
            .setContentTitle(title)
            .setContentText(body)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setSilent(true)
            .setProgress(if (indeterminate) 0 else max, if (indeterminate) 0 else progress, indeterminate)
            .setContentIntent(buildContentIntent(context))
            .build()

        manager.notify(NOTIFICATION_ID, notification)
    }

    fun showComplete(context: Context, title: String, body: String) {
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        ensureChannels(context, manager)

        val notification = NotificationCompat.Builder(context, STATUS_CHANNEL_ID)
            .setSmallIcon(smallIcon(context))
            .setColor(Color.parseColor("#16A34A"))
            .setContentTitle(title)
            .setContentText(body)
            .setOngoing(false)
            .setAutoCancel(true)
            .setProgress(0, 0, false)
            .setContentIntent(buildContentIntent(context))
            .build()

        manager.notify(NOTIFICATION_ID, notification)
    }

    fun showError(context: Context, title: String, body: String) {
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        ensureChannels(context, manager)

        val notification = NotificationCompat.Builder(context, STATUS_CHANNEL_ID)
            .setSmallIcon(smallIcon(context))
            .setColor(Color.parseColor("#DC2626"))
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setOngoing(false)
            .setAutoCancel(true)
            .setProgress(0, 0, false)
            .setContentIntent(buildContentIntent(context))
            .build()

        manager.notify(NOTIFICATION_ID, notification)
    }

    fun cancel(context: Context) {
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.cancel(NOTIFICATION_ID)
    }
}
