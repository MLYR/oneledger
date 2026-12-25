# OneLedger 移动端产品与技术规格文档 (Mobile Spec)

> 状态：已确认（基于 3 轮 `/grill-me` 与 2026-12-25 视觉收口定稿）  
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
   - **`OneLedgerBrandMark`**：严格对齐 `docs/brand-guidelines.md` 几何规范（圆角外框 + 左双账本脊线 + 右阶梯净值柱 + 顶部焦点圆点），统一用于顶栏、启动页、登录页、生物识别锁屏与多任务隐私遮罩。
   - **`OneLedgerBackdrop`**：支持 `tonal`（柔和色调渐变）/ `solid`（纯色）/ `wallpaper`（自选壁纸 + 可调模糊度 + 自适应可读性遮罩），独立 `RepaintBoundary`。
   - **`OpticalSurfaceCard`**：三档光学玻璃（`full` 完整折射 / `light` 轻量磨砂 / `solid` 高对比实体），支持滚动帧预算自动降级与防嵌套保护。
   - **`OpticalPageBar`**：统一页头与圆形玻璃操作按钮。
   - **`TravelingGlassTabs` & `IntensitySlider`**：弹性滑动折射分段标签与主色柔和渐变滑块（移除彩虹频谱轨道）。
   - 数字字体统一使用 **`JetBrains Mono`**（`tabularFigures` 等宽对齐），常规图标统一使用 **`lucide_icons_flutter`**。
3. **8 组 16 套原创金融双生主题**：
   - 默认旗舰主题「**瓷白薄荷**」（100% 对齐 Web `docs/brand-guidelines.md`：浅色暖瓷白 `#f6efef` / 深黑曜石 `#090a0d` / 薄荷青 `#4fc4cf`），其余 7 组：曜石琥珀、北欧石板、青玉账册、暖砂手账、靛蓝金库、微醺玫瑰、石墨极简（每组含浅/深双生配色，无终端 ANSI 字段）。
   - 核心卡片呼吸光环默认关闭，用户可按需在材质页开启。
4. **「外观与材质」页（顶部固定实时预览 + 3-Tab）**：
   - 顶部固定渲染 `StudioLivePreview`（OneLedger 总净资产卡 + 真实可交互 `FloatingGlassDock`）。
   - 下方 3-Tab：`主题配色`（明暗模式 + OLED 纯黑 + 8 组双生主题网格 + 色相圆环/色块与跟随主题 + CN/Global 涨跌色）｜ `背景壁纸`（渐变/纯色/自定义壁纸 + 遮罩 `0%–100%` 默认 `25%` / 模糊滑块）｜ `玻璃材质`（三档材质 + 卡片表面不透明度 `0%–100%` 默认 `25%` / 圆角 / 字体 + 动效开关 + JSON 导入导出）。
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
| **图表可视化** | `fl_chart` + 自研 `CustomPainter` / `GridView` | 折线/面积/柱状/环形图用 `fl_chart`；收益日历热力图自研 |
| **列表与交互** | `easy_refresh` + `flutter_slidable` + `skeletonizer` | 下拉刷新/分页、流水左滑操作、骨架屏占位 |
| **原生桥接** | `pigeon` + Android Kotlin 原生模块 | 类型安全通信，承载无障碍服务、通知栏监听与悬浮窗确认 |

---

## 4. 全局导航与逐页布局规格

### 4.1 全局导航壳层（方案 C：`prism.NavigationDock` 滑动折射透镜底栏）
- **5 槽真实滑动放大折射液态玻璃胶囊底栏**：
  - `总览`（0）｜ `账本`（1，内含 `记账 | 投资`，投资下再分 `持仓 | 合约`）｜ **`+` 圆章（2，中央独立主操作）** ｜ `账户`（3）｜ `设置`（4）
  - 4 个导航键采用 OneLedger 自研 24×24 `Glyph` 矢量轮廓；中央 `记一笔` 槽位留空并居中叠加 `CenterQuickEntryButton`（`48×48dp` 主色渐变高光 `+` 圆章，无底部小字），与 4 个导航键明确拉开视觉层级。
  - 点击中央 **`+`**：打开「手动记一笔」半屏抽屉（内含快捷「自动记账」入口胶囊）；从侧边拖拽透镜经过槽位 2 松手时触发弹性回弹回原业务 Tab。
  - 长按中央 **`+`**（`GestureDetector.onLongPress` 原生检测 + 震动反馈）：直达「自动记账中心」。
  - 开启减弱动效或超窄屏（`< 251dp`）时降级为 `StationaryDock`。
- **顶栏常驻**：左侧 `OneLedgerBrandMark` + 页面标题；右侧「隐私隐藏（`****`）」圆形玻璃按钮；有待同步离线账单时顶部显示黄色待补发胶囊。

### 4.2 逐页设计明细

1. **登录与指纹锁 (`auth`)**：
   - 居中 `OneLedgerBrandMark` 与玻璃表单（邮箱、密码、可选 6 位 TOTP），**不提供服务器地址输入框**；支持初始化管理员与邮箱异步回填。
   - 已登录重进 App 时先展示指纹/面容解锁层（支持切回密码登录），切后台多任务视图自动遮罩隐私幕。
