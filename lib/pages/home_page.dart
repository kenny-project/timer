import 'package:flutter/material.dart';

import '../models/timer_history.dart';
import '../state/timer_model.dart';
import '../widgets/countdown_ring.dart';
import '../widgets/history_menu.dart';
import 'timer_setting_page.dart';

/// 主界面：4 色分段计时环 + 内嵌历史的菜单。
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.model,
    required this.historyStore,
    required this.onOpenAbout,
  });

  final TimerModel model;
  final HistoryStore historyStore;
  final VoidCallback onOpenAbout;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Duration _selectedDuration = const Duration(minutes: 5);
  List<TimerHistory> _history = [];
  TimerStatus _lastStatus = TimerStatus.idle;

  @override
  void initState() {
    super.initState();
    widget.model.addListener(_onModelChanged);
    _reloadHistory();
  }

  @override
  void dispose() {
    widget.model.removeListener(_onModelChanged);
    super.dispose();
  }

  void _onModelChanged() {
    if (!mounted) return;
    final status = widget.model.status;
    if (status != _lastStatus) {
      _lastStatus = status;
      _reloadHistory(); // 计时结束/停止时菜单里的历史需要刷新
    }
    setState(() {});
  }

  Future<void> _reloadHistory() async {
    final history = await widget.historyStore.load();
    if (mounted) setState(() => _history = history);
  }

  void _startTimer(Duration duration) {
    if (duration <= Duration.zero) return;
    setState(() => _selectedDuration = duration);
    // 已有计时在跑则先停掉，再开始新计时（停止会产生一条"停止"历史）。
    if (widget.model.status != TimerStatus.idle) {
      widget.model.stop();
    }
    widget.model.start(duration);
  }

  Future<void> _openSettingPage() async {
    final duration = await Navigator.push<Duration>(
      context,
      MaterialPageRoute(builder: (_) => const TimerSettingPage()),
    );
    if (duration != null && duration > Duration.zero) {
      _startTimer(duration);
    }
  }

  Future<void> _openMenu() async {
    final value = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        MediaQuery.sizeOf(context).width - 8,
        kToolbarHeight + 8,
        8,
        0,
      ),
      items: [
        ...buildHistoryMenuItems(_history),
        const PopupMenuItem<String>(
          value: 'about',
          height: 44,
          child: Row(
            children: [
              Icon(Icons.info_outline, size: 18),
              SizedBox(width: 8),
              Text('关于'),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'setting',
          height: 44,
          child: Row(
            children: [
              Icon(Icons.timer_outlined, size: 18),
              SizedBox(width: 8),
              Text('设置定时'),
            ],
          ),
        ),
      ],
    );
    if (!mounted || value == null) return;
    switch (value) {
      case 'about':
        widget.onOpenAbout();
      case 'setting':
        await _openSettingPage();
      default:
        if (value.startsWith('history:')) {
          final index = int.parse(value.substring('history:'.length));
          if (index < _history.length) {
            setState(() {
              _selectedDuration = Duration(seconds: _history[index].totalSeconds);
            });
          }
        }
    }
  }

  String get _displayTime {
    final model = widget.model;
    return formatDuration(
      model.status == TimerStatus.idle ? _selectedDuration : model.displayRemaining,
    );
  }

  double get _ringProgress {
    final model = widget.model;
    switch (model.status) {
      case TimerStatus.idle:
        return 1.0;
      case TimerStatus.running:
      case TimerStatus.paused:
        final total = model.total.inMilliseconds;
        return total <= 0 ? 0.0 : model.displayRemaining.inMilliseconds / total;
      case TimerStatus.finished:
        return 0.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final running = model.status == TimerStatus.running;
    final paused = model.status == TimerStatus.paused;

    return Scaffold(
      appBar: AppBar(
        title: const Text('计时器'),
        actions: [
          IconButton(icon: const Icon(Icons.more_vert), onPressed: _openMenu),
        ],
      ),
      body: Column(
        children: [
          const Spacer(),
          GestureDetector(
            onTap: () {
              if (running) {
                model.pause();
              } else if (paused) {
                model.resume();
              }
            },
            child: CountdownRing(
              progress: _ringProgress,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _displayTime,
                    style: TextStyle(
                      fontSize: 56,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: paused ? Colors.grey : Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    switch (model.status) {
                      TimerStatus.idle => '点击开始',
                      TimerStatus.running => '计时中 · 点按暂停',
                      TimerStatus.paused => '已暂停 · 点按继续',
                      TimerStatus.finished => '计时结束',
                    },
                    style: const TextStyle(color: Colors.grey, fontSize: 14),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          _buildControls(model),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildControls(TimerModel model) {
    final canStart =
        model.status == TimerStatus.idle && _selectedDuration > Duration.zero;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        // 重置
        SizedBox(
          width: 64,
          height: 64,
          child: IconButton.filledTonal(
            onPressed: model.status == TimerStatus.finished
                ? model.reset
                : (model.status == TimerStatus.running ||
                        model.status == TimerStatus.paused)
                ? model.stop
                : null,
            icon: const Icon(Icons.refresh, size: 28),
          ),
        ),
        // 开始 / 暂停 / 继续
        SizedBox(
          width: 88,
          height: 88,
          child: FloatingActionButton.large(
            onPressed: () {
              if (canStart) {
                _startTimer(_selectedDuration);
              } else if (model.status == TimerStatus.running) {
                model.pause();
              } else if (model.status == TimerStatus.paused) {
                model.resume();
              }
            },
            shape: const CircleBorder(),
            child: Icon(
              switch (model.status) {
                TimerStatus.idle || TimerStatus.finished => Icons.play_arrow,
                TimerStatus.running => Icons.pause,
                TimerStatus.paused => Icons.play_arrow,
              },
              size: 44,
            ),
          ),
        ),
        // 与左侧对称的占位
        const SizedBox(width: 64, height: 64),
      ],
    );
  }
}
