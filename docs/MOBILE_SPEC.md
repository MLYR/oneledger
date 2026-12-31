# OneLedger 移动端产品与技术规格文档 (Mobile Spec)

> 状态：已确认（基于 3 轮 `/grill-me` 与 2026-12-26 V2 交互原型定稿）  
> 适用范围：二期独立手机 App（`mobile/`，Flutter 跨端，Android 优先实机发版，iOS 保持代码纯净预留）  
> 工程约束：详见 [`mobile/AGENTS.md`](../mobile/AGENTS.md) 与根目录 [`AGENTS.md`](../AGENTS.md)  
> 契约基线：100% 复用一期 FastAPI `/api/v1` OpenAPI 3.1 契约（增量扩展移动端 Refresh Token）

---

## 1. 核心定位与不可变红线

1. **平台与仓库策略**：
   - Monorepo 存放于仓库 `mobile/` 目录，与 `backend/`、`frontend/`、`docs/` 共享单一真相源（SSOT）。
   - **Android 优先**：首期完成 Android 真机/模拟器验收与 Release APK 交付；业务层保持跨平台纯净，Android 专属能力（屏幕监控自动记账）通过抽象接口与原生桥接隔离，不阻塞未来打包 iOS。
   - 应用桌面名称统一为 **`OneLedger`**（`android:label="OneLedger"`）。
2. **功能边界（全功能对等 Web + 专属自动记账，砍掉 AI 记一笔）**：
   - Web 端全部核心与运维功能（总览、投资统计、收支统计、消费记账、预算、周期账单、CSV 导入、投资持仓、币安合约全明细与历史、QDII 估值配置与回补、多账户管理与对账、交易所连接管理、快照回补与备份）均在移动端实现。
   - **明确排除**：移动端**不包含**「AI 一句话记账」与「AI 截图识别记账」。
   - **明确新增**：Android 原生 **「监控屏幕自动记账」**（无障碍服务 + 通知栏监听双通道 + 本地规则引擎 + 悬浮窗 1 秒确认）。
3. **离线与弱网策略（在线优先 + 本地读缓存 + 离线记账 Outbox）**：
   - 看板、持仓、流水、账户等读接口本地 SQLite 缓存，冷启动与弱网秒开不白屏。
   - 断网时支持新增日常记账写入本地 Outbox 队列（自动附带 `Idempotency-Key` UUID），恢复联网或回前台时静默补发防重复入账；启动补发前自动将进程强杀滞留的 `syncing` 条目复位为 `pending`；退出登录前若仍有待发账单须弹出二次确认提示。
   - 编辑/删除与投资/运维写入要求在线。
4. **鉴权、连接配置与安全**：
   - **后端地址隐藏**：通过构建配置 / 环境变量（`--dart-define-from-file=env.local.json` 或 `--dart-define=API_BASE_URL=...`）注入，登录页不提供服务器地址输入框；设置页仅 `kDebugMode` 展示 `API_BASE_URL`，Release 构建隐藏并展示脱敏连接摘要；明文 `http://` 仅在 `android/app/src/debug/AndroidManifest.xml` 中放行，Release 默认强制 HTTPS。
   - **Refresh Token 扩展与弱网保护**：移动端请求携带 `X-Client-Type: mobile` 请求头，`/auth/setup`、`/auth/login`、`/auth/totp/verify`、`/auth/refresh` 在 JSON 中返回 `refresh_token`；刷新遇到 HTTP `401` / `403` 时才清空会话，网络异常/超时/`5xx` 必须保留本地令牌与只读缓存。
   - **本地安全**：`refresh_token` 存入系统加密保险箱（`flutter_secure_storage`）；默认开启本地指纹/面容解锁（`local_auth`，设置页可关）；进入后台切换多任务列表时自动覆盖 `PrivacySwitcherCurtain` 隐私遮罩；登录页监听 `prefillEmail` 异步回填。
5. **金融计算红线**：
   - 严禁使用 Dart `double` 做任何金额、份额、价格、汇率、盈亏运算，全部字符串反序列化为 `Decimal`（`package:decimal` + `MoneyUtils`）。

---

## 2. 光学玻璃与品牌去同质化规范

1. **引擎与许可合规**：
   - 保留 **`prism_ui`**（GPL-3.0，仅个人自用合规，许可文件随 `mobile/assets/licenses/prism_ui-LICENSE.txt` 与 `prism_ui-NOTICE.txt` 分发）提供 GPU 液态玻璃折射着色器、弹性按压与帧率自适应降级（`OpticalGlassHost`）。
   - **去同质化红线**：严禁拷贝任何外部参考项目的类名、注释、文案、本机绝对路径或终端/工控色盘；所有组件、品牌图标与主题预设均为 OneLedger 原创命名。
