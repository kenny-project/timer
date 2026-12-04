import 'package:flutter/material.dart';

import 'models/timer_history.dart';
import 'pages/home_page.dart';
import 'services/notification_service.dart';
import 'state/timer_model.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final notifications = NotificationService();
  // 先出界面再初始化通知/恢复静音配置（后台完成），不阻塞首帧。
  runApp(TimerApp(notifications: notifications));
  notifications.init().then((_) => notifications.loadAlarmMuted());
}

class TimerApp extends StatelessWidget {
  const TimerApp({super.key, required this.notifications});

  final NotificationService notifications;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '计时器',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2962FF),
          brightness: Brightness.dark,
          surface: Colors.black,
        ),
      ),
      home: _HomePageWithModel(notifications: notifications),
    );
  }
}

class _HomePageWithModel extends StatefulWidget {
  const _HomePageWithModel({required this.notifications});

  final NotificationService notifications;

  @override
  State<_HomePageWithModel> createState() => _HomePageWithModelState();
}

class _HomePageWithModelState extends State<_HomePageWithModel> {
  late final TimerModel _model;
  late final HistoryStore _historyStore;
  late final ScreenKeeper _keeper;

  @override
  void initState() {
    super.initState();
    _historyStore = HistoryStore();
    _keeper = WakelockScreenKeeper();
    _model = TimerModel(
      notifier: widget.notifications,
      onTimerEvent: (total, completed, startedAt) async {
        await _historyStore.add(
          TimerHistory(
            totalSeconds: total.inSeconds,
            // 记录用户点开始定时的时刻，而非结束/停止时刻。
            triggeredAt: startedAt,
            completed: completed,
          ),
        );
      },
    );
    // 通知栏按钮 → 计时引擎。
    widget.notifications.actions = NotificationActions(
      onPause: _model.pause,
      onResume: _model.resume,
      onStop: _model.stop,
    );
  }

  @override
  void dispose() {
    widget.notifications.actions = null;
    _model.dispose();
    super.dispose();
  }

  void _showAbout() {
    showAboutDialog(
      context: context,
      applicationName: '计时器',
      applicationVersion: '1.0.0',
      applicationIcon: const Icon(Icons.timer, size: 48, color: Color(0xFF2962FF)),
      children: const [
        Text('一个 4 色可视化倒计时应用。\n计时期间通知栏常驻显示，并保持屏幕常亮。'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return HomePage(
      model: _model,
      historyStore: _historyStore,
      keeper: _keeper,
      notifications: widget.notifications,
      onOpenAbout: _showAbout,
    );
  }
}
