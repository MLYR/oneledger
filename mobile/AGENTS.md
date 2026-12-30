# mobile/AGENTS.md — OneLedger Flutter 移动端 AI 开发约束

> 修改 `mobile/` 下任何代码或原生配置前，必须同时遵守根目录 [`../AGENTS.md`](../AGENTS.md)、[`../docs/MOBILE_SPEC.md`](../docs/MOBILE_SPEC.md) 与本文件。

---

## 1. 目录分层与体积上限

- `lib/core/`：配置（`app_config.dart`）、网络（`Dio` 鉴权拦截器/异常）、本地库（`Drift` 缓存/Outbox/规则表）、安全存储（`TokenStorage` / `BiometricService`）、高精度金融工具（`MoneyUtils`）。
- `lib/features/`：按业务拆分（`auth`、`shell`、`theme_studio`、`overview`、`ledger`、`investments`、`accounts`、`auto_bookkeeping`、`settings`、`update`）。
- Android 原生自动记账扩展：端侧离线中文 OCR 依赖 `com.google.mlkit:text-recognition-chinese:16.0.1`（内置模型，无 GMS 手机离线可用），新增模块位于 `android/app/src/main/kotlin/com/oneledger/oneledger_mobile/autobookkeeping/`。
- **升级保权与 Android 14+ 自动记账防坑**：
  - `OneLedgerAccessibilityService` 与 `OneLedgerNotificationService` 必须保留原包名 `com.oneledger.oneledger_mobile` 与原类名，防止覆盖安装丢失系统无障碍/通知授权。
  - `QuickConfirmOverlayManager` 为进程级单例；`AutoBookkeepingBridge.dispose()` 仅注销通道监听，**严禁**隐藏或销毁浮卡与后台服务；`TYPE_ACCESSIBILITY_OVERLAY` 须使用活跃 `AccessibilityService` 上下文的 `WindowManager`。
  - `ScreenCaptureService` 须先以 `FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION` 调用 `startForeground` 再调 `getMediaProjection`，并在 `createVirtualDisplay` 前注册 `MediaProjection.Callback`；`ScreenCaptureTileService` 在 API 34+ 须调用 `startActivityAndCollapse(PendingIntent)`。
  - **ML Kit Release 防裁剪与微信无障碍防坑**：`android/app/proguard-rules.pro` 必须保留 `* implements com.google.firebase.components.ComponentRegistrar { public <init>(); public *; }` 与 `com.google.mlkit.**`，防止 Release R8 裁剪 `TextRegistrar.<init>()` 引发 `Object.getClass()` 空指针；`MlKitOcrRecognizer` 须显式调用 `MlKitContext.initializeIfNeeded(appContext)` 兜底并转换 `HARDWARE` 位图。`oneledger_accessibility_config.xml` 须声明 `android:isAccessibilityTool="true"`、`android:canTakeScreenshot="true"` 与 `feedbackAllMask`（`AndroidManifest.xml` 配 `android:stopWithTask="false"`），以穿透 Android 14–16 微信 `accessibilityDataSensitive="yes"` 视图并提供 API 30+ 静音 `takeScreenshot()` OCR 兜底。
  - 严禁在任何源码/资源/注释中残留参考项目或第三方闭源命名（如 `miaomiao`/`kittykeeping`/`youqi`/`mlethe`/`SelectToSpeakService`）。
- `lib/ui/`：`brand/`（`OneLedgerBrandMark`）、`backdrop/`（`OneLedgerBackdrop`）、`glass/`（`prism_ui` 折射宿主/滑块/分段标签）、`core/`（`FloatingGlassDock` + `dock_items.dart`）、`overlays/`、`surfaces/`、`theme/`（8 组 16 套原创金融双生主题 + 独立金融语义色）。
- **硬性体积门禁**：`mobile/lib/**/*.dart`（排除 `*.g.dart`）单文件不得超过 **400 行**。

---

## 2. 视觉质感与去同质化红线