2. **专属品牌与核心组件**：
   - **`OneLedgerBrandMark`（「洞见账」双轨日冕）与原生应用图标/启动页**：严格对齐 `docs/brand-guidelines.md` `256×256` 母版（反向开口双轨圆弧 + 偏上暖阳黄瞳核 + 右下微点），统一用于顶栏、启动页、登录页、生物识别锁屏与多任务隐私遮罩；桌面展示名更新为 **`洞见账`**（严格保留 Android 包名 `com.oneledger.oneledger_mobile` 与无障碍/通知服务类名以保升级权限）；Android 落地 API 26+ Adaptive Icon（`ic_launcher_background/foreground/monochrome`）、5 档传统/圆形 Mipmap 与亮暗启动页（`ic_splash_logo` + API 31+ `SplashScreen`）；iOS 落地 19 档不透明 sRGB `AppIcon` 与 3 档 `LaunchImage`。
   - **统一业务图标体系（方向 C：精密圆线 + 单一焦点圆点）**：常规操作 100% 使用 **`lucide_icons_flutter`**；分类、账户渠道与底栏全面升级为同源方向 C 矢量图标：`OpticalVectorGlyph`（`lib/ui/icons/optical_glyph_painter.dart`）+ `category_glyph_registry.dart`（**50 枚分类：12 一级 + 38 二级/扩展 + 7 类账户渠道与兜底**，支持中文细分名智能匹配）；`CategoryIconBadge` 与 `AccountChannelBadge` 与 Web 及 Android 原生浮卡（`OverlayIconRegistry.kt` + `OverlayIconCanvas.kt`，**彻底告别 emoji**）100% 像素级同源；底栏 4 槽 `Glyph` 同步融入方向 C 焦点圆点。
   - **`OneLedgerBackdrop`**：支持 `tonal`（柔和色调渐变）/ `solid`（纯色）/ `wallpaper`（自选壁纸 + 可调模糊度 + 自适应可读性遮罩），独立 `RepaintBoundary`；浅色模式非零壁纸遮罩经 `effectiveBackdropScrimAlpha` 平滑抬升薄雾基线（默认 `25%` → `46%`，暗色维持线性）。
   - **浅色模式可读性与极性锁定（`UI-MOBILE-19`）**：`OpticalColorMath.readableArgb` 支持 `forceTargetArgb` 锁定明暗极性（浅色恒向纯黑加深、暗色恒向纯白提亮，杜绝浅色叠深色壁纸时误反转为白字）；`OpticalThemeContrast.underPlates` 纳入壁纸极端底色（浅色防暗区、暗色防亮区）；浅色 `text` 下限提至 `12.0`、`textDim` 常规 `8.5` / 低不透明度 `10.0` / 壁纸态 `11.5`、`primary` 常规 `6.2` / 壁纸态 `7.5`；浅色非涨跌语义色深化为 `income=#0A5C56`、`warning=#8A4B00`（严格保留 `pnlUp=#DC2626` / `pnlDown=#15803D` 不变）；浅色壁纸平面文字（页头、`显示已归档`）自动挂载 `OpticalSurfaceCard.planeTextShadows` 柔和浅光晕，`DockOptics.outsideInk` 改走 `theme.cardInk` 校准，卡片边框透明度由 `0.115` 略增至 `0.16`（卡片填充 alpha 仍严格忠实于用户滑条）。
   - **`OpticalSurfaceCard` 与全局滚动行为**：全站非弹窗 `OpticalSurfaceCard`（含首页总净资产、投资总市值、账户总览与详情 Hero 卡）及 **`TravelingGlassTabs` 轨道底面**（`DockOptics.rail`）统一使用单层 `effectiveCardSurface` 透明度（与普通小卡 100% 一致、严格跟随「页面卡片与切换栏不透明度」滑条，默认 `25%`）；弹出层与模态弹窗（查看流水、极速记账、日期选择、双列分类等）独立跟随「弹出层与弹窗不透明度」滑条（默认 `85%`，`0%–100%` 可调并保留 `BackdropFilter(16)` 防透字）；`MaterialApp.router` 全局装配 `OneLedgerScrollBehavior`（`lib/ui/core/optical_scroll_behavior.dart`）禁用 Android `StretchingOverscrollIndicator`，全站 `RefreshIndicator` 内列表统一使用 `AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics())`，防止下拉时 `ImageFilterLayer` 截断 `prism_ui` 背景采样导致玻璃背景突变。
   - **`OpticalPageBar`**：统一页头与 `40×40dp` 圆形玻璃操作按钮（图标 `18dp`），与左侧 `34dp` 品牌标齐平。
   - **统一光学按钮体系（`lib/ui/buttons/optical_button.dart`）**：全站收口为 **`OpticalButton`**（5 变体：`primary` 主操作 / `tonal` 轻调辅助 / `secondary` 玻璃描边次级 / `ghost` 透明幽灵 / `danger` 轻调或 `solidDanger` 实心危险；4 尺寸：`xs 30dp` / `sm 34dp` / `md 40dp` / `lg 44dp`，内置文本 `ellipsis` 保护、`AnimatedScale` 微反馈、加载态与 `Semantics`）与 **`OpticalIconAction`**（4 变体：`ghost` / `surface` / `tonal` / `danger`；3 尺寸：`sm 30dp` / `md 34dp` / `lg 40dp`，含 `.close()` 标准关闭构造）；`optical_theme_material.dart` 引入 `buttonRadius = (cornerRadius - 4).clamp(10, 14)`，并将全局默认 `IconButtonThemeData` 改为透明幽灵态（`36dp`、`shrinkWrap`），彻底消除输入框密码眼、弹窗关闭 `X` 与行内操作膨胀为 `48×48dp` 实心方块挤压内容的问题；`OutlinedButtonThemeData` 恢复光学玻璃描边次级态，`FilledButton`/`TextButton`/`Chip` 与 `prismButtons` 同步收紧高度与高光层。
   - **`TravelingGlassTabs` & `IntensitySlider`**：弹性滑动折射分段标签与主色柔和渐变滑块（移除彩虹频谱轨道）。
   - **统一交互与状态原语**：全局 `toMaterialTheme()` 补齐 `inputDecorationTheme` / `snackBarTheme` / `chipTheme` / `switchTheme` / `dividerTheme` 与平台原生 `pageTransitionsTheme`（正常态保留 Android 预测性返回与 iOS 边缘右滑返回，应用内减少动效态退回纯淡切）；全站筛选标签统一复用 `OpticalFilterPill`（32dp+ 热区与震动反馈）；加载/错误/空状态统一复用 `OpticalSkeletonView`（遵循 `motionOff` 零动画帧降级）、`OpticalErrorStateCard` 与 `OpticalEmptyStateCard`；卡片次级文字经 `OpticalSurfaceCard.inkOnCard` 保对比度；持仓详情 9 项指标与账户区间统计采用无嵌套细线分隔矩阵（避免套娃边框与大字号溢出）；跨月日历支持今日高亮与自适应最小行高（`minHeight: 54dp`）。
   - **统一原生动效体系（`lib/ui/motion/`，对齐 Impeccable Operate + Native）**：
     - 全站坚持原生 Flutter 渲染管线（零第三方重型动画库），统一由 `OpticalMotion`（`motion_tokens.dart`）管理时长阶梯（微反馈 `130ms` / 常规状态 `200ms` / 同级 Tab `220ms` 进 `160ms` 出 / Dialog `260ms` 进 `170ms` 出 / BottomSheet `300ms` 进 `200ms` 出 / 金额滚动 `320ms`）与自然指数减速曲线 `Cubic(0.16, 1.0, 0.3, 1.0)`，严格遵守退场快于进场、零装饰性页面加载入场秀；
     - 四档分级降级（`full` / `calm` / `reduced` / `off`）彻底解耦「弹性动效」与「减少动效」：关闭「弹性动效」仅去除弹簧按压与滑块过冲（不误降级静态底栏）；开启应用内「减少动效」停用所有位移/滚动/呼吸与骨架脉动并降级静态底栏，但保留 `120ms` 柔和淡切维持状态感知；仅系统级 `MediaQuery.disableAnimations` 开启时退回全站 `Duration.zero` 零帧；
     - 连续性与唯一高光原语：`OpticalAxisSwitcher`（总览 4 子页、账本/投资、记账 3 子页、投资 4 子页、外观与材质 3 Tab 方向感知短距滑切）、`OpticalFadeThrough`（日历↔曲线与骨架屏→实数据原地淡切）、`OpticalExpandable`（记账周块与折叠条同步展开收起）、`OpticalRollingMoney`（全站唯一高光微动效：仅用于首页 Hero 与统计页核心金额 KPI，严格 `Decimal + BigInt` 万分位缩放零 `double` 运算、首次挂载直出、隐私模式立刻切 `****`）。
   - 数字字体统一使用 **`JetBrains Mono`**（`tabularFigures` 等宽对齐），常规图标统一使用 **`lucide_icons_flutter`**（全端禁用零散 Material `Icons.*` 混用）。
