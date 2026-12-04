import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// 设置定时页（参考 002）：滚轮 时:分:秒 + 快捷时长 + 开始按钮。
/// 返回选中的 Duration（通过底部开始按钮确认）。
class TimerSettingPage extends StatefulWidget {
  const TimerSettingPage({super.key});

  @override
  State<TimerSettingPage> createState() => _TimerSettingPageState();
}

class _TimerSettingPageState extends State<TimerSettingPage> {
  static const _quickMinutes = [1, 3, 5, 10, 15, 30];

  final _hourCtrl = FixedExtentScrollController();
  final _minuteCtrl = FixedExtentScrollController();
  final _secondCtrl = FixedExtentScrollController();

  @override
  void dispose() {
    _hourCtrl.dispose();
    _minuteCtrl.dispose();
    _secondCtrl.dispose();
    super.dispose();
  }

  Duration get _picked => Duration(
    hours: _hourCtrl.selectedItem % 24,
    minutes: _minuteCtrl.selectedItem % 60,
    seconds: _secondCtrl.selectedItem % 60,
  );

  void _setQuickMinutes(int minutes) {
    _hourCtrl.jumpToItem(0);
    _minuteCtrl.jumpToItem(minutes % 60);
    _secondCtrl.jumpToItem(0);
    setState(() {});
  }

  void _reset() {
    _hourCtrl.jumpToItem(0);
    _minuteCtrl.jumpToItem(0);
    _secondCtrl.jumpToItem(0);
    setState(() {});
  }

  void _start() {
    final d = _picked;
    if (d <= Duration.zero) return;
    Navigator.pop(context, d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置定时')),
      body: Column(
        children: [
          const Spacer(),
          SizedBox(
            height: 220,
            child: Row(
              children: [
                _buildPicker(_hourCtrl, 24, '时'),
                _buildPicker(_minuteCtrl, 60, '分'),
                _buildPicker(_secondCtrl, 60, '秒'),
              ],
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 2.6,
              children: [
                for (final m in _quickMinutes)
                  OutlinedButton(
                    onPressed: () => _setQuickMinutes(m),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$m',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '分钟',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton.filledTonal(
                  onPressed: _reset,
                  icon: const Icon(Icons.refresh, size: 28),
                ),
                FloatingActionButton.large(
                  shape: const CircleBorder(),
                  onPressed: _start,
                  child: const Icon(Icons.play_arrow, size: 44),
                ),
                // 对称占位
                const SizedBox(width: 48, height: 48),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPicker(
    FixedExtentScrollController controller,
    int itemCount,
    String unit,
  ) {
    return Expanded(
      child: Row(
        children: [
          Expanded(
            child: CupertinoPicker(
              key: ValueKey(unit),
              scrollController: controller,
              itemExtent: 44,
              magnification: 1.3,
              squeeze: 1.1,
              useMagnifier: true,
              looping: true,
              onSelectedItemChanged: (_) => setState(() {}),
              children: [
                for (var i = 0; i < itemCount; i++)
                  Center(
                    child: Text(
                      i.toString().padLeft(2, '0'),
                      style: const TextStyle(
                        fontSize: 28,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(unit, style: const TextStyle(fontSize: 14, color: Colors.grey)),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}
