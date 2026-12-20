import 'dart:io';

Future<void> showDesktopNotification(String title, String body) async {
  try {
    if (Platform.isLinux) {
      await Process.run('notify-send', <String>['--', title, body]);
    } else if (Platform.isMacOS) {
      await Process.run('osascript', <String>[
        '-e',
        'on run argv',
        '-e',
        'display notification (item 2 of argv) with title (item 1 of argv)',
        '-e',
        'end run',
        title,
        body,
      ]);
    } else if (Platform.isWindows) {
      await Process.run('powershell', <String>[
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r'param([string]$title,[string]$body); Add-Type -AssemblyName System.Windows.Forms; $n=New-Object System.Windows.Forms.NotifyIcon; $n.BalloonTipTitle=$title; $n.BalloonTipText=$body; $n.Visible=$true; $n.ShowBalloonTip(5000)',
        title,
        body,
      ]);
    }
  } catch (_) {
    // Notifications are optional on desktop installations without a provider.
  }
}