3. **8 组 16 套原创金融双生主题**：
   - 默认旗舰主题「**瓷白薄荷**」（100% 对齐 Web `docs/brand-guidelines.md`：浅色暖瓷白 `#f6efef` / 深黑曜石 `#090a0d` / 薄荷青 `#4fc4cf`），其余 7 组：曜石琥珀、北欧石板、青玉账册、暖砂手账、靛蓝金库、微醺玫瑰、石墨极简（每组含浅/深双生配色，无终端 ANSI 字段）。
   - 核心卡片呼吸光环默认关闭，用户可按需在材质页开启。
4. **「外观与材质」页（顶部固定实时预览 + 3-Tab）**：
   - 顶部固定渲染 `StudioLivePreview`（OneLedger 总净资产卡 + 真实可交互 `FloatingGlassDock`）。
   - 下方 3-Tab：`主题配色`（明暗模式 + OLED 纯黑 + 8 组双生主题网格 + 色相圆环/色块与跟随主题 + CN/Global 涨跌色）｜ `背景壁纸`（渐变/纯色/自定义壁纸 + 遮罩 `0%–100%` 默认 `25%` / 模糊滑块）｜ `玻璃材质`（三档材质 + **页面卡片与切换栏不透明度 `0%–100%` 默认 `25%`** + **弹出层与弹窗不透明度 `0%–100%` 默认 `85%`** / 圆角 / 字体 + 动效开关 + JSON 导入导出）。
5. **金融语义色独立锁定**：
   - 主题与强调色自由切换，但 **CN（红涨绿跌）/ Global（绿涨红跌）涨跌色** 以及 **收入（青色）/ 系统危险（红色）/ 警告（琥珀）** 语义色独立锁定，不随强调色变化造成盈亏误判。

---

## 3. Flutter 工程技术栈

| 模块 | 选定依赖 | 用途说明 |
| :--- | :--- | :--- |
| **UI 与材质** | `prism_ui` + `material_ui` + `lucide_icons_flutter` + `JetBrains Mono` | GPU 液态玻璃折射、`prism.NavigationDock`、统一图标、金融等宽数字 |
| **状态管理** | `flutter_riverpod` | 响应式全局状态、多接口异步缓存与失效联动 |
| **路由导航** | `go_router`（`StatefulShellRoute.indexedStack`） | 4 业务分支保活切页、深链、登录/锁屏守卫 |
| **网络请求** | `dio` | JWT 单飞续期、弱网保会话、`Idempotency-Key` 注入 |
| **本地数据库** | `drift` + `sqlite3_flutter_libs` | 看板/流水/持仓读缓存、离线 Outbox 队列（含崩溃恢复）、自动记账本地规则库 |
| **安全与偏好** | `flutter_secure_storage` + `shared_preferences` + `local_auth` | 加密存 Token、主题/偏好持久化、指纹/面容解锁 |
| **金融精度** | `decimal` | 全链路零 `double` 财务计算与格式化 |
| **图表可视化** | `fl_chart` + 自研跨月日历网格 | 折线/曲线/环形下钻图统一使用 `fl_chart`；7 列完整周跨月日历自研 |
| **列表与交互** | `easy_refresh` + `flutter_slidable` + `skeletonizer` | 下拉刷新/分页、流水左滑操作、骨架屏占位 |
| **原生桥接** | `MethodChannel + EventChannel` + Android Kotlin 原生模块 | 强类型封装承载无障碍服务、通知栏监听、悬浮窗确认与轻量 CSV 选择器 |

---

## 4. 全局导航与逐页布局规格

### 4.1 全局导航壳层（方案 C：`prism.NavigationDock` 滑动折射透镜底栏）
- **5 槽真实滑动放大折射液态玻璃胶囊底栏**：
  - `总览`（0）｜ `账本`（1，内含 `记账 | 投资`）｜ **`+` 圆章（2，中央独立主操作）** ｜ `账户`（3）｜ `设置`（4）
  - 4 个导航键采用 OneLedger 自研 24×24 `Glyph` 矢量轮廓；中央 `记一笔` 槽位留空并居中叠加 `CenterQuickEntryButton`（`48×48dp` 主色渐变高光 `+` 圆章，无底部小字），与 4 个导航键明确拉开视觉层级。
  - 点击中央 **`+`**：打开「手动记一笔」半屏抽屉（内含快捷「自动记账」入口胶囊）；从侧边拖拽透镜经过槽位 2 松手时触发弹性回弹回原业务 Tab。
  - 长按中央 **`+`**（`GestureDetector.onLongPress` 原生检测 + 震动反馈）：直达「自动记账中心」。
  - 开启减弱动效或超窄屏（`< 251dp`）时降级为 `StationaryDock`。
