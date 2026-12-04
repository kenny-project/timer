import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// 计时器状态。
enum TimerStatus { idle, running, paused, finished }

/// 时间格式化：mm:ss，超过 1 小时显示 h:mm:ss；负值显示 -mm:ss（超时）。
String formatDuration(Duration d) {
  final negative = d.inMilliseconds < 0;
  final totalSeconds = (d.inMilliseconds.abs() + 999) ~/ 1000;
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  final sign = negative ? '-' : '';
  return '$sign${h > 0 ? '$h:$mm:$ss' : '$mm:$ss'}';
}

/// 通知栏抽象（倒计时刷新 / 结束提醒 / 取消），便于单元测试替换。
abstract class TimerNotifier {
  void showCountdown(Duration remaining, {required bool paused});
  void showFinished(Duration total);
  void cancel();
}

/// 屏幕常亮抽象：由首页持有，首页可见期间保持常亮。
abstract class ScreenKeeper {
  void setAwake(bool awake);
}

class WakelockScreenKeeper implements ScreenKeeper {
  @override
  void setAwake(bool awake) {
    if (awake) {
      WakelockPlus.enable();
    } else {
      WakelockPlus.disable();
    }
  }
}

/// 计时引擎：基于 DateTime deadline 计算，避免 Timer 累计漂移。
class TimerModel extends ChangeNotifier {
  TimerModel({
    required TimerNotifier notifier,
    this.onTimerEvent,
  }) : // ignore: prefer_initializing_formals
       _notifier = notifier;

  static const _tickInterval = Duration(milliseconds: 200);

  final TimerNotifier _notifier;

  /// 计时事件回调：(总时长, 是否自然完成, 开始时刻)。
  /// 开始时刻即用户点击开始定时的时间，用于历史记录。
  final void Function(Duration total, bool completed, DateTime startedAt)?
      onTimerEvent;

  Timer? _ticker;
  DateTime? _deadline;
  DateTime? _finishedAt;
  DateTime? _startedAt;
  Duration _remainingAtPause = Duration.zero;
  Duration _total = Duration.zero;
  int _lastShownSeconds = -1;
  int? _lastOvertimeSeconds;
  bool _overtimePaused = false; // 超时走表是否已被暂停（冻结负数）
  Duration _pausedOvertime = Duration.zero; // 超时暂停时冻结的负数值
  TimerStatus _status = TimerStatus.idle;

  TimerStatus get status => _status;
  Duration get total => _total;

  /// 超时走表是否处于暂停（冻结）状态。
  bool get overtimePaused => _overtimePaused;

  /// 原始剩余时长。
  Duration get remaining => switch (_status) {
    TimerStatus.running => _deadline!.difference(clock.now()),
    TimerStatus.paused => _remainingAtPause,
    TimerStatus.finished => Duration.zero,
    TimerStatus.idle => Duration.zero,
  };

  /// 用于界面显示的剩余时长：运行中向上取整到秒（保证从 15:00 开始而非 14:59）；
  /// 超时（finished）后继续走表，显示为负数。
  Duration get displayRemaining {
    final r = remaining;
    switch (_status) {
      case TimerStatus.running:
        final ms = r.inMilliseconds;
        return Duration(milliseconds: ms <= 0 ? 0 : ((ms + 999) ~/ 1000) * 1000);
      case TimerStatus.finished:
        // 超时暂停时返回冻结值，否则按 finishedAt 继续推算。
        if (_overtimePaused) return _pausedOvertime;
        return Duration.zero - clock.now().difference(_finishedAt!);
      default:
        return r;
    }
  }

  /// 开始一个新计时。
  void start(Duration duration) {
    if (duration <= Duration.zero) return;
    _ticker?.cancel();
    _finishedAt = null;
    _total = duration;
    _startedAt = clock.now();
    _deadline = _startedAt!.add(duration);
    _remainingAtPause = Duration.zero;
    _overtimePaused = false;
    _pausedOvertime = Duration.zero;
    _lastShownSeconds = -1;
    _status = TimerStatus.running;
    _ticker = Timer.periodic(_tickInterval, (_) => _tick());
    _tick();
    // 点开始即记录历史（completed=false，自然完成后更新为 true）。
    onTimerEvent?.call(_total, false, _startedAt!);
  }

