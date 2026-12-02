import 'package:flutter_test/flutter_test.dart';
import 'package:fake_async/fake_async.dart';
import 'package:timer/models/timer_history.dart';
import 'package:timer/state/timer_model.dart';

class _FakeNotifier implements TimerNotifier {
  final List<String> log = [];
  Duration? lastCountdown;
  bool lastPaused = false;

  @override
  void showCountdown(Duration remaining, {required bool paused}) {
    lastCountdown = remaining;
    lastPaused = paused;
    log.add('countdown');
  }

  @override
  void showFinished(Duration total) => log.add('finished');

  @override
  void cancel() => log.add('cancel');
}

class _FakeKeeper implements ScreenKeeper {
  bool awake = false;
  @override
  void setAwake(bool awake) => this.awake = awake;
}

void main() {
  late _FakeNotifier notifier;
  late _FakeKeeper keeper;
  late TimerModel model;
  final events = <(Duration, bool)>[];

  setUp(() {
    notifier = _FakeNotifier();
    keeper = _FakeKeeper();
    events.clear();
    model = TimerModel(
      notifier: notifier,
      keeper: keeper,
      onTimerEvent: (total, completed) => events.add((total, completed)),
    );
  });

  test('start → running，屏幕常亮，通知显示倒计时', () {
    fakeAsync((async) {
      model.start(const Duration(seconds: 3));
      expect(model.status, TimerStatus.running);
      expect(keeper.awake, isTrue);
      async.elapse(const Duration(milliseconds: 300));
      expect(notifier.lastCountdown, const Duration(seconds: 3));
      expect(notifier.lastPaused, isFalse);
      expect(formatDuration(model.displayRemaining), '00:03');
    });
  });

  test('倒计时随时间减少，结束后触发 finished 事件并提醒', () {
    fakeAsync((async) {
      model.start(const Duration(seconds: 2));
      async.elapse(const Duration(seconds: 1));
      expect(formatDuration(model.displayRemaining), '00:01');
      async.elapse(const Duration(seconds: 2));
      expect(model.status, TimerStatus.finished);
      expect(keeper.awake, isFalse);
      expect(notifier.log.contains('finished'), isTrue);
      expect(events, hasLength(1));
      expect(events.first.$1, const Duration(seconds: 2));
      expect(events.first.$2, isTrue); // 自然完成
    });
  });

  test('暂停 → 冻结剩余时间且关闭常亮；恢复 → 继续', () {
    fakeAsync((async) {
      model.start(const Duration(seconds: 10));
      async.elapse(const Duration(seconds: 4));
      model.pause();
      expect(model.status, TimerStatus.paused);
      expect(keeper.awake, isFalse);
      final frozen = model.displayRemaining;
      async.elapse(const Duration(seconds: 3));
      expect(model.displayRemaining, frozen); // 冻结
      // 暂停态通知
      expect(notifier.lastPaused, isTrue);

      model.resume();
      expect(model.status, TimerStatus.running);
      expect(keeper.awake, isTrue);
      async.elapse(const Duration(seconds: 7));
      expect(model.status, TimerStatus.finished);
    });
  });

  test('运行中手动停止 → 记录一条停止历史并取消通知', () {
    fakeAsync((async) {
      model.start(const Duration(minutes: 1));
      async.elapse(const Duration(seconds: 5));
      model.stop();
      expect(model.status, TimerStatus.idle);
      expect(events, hasLength(1));
      expect(events.first.$2, isFalse); // 手动停止
      expect(notifier.log.contains('cancel'), isTrue);
      expect(keeper.awake, isFalse);
    });
  });

  test('finished 后 reset 回到 idle，不重复记录', () {
    fakeAsync((async) {
      model.start(const Duration(milliseconds: 500));
      async.elapse(const Duration(seconds: 1));
      model.reset();
      expect(model.status, TimerStatus.idle);
      expect(events, hasLength(1));
    });
  });

  test('start 时长为 0 直接忽略', () {
    model.start(Duration.zero);
    expect(model.status, TimerStatus.idle);
  });

  test('formatDuration：超过 1 小时显示 h:mm:ss', () {
    expect(formatDuration(const Duration(minutes: 15)), '15:00');
    expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
  });

  test('HistoryStore 只保留最近 5 条，最新在前', () async {
    final store = HistoryStore(store: _MemoryStore());
    for (var i = 0; i < 7; i++) {
      await store.add(
        TimerHistory(totalSeconds: i, triggeredAt: DateTime(2026, 1, 1, 0, i), completed: true),
      );
    }
    final list = await store.load();
    expect(list, hasLength(5));
    expect(list.first.totalSeconds, 6);
    expect(list.last.totalSeconds, 2);
  });
}

class _MemoryStore implements KeyValueStore {
  final Map<String, String> _data = {};
  @override
  Future<String?> getString(String key) async => _data[key];
  @override
  Future<void> setString(String key, String value) async => _data[key] = value;
}
