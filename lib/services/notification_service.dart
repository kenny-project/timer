import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';

import '../models/timer_history.dart';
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
  NotificationService({KeyValueStore? store})
      : _store = store ?? SharedPrefsStore();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final FlutterRingtonePlayer _ringtones = FlutterRingtonePlayer();
  final KeyValueStore _store;
  // 与 MainActivity.kt 中的平台通道对应：响铃时拉满系统闹钟音量、停止后恢复。
  static const _volumeChannel = MethodChannel('timer/alarm_volume');

  /// 由界面层设置，通知按钮点击时触发。
  NotificationActions? actions;

  /// 结束提醒是否静音（true = 静音）。持久化。
  bool alarmMuted = false;

  static const _mutedKey = 'alarm_muted';
  static const _countdownId = 1;
  static const _finishedId = 2;
  // 渠道设置只在首次创建时生效，改配置需换新 ID 强制重建。
  static const _countdownChannel = 'timer_channel_v3';
  static const _alertChannel = 'timer_alert_v4';
  // 历代旧渠道 ID：init 时统一删除，避免旧配置（有声/低 importance）残留。
  static const _staleChannels = [
    'timer_channel',
    'timer_alert',
    'timer_channel_v2',
    'timer_alert_v2',
    'timer_alert_v3',
  ];

  Future<void> init() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    // 默认即请求 alert/sound 权限。
    const iosInit = DarwinInitializationSettings();
    await _plugin.initialize(
      settings: const InitializationSettings(android: androidInit, iOS: iosInit),
      onDidReceiveNotificationResponse: _onResponse,
    );
    // 清掉历代旧渠道（渠道属性创建后不可改，只能删除重建）。
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      for (final id in _staleChannels) {
        await android?.deleteNotificationChannel(channelId: id);
      }
    }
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

  /// 恢复持久化的静音状态（启动时调用一次）。
  Future<void> loadAlarmMuted() async {
    alarmMuted = (await _store.getString(_mutedKey)) == '1';
  }

  /// 设置结束提醒静音并持久化。
  Future<void> setAlarmMuted(bool muted) async {
    alarmMuted = muted;
    await _store.setString(_mutedKey, muted ? '1' : '0');
  }

  @override
  void showCountdown(Duration remaining, {required bool paused}) {
    // 超时暂停时停掉循环响铃（用户已确认）。
    if (paused) _stopRinging();
    final title = formatDuration(remaining);
    final androidDetails = AndroidNotificationDetails(
      _countdownChannel,
      '计时器倒计时',
      channelDescription: '计时进行中的常驻倒计时通知',
      ongoing: true,
      onlyAlertOnce: true,
      showWhen: false,
      autoCancel: false,
      category: AndroidNotificationCategory.alarm,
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
    // 响铃走自带闹铃音频（assets/alarm.wav，经典双音 beep），
    // 循环播放并临时拉满系统闹钟音量，直到用户暂停/停止/重置才停。
    // 通知本身不再发声（v4 渠道静音），避免与铃声叠加。
    if (!alarmMuted) {
      _volumeChannel.invokeMethod('maximize').catchError((_) {});
      _ringtones.play(
        fromAsset: 'assets/alarm.wav',
        volume: 1.0,
        looping: true,
        asAlarm: true,
      );
    }
    final androidDetails = AndroidNotificationDetails(
      _alertChannel,
      '计时结束提醒',
      channelDescription: '倒计时结束时的提醒通知',
      importance: Importance.high,
      priority: Priority.high,
      enableVibration: !alarmMuted,
      playSound: false, // 声音由应用内播放器负责
      category: AndroidNotificationCategory.alarm,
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

  /// 停止响铃并恢复系统闹钟音量。
  void _stopRinging() {
    _ringtones.stop();
    _volumeChannel.invokeMethod('restore').catchError((_) {});
  }

  @override
  void cancel() {
    _stopRinging();
    _plugin.cancel(id: _countdownId);
  }
}
