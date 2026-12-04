import 'dart:math';

import 'package:flutter/material.dart';

/// 仿 004 实物的花瓣计时盘：
/// 24 片水滴形花瓣，从 12 点顺时针按 红→橙→黄→蓝 各 1/4 圈分组；
/// 随倒计时进度花瓣从尾部逐个熄灭；中央为百分比 + 七段数码管时间。
///
/// 所有尺寸均按组件边长比例计算，可自适应不同屏幕。
class CountdownRing extends StatelessWidget {
  const CountdownRing({
    super.key,
    required this.progress,
    required this.timeText,
  });

  /// 剩余比例 0.0 ~ 1.0。
  final double progress;

  /// 中央显示的时间文本（mm:ss 或 h:mm:ss）。
  final String timeText;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = min(constraints.maxWidth, constraints.maxHeight);
          final percent = (progress.clamp(0.0, 1.0) * 100).round();
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _PetalPainter(progress: progress),
                ),
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$percent%',
                      style: TextStyle(
                        fontSize: side * 0.047,
                        color: const Color(0xFFCFD3D7),
                      ),
                    ),
                    SizedBox(height: side * 0.02),
                    SevenSegmentText(
                      timeText,
                      height: side * 0.068,
                      maxWidth: side * 0.34,
                      color: const Color(0xFFF2F3F5),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 4 色循环（004 取色）：红 橙 黄 蓝。
  static const ringColors = [
    Color(0xFFE23A38),
    Color(0xFFF59B07),
    Color(0xFFFADC06),
    Color(0xFF1F55B4),
  ];
}

/// 花瓣绘制：24 片，每片是内窄外宽、外端圆头的水滴形。
class _PetalPainter extends CustomPainter {
  _PetalPainter({required this.progress});

  final double progress;

  static const _segmentCount = 24;
  static const _darkColor = Color(0xFF242527);

  // 花瓣几何（比例 of 盘半径 R）：内外端半径、内外端半宽。
  static const _rIn = 0.42, _rOut = 0.86;
  static const _wIn = 0.042, _wOut = 0.09;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide * 0.426; // 留边距，保证外圈完整
    final center = size.center(Offset.zero);
    final lit = progress.clamp(0.0, 1.0) * _segmentCount;

