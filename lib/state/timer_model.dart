import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// 计时器状态。
enum TimerStatus { idle, running, paused, finished }

/// 时间格式化：mm:ss，超过 1 小时显示 h:mm:ss。
String formatDuration(Duration d) {
  final totalSeconds = d.inMilliseconds <= 0 ? 0 : (d.inMilliseconds + 999) ~/ 1000;
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

/// 通知栏抽象（倒计时刷新 / 结束提醒 / 取消），便于单元测试替换。
abstract class TimerNotifier {
  void showCountdown(Duration remaining, {required bool paused});
  void showFinished(Duration total);
  void cancel();
}

/// 屏幕常亮抽象：仅计时 running 时点亮。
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
    ScreenKeeper? keeper,
    this.onTimerEvent,
  }) : _keeper = keeper ?? WakelockScreenKeeper(),
       // ignore: prefer_initializing_formals
       _notifier = notifier;

  static const _tickInterval = Duration(milliseconds: 200);

  final TimerNotifier _notifier;
  final ScreenKeeper _keeper;

  /// 计时事件回调：(总时长, 是否自然完成)。用于写入历史记录。
  final void Function(Duration total, bool completed)? onTimerEvent;

  Timer? _ticker;
  DateTime? _deadline;
  Duration _remainingAtPause = Duration.zero;
  Duration _total = Duration.zero;
  int _lastShownSeconds = -1;
  TimerStatus _status = TimerStatus.idle;

  TimerStatus get status => _status;
  Duration get total => _total;

  /// 原始剩余时长。
  Duration get remaining => switch (_status) {
    TimerStatus.running => _deadline!.difference(clock.now()),
    TimerStatus.paused => _remainingAtPause,
    TimerStatus.finished => Duration.zero,
    TimerStatus.idle => Duration.zero,
  };

  /// 用于界面显示的剩余时长：运行中向上取整到秒（保证从 15:00 开始而非 14:59）。
  Duration get displayRemaining {
    final r = remaining;
    if (_status == TimerStatus.running) {
      final ms = r.inMilliseconds;
      return Duration(milliseconds: ms <= 0 ? 0 : ((ms + 999) ~/ 1000) * 1000);
    }
    return r;
  }

  /// 开始一个新计时。
  void start(Duration duration) {
    if (duration <= Duration.zero) return;
    _ticker?.cancel();
    _total = duration;
    _deadline = clock.now().add(duration);
    _remainingAtPause = Duration.zero;
    _lastShownSeconds = -1;
    _status = TimerStatus.running;
    _keeper.setAwake(true);
    _ticker = Timer.periodic(_tickInterval, (_) => _tick());
    _tick();
  }

  /// 暂停：冻结剩余值，屏幕常亮恢复系统默认。
  void pause() {
    if (_status != TimerStatus.running) return;
    _remainingAtPause = displayRemaining;
    _ticker?.cancel();
    _ticker = null;
    _status = TimerStatus.paused;
    _keeper.setAwake(false);
    _notifier.showCountdown(_remainingAtPause, paused: true);
    notifyListeners();
  }

  /// 恢复：基于剩余值重算 deadline。
  void resume() {
    if (_status != TimerStatus.paused) return;
    _deadline = clock.now().add(_remainingAtPause);
    _lastShownSeconds = -1;
    _status = TimerStatus.running;
    _keeper.setAwake(true);
    _ticker = Timer.periodic(_tickInterval, (_) => _tick());
    notifyListeners();
  }

  /// 停止：运行/暂停中触发则记录一条历史（completed = false）。
  void stop() {
    final hadRun = _status == TimerStatus.running || _status == TimerStatus.paused;
    _teardown();
    if (hadRun) {
      onTimerEvent?.call(_total, false);
    }
    _notifier.cancel();
    _status = TimerStatus.idle;
    notifyListeners();
  }

  /// 结束态复位到初始态（不再重复记录历史）。
  void reset() {
    if (_status != TimerStatus.finished) return;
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
    _status = TimerStatus.finished;
    onTimerEvent?.call(_total, true);
    _notifier.showFinished(_total);
    notifyListeners();
  }

  void _teardown() {
    _ticker?.cancel();
    _ticker = null;
    _deadline = null;
    _keeper.setAwake(false);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _keeper.setAwake(false);
    super.dispose();
  }
}
