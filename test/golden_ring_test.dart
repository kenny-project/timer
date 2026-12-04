import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timer/widgets/countdown_ring.dart';

// 手动生成黄金文件：flutter test test/golden_ring_test.dart --update-goldens
void main() {
  testWidgets('生成花瓣环渲染基准图', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: Colors.black),
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 380,
                height: 380,
                child: CountdownRing(progress: 1.0, timeText: '05:00'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('golden/ring_full.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}
