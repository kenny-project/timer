import 'dart:math';

import 'package:flutter/material.dart';

import '../models/timer_history.dart';
import '../services/notification_service.dart';
import '../state/timer_model.dart';
import '../widgets/countdown_ring.dart';
import '../widgets/history_menu.dart';
import 'timer_setting_page.dart';

/// 主界面：花瓣计时盘 + 右上角菜单（内嵌历史）。
/// 布局尺寸按屏幕宽高比例计算，适配不同屏幕。
/// 首页可见期间保持屏幕常亮，退出页面/退到后台后恢复系统默认。
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.model,
    required this.historyStore,
    required this.keeper,
    required this.notifications,
    required this.onOpenAbout,
  });

  final TimerModel model;
  final HistoryStore historyStore;
  final ScreenKeeper keeper;
  final NotificationService notifications;
  final VoidCallback onOpenAbout;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  Duration _selectedDuration = const Duration(minutes: 5);
  List<TimerHistory> _history = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.keeper.setAwake(true); // 首页打开即常亮
    widget.model.addListener(_onModelChanged);
    // 历史写入（开始定时即记录）后由 store 通知刷新，避免读旧列表的竞态。
    widget.historyStore.addListener(_reloadHistory);
    _reloadHistory();
  }

  @override
  void dispose() {
    widget.historyStore.removeListener(_reloadHistory);
    WidgetsBinding.instance.removeObserver(this);
    widget.keeper.setAwake(false); // 退出后恢复原状
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 退到后台熄屏恢复系统默认，回到前台重新常亮。
    widget.keeper.setAwake(state == AppLifecycleState.resumed);
  }

  void _onModelChanged() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _reloadHistory() async {
    final history = await widget.historyStore.load();
    if (!mounted) return;
    setState(() {
      _history = history;
      // 默认定时 = 历史最新一条；历史为空时保持默认 5 分钟。
      if (history.isNotEmpty) {
        _selectedDuration = Duration(seconds: history.first.totalSeconds);
      }
    });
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
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 自适应：以 412 逻辑宽为基准缩放，窄屏/宽屏/平板都保持比例。
            final scale =
                (constraints.maxWidth / 412).clamp(0.8, 1.6).toDouble();
            final playSize = (92 * scale).clamp(64.0, 132.0);
            final sideSize = playSize * 0.74;
            final gap = 56.0 * scale;
            final controlsBottom = 48.0 * scale;
            // 计时盘占可用区域的比例，避免在小屏/横屏上溢出。
            final ringSide = min(
              min(constraints.maxWidth - 32, constraints.maxHeight * 0.58),
              430.0,
            );

            // expand：让非定位子组件铺满 SafeArea，保证底部按钮贴底。
            return Stack(
              fit: StackFit.expand,
              children: [
                // 右上角菜单
                Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8, right: 8),
                    child: IconButton(
                      icon: const Icon(Icons.more_vert, size: 28),
                      onPressed: _openMenu,
                    ),
                  ),
                ),
                // 中央计时盘（点击暂停/恢复/开始）
                Center(
                  child: SizedBox(
                    width: ringSide,
                    height: ringSide,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        switch (model.status) {
                          case TimerStatus.idle:
                            _startTimer(_selectedDuration);
                          case TimerStatus.finished:
                            // 超时走表：点击表盘暂停/恢复（与中间按钮一致）
                            model.overtimePaused ? model.resume() : model.pause();
                          case TimerStatus.running:
                            model.pause();
                          case TimerStatus.paused:
                            model.resume();
                        }
                      },
                      child: CountdownRing(
                        progress: _ringProgress,
                        timeText: _displayTime,
                      ),
                    ),
                  ),
                ),
                // 底部控制按钮
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: controlsBottom),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: gap,
                      children: [
                        // 左：重置/重新开始
                        _CircleButton(
                          size: sideSize,
                          backgroundColor: const Color(0xFF1C1C1E),
                          foregroundColor: _canRestart ? Colors.white : Colors.white24,
                          onPressed: switch (model.status) {
                            TimerStatus.finished => model.reset,
                            TimerStatus.running ||
                            TimerStatus.paused =>
                              () => _startTimer(model.total),
                            TimerStatus.idle => null,
                          },
                          child: const Icon(Icons.refresh, size: 30),
                        ),
                        // 中：开始 / 暂停 / 继续（含超时走表的暂停/恢复）
                        _CircleButton(
                          size: playSize,
                          // 超时未暂停保持运行态灰色观感；超时已暂停则同暂停态蓝色。
                          backgroundGradient:
                              model.status == TimerStatus.running ||
                                  (model.status == TimerStatus.finished &&
                                      !model.overtimePaused)
                              ? const [Color(0xFF555555), Color(0xFF222222)]
                              : const [Color(0xFF3D6BFF), Color(0xFF1F3FD8)],
                          foregroundColor: Colors.white,
                          child: Icon(
                            switch (model.status) {
                              TimerStatus.running ||
                              TimerStatus.finished when !model.overtimePaused =>
                                Icons.pause,
                              _ => Icons.play_arrow,
                            },
                            size: playSize * 0.46,
                          ),
                          onPressed: () {
                            switch (model.status) {
                              case TimerStatus.idle:
                                _startTimer(_selectedDuration);
                              case TimerStatus.finished:
                                // 超时走表：暂停冻结负数 / 恢复继续走
                                model.overtimePaused
                                    ? model.resume()
                                    : model.pause();
                              case TimerStatus.running:
                                model.pause();
                              case TimerStatus.paused:
                                model.resume();
                            }
                          },
                        ),
                        // 右：运行/暂停/超时态显示停止；空闲态显示铃声开关
                        if (model.status == TimerStatus.running ||
                            model.status == TimerStatus.paused ||
                            model.status == TimerStatus.finished)
                          _CircleButton(
                            size: sideSize,
                            backgroundColor: const Color(0xFF1C1C1E),
                            foregroundColor: Colors.white,
                            onPressed: model.stop,
                            child: const Icon(Icons.close, size: 26),
                          )
                        else
                          _CircleButton(
                            size: sideSize,
                            backgroundColor: const Color(0xFF1C1C1E),
                            foregroundColor: widget.notifications.alarmMuted
                                ? Colors.white24
                                : Colors.white,
                            onPressed: () {
                              widget.notifications.setAlarmMuted(
                                  !widget.notifications.alarmMuted);
                              setState(() {});
                            },
                            child: Icon(
                              widget.notifications.alarmMuted
                                  ? Icons.notifications_off
                                  : Icons.notifications_active,
                              size: 24,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  bool get _canRestart => widget.model.status != TimerStatus.idle;
}

/// 圆形按钮的柔和光晕：中心模糊圆，越往外越透明。
class _GlowPainter extends CustomPainter {
  const _GlowPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 * 0.58;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.shortestSide * 0.1),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter oldDelegate) => oldDelegate.color != color;
}

