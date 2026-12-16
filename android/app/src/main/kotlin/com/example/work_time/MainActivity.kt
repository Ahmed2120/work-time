package com.ashraf.workTime

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val CHANNEL = "app/attendance_alarms"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scheduleAlarm" -> {
                        val id = (call.argument<Number>("id")?.toInt()) ?: 1001
                        val title = call.argument<String>("title") ?: "تذكير التمام اليومي 📋"
                        val body = call.argument<String>("body") ?: "حان وقت تسجيل حضور وانصراف العمال لليوم."
                        val hour = (call.argument<Number>("hour")?.toInt()) ?: 9
                        val minute = (call.argument<Number>("minute")?.toInt()) ?: 0

                        AttendanceAlarmScheduler.schedule(
                            context = this,
                            id = id,
                            title = title,
                            body = body,
                            hour = hour,
                            minute = minute
                        )
                        result.success(true)
                    }

                    "cancelAlarm" -> {
                        val id = (call.argument<Number>("id")?.toInt()) ?: 1001
                        AttendanceAlarmScheduler.cancel(this, id)
                        result.success(true)
                    }

                    "rescheduleAll" -> {
                        val reminders = call.argument<List<Map<String, Any>>>("reminders")
                        if (reminders != null) {
                            for (item in reminders) {
                                val enabled = (item["enabled"] as? Boolean) ?: true
                                if (!enabled) continue
                                val id = (item["id"] as? Number)?.toInt() ?: 1001
                                val title = (item["title"] as? String) ?: "تذكير التمام اليومي 📋"
                                val body = (item["body"] as? String) ?: "حان وقت تسجيل حضور وانصراف العمال لليوم."
                                val hour = (item["hour"] as? Number)?.toInt() ?: 9
                                val minute = (item["minute"] as? Number)?.toInt() ?: 0
                                AttendanceAlarmScheduler.schedule(this, id, title, body, hour, minute)
                            }
                        } else {
                            AttendanceAlarmScheduler.rescheduleFromPrefs(this)
                        }
                        result.success(true)
                    }

                    "testNotification" -> {
                        val title = call.argument<String>("title") ?: "تجربة التنبيه 🔔"
                        val body = call.argument<String>("body") ?: "تم ضبط التنبيه اليومي بنجاح لتسجيل حضور العمال."
                        AttendanceAlarmReceiver.showNotification(this, 9999, title, body)
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