- **顶栏常驻与动态标题**：
  - 左侧 `OneLedgerBrandMark` + 动态页面标题（随当前页面/子页精确切换：`首页` / `资产总览` / `投资统计` / `收支统计` / `消费账本` / `月度预算` / `周期账单` / `股票持仓` / `基金持仓` / `虚拟货币` / `合约持仓` / `账户资产` / `系统设置`；二级页显示具体标的名 / 账户名 / 配置页名 + 返回键）。
  - 全站右上角**移除隐私隐藏眼睛按钮**（隐私开关统一收口至 `设置 → 偏好与安全 → 隐私隐藏模式`）；进入「资产总览 / 投资统计 / 收支统计」子页时，右上角改为紧凑双态光学玻璃胶囊切换「**日历 / 曲线**」视图。有待同步离线账单时顶部显示黄色待补发胶囊。

### 4.2 逐页设计明细

1. **登录与指纹锁 (`auth`)**：
   - 居中 `OneLedgerBrandMark` 与玻璃表单（邮箱、密码、可选 6 位 TOTP），**不提供服务器地址输入框**；支持初始化管理员与邮箱异步回填。
   - 已登录重进 App 时先展示指纹/面容解锁层（支持切回密码登录），切后台多任务视图自动遮罩隐私幕。
2. **总览 & 统计 (`overview`)**：
   - 顶部 `TravelingGlassTabs` 4 子页：**`首页 | 总览 | 投资 | 收支`**（**固定吸顶**于刷新列表上方，不随内容滚出屏幕）。
   - **首页**：总净资产 Hero 卡（展示**今日支出**、**今日投资收益**`估`与昨日已结算，右侧金额列与固定宽 `56dp` 涨跌幅列分开右对齐齐平；总资产/负债待还；无内嵌曲线）、本月收支/月度预算双卡、资产分布彩色横条（带分隔线与点击跳转）、**近期流水（最新 5 笔，点击直接打开流水详情抽屉编辑/删除）**、持仓异动 Top 4（优先直达全屏持仓详情页，纯合约回落合约子页）、待处理到期提醒、一键强刷行情。
   - **总览（资产总览）**：顶部采用紧凑 **时钟时间范围栏 `StatsDateRangeBar`**（左侧维度短徽标 + 居中完整点号区间如 `2026.12.01-2026.12.28` + 右侧时钟图标入口），点击打开底部光学玻璃时间范围抽屉（**`按周 | 按月 | 按年 | 自定义`** + 右上角「全部历史」，按周整行高亮自然周、按月 4×3 网格、按年 3 列倒序网格、自定义起止年月日三列滚轮与 `当日/昨日/近7天/近30天` 捷径）、右上角顶栏切换 **`日历 / 曲线`**（曲线浮窗保留精确两位小数，不缩写成 `w`/`k`）、**单张十字细线合并 2×2 统计卡**、**完整周跨月日历**（`AnimatedSize` + 顶部 2px 静默加载进度条 + 保持挂载零闪屏平滑滑切，全部模式下切月零网络请求）、当日全资产快照卡（含**当日投资 / 当日支出 / 当日收入**三列拆解及可用现金/投资市值/负债待还）。
   - **投资（投资统计）**：顶部同样复用 **`StatsDateRangeBar`** + 右上角顶栏切换 `日历 / 曲线` + 市场筛选（`全部 | A股 | 美股 | QDII | 虚拟币`）+ **单张合并 2×2 统计卡（`本段盈亏`含收益率 ｜ `股票盈亏` ｜ `基金盈亏` ｜ `加密盈亏`）** + 无闪屏平滑滑动跨月日历 + 当日收益明细（**仅展示当日实际产生收益的非零持仓与分类**）+「持仓盈亏排行」（**严格仅显示当前选定区间产生盈亏变动的持仓**，标题右侧标明区间；`CRYPTO_FUTURES` 如币安主账户直达 `投资 → 合约` 子页）。
   - **收支（收支统计）**：顶部同样复用 **`StatsDateRangeBar`** + 右上角顶栏切换 `日历 / 曲线`（浮窗两位小数）+ **单张合并 2×2 统计卡（`总支出` ｜ `总收入` ｜ `净结余` ｜ `日均支出`）** + 无闪屏平滑滑动跨月日历 + 分类环形图二级下钻 + 可点击详情的「大额消费 Top 5」+ **其下方的自动分块全量流水明细**（严随顶部时间范围自动切换粒度：按周/当日→按天、本月/上月→按周、按年→按月、全部→按年、自定义按跨度自动匹配；点击日历某一天时切换为单日视图：显示「查看整段」摘要卡 + 仅当日支出分类 + 仅当日流水，再次点击同一天恢复整段，每条流水均可点击打开详情）。
