import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<void> showWebNotification(String title, String body) async {
  if (web.Notification.permission == 'granted') {
    web.Notification(title, web.NotificationOptions(body: body));
  } else if (web.Notification.permission != 'denied') {
    await web.Notification.requestPermission().toDart;
    if (web.Notification.permission == 'granted') {
      web.Notification(title, web.NotificationOptions(body: body));
    }
  }
}
