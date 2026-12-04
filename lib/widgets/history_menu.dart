import 'package:flutter/material.dart';

import '../models/timer_history.dart';
import '../state/timer_model.dart';

/// 菜单内嵌的历史记录列表（最近 5 条，无独立历史页）。
/// 顶部为"历史定时"提示，条目仅显示定时分钟数。
/// 菜单项 value 形如 `history:<index>`。
List<PopupMenuEntry<String>> buildHistoryMenuItems(List<TimerHistory> history) {
  final items = <PopupMenuEntry<String>>[];
  // 历史区提示头
  items.add(
    const PopupMenuItem<String>(
      enabled: false,
      height: 36,
      child: Text('历史定时', style: TextStyle(fontSize: 12, color: Colors.grey)),
    ),
  );
  if (history.isEmpty) {
    items.add(
      const PopupMenuItem<String>(
        enabled: false,
        height: 40,
        child: Text('暂无记录', style: TextStyle(color: Colors.grey)),
      ),
    );
  } else {
    for (final (i, h) in history.indexed) {
      final seconds = h.totalSeconds;
      final label = seconds % 60 == 0
          ? '${seconds ~/ 60} 分钟'
          : formatDuration(Duration(seconds: seconds));
      items.add(
        PopupMenuItem<String>(
          value: 'history:$i',
          height: 44,
          child: Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
    }
  }
  items.add(
    const PopupMenuItem<String>(
      enabled: false,
      height: 8,
      child: Divider(height: 1),
    ),
  );
  return items;
}
