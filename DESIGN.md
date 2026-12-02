# 计时器应用设计文档

- **项目名称**：timer（Android 包名 `com.kenny.timer`）
- **平台**：Android / iOS
- **框架**：Flutter 3.51 + Dart 3.12
- **日期**：2026-12-02
- **参考图**：`001.png`（通知栏）、`002.png`（设置定时页）、`003.png`（彩色分段计时环）

---

## 1. 功能概述

一个仿得力可视化计时器的倒计时应用：

| 编号 | 功能 | 说明 |
|---|---|---|
| F1 | 主界面（计时环） | 4 色分段圆环倒计时，随进度逐渐减少（参考 003） |
| F2 | 设置定时页 | 滚轮式 时:分:秒 选择 + 快捷时长按钮（参考 002） |
| F3 | 通知栏倒计时 | 计时中在通知栏显示常驻通知，含"暂停/恢复"与"停止"按钮（参考 001） |
| F4 | 历史记录 | 菜单内直接展示最近 5 条触发过的定时记录（无独立历史页） |
| F5 | 关于 | 菜单入口，应用信息对话框 |
| F6 | 屏幕常亮 | 计时运行期间保持屏幕常亮（暂停/停止/结束后恢复系统默认） |

**依赖**：`flutter_local_notifications`（通知栏）、`shared_preferences`（历史存储）、`wakelock_plus`（屏幕常亮）。

## 2. 页面结构

```
App 启动
└── 首页 HomePage（主界面 / 计时环）
    ├── PopupMenu 菜单（右上角 ⋮）
    │   ├── ── 历史（最近 5 条，直接内嵌在菜单中）──
    │   │     ├ 15:00  完成 · 12-01 09:30
    │   │     ├ 03:00  停止 · 11-30 21:05
    │   │     └ …（不足 5 条时只显示已有条目，无记录时显示"暂无记录"）
    │   ├── ──────────────
    │   ├── 关于        → AboutDialog
    │   └── 设置定时    → TimerSettingPage
    └── 开始计时 → 计时运行态（环开始消耗，通知栏出现）
```

### 2.1 主界面 HomePage（计时环）

参考 003 的产品形态：

- **中央显示**：剩余时间大数字 `MM:SS`（超过 1 小时显示 `HH:MM:SS`）。
- **分段圆环**（`CustomPainter` 实现）：
  - 共 60 个扇形段，组成一个花环/圆环；
  - 每段按其所在角度归入 **4 种颜色** 循环（红 → 橙 → 绿 → 蓝），与 003 的多彩视觉一致；
  - 随倒计时进度，段从尾部逐个"熄灭"（变暗），视觉上不断变少；
  - 剩余比例 = `remaining / total`，点亮的段数 = `ceil(60 × ratio)`，进度平滑过渡用 `AnimationController`/`Tween`。
- **运行中操作**：
  - 中央点击：暂停 / 恢复；
  - 底部按钮：取消（重置）。
- **计时结束**：环全灭 → 通知栏发送"计时结束"通知（可带声音）→ 记录一条历史 → 自动回到初始态。

### 2.2 设置定时页 TimerSettingPage（参考 002）

- **滚轮选择器**：三列 `CupertinoPicker`，时(0-23) / 分(0-59) / 秒(0-59)，
  上下相邻值灰色淡显（`magnification` + `squeeze` 实现居中放大效果）；
- **快捷时长按钮**：两行六宫格 —— 1 / 3 / 5 / 10 / 15 / 30 分钟，点按直接填充滚轮；
- **底部操作栏**：重置按钮（滚轮归零）、开始按钮（蓝色圆形，校验总时长 > 0 后启动并返回主页）。

### 2.3 历史（内嵌菜单展示，无独立页面）

- `PopupMenu` 菜单顶部直接列出最近 **5** 条"触发过"的记录（计时完成或被停止时写入）；
- 每条菜单项：定时总时长、结果（完成 / 停止）、触发时间（`MM-dd HH:mm`）；
- 无记录时显示一条灰色的"暂无记录"；
- 点按某条历史记录 → 将该时长回填到主界面（不自动开始），方便重复使用；
- 数据持久化：`shared_preferences` 存储 JSON 数组，只保留最近 5 条。

### 2.4 关于

使用 Flutter 自带 `AboutDialog`（应用名、版本、图标），无独立页面。

## 3. 通知栏设计（参考 001）

```
┌──────────────────────────────────────────┐
│  56:48  计时器            (⏸ 暂停)  (✕ 停止) │   ← 常驻通知， ongoing
└──────────────────────────────────────────┘
```

- 插件：`flutter_local_notifications`；
- **屏幕常亮（F6）**：`wakelock_plus`，状态机联动 —— `status == running` 时 `WakelockPlus.enable()`，
  `paused / idle / finished` 时 `WakelockPlus.disable()`；