3. **账本 · 记账 / 投资双视图 (`ledger_invest`)**：
   - 顶部一级 `TravelingGlassTabs` 切换 **`记账 | 投资`**。
   - **账本 → 记账**（子页 `账单流水 | 月度预算 | 周期账单`，**CSV 导入入口暂隐藏**）：支持 **`RefreshIndicator` 下拉刷新**（联动刷新分类树、活跃账户列表、账单流水、预算、周期账单并同步原生自动记账快照）；顶部统一复用 **`StatsDateRangeBar`**（全部历史透传空区间拉取全量流水）+ 区间支/收/结余 KPI + **周块（每周总览可折叠）→ 天块（每天总览）→ 明细**；流水详情抽屉（`TransactionDetailSheet`）点击分类弹出**光学玻璃双列联动二级分类选择器**（`CategoryCascaderSheet`：左列一级带图标高亮、右列二级与「不细分」项、顶栏「未分类」快捷清除）；支持预算分类跳转筛选与周期账单一键预填记账。
   - **跨端数据自动同步保鲜与弱网提速（`PERF-MOBILE-3`）**：`AppConfig` 建连/读取超时放宽至 `15s / 25s`；`api_client.dart` 新增 `isJwtExpiringSoon` 在发请求前预检 JWT `exp`（30s 提前量）并单飞预刷新（零无效 `401` 往返），同时 `onError` 对迟到旧 Token 的 `401` 直接复用已轮换新令牌重放（消除重复 `/auth/refresh` 风暴）；`LedgerRepository.getWithCache` 按 `cacheKey` 单飞合并并发重复请求；`AppShell` 在切回前台（`resumed`，`5s` 防抖）时静默刷新分类树、账户列表、账单流水、投资持仓/合约（`positionsProvider` / `futuresOverviewProvider`）与当前可见总览页（`refreshOverviewAll(activeOnly: true, includeCatalog: false)` 不拉取隐藏统计子页、不重复失效目录）；`AutoBookkeepingController.syncOnAppResumed` 保持权限/队列/诊断即时同步，但网络目录快照按 `60s` 冷却防争抢通道；点击底栏回到「账本 → 投资」或由「记账」切换至「投资」Tab 时静默保鲜持仓快照，点击中央 `+` 弹出记一笔抽屉前（`3s` 防抖）静默保鲜分类与账户（Riverpod 保留旧值渲染零闪屏）；「总览」下拉强刷同步失效分类/账户/持仓/合约与账户汇总（且异步返回后守卫 `ref.context.mounted`）；「账户」下拉刷新同步失效分类/账户目录缓存。
   - **已结算与待开盘动态文案口径**：投资摘要卡、5 列紧凑持仓表头、底部本类合计卡、持仓详情页及首页资产卡均按用户本地当日动态判断 `settledDate` / `latestSettledDate`——当日已结算时标为「`已结` / `今日已结`」（否则为「`昨日` / `昨日结算`」）；工作日当日净值已结算、尚待海外开盘估值的基金（`liveStatus == 'closed'` 且 `livePnlBase == null`）显示「`待开盘`」，周末仍显示「`休市`」。
   - **账本 → 投资**：顶部总市值卡合并原「刷新行情」与「同步币安」为单一「**刷新**」按钮（与下拉刷新共用 `refreshInvestmentsAll`，防重入且展示 `loading` 态，先同步交易所资产再强刷股票/基金/虚拟货币行情，失效全部持仓/合约/账户视图并在完成后弹出简短中文 `SnackBar` 结果提示）；拆分 **`股票 | 基金 | 虚拟货币 | 合约`**（股票支持 `全部 | A股 | 美股` 筛选）；持仓采用**紧凑统一列表**（单容器 + 共享 5 列表头：`总市值 / 昨日 / 今日 / 持有 / 累计`，第 1 行完整名称 + 品类徽标 + 代码 + `估`，第 2 行 5 列无框等宽对齐，不做多格小方块卡片）；合约区含净权益/未实现/当日盈亏/风险率 `uniMMR` 与 `当前持仓 | 成交历史 | 资金费率/盈亏`。
   - **全屏持仓详情页（二级路由）**：点击任意持仓推入（参照 Web `PositionDetailDrawer`）：买入/卖出/分红/迁移账户/QDII 估值配置、9 项核心指标（右上角回本/盈利安全垫徽标**字体居中**）、**支持 `价格 | 市值` 切换的走势卡片**（价格态附均价水平参考线；市值态基于买卖/拆合股/调整流水纯 `Decimal` 逐日重放真实历史持仓份额 × 收盘价 × 汇率，并附持仓成本水平参考线）、单标的跨月收益日历、买卖与分红流水列表。
4. **手动记一笔抽屉 (`quick_entry`)**：
   - 单手黄金排布光学玻璃抽屉（固定主体高度 `min(screenH * 0.86, 660)`；软键盘输入备注时**不缩高底层分类底板**，通过三层解耦实现「固定分类底板 + 聚焦暗化遮罩 + 独立 GPU `Transform.translate` 贴键输入条与实底延伸裙边」，点击暗化遮罩或键盘完成键立即收起输入法而不关闭抽屉）：
     - **顶部单行**：左关闭钮 ｜ 中 `支出 | 收入 | 转账` `TravelingGlassTabs` ｜ 右紧凑「自动」入口胶囊直达自动记账中心；
     - **中部主舞台**：支出/收入展示 **4 列圆形大图标分类网格**（复用 `CategoryIconBadge`，含子类的一级图标右下角带展开角标），点击一级分类平滑滑切展开二级分类（顶部 `← 返回` 返航栏 + 首格固定「不细分」记入父级）；转账模式展示转出/转入双账户大卡与一键对调；
     - **底部一体化托盘**：上方单行状态摘要（`账户名 · 分类`）+ 左侧圆形账户选择钮（弹出 `showQuickEntryAccountPicker`）+ 右侧胶囊（内联备注输入 ｜ 实时等宽金额与表达式求值）+ 固定 4×4 纯 `Decimal` 键盘（首行右侧日期键显示 `今天 / 昨天 / MM-dd` 呼出居中日历弹窗，末行 `⌫` 短按退格/长按清零，主色 `完成` 键；支持记忆上次账户与断网自动进 Outbox）。
5. **账户 (`accounts`)**：
   - 4 格 KPI（净资产/可用资金/投资市值/负债待还）+ 分组筛选（`全部 | 日常资金 | 投资账户 | 信用卡` + 已归档切换）、新建/编辑/排序/归档恢复、**已归档账户永久删除（二次确认并校验活跃持仓与交易所绑定）**、**余额校准留痕（填写差额原因并调用 `POST /accounts/{id}/calibrate`）**、一键还款/资金划转/记一笔。
   - **分组总资金与跨分组持仓（支付宝基金等）展示规范**：每个 `AccountGroupCard` 页头右上角按纯 `Decimal` 汇总该分组总资金（含活跃账户时仅汇总活跃账户以与顶部总览口径严格守恒，全归档组则全算）；`日常资金` 与 `投资账户` 若含持仓或投资现金，副行附 `资金 · 持仓` 拆解；`信用卡负债` 汇总待还余额并以中性前景色 + `−` 显示（严禁混用涨跌色，隐私模式输出 `¥****` 不泄负号）。凡 `showsHoldingsView`（`isInvestment || positionCount > 0 || investMarketValueBase > 0`）的账户（如挂有基金持仓的 `支付宝`）均展示总资产、独立一行 `资金 · 持仓` 拆解、`N项持仓` / `含合约权益` 与 `估` 徽标及 `看持仓` 按钮，点击按账户活跃持仓市值最大品类智能跳转至对应投资子页（基金直达 `投资 → 基金`）。
   - **全屏账户详情页（二级路由）**：点击任意账户推入，**最顶部置顶统一 `StatsDateRangeBar`**（位于 Hero 卡之上；日历模式直查当前 6×7 网格防超 366 天，曲线模式自动钳制跨度 `<= 366` 天防后端 400），直连后端 `GET /api/v1/accounts/{id}/daily-history`（非负债账户统一离线重放持仓与合约市值，覆盖支付宝等日常资金户），对 `showsHoldingsView` 账户在 Hero 展示账户总资产与可用资金/持仓市值拆解（外币户附原币余额），并在日历/曲线上方展示**精简「名下有 N 个持仓」摘要卡**（不再展开逐支持仓明细，点击按最大持仓品类跳转投资页/合约页查看）+ 余额/总资产曲线 + **校准记录审计卡** + **可点击打开 `TransactionDetailSheet` 查看/编辑/删除的账户流水**（支持筛选选中日）。
   - **全站日历正负语义底色统一规则**：`CrossMonthCalendar`（覆盖总览资产、投资统计、收支统计、持仓详情与全部账户详情日历）统一按数值正负映射设置中的涨跌语义色（`PnlColorScheme.cn` 正红负绿 / `global` 正绿负红；零值、休市与未来格保持中性无红绿底，正负格未传强度时兜底 1 档底色）。
