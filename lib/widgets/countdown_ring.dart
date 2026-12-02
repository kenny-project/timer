import 'dart:math';

import 'package:flutter/material.dart';

/// 4 色分段倒计时环：60 段花环，随倒计时进度段从尾部逐个熄灭（参考 003）。
class CountdownRing extends StatelessWidget {
  const CountdownRing({
    super.key,
    required this.progress,
    required this.child,
  });

  /// 剩余比例 0.0 ~ 1.0。
  final double progress;

  /// 环中央内容（剩余时间等）。
  final Widget child;

  static const _segmentCount = 60;

  /// 4 色循环，与 003 参考一致。
  static const ringColors = [
    Color(0xFFE53935), // 红
    Color(0xFFFFB300), // 橙
    Color(0xFF43A047), // 绿
    Color(0xFF1E88E5), // 蓝
  ];

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        painter: _RingPainter(progress: progress),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 16.0;
    final radius = min(size.width, size.height) / 2 - strokeWidth;
    final center = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: center, radius: radius);

    const gapDeg = 2.0;
    final segDeg = 360 / CountdownRing._segmentCount;
    final sweep = degToRad(segDeg - gapDeg);

    final lit = progress.clamp(0.0, 1.0) * CountdownRing._segmentCount;

    for (var i = 0; i < CountdownRing._segmentCount; i++) {
      final startAngle = degToRad(i * segDeg) - pi / 2; // 12 点方向起，顺时针
      final t = lit - i; // >1 全亮，0~1 渐隐，<0 熄灭
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      if (t <= 0) {
        paint.color = const Color(0xFF2A2A2A); // 已消耗段保持环形完整
      } else {
        final base = CountdownRing.ringColors[i % CountdownRing.ringColors.length];
        paint.color = base.withValues(alpha: t.clamp(0.0, 1.0).toDouble());
      }
      canvas.drawArc(rect, startAngle + degToRad(gapDeg) / 2, sweep, false, paint);
    }
  }

  static double degToRad(double deg) => deg * pi / 180;

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => oldDelegate.progress != progress;
}
