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

void main() {
  late _FakeNotifier notifier;
  late TimerModel model;
  final events = <(Duration, bool)>[];

  setUp(() {
    notifier = _FakeNotifier();
    events.clear();
    model = TimerModel(
      notifier: notifier,
      onTimerEvent: (total, completed, startedAt) =>
          events.add((total, completed)),
    );
  });

  test('start → running，通知显示倒计时，并立即记录历史事件', () {
    fakeAsync((async) {
      model.start(const Duration(seconds: 3));
      expect(model.status, TimerStatus.running);
      // 点开始瞬间就有历史记录（completed=false）
      expect(events, hasLength(1));
      expect(events.first.$1, const Duration(seconds: 3));
      expect(events.first.$2, isFalse);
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
      expect(notifier.log.contains('finished'), isTrue);
      expect(events, hasLength(2)); // start + finish
      expect(events.first.$2, isFalse); // 开始时写入
      expect(events.last.$1, const Duration(seconds: 2));
      expect(events.last.$2, isTrue); // 自然完成
      model.stop(); // 清理超时走表定时器
    });
  });

  test('超时后继续走表显示负数，stop 后回 idle', () {
    fakeAsync((async) {
      model.start(const Duration(seconds: 2));
      async.elapse(const Duration(seconds: 5)); // 超时 3 秒
      expect(model.status, TimerStatus.finished);
      expect(model.displayRemaining, const Duration(seconds: -3));
      expect(formatDuration(model.displayRemaining), '-00:03');
      async.elapse(const Duration(seconds: 2));
      expect(model.displayRemaining, const Duration(seconds: -5));
      // 超时期间通知栏同步更新为负数（最后一次应为 -00:05）
      expect(notifier.lastCountdown, const Duration(seconds: -5));
      expect(notifier.lastPaused, isFalse);
      model.stop();
      expect(model.status, TimerStatus.idle);
      expect(model.displayRemaining, Duration.zero);
    });
  });

  test('暂停 → 冻结剩余时间；恢复 → 继续', () {
    fakeAsync((async) {
      model.start(const Duration(seconds: 10));
      async.elapse(const Duration(seconds: 4));
      model.pause();
      expect(model.status, TimerStatus.paused);
      final frozen = model.displayRemaining;
      async.elapse(const Duration(seconds: 3));
      expect(model.displayRemaining, frozen); // 冻结
      // 暂停态通知
      expect(notifier.lastPaused, isTrue);

      model.resume();
      expect(model.status, TimerStatus.running);
      async.elapse(const Duration(seconds: 7));
      expect(model.status, TimerStatus.finished);
      model.stop(); // 清理超时走表定时器
    });
  });

  test('超时暂停 → 冻结负数；恢复 → 继续走表；reset 回 idle', () {
    fakeAsync((async) {
      model.start(const Duration(seconds: 2));
      async.elapse(const Duration(seconds: 5)); // 超时 3 秒
      expect(model.status, TimerStatus.finished);
      expect(model.overtimePaused, isFalse);

      model.pause();
      expect(model.overtimePaused, isTrue);
      final frozen = model.displayRemaining;
      expect(frozen, const Duration(seconds: -3));
      async.elapse(const Duration(seconds: 4));
      expect(model.displayRemaining, frozen); // 冻结不走
      expect(notifier.lastPaused, isTrue); // 通知栏同步为暂停

      model.resume();
      expect(model.overtimePaused, isFalse);
      async.elapse(const Duration(seconds: 2));
      expect(model.displayRemaining, const Duration(seconds: -5));
      expect(notifier.lastPaused, isFalse);

      model.reset();
      expect(model.status, TimerStatus.idle);
      expect(model.displayRemaining, Duration.zero);
    });
  });

  test('运行中手动停止 → 回 idle（历史已在 start 时记录）', () {
    fakeAsync((async) {
      model.start(const Duration(minutes: 1));
      async.elapse(const Duration(seconds: 5));
      model.stop();
      expect(model.status, TimerStatus.idle);
      expect(events, hasLength(1)); // 仅 start 时那条
      expect(events.first.$2, isFalse); // 未自然完成
      expect(notifier.log.contains('cancel'), isTrue);
    });
  });

  test('finished 后 reset 回到 idle，不重复记录', () {
    fakeAsync((async) {
      model.start(const Duration(milliseconds: 500));
      async.elapse(const Duration(seconds: 1));
      model.reset();
      expect(model.status, TimerStatus.idle);
      expect(events, hasLength(2)); // start + finish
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

  test('HistoryStore.add 后通知监听者（界面据此即时刷新菜单）', () async {
    final store = HistoryStore(store: _MemoryStore());
    var notified = 0;
    store.addListener(() => notified++);
    await store.add(TimerHistory(totalSeconds: 60, triggeredAt: DateTime(2026, 1, 1), completed: true));
    expect(notified, 1);
    store.dispose();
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

  test('HistoryStore 相同定时秒数只保留一条，新记录替换旧记录', () async {
    final store = HistoryStore(store: _MemoryStore());
    await store.add(TimerHistory(totalSeconds: 60, triggeredAt: DateTime(2026, 1, 1, 8, 0), completed: true));
    await store.add(TimerHistory(totalSeconds: 300, triggeredAt: DateTime(2026, 1, 1, 9, 0), completed: false));
    await store.add(TimerHistory(totalSeconds: 60, triggeredAt: DateTime(2026, 1, 1, 10, 0), completed: true));
    final list = await store.load();
    expect(list, hasLength(2)); // 60 秒的旧记录被删掉
    expect(list.first.totalSeconds, 60); // 新的 60 秒在最前
    expect(list.first.triggeredAt, DateTime(2026, 1, 1, 10, 0));
    expect(list.last.totalSeconds, 300);
  });
}

class _MemoryStore implements KeyValueStore {
  final Map<String, String> _data = {};
  @override
  Future<String?> getString(String key) async => _data[key];
  @override
  Future<void> setString(String key, String value) async => _data[key] = value;
}
