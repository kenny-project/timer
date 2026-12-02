import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../state/timer_model.dart';

/// 通知按钮行为回调（Android 全功能；iOS 以点击通知回到应用操作为主）。
class NotificationActions {
  const NotificationActions({
    required this.onPause,
    required this.onResume,
    required this.onStop,
  });

  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;
}

/// 通知栏封装：常驻倒计时通知（暂停/恢复 + 停止按钮）与结束提醒。
class NotificationService implements TimerNotifier {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  /// 由界面层设置，通知按钮点击时触发。
  NotificationActions? actions;

  static const _countdownId = 1;
  static const _finishedId = 2;
  static const _countdownChannel = 'timer_channel';
  static const _alertChannel = 'timer_alert';

  Future<void> init() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    // 默认即请求 alert/sound 权限。
    const iosInit = DarwinInitializationSettings();
    await _plugin.initialize(
      settings: const InitializationSettings(android: androidInit, iOS: iosInit),
      onDidReceiveNotificationResponse: _onResponse,
    );
    await _requestPermissions();
  }

  Future<void> _requestPermissions() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      await ios?.requestPermissions(alert: true, sound: true);
    }
  }

  void _onResponse(NotificationResponse response) {
    final a = actions;
    if (a == null) return;
    switch (response.actionId) {
      case 'pause':
        a.onPause();
      case 'resume':
        a.onResume();
      case 'stop':
        a.onStop();
    }
  }

  @override
  void showCountdown(Duration remaining, {required bool paused}) {
    final title = formatDuration(remaining);
    final androidDetails = AndroidNotificationDetails(
      _countdownChannel,
      '计时器倒计时',
      channelDescription: '计时进行中的常驻倒计时通知',
      ongoing: true,
      onlyAlertOnce: true,
      showWhen: false,
      autoCancel: false,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      actions: [
        AndroidNotificationAction(paused ? 'resume' : 'pause', paused ? '恢复' : '暂停'),
        const AndroidNotificationAction('stop', '停止'),
      ],
    );
    final iosDetails = const DarwinNotificationDetails(presentAlert: true);
    _plugin.show(
      id: _countdownId,
      title: title,
      body: paused ? '计时器 · 已暂停' : '计时器',
      notificationDetails: NotificationDetails(android: androidDetails, iOS: iosDetails),
    );
  }

  @override
  void showFinished(Duration total) {
    final androidDetails = AndroidNotificationDetails(
      _alertChannel,
      '计时结束提醒',
      channelDescription: '倒计时结束时的提醒通知',
      importance: Importance.high,
      priority: Priority.high,
      enableVibration: true,
      playSound: true,
      showWhen: true,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentSound: true,
    );
    _plugin.show(
      id: _finishedId,
      title: '计时结束',
      body: '定时 ${formatDuration(total)} 已到',
      notificationDetails: NotificationDetails(android: androidDetails, iOS: iosDetails),
    );
  }

  @override
  void cancel() {
    _plugin.cancel(id: _countdownId);
  }
}
