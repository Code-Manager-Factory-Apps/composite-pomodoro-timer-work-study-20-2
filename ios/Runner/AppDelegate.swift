import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let notificationChannelName = "com.ahmed.composite_pomodoro/ios_notifications"
  private let timerCategoryId = "POMODORO_TIMER_CATEGORY"
  private let dismissActionId = "DISMISS_ALARM"
  private let stopActionId = "STOP_TIMER"
  private var notificationChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    registerNotificationCategories(center)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: notificationChannelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    notificationChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleNotificationCall(call, result: result)
    }
  }

  private func registerNotificationCategories(_ center: UNUserNotificationCenter) {
    let dismissAction = UNNotificationAction(
      identifier: dismissActionId,
      title: "Dismiss",
      options: []
    )
    let stopAction = UNNotificationAction(
      identifier: stopActionId,
      title: "Stop",
      options: [.destructive]
    )
    let category = UNNotificationCategory(
      identifier: timerCategoryId,
      actions: [dismissAction, stopAction],
      intentIdentifiers: [],
      options: [.customDismissAction]
    )
    center.setNotificationCategories([category])
  }

  private func handleNotificationCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    switch call.method {
    case "requestPermissions":
      center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
        DispatchQueue.main.async {
          if let error = error {
            result(FlutterError(code: "IOS_NOTIF_AUTH", message: error.localizedDescription, details: nil))
          } else {
            result(granted)
          }
        }
      }

    case "scheduleNotification":
      guard let args = call.arguments as? [String: Any],
            let id = args["id"] as? String,
            let title = args["title"] as? String,
            let body = args["body"] as? String,
            let delaySeconds = args["delaySeconds"] as? Double else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing id, title, body, or delaySeconds", details: nil))
        return
      }
      let content = UNMutableNotificationContent()
      content.title = title
      content.body = body
      content.sound = .default
      content.categoryIdentifier = timerCategoryId
      if #available(iOS 15.0, *) {
        content.interruptionLevel = .timeSensitive
      }

      let interval = max(1.0, delaySeconds)
      let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
      let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)

      center.removePendingNotificationRequests(withIdentifiers: [id])
      center.add(request) { error in
        DispatchQueue.main.async {
          if let error = error {
            result(FlutterError(code: "IOS_NOTIF_SCHED", message: error.localizedDescription, details: nil))
          } else {
            result(true)
          }
        }
      }

    case "cancelNotification":
      if let args = call.arguments as? [String: Any], let id = args["id"] as? String {
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
      }
      result(true)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .list, .sound])
    } else {
      completionHandler([.alert, .sound])
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let id = response.notification.request.identifier
    let actionName: String?
    switch response.actionIdentifier {
    case stopActionId:
      actionName = "stop"
    case dismissActionId, UNNotificationDismissActionIdentifier:
      actionName = "dismiss"
    default:
      actionName = nil
    }
    if let actionName = actionName {
      let completedAtEpochMs = Int(Date().timeIntervalSince1970 * 1000)
      DispatchQueue.main.async { [weak self] in
        self?.notificationChannel?.invokeMethod(
          "onNativeTimerEvent",
          arguments: [
            "id": id,
            "action": actionName,
            "completedAtEpochMs": completedAtEpochMs,
          ]
        )
      }
    }
    completionHandler()
  }
}