6. **自动记账中心 (`auto_bookkeeping`，Android 双链路原生引擎)**：
   - **链路一（无障碍 + 通知栏融合）**：`OneLedgerAccessibilityService`（保持原包名/类名保升级权限，配置声明 `isAccessibilityTool="true"`、`canTakeScreenshot="true"`、`feedbackAllMask` 与 `stopWithTask="false"` 以兼容 Android 14–16 `accessibilityDataSensitive="yes"` 视图）基于后台 `HandlerThread` + 防饥饿 `150ms/380ms` 防抖（**黏性保留 `pendingWindowChange` 及 `2.5s` 近期窗口切换、`8s` 近期结账/敏感页上下文，防动画内容刷新抹除切换标记**）、多窗口聚合扫描 + `event.source` 向上攀爬兜底、容器 `4500` / 文本 `600` / 深度 `60` 分离上限与 `450ms` 补探，覆盖微信/支付宝/云闪付/淘宝/天猫/抖音系/美团/外卖/京东/京东金融/拼多多 **13 个目标应用**（支付结果页、可开关账单详情页、转账、红包与退款）；由纯 Kotlin `AccessibilityFallbackPolicy` 统一决策重探与静音 OCR 兜底——微信/支付宝遇 `empty_roots`、`empty_nodes`、`no_amount`（金额被局部屏蔽）或稀疏结果页壳（`not_bill_page` 且 `nodes<=6`）时，在 Android 11+ (API 30+) 自动触发静音 `takeScreenshot()` 转离线 ML Kit OCR 兜底（4s 冷却、锁屏/浮卡展示态跳过并即时关闭 `HardwareBuffer`；普通聊天页、密码/验证码敏感页与待付款页一律硬拦截绝不截屏）；`OneLedgerNotificationService` 覆盖微信/支付宝/云闪付及 15+ 银行通知与动账短信（保留防普通微信聊天误判）。
   - **链路二（截屏离线 OCR）**：下拉快捷设置磁贴（`ScreenCaptureTileService`）+ 可选边缘悬浮触发球（`FloatingCaptureBallService`，默认关）+ 页内相册选截图识图，采用端侧离线 `com.google.mlkit:text-recognition-chinese:16.0.1`（无 GMS 可用，Release 包通过 `proguard-rules.pro` 保留 `ComponentRegistrar` 构造函数与 ML Kit 类，首次调用显式 `MlKitContext.initializeIfNeeded` 兜底，自动转换 `HARDWARE` 位图并按 `1600px` 缩放，文件解码走单线程后台执行器），与无障碍共享纯 Kotlin `(text, Rect)` 几何模板解析器 `PaymentPageParser`（动态行聚类并过滤 `<24px` 头像微字碎片、字框高度权重主金额定位、优惠/余额抗干扰、硬敏感验证屏精准过滤）。
   - **原生独立运行与双轨落库**：`NativeAutoStore` 原子持久化配置/账户分类规则快照（含账户 `currentBalance` 与分类 `icon`）/独立 `overlay_theme.json` 主题快照/商户学习表/`paymentMethodAccountMap` 支付方式学习表/近期流水摘要/`confirmed_queue.json`/最近 50 条捕获历史/40 条脱敏诊断日志；`CrossChannelDedup` 执行页面驻留防重 + `±120s` 跨通道/历史去重（20s 内硬抑制，20–120s 或命中历史标「疑似重复」并禁用静默直写）；`NativeSmartMatcher` 与 Dart `AutoRuleEngine` 统一按 **`(actionPriority, sourceAppFilter != "any", channelFilter != "any")`** 特异度排序（防止全通道泛化银行规则劫持指定 App 规则，`preset_bank_unionpay` 收口仅监听 `notification` 并幂等迁移旧配置），并执行 5 级加权账户自动映射（历史支付方式学习 → 规则 → 卡种隔离加权匹配 → 来源主户 → 默认户）与 3 级分类推导（历史商户学习 → 规则 → 内置中文词库）；`QuickConfirmOverlayManager` 进程级单例按 `TYPE_APPLICATION_OVERLAY` → `TYPE_ACCESSIBILITY_OVERLAY` → 可操作高优通知三级降级（默认允许窗口聚焦且禁用自动弹键盘），通过 `BottomConfirmSheetBuilder` + `OverlaySheetTheme` + `OverlaySubPickers` 渲染**与软件内亮暗及配色完全一致的底部圆角确认面板**：OneLedger 品牌 + 来源徽标 + `支出 / 收入` 切换、**两级分类 4 列网格**（点击有子类的一级滑入二级视图，首格固定「不细分」配 `← 返回`）、**边框化「备注 | 金额」原地直接编辑一体框**（单击即拉起输入法，API 30+ 直接取系统真实导航栏 inset 并通过 `WindowInsetsAnimation.Callback` 逐帧驱动整卡含分类网格随输入法 1:1 丝滑 GPU `translationY` 升高，**绝不隐藏分类区**；仅极矮屏会撞近状态栏时温和收紧分类滚动区最大高度并保底 `86dp`）、**可精确选月历日期与时分滚轮的时间胶囊**（含 `现在 / 今天 / 昨天 / 原账单` 快捷定位）、**与「记一笔」完全一致的账户选择弹窗**（Canvas 7 类渠道微标 + 账户类型 + 纯字符串余额/隐私脱敏 + 勾选态；外层遮罩显式 `32dp` Z 轴置顶于主面板 `8dp` 之上）及 `取消 / 保存`（已移除浮卡内冗余的「详细编辑」按钮，保留降级通知栏点击进 App 预填）；App 在线实时交 Flutter 写入 `/transactions`（弱网进 Outbox），进程被杀时先入原生队列并带不可变 UUID `idempotencyKey` 于下次进入/回前台自动静默补发；Flutter 端监听 `themeControllerProvider` 变更实时通过 `syncOverlayTheme` 推送亮/暗双套 ARGB Token，切夜间/白天即刻生效。
   - **Flutter 端**：`AppShell` 启动即挂载 `autoBookkeepingControllerProvider` 并监听 `resumed` 自动同步快照/消费队列；`AutoRuleEngine.migrateLegacyPresets` 幂等修复旧版微信/支付宝单通道预置错配并补齐电商/OCR 预置；页面含权限与保活体检卡、全局控制与截屏 OCR 卡、规则编辑器（含真实账户/分类选择器）及可折叠实时抓包诊断日志面板。
