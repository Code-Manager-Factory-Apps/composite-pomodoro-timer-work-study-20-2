import 'package:composite_pomodoro/platform/bell_audio_player.dart';
import 'package:composite_pomodoro/platform/desktop_web_alarm_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBellAudioPlayer implements BellAudioPlayer {
  int playOnceCount = 0;
  int startLoopCount = 0;
  int stopCount = 0;
  int disposeCount = 0;

  @override
  Future<void> playOnce() async {
    playOnceCount++;
  }

  @override
  Future<void> startLoop() async {
    startLoopCount++;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
  }
}

void main() {
  test(
    'DesktopWebAlarmBridge delegates bell loop, test bell, stop, and dispose',
    () async {
      final player = _FakeBellAudioPlayer();
      final bridge = DesktopWebAlarmBridge(player: player);

      await bridge.testBell();
      expect(player.playOnceCount, 1);

      await bridge.notifyCompletion(title: 'Done', body: 'Focus finished');
      expect(player.startLoopCount, 1);

      await bridge.dismissAlarm(id: 'work');
      expect(player.stopCount, 1);

      await bridge.stopTimer(id: 'work');
      expect(player.stopCount, 2);

      await bridge.dispose();
      expect(player.disposeCount, 1);
    },
  );
}