1. **保留高质感引擎，禁止照搬皮肤**：保留 `prism_ui`（GPL-3.0，许可随 `assets/licenses/prism_ui-*.txt` 分发）GPU 折射着色器与 `OpticalGlassHost` 帧预算降级；**严禁**拷贝外部参考项目的类名、注释、文案、本机路径或终端色盘（`terminalBg`、`ansiArgb` 等）。
2. **底栏方案 C（锁定）**：
   - 使用 **`prism.NavigationDock`** 实现真实滑动放大折射液态玻璃底栏，4 个导航槽采用自研矢量 `Glyph`（`总览` / `账本` / `账户` / `设置`），中央槽位留空并居中叠加独立 `CenterQuickEntryButton`（主色渐变高光 `+` 圆章，无底部小字），与两侧导航键清晰区分。
   - 中央 `+` 短按打开 `QuickEntrySheet`，长按（原生 `onLongPress` + 震动）直达自动记账中心；侧边拖拽经过槽位 2 松手时保持同一 Widget `Key` 触发透镜弹性回弹至原业务 Tab。
   - 减弱动效或宽度 `< 251dp` 时降级为 `StationaryDock`（中央仍保留紧凑圆章按钮）。
3. **品牌与配色**：
   - 默认旗舰主题「**瓷白薄荷**」（浅色暖瓷白 `#f6efef` / 深色黑曜石 `#090a0d` / 薄荷青 `#4fc4cf`），共 **8 组 16 套**金融双生主题，兼容旧本地缓存 `familyId` 迁移（仅保留 `theme_catalog.dart` 内 `_legacyIds` 纯数据键）。
   - 顶栏、启动页、登录页、生物识别锁屏与多任务隐私遮罩统一使用 `OneLedgerBrandMark`。
   - 金融涨跌色（CN 红涨绿跌 / Global 绿涨红跌）与 `--income` / `--danger` / `--warning` 严格与强调色解耦。
4. **「外观与材质」页**：顶部固定实时预览（资产卡 + 真实底栏），下方固定 3-Tab（`主题配色` / `背景壁纸` / `玻璃材质`）；禁止放回假交互演示控件、彩虹频谱轨道或默认开启呼吸霓虹边。

---

## 3. 金融精度、安全与离线防坑

1. **零 `double` 运算**：金额、份额、价格、汇率、盈亏一律使用 `decimal` 与 `MoneyUtils`，API 层以十进制字符串传输。
2. **后端地址保护**：登录页不展示服务器地址；设置页仅 `kDebugMode` 显示 `AppConfig.apiBaseUrl`，Release 显示脱敏连接摘要；明文 HTTP 仅允许写在 `android/app/src/debug/AndroidManifest.xml`。
3. **弱网不误踢登录**：`AuthRefreshInterceptor` 仅在服务端明确返回 HTTP `401` / `403` 时清理会话，网络异常/超时/`5xx` 必须保留本地令牌与只读缓存。
4. **Outbox 防丢单**：`flushPending()` 必须先调用 `recoverStuckSyncingOutbox()` 复位进程强杀遗留的 `syncing` 条目；`watchPendingOutboxCount()` 包含 `pending | failed | syncing`；退出登录前若仍有待发账单必须弹确认框。
5. **后台隐私遮罩**：App 进入 `inactive` / `paused` 且已登录（开启隐私模式或生物识别锁）时覆盖 `PrivacySwitcherCurtain`，后台超 60s 回前台触发本地指纹/面容锁，否则自动静默补发 Outbox。

---

## 4. 验收门禁（每次改动后必跑）

```bash
# 1. 外部项目残留检查（仅允许 theme_catalog.dart _legacyIds 数据键及对应迁移单测）
grep -rn -i "orchestella\|workstation\|workbench\|mascot\|terminalBg\|ansiArgb" lib test

# 2. 单文件 400 行门禁（须无输出）
find lib -name "*.dart" ! -name "*.g.dart" -exec wc -l {} + | awk '$1 > 400 && $2 != "total"'

# 3. 静态检查、测试与 Debug 构建
flutter analyze && flutter test && flutter build apk --debug
```