  /// 暂停：运行中冻结剩余值；超时走表中冻结负数（停在当前 -00:xx 不再走）。
  void pause() {
    switch (_status) {
      case TimerStatus.running:
        _remainingAtPause = displayRemaining;
        _ticker?.cancel();
        _ticker = null;
        _status = TimerStatus.paused;
        _notifier.showCountdown(_remainingAtPause, paused: true);
        notifyListeners();
      case TimerStatus.finished when !_overtimePaused:
        _pausedOvertime = displayRemaining; // 负数冻结值（先取值再置标志）
        _overtimePaused = true;
        _ticker?.cancel();
        _ticker = null;
        _notifier.showCountdown(_pausedOvertime, paused: true);
        notifyListeners();
      case _:
        break;
    }
  }

  /// 恢复：暂停态继续倒计时；超时暂停态继续走负数。
  void resume() {
    switch (_status) {
      case TimerStatus.paused:
        _deadline = clock.now().add(_remainingAtPause);
        _lastShownSeconds = -1;
        _status = TimerStatus.running;
        _ticker = Timer.periodic(_tickInterval, (_) => _tick());
        notifyListeners();
      case TimerStatus.finished when _overtimePaused:
        // 把 finishedAt 往回挪，保持冻结的超时值不变，从那里继续走表。
        _finishedAt = clock.now().add(_pausedOvertime);
        _overtimePaused = false;
        _lastOvertimeSeconds = null;
        _ticker = Timer.periodic(_tickInterval, (_) => _overtimeTick());
        notifyListeners();
      case _:
        break;
    }
  }

  /// 停止：结束超时走表/倒计时，回到初始态。
  /// 历史记录已在 start 时写入，这里不再重复记录。
  void stop() {
    _teardown();
    _finishedAt = null;
    _notifier.cancel();
    _status = TimerStatus.idle;
    notifyListeners();
  }

  /// 结束态（含超时走表）复位到初始态（不再重复记录历史）。
  void reset() {
    if (_status != TimerStatus.finished) return;
    _teardown();
    _finishedAt = null;
    _overtimePaused = false;
    _pausedOvertime = Duration.zero;
    _notifier.cancel(); // 清掉结束提醒通知并停止到点响铃
    _status = TimerStatus.idle;
    notifyListeners();
  }

  void _tick() {
    if (_status != TimerStatus.running) return;
    final left = _deadline!.difference(clock.now());
    if (left <= Duration.zero) {
      _finish();
      return;
    }
    final seconds = (left.inMilliseconds + 999) ~/ 1000;
    if (seconds != _lastShownSeconds) {
      _lastShownSeconds = seconds;
      _notifier.showCountdown(left, paused: false);
    }
    notifyListeners();
  }

  void _finish() {
    _teardown();
    _finishedAt = clock.now();
    _status = TimerStatus.finished;
    onTimerEvent?.call(_total, true, _startedAt!);
    _notifier.showFinished(_total);
    notifyListeners();
    // 超时走表：到点后不停止计时器，界面继续显示负数直到用户停止/重置。
    // 通知栏同步显示负数，每秒更新一次。
    _lastOvertimeSeconds = null;
    _ticker = Timer.periodic(_tickInterval, (_) => _overtimeTick());
  }

  /// 超时走表节拍：把负数剩余时间更新到通知栏（界面由 notifyListeners 驱动）。
  void _overtimeTick() {
    notifyListeners();
    final seconds = displayRemaining.inSeconds; // 负数
    if (seconds == _lastOvertimeSeconds) return;
    _lastOvertimeSeconds = seconds;
    _notifier.showCountdown(displayRemaining, paused: false);
  }

  void _teardown() {
    _ticker?.cancel();
    _ticker = null;
    _deadline = null;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
