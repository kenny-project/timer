import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timer/models/timer_history.dart';
import 'package:timer/pages/home_page.dart';
import 'package:timer/services/notification_service.dart';
import 'package:timer/state/timer_model.dart';

class _FakeNotifier implements TimerNotifier {
  @override
  void showCountdown(Duration remaining, {required bool paused}) {}
  @override
  void showFinished(Duration total) {}
  @override
  void cancel() {}
}

class _MemoryStore implements KeyValueStore {
  final Map<String, String> _data = {};
  @override
  Future<String?> getString(String key) async => _data[key];
  @override
  Future<void> setString(String key, String value) async => _data[key] = value;
}

class _FakeKeeper implements ScreenKeeper {
  @override
  void setAwake(bool awake) {}
}

void main() {
  testWidgets('底部控制行应贴底显示（模拟器竖屏 411x914）', (tester) async {
    final notifications = NotificationService(store: _MemoryStore());
    final model = TimerModel(notifier: _FakeNotifier());
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625; // 逻辑 411 x 914
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: HomePage(
              model: model,
              historyStore: HistoryStore(store: _MemoryStore()),
              keeper: _FakeKeeper(),
              notifications: notifications,
              onOpenAbout: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final playIcon = find.byIcon(Icons.play_arrow);
    expect(playIcon, findsOneWidget);
    final center = tester.getCenter(playIcon);
    // ignore: avoid_print
    print('play button center: $center');
    // 屏幕高 914 逻辑像素，播放按钮应贴底（>700）而不是叠在计时盘中部。
    expect(center.dy, greaterThan(700), reason: '播放按钮应贴底，位于中部说明布局有误');
    // 屏幕高 914 逻辑像素，播放按钮应贴底（>700）而不是叠在计时盘中部。
    expect(center.dy, greaterThan(700), reason: '播放按钮应贴底，位于中部说明布局有误');
  });
}