7. **设置 & 外观与材质 (`settings`)**：
   - **全部子设置均为独立全屏页面**（`外观与材质` / `自动记账中心` / `交易所连接管理` / `偏好设置` / `双因素认证 (2FA)` / `运维与备份` / `应用更新`），不再使用底部弹出抽屉；「偏好与安全」分组内置全站 **「隐私隐藏模式」开关**；全部保留的业务底部抽屉与对话框统一经 `showOpticalBottomSheet` / `showOpticalDialog`（`useRootNavigator: true` + `isOverlay: true` 高不透明磨砂底面 `0.94`/`0.96` 与 `BackdropFilter` 防背页透字）弹出并适配系统导航栏/键盘安全区；壳层内跨 Tab/子页切换通过 `PopScope` + 导航历史栈逐级回退，避免按返回直退桌面。
   - **应用更新（`/settings/update` + 启动/前台静默检更提示）**：复用当前后端 `/app/releases/latest` 与 `GET`/`HEAD /app/releases/download` 实现自托管检查更新、**启动/切回前台（`30m` 冷却）静默自动检更**（断网/404/本地无效版本号均静默跳过不报错，不打断下载/待安装态）、检测到新版弹出**光学玻璃更新提示弹窗**（支持 `立即更新/继续下载/立即安装` 直达更新页并自动触发、`稍后再说` 当次会话去重、`忽略此版本` 持久化 `ol_update_dismissed_version_code` 至更高版本自动恢复、`forceUpdate` 穿透忽略且禁用遮罩/返回/Esc 关闭），并在设置页「应用更新」行常驻主色 **`新版`** 角标；底层支持 **HTTP Range / `If-Range` 断点续传**（`.part` 绑定 `shortSha256` 隔离版本、跨会话自动识别未完成进度、暂停保留分片、一键重新下载）、**弱网断流自动退避重连**（20s 分片卡死超时 + 连续 4 次 / 总计 12 次重连）、节流进度与实时下载速率（`MB/s` / `KB/s`）、`X-Release-Sha256` 变更自动刷新、`com.oneledger/app_update` 原生桥接（`FileProvider` + `REQUEST_INSTALL_PACKAGES` + `SHA-256` 完整性校验）与覆盖安装；更新页与日常版本展示仅显示干净版本号（如 `v0.1.6`，底层仍以 `versionCode` 比大小）；`scripts/publish_mobile_release.sh` 默认仅构建 `android-arm64` 精简包（体积约 25 MiB，追加 `--universal` 可构建全架构包）；Release 优先读取本地 `.gitignore` 忽略的 `mobile/android/key.properties` 长期正式签名证书（缺失时回退 debug 签名）。

---

## 5. 分阶段实施里程碑（P2-M0 ~ P2-M6）

