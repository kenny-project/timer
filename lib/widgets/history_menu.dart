import 'package:flutter/material.dart';

import '../models/timer_history.dart';
import '../state/timer_model.dart';

/// 菜单内嵌的历史记录列表（最近 5 条，无独立历史页）。
/// 菜单项 value 形如 `history:<index>`。
List<PopupMenuEntry<String>> buildHistoryMenuItems(List<TimerHistory> history) {
  final items = <PopupMenuEntry<String>>[];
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
      final time =
          '${h.triggeredAt.month.toString().padLeft(2, '0')}-${h.triggeredAt.day.toString().padLeft(2, '0')} '
          '${h.triggeredAt.hour.toString().padLeft(2, '0')}:${h.triggeredAt.minute.toString().padLeft(2, '0')}';
      items.add(
        PopupMenuItem<String>(
          value: 'history:$i',
          height: 44,
          child: Row(
            children: [
              Text(
                formatDuration(Duration(seconds: h.totalSeconds)),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                h.completed ? '完成' : '停止',
                style: TextStyle(
                  fontSize: 12,
                  color: h.completed ? Colors.green : Colors.orange,
                ),
              ),
              const Spacer(),
              Text(
                time,
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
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
