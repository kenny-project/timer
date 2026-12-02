import 'package:flutter/material.dart';

import 'models/timer_history.dart';
import 'pages/home_page.dart';
import 'services/notification_service.dart';
import 'state/timer_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final notifications = NotificationService();
  await notifications.init();
  runApp(TimerApp(notifications: notifications));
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
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2962FF),
          brightness: Brightness.dark,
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

  @override
  void initState() {
    super.initState();
    _historyStore = HistoryStore();
    _model = TimerModel(
      notifier: widget.notifications,
      onTimerEvent: (total, completed) async {
        await _historyStore.add(
          TimerHistory(
            totalSeconds: total.inSeconds,
            triggeredAt: DateTime.now(),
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
      onOpenAbout: _showAbout,
    );
  }
}
