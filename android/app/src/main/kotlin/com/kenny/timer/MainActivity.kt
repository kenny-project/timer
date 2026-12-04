package com.kenny.timer

import android.media.AudioManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var prevAlarmVolume = -1

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "timer/alarm_volume"
        ).setMethodCallHandler { call, result ->
            val audio = getSystemService(AUDIO_SERVICE) as AudioManager
            when (call.method) {
                // 记住当前闹钟音量并拉满，响铃时确保够响
                "maximize" -> {
                    val max = audio.getStreamMaxVolume(AudioManager.STREAM_ALARM)
                    prevAlarmVolume = audio.getStreamVolume(AudioManager.STREAM_ALARM)
                    audio.setStreamVolume(AudioManager.STREAM_ALARM, max, 0)
                    result.success(null)
                }
                // 恢复响铃前的闹钟音量
                "restore" -> {
                    if (prevAlarmVolume >= 0) {
                        audio.setStreamVolume(AudioManager.STREAM_ALARM, prevAlarmVolume, 0)
                        prevAlarmVolume = -1
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
