# 启动速度优化方案

> 2026-12-04 | 背景：冷启动曾达 2s+（debug），且有一闪而过的启动画面/白屏。
> 优化后：真机 release 冷启动首帧约 **0.5s**，全程纯黑无缝、无启动图。

## 一、问题构成

Android 冷启动的三个阶段（官方文档：
[launch-time](https://developer.android.com/topic/performance/vitals/launch-time)）：

| 阶段 | 显示内容 | 谁控制 |
|---|---|---|
| 1. 点图标 → 进程创建 | 系统"空白起始窗口"（Android 12+ 会自动加居中应用图标，即系统启动屏） | 系统 |
| 2. Activity 创建 → Flutter 引擎就绪 | `NormalTheme` 的 `windowBackground` | 应用 |
| 3. Flutter 首帧绘制 | 真正的应用界面 | 应用 |

黑屏 = 阶段 1+2 的空窗期。原生应用阶段 2 极短（`setContentView` 后立即绘制），
而 Flutter 要先启动 Dart VM + 引擎、跑完 `main()` 才画第一帧，空窗期被拉长。
**该窗口期无法删除，只能缩短 + 用同色背景让它不可见。**

## 二、修复措施（按收益排序）

### 1. 初始化移出首帧路径（lib/main.dart）

`runApp()` 之前不要 `await` 任何平台通道调用。此前 `main()` 在 `runApp` 前同步等待
通知插件初始化（含删除 5 个旧渠道）、权限请求、SharedPreferences 读取，
全部阻塞首帧。修复后：

```dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final notifications = NotificationService();
  runApp(TimerApp(notifications: notifications)); // 先出界面
  notifications.init().then((_) => notifications.loadAlarmMuted()); // 后台初始化
}
```

原则：**只把"首帧渲染必需"的东西留在 runApp 之前**；其余（通知、配置恢复等）
一律延后。若某初始化必须先于首帧（本应用没有），考虑在 Dart 侧用
`WidgetsBinding.instance.endOfFrame` 等待首帧后再做。

### 2. 启动画面全程纯黑（视觉上"删掉"启动屏）

应用是纯黑主题，三段背景必须同为黑色，切换才无缝：

- `android/app/src/main/res/drawable*/launch_background.xml` → `@android:color/black`
- `values/styles.xml` 的 `LaunchTheme`/`NormalTheme` parent 改 `Theme.Black.NoTitleBar`
  （原来是 `Theme.Light`，闪白特别扎眼）
- `values-night/styles.xml` 同步保持黑色

**注意**：不要试图删除 launch_background——它是 Android 必须的窗口背景，
删掉后系统会显示默认白屏。纯黑同色就是"无启动画面"的最佳等价实现。

### 3. 隐藏 Android 12+ 系统启动屏图标（values-v31/styles.xml）

Android 12+ 的系统启动屏（居中图标）不走 launch_background，需 v31 专属属性：

```xml
<style name="LaunchTheme" parent="@android:style/Theme.Black.NoTitleBar">
    <item name="android:windowBackground">@drawable/launch_background</item>
    <item name="android:windowSplashScreenBackground">@android:color/black</item>
    <item name="android:windowSplashScreenAnimatedIcon">@android:color/transparent</item>
</style>
```

### 4. 禁用启动屏淡出动画（MainActivity.kt）

启动屏消失时系统默认播一次渐隐动画（Flutter 官方文档推荐禁用以消除首帧前闪烁）：

```kotlin
override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        splashScreen.setOnExitAnimationListener { it.remove() }
    }
}
```

### 5. 使用 release 包（非代码改动）

debug 是 JIT 编译，冷启动天然慢一倍以上。日常使用/分发一律 release：
`flutter build apk --release`（输出 build/app/outputs/flutter-apk/app-release.apk）。

## 三、实测数据（am start -W TotalTime）

| 环境 | 优化前 (debug) | 优化后 (release) |
|---|---|---|
| 模拟器 Medium_Phone_API_35 | 2350ms | ~700-1000ms（含离群值 3.1s） |
| 真机 Huawei AF2Q025C18006494 | 2s+ | **535ms** |

## 四、后续开发注意事项

1. **新增依赖/插件时**，初始化调用放 `runApp` 之后的后台链，勿加回 `main()` 的 await。
2. **改动主题/背景色时**，同步检查上面第 2、3 条的三处背景 + values-v31。
3. **测量口径**：`adb shell am start -W` 的 `TotalTime`（TTID）；
   logcat 过滤 `Displayed com.kenny.timer` 亦可。模拟器有离群值，多测几次。
4. 若未来首帧前需要读取关键数据（如恢复运行中计时器），用
   `FlutterEngine` pre-warm 或把数据读取做成同步缓存，而不是把 await 加回 main()。
5. Flutter 已内置 Baseline Profiles（AOT 启动路径预编译），无需手动配置。

## 五、相关文件

- `lib/main.dart` — main() 启动顺序
- `android/app/src/main/res/values/styles.xml`、`values-night/`、`values-v31/` — 启动主题
- `android/app/src/main/res/drawable*/launch_background.xml` — 启动窗口背景
- `android/app/src/main/kotlin/com/kenny/timer/MainActivity.kt` — 淡出动画禁用 + 闹钟音量通道