- **标题**：剩余时间（每秒刷新，与主页同步）；
- **正文**："计时器"（暂停时显示"已暂停"）；
- **按钮**：
  - 暂停/恢复（切换文字）—— 通知 action 触发，回调到计时引擎；
  - 停止（✕）—— 终止计时、移除通知、写入历史；
- **特性**：`ongoing: true` 常驻不可滑动删除；计时结束后替换为一次性"计时完成"通知；
- **权限**：
  - Android：`POST_NOTIFICATIONS`（13+）、`FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_SPECIAL_USE`、`VIBRATE`；
  - iOS：`UNAuthorizationOption.alert + .sound`；
- **图标**：Android 使用 `mipmap/ic_launcher` 小图标；
- **通道**：`timer_channel`（低重要性、常驻），结束提醒用 `timer_alert_channel`（带声音/振动）。

## 4. 计时引擎与状态管理

- **方案**：轻量 `ChangeNotifier`（`TimerModel`）+ `provider` 风格手动注入（应用体量小，不引入 Riverpod/Bloc）；
- **核心状态**：

```dart
enum TimerStatus { idle, running, paused, finished }
```

| 字段 | 说明 |
|---|---|
| `totalDuration` | 定时总时长 |
| `_deadline` | 结束时刻（暂停时冻结并重算 deadline，保证真实时间） |
| `remaining` | 剩余时长（派生） |
| `status` | 当前状态 |

- **实现要点**：
  - `Timer.periodic(200ms)` 轮询 + 基于 `DateTime` deadline 计算，避免累计漂移；
  - 暂停：记录剩余值，取消 deadline；恢复：`deadline = now + remaining`；
  - 通知更新节流：仅在剩余秒数变化时 `show()` 刷新通知（id 固定复用）；
  - **屏幕常亮**：状态切换处统一调用 `WakelockPlus.enable()/disable()`（仅 running 时点亮）；
  - 单实例计时：同一时刻最多一个活动计时器。

## 5. 4 色分段环绘制（F1 核心）

```dart
// 颜色按 4 色循环，与 003 参考一致
static const ringColors = [红 Color(0xFFE53935), 橙 Color(0xFFFFB300),
                           绿 Color(0xFF43A047), 蓝 Color(0xFF1E88E5)];
```

- 段 i（0..59）颜色 = `ringColors[i % 4]`；
- 从顶部 12 点方向顺时针排布；
- 剩余比例 `r`：段序号 < `60 × r` 的段全亮，接近熄灭阈值的段做透明度渐隐；
- 已消耗段绘制为深灰（`Color(0xFF2A2A2A)`）背景段，保持环形完整。

## 6. 数据模型

```dart
class TimerHistory {
  final int totalSeconds;   // 定时总时长
  final DateTime triggeredAt; // 触发时刻（完成或停止）
  final bool completed;     // true=自然完成, false=手动停止
}
```

存储：`shared_preferences`，key `timer_history`，JSON 数组，插入头部、截断至 5 条。

## 7. 项目结构

```
lib/
├── main.dart                  # 入口、主题（深色）、路由
├── models/
│   └── timer_history.dart     # 历史记录模型 + 存取
├── state/
│   └── timer_model.dart       # 计时引擎 ChangeNotifier
├── services/
│   └── notification_service.dart # 通知栏封装（初始化/更新/按钮）
├── pages/
│   ├── home_page.dart         # 主界面（计时环 + 内嵌历史的菜单）
│   └── timer_setting_page.dart# 设置定时页（滚轮）
└── widgets/
    ├── countdown_ring.dart    # 4 色分段环 CustomPainter
    └── history_menu.dart      # 菜单内嵌的历史记录列表（最近 5 条）
```

## 8. 主题与视觉

- 深色主题为主（参考 002/003 的黑底风格），Material 3；
- 主色调蓝色 `Color(0xFF2962FF)`（对应 002 的开始按钮）；
- 大数字使用系统等宽数字字体（`FontFeature.tabularFigures`）避免跳动。

## 9. 已知限制（v1 范围）

- **进程被杀**：通知按钮回调依赖应用进程存活；App 被系统杀死后通知计时可能冻结。v1 采用"通知刷新保活 + 前台运行"策略，后续可引入 `foreground_service` 原生前台服务保活；
- **iOS**：通知按钮交互受 APNs 限制，暂停/停止按钮在 iOS 上以通知点击跳回应用为主要操作路径（Android 全功能）；
- 单计时器，不支持多任务并行。

## 10. 里程碑

| 阶段 | 内容 | 状态 |
|---|---|---|
| M0 | 项目初始化 + 依赖 | ✅ 已完成 |
| M1 | 计时引擎 TimerModel + 单元测试 | 待开始 |
| M2 | 主界面 4 色分段环 | 待开始 |
| M3 | 设置定时页 | 待开始 |
| M4 | 通知栏集成 | 待开始 |
| M5 | 历史（内嵌菜单）+ 关于 | 待开始 |
| M6 | 联调验收（Android 真机） | 待开始 |