- **P2-M0 · 环境、后端契约与工程骨架**：扩展后端移动端 Refresh Token 契约并同步 OpenAPI/TS → 初始化 `mobile/` Flutter 工程、配置化后端地址注入与核心依赖验证。
- **P2-M1 · 光学玻璃底座、方案 C 折射底栏与「外观与材质」**：保留 `prism_ui` 折射引擎（补齐 GPL 许可声明）、移植方案 C `prism.NavigationDock` 真实滑动放大折射底栏（5 槽自研 `Glyph` + 中央弹性回弹）、原创 `OneLedgerBrandMark`、8 组 16 套金融双生主题与顶部固定实时预览 3-Tab「外观与材质」页，零外部项目残留且单文件 `<= 400` 行。
- **P2-M2 · 网络层、本地库与登录安全**：`Dio` 单飞 401 刷新（弱网/5xx 保会话）+ `Idempotency-Key`、`Drift` 三表与 `syncing` 崩溃恢复、`decimal` 工具、`flutter_secure_storage`、登录/2FA（异步邮箱回填）、`local_auth` 指纹锁、多任务隐私遮罩、Android Debug-only HTTP 与 Release 隐藏 URL。
- **P2-M3 · 核心看板与记账闭环**：顶栏动态标题、总览 4 子页（`首页`含近期 5 笔流水 / `总览` / `投资`含「持仓盈亏排行」 / `收支`含分类环形图二级下钻）、通用日期范围栏 + 完整周跨月日历 + 纯曲线图表、记账时间轴（周块可折叠 → 天块 → 明细）/月度预算/周期账单、中央 `+` 手动记一笔与离线 Outbox 补发。
- **P2-M4 · 投资、合约与账户全功能**：投资拆分为 **`股票 | 基金 | 虚拟货币 | 合约`**（紧凑 5 列无框统一持仓列表）、全屏持仓详情页（9 项指标/成本线价格曲线/单标跨月收益日历/买卖分红/迁移账户/QDII 估值配置）、币安合约全维度明细与成交/资金费率历史、账户汇总/划转/还款/对账与全屏账户详情页（范围/跨月日历/余额曲线/流水）、CSV 导入。
- **P2-M5 · Android 自动记账双链路原生引擎**：`MethodChannel + EventChannel` 桥接、Kotlin 13 应用无障碍服务 + 15+ 银行通知栏监听、快捷磁贴/悬浮球/相册离线 ML Kit 中文 OCR、统一 `(text, Rect)` 几何模板解析器、`±120s` 跨通道去重、4 级账户/3 级分类智能匹配、增强型三级降级原生浮卡、双轨持久化补发队列与实时诊断面板。
- **P2-M6 · 运维收尾与真机打磨**：交易所连接管理、快照回补/加密备份入口、亮/暗/OLED/壁纸/CN-Global 全组合回归、120Hz 滚动降级验收、Release APK 实机安装验收。
- **移动端本机诊断日志与上报闭环（`/settings/logs`）**：
  - `main.dart` 启用 `runZonedGuarded`、`FlutterError.onError` 与 `PlatformDispatcher.instance.onError` 全局捕获；遵循「清晰四分工」与「服务端日志仅 Web 端可见」边界，移动端本机仅聚焦手机独有现场（路由切页、自动记账命中/未命中与悬浮条状态、离线 Outbox 补发汇总、应用内更新、弱网慢请求 `>=2s` 与断网/报错、崩溃堆栈），写入双文件轮转（上限 `2MB`）并通过 `ClientLogReporter` 5 秒防抖 + 切后台/回前台自动静默同步至服务端 `mobile.jsonl` 供 Web 端 `/logs` 排查（普通行为零写 DB，严重错误同步落库）；
  - 设置页提供「本机诊断日志」入口（不轮询也不展示服务端未读错误红点），点入 `/settings/logs` **仅展示当前手机本机诊断日志**（支持按级别筛选、展开脱敏上下文与堆栈、复制全文、一键上传最近 200 条至服务端供 Web 端排查、清空本机日志）；服务端日志查看、摘要、DEBUG 切换与下载能力仅保留在 Web 端，且后端对移动端 `X-Client-Type: mobile` 返回 `403 WEB_ONLY_LOG_ACCESS`。
- **综合体验升级、输入法性能优化与清仓分轮闭环（`UI-MOBILE-13 / FEAT-12`）**：
  - **输入法防卡顿重影（`PERF-MOBILE-2` 持续优化）**：`AppShell` 开启 `resizeToAvoidBottomInset: false` 阻断软键盘抬起时底层壁纸与悬浮底栏逐帧重排；`PrismGlassStage` 移除 `MediaQuery.viewInsetsOf` 直接订阅（仅由 `didChangeMetrics` 在开/关翻转时切换 `_keyboard`）；`app.dart` 引入 `ResolvedAppThemesCache` 复用主题对象、`OpticalThemeCrossFade` 补齐 `prism.ThemeData` 语义判等（阻断 upstream 未重写 `operator ==` 导致的每个键盘帧全屏 `toImageSync` 截屏与 `dstOut + plus` 重影）；`OpticalSurfaceCard` 将背景层抽离为独立兄弟 `_OverlayCardBackdrop`（独占 `viewInsets` 订阅，切换 `BackdropFilter(16)` 与加深实底时绝不重建兄弟内容及 `TextField` / `EditableText`）；`QuickEntryTopBar` 关闭嵌套折射 `refractionEnabled: false`；`QuickEntrySheet` 重构为「固定分类与键盘底板 + 聚焦暗化遮罩 + 独立 GPU `Transform.translate` 贴键输入条与实底延伸裙边」（`QuickEntryImeInputTray` 独占 `viewInsets` 订阅，彻底消除 660→316 塌陷重排与底部露缝）；原生 `BottomConfirmSheetBuilder` 升级 API 30+ `WindowInsetsAnimation.Callback` 逐帧 GPU `translationY` 同步。
  - **底栏默认首屏与返回栈**：点击任意底栏（含重复点击）调用 `selectDockBranch` 清空壳层返回栈并复位至默认首屏（`总览 → 首页`、`账本 → 记账 → 账单流水`、`投资 → 股票`）；账本内手动切换 `记账 / 投资` 复位至首子页；页内跳转继续经 `navigateInShell` 压栈，支持系统返回键精准回到跳转前子页。
  - **首页/总览/投资/收支统计**：首页「持仓异动 Top 4」右上角补「全部持仓 >」跳至 `账本 → 投资 → 股票`；总览 4 格改为「净资产变化（附期末）/ 投资资金变化（附期末）/ 总支出 / 总收入」；投资统计 4 格改为「本段盈亏（含收益率）/ 股票 / 基金 / 加密」，其中大类主行显示当前总市值（加密含现货 + 币安合约净权益）、副行红绿显示本段盈亏；收支明细升级为多层嵌套（按周/月采用可折叠「周→日→明细」且跨月首尾周钳制仅算区间内流水，按年/全部外包可折叠「月→周→日→明细」默认仅展开最新月），全站周/日/月统计支或收为 0 均隐藏（同步修复记账页 `支 ¥0.00`）。
  - **持仓列、底部合计与清仓分轮**：`HoldingCompactList` 共用 `[17, 19, 19, 24, 21]` 列宽权重与 `6dp` 固定列间距（消除「总市值—昨日」过大空白与「今日—持有」紧贴），基金行采用三行清晰结构（第一行名称、第二行 `基金·QDII/公募` 徽标与代码及 `第N轮`/`估`、第三行 5 列指标）；第 4 列「持有」改为持有数量（股票 `股` / 基金 `份`）+ 副行持仓均价，复买多轮标的附 `第N轮` 徽标；股票/基金/虚拟货币底部新增 `HoldingCategoryFooterCard`（含本类已清仓累计盈亏），合约底部新增 `FuturesPositionsFooterCard`；各品类下方新增默认折叠的 `ClosedPositionsSection`（`已清仓 (N)` + 战绩 + 复买）；买卖抽屉卖出态提供精确「一键清仓」；持仓详情支持已清仓态、多轮复买摘要（本轮浮盈 vs 历史总累计 + 本轮持有天数）与 `PositionRoundsTxCard` 分轮交易流水。