    for (var i = 0; i < _segmentCount; i++) {
      final t = lit - i; // >1 全亮，0~1 渐隐，<0 熄灭
      // 花瓣中心角：12 点方向起顺时针，每片占 15°。
      final a = (i * 15 + 7.5 - 90) * pi / 180;
      final ca = cos(a), sa = sin(a);
      // 径向的垂直方向。
      final px = -sa, py = ca;
      final r0 = radius * _rIn, r1 = radius * _rOut;
      final w0 = radius * _wIn, w1 = radius * _wOut;

      final inner = Offset(center.dx + ca * r0, center.dy + sa * r0);
      final outer = Offset(center.dx + ca * r1, center.dy + sa * r1);

      final paint = Paint()..style = PaintingStyle.fill;
      if (t <= 0) {
        paint.color = _darkColor;
      } else {
        paint.color = CountdownRing.ringColors[
                i ~/ (_segmentCount / CountdownRing.ringColors.length) %
                    CountdownRing.ringColors.length]
            .withValues(alpha: t.clamp(0.0, 1.0).toDouble());
      }
      // 水滴形 = 内窄外宽的四边形 + 外端圆形帽（避免 arc 方向歧义）。
      final path = Path()
        ..moveTo(inner.dx + px * w0, inner.dy + py * w0)
        ..lineTo(outer.dx + px * w1, outer.dy + py * w1)
        ..lineTo(outer.dx - px * w1, outer.dy - py * w1)
        ..lineTo(inner.dx - px * w0, inner.dy - py * w0)
        ..close();
      canvas.drawPath(path, paint);
      canvas.drawCircle(outer, w1, paint);
    }
  }

  @override
  bool shouldRepaint(_PetalPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// 七段数码管风格文本（0-9 与冒号），尺寸按 height 等比缩放，
/// 超出 maxWidth 时自动缩小以适配窄屏/长时间格式。
class SevenSegmentText extends StatelessWidget {
  const SevenSegmentText(
    this.text, {
    super.key,
    required this.height,
    this.maxWidth,
    this.color = Colors.white,
  });

  final String text;
  final double height;
  final double? maxWidth;
  final Color color;

  // 每字符相对 digit 高度的宽度单位（- 为超时负号）。
  static const _digitW = 0.62, _colonW = 0.20, _minusW = 0.34, _gap = 0.16;

  static double _charUnits(String ch) =>
      ch == ':' ? _colonW : ch == '-' ? _minusW : _digitW;

  @override
  Widget build(BuildContext context) {
    var units = 0.0;
    for (var i = 0; i < text.length; i++) {
      units += _charUnits(text[i]) + (i > 0 ? _gap : 0);
    }
    var h = height;
    if (maxWidth != null && units * h > maxWidth! && units > 0) {
      h = maxWidth! / units;
    }
    return SizedBox(
      width: units * h,
      height: h,
      child: CustomPaint(
        painter: _SevenSegmentPainter(text: text, height: h, color: color),
      ),
    );
  }
}

class _SevenSegmentPainter extends CustomPainter {
  _SevenSegmentPainter({
    required this.text,
    required this.height,
    required this.color,
  });

  final String text;
  final double height;
  final Color color;

  static const _digitSegs = {
    '0': 'abcdef',
    '1': 'bc',
    '2': 'abged',
    '3': 'abgcd',
    '4': 'fgbc',
    '5': 'afgcd',
    '6': 'afgedc',
    '7': 'abc',
    '8': 'abcdefg',
    '9': 'abcfgd',
  };

  @override
  void paint(Canvas canvas, Size size) {
    final digitW = height * SevenSegmentText._digitW;
    final gap = height * SevenSegmentText._gap;
    final colonW = height * SevenSegmentText._colonW;
    final thickness = digitW * 0.16;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round
      ..color = color;

    var x = 0.0;
    final cy = size.height / 2;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == ':') {
        final dotR = height * 0.07;
        canvas.drawCircle(Offset(x + colonW / 2, cy - height * 0.22), dotR, paint..style = PaintingStyle.fill);
        canvas.drawCircle(Offset(x + colonW / 2, cy + height * 0.22), dotR, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        x += colonW + gap;
      } else if (ch == '-') {
        // 负号 = 中段横线（超时标记）。
        final w = height * SevenSegmentText._minusW;
        _line(canvas, paint, x + thickness, cy, x + w - thickness, cy);
        x += w + gap;
      } else {
        _paintDigit(canvas, ch, x, 0, digitW, height, paint, thickness);
        x += digitW + gap;
      }
    }
  }

  void _line(Canvas canvas, Paint paint, double x1, double y1, double x2, double y2) {
    canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
  }

  void _paintDigit(Canvas canvas, String ch, double x, double y,
      double w, double h, Paint paint, double t) {
    final segs = _digitSegs[ch] ?? '';
    bool on(String s) => segs.contains(s);
    // a 上 / b 右上 / c 右下 / d 下 / e 左下 / f 左上 / g 中
    if (on('a')) _line(canvas, paint, x + t, y, x + w - t, y);
    if (on('b')) _line(canvas, paint, x + w, y + t, x + w, y + h / 2 - t / 2);
    if (on('c')) _line(canvas, paint, x + w, y + h / 2 + t / 2, x + w, y + h - t);
    if (on('d')) _line(canvas, paint, x + t, y + h, x + w - t, y + h);
    if (on('e')) _line(canvas, paint, x, y + h / 2 + t / 2, x, y + h - t);
    if (on('f')) _line(canvas, paint, x, y + t, x, y + h / 2 - t / 2);
    if (on('g')) _line(canvas, paint, x + t, y + h / 2, x + w - t, y + h / 2);
  }

  @override
  bool shouldRepaint(_SevenSegmentPainter oldDelegate) =>
      oldDelegate.text != text ||
      oldDelegate.height != height ||
      oldDelegate.color != color;
}
