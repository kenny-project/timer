import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 一条触发过的定时记录（计时完成或被停止时写入）。
class TimerHistory {
  const TimerHistory({
    required this.totalSeconds,
    required this.triggeredAt,
    required this.completed,
  });

  /// 定时总时长（秒）。
  final int totalSeconds;

  /// 触发时刻（完成或停止）。
  final DateTime triggeredAt;

  /// true = 自然完成，false = 手动停止。
  final bool completed;

  Map<String, dynamic> toJson() => {
    'totalSeconds': totalSeconds,
    'triggeredAt': triggeredAt.millisecondsSinceEpoch,
    'completed': completed,
  };

  factory TimerHistory.fromJson(Map<String, dynamic> json) => TimerHistory(
    totalSeconds: json['totalSeconds'] as int,
    triggeredAt: DateTime.fromMillisecondsSinceEpoch(json['triggeredAt'] as int),
    completed: json['completed'] as bool,
  );
}

/// 简单 KV 存储，便于单元测试注入内存实现。
abstract class KeyValueStore {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
}

/// 基于 shared_preferences 的实现。
class SharedPrefsStore implements KeyValueStore {
  @override
  Future<String?> getString(String key) async =>
      (await SharedPreferences.getInstance()).getString(key);

  @override
  Future<void> setString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }
}

/// 历史记录存取：持久化，只保留最近 5 条。
class HistoryStore {
  HistoryStore({KeyValueStore? store}) : _store = store ?? SharedPrefsStore();

  static const _key = 'timer_history';
  static const maxEntries = 5;

  final KeyValueStore _store;

  Future<List<TimerHistory>> load() async {
    final raw = await _store.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .map<TimerHistory>((e) => TimerHistory.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// 插入头部并截断至 [maxEntries] 条。
  Future<void> add(TimerHistory entry) async {
    final list = await load();
    list.insert(0, entry);
    if (list.length > maxEntries) {
      list.removeRange(maxEntries, list.length);
    }
    await _store.setString(_key, jsonEncode(list));
  }
}