2. **总览 & 统计 (`overview`)**：
   - 顶部 `TravelingGlassTabs` 三子页：`今日总览` ｜ `投资统计` ｜ `收支统计`。
   - **今日总览**：总净资产 Hero 卡（昨日已结算与今日实时/估盈亏双值分离展示、今日消费）、近 30 日迷你趋势线、资产大类占比条、涨跌 Top 持仓、核心账户快照、待到期周期账单与预算预警、一键强刷行情（5s 预算）。
   - **投资统计**：区间切换（`7D`/`30D`/`90D`/`YTD`/`ALL` + 自定义区间）、**自研收益日历热力图**、三维度资产走势曲线、胜率/最大回撤/盈亏比 KPI、周期对比柱状图、品种累计归因排行。
   - **收支统计**：自然月快切与自定义区间、总支出/总收入/净结余/储蓄率与环比、分类环形图与下钻、支付账户分布、每日收支双向柱状图、大额消费 Top 10、预算日均可用额度。
3. **账本 · 记账 / 投资双视图 (`ledger_invest`)**：
   - 顶部一级 `TravelingGlassTabs` 切换 **`记账` ｜ `投资`**；投资子视图再分 **`持仓` ｜ `合约`**。
   - 涵盖消费流水时间轴、预算管理、周期规则、支付宝/微信 CSV 导入、多市场持仓与 QDII 映射配置、币安合约全维度明细与成交/资金费率历史。
4. **手动记一笔抽屉 (`quick_entry`)**：
   - 可打断半屏玻璃抽屉（顶部含「自动记账」入口胶囊）+ 内置数字计算键盘、`支出 | 收入 | 转账` 滑块、记忆常用账户与分类、断网自动进 Outbox。
5. **账户 (`accounts`)**：
   - 4 格 KPI + 三色资产结构条、分组账户卡片、新建/编辑/排序/归档恢复、一键还款、划转、对账与详情抽屉。
6. **自动记账中心 (`auto_bookkeeping`，Android 原生双通道)**：
   - 权限体检卡、无障碍 + 通知栏双通道采集、本地 JSON 规则引擎（微信/支付宝/银行云闪付）、悬浮窗 1 秒确认与白名单静默直写。
7. **设置 & 外观与材质 (`settings`)**：
   - 直达「外观与材质」（顶部实时预览 + 3-Tab，涨跌色语义统一收口至此处不再在设置首页重复展示）、主币种/主时区/指纹锁开关/2FA 管理、交易所连接管理、快照回补/备份、待发队列补发（登出前有待发账单弹确认）、Debug-only 后端地址展示、清缓存与退出登录。

---

## 5. 分阶段实施里程碑（P2-M0 ~ P2-M6）

- **P2-M0 · 环境、后端契约与工程骨架**：扩展后端移动端 Refresh Token 契约并同步 OpenAPI/TS → 初始化 `mobile/` Flutter 工程、配置化后端地址注入与核心依赖验证。
- **P2-M1 · 光学玻璃底座、方案 C 折射底栏与「外观与材质」**：保留 `prism_ui` 折射引擎（补齐 GPL 许可声明）、移植方案 C `prism.NavigationDock` 真实滑动放大折射底栏（5 槽自研 `Glyph` + 中央弹性回弹）、原创 `OneLedgerBrandMark`、8 组 16 套金融双生主题与顶部固定实时预览 3-Tab「外观与材质」页，零外部项目残留且单文件 `<= 400` 行。
- **P2-M2 · 网络层、本地库与登录安全**：`Dio` 单飞 401 刷新（弱网/5xx 保会话）+ `Idempotency-Key`、`Drift` 三表与 `syncing` 崩溃恢复、`decimal` 工具、`flutter_secure_storage`、登录/2FA（异步邮箱回填）、`local_auth` 指纹锁、多任务隐私遮罩、Android Debug-only HTTP 与 Release 隐藏 URL。
- **P2-M3 · 核心看板与记账闭环**：总览（今日总览 / 投资统计 + 自研收益日历热力图 / 收支统计）、记账时间轴/筛选/预算/周期规则、中央 `记一笔` 手动记一笔与离线 Outbox 补发。
- **P2-M4 · 投资、合约与账户全功能**：持仓全景与 8 类事件、QDII 映射配置与回补、币安合约全维度明细与成交/资金费率历史、账户汇总/划转/还款/对账、CSV 导入。
- **P2-M5 · Android 自动记账原生引擎**：`pigeon` 桥接、Kotlin 无障碍服务 + 通知栏监听、本地 JSON 规则库、悬浮窗 1 秒确认与白名单静默直写。
- **P2-M6 · 运维收尾与真机打磨**：交易所连接管理、快照回补/加密备份入口、亮/暗/OLED/壁纸/CN-Global 全组合回归、120Hz 滚动降级验收、Release APK 实机安装验收。