/// 圆形按钮：支持纯色或径向渐变背景。
class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.size,
    required this.child,
    this.onPressed,
    this.backgroundColor,
    this.backgroundGradient,
    this.foregroundColor = Colors.white,
  });

  final double size;
  final Widget child;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final List<Color>? backgroundGradient;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    // 内圈按钮：圆形渐变/纯色 + InkWell。
    final button = SizedBox(
      width: size,
      height: size,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            // 渐变半径收进圆内，避免把边缘色涂到圆外。
            gradient: backgroundGradient == null
                ? null
                : RadialGradient(
                    colors: backgroundGradient!,
                    radius: 1.0,
                    center: const Alignment(-0.3, -0.4),
                  ),
            color: backgroundGradient == null
                ? (backgroundColor ?? const Color(0xFF1C1C1E))
                : null,
          ),
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: Center(
              child: IconTheme.merge(
                data: IconThemeData(color: foregroundColor),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
    // 渐变按钮外圈光晕：CustomPaint 画模糊圆，保证圆形（boxShadow 在部分
    // 设备上会渲染成方形）。必须用 SizedBox 收紧——CustomPaint 的 size 参数
    // 不约束子组件，Center 会在松约束下撑满可用空间，把整行撑高。
    if (backgroundGradient != null && !disabled) {
      final glowSide = size * 1.45;
      return SizedBox(
        width: glowSide,
        height: glowSide,
        child: CustomPaint(
          painter: _GlowPainter(color: backgroundGradient!.first),
          child: Center(child: button),
        ),
      );
    }
    return button;
  }
}
