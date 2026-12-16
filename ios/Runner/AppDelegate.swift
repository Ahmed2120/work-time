import UIKit
import Flutter
import UserNotifications

@UIApplicationMain
@objc class AppDelegate: FlutterAppDelegate {
  private let alarmChannelName = "app/attendance_alarms"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: alarmChannelName,
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleAlarmMethodCall(call: call, result: result)
      }
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func handleAlarmMethodCall(call: FlutterMethodCall, result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    let args = call.arguments as? [String: Any]

    switch call.method {
    case "scheduleAlarm":
      let id = (args?["id"] as? NSNumber)?.intValue ?? 1001
      let title = (args?["title"] as? String) ?? "تذكير التمام اليومي 📋"
      let body = (args?["body"] as? String) ?? "حان وقت تسجيل حضور وانصراف العمال لليوم."
      let hour = (args?["hour"] as? NSNumber)?.intValue ?? 9
      let minute = (args?["minute"] as? NSNumber)?.intValue ?? 0

      scheduleNotification(center: center, id: id, title: title, body: body, hour: hour, minute: minute)
      result(true)

    case "cancelAlarm":
      let id = (args?["id"] as? NSNumber)?.intValue ?? 1001
      center.removePendingNotificationRequests(withIdentifiers: ["attendance_alarm_\(id)"])
      result(true)

    case "rescheduleAll":
      if let reminders = args?["reminders"] as? [[String: Any]] {
        for item in reminders {
          let enabled = (item["enabled"] as? Bool) ?? true
          if !enabled { continue }
          let id = (item["id"] as? NSNumber)?.intValue ?? 1001
          let title = (item["title"] as? String) ?? "تذكير التمام اليومي 📋"
          let body = (item["body"] as? String) ?? "حان وقت تسجيل حضور وانصراف العمال لليوم."
          let hour = (item["hour"] as? NSNumber)?.intValue ?? 9
          let minute = (item["minute"] as? NSNumber)?.intValue ?? 0
          scheduleNotification(center: center, id: id, title: title, body: body, hour: hour, minute: minute)
        }
      }
      result(true)

    case "testNotification":
      let title = (args?["title"] as? String) ?? "تجربة التنبيه 🔔"
      let body = (args?["body"] as? String) ?? "تم ضبط التنبيه اليومي بنجاح لتسجيل حضور العمال."
      let content = UNMutableNotificationContent()
      content.title = title
      content.body = body
      content.sound = .default
      let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
      let request = UNNotificationRequest(identifier: "attendance_alarm_test", content: content, trigger: trigger)
      center.add(request)
      result(true)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func scheduleNotification(
    center: UNUserNotificationCenter,
    id: Int,
    title: String,
    body: String,
    hour: Int,
    minute: Int
  ) {
    let identifier = "attendance_alarm_\(id)"
    center.removePendingNotificationRequests(withIdentifiers: [identifier])

    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    content.sound = .default

    var dateComponents = DateComponents()
    dateComponents.hour = hour
    dateComponents.minute = minute

    let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
    let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    center.add(request)
  }
}
