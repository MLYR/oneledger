# AGENTS.md — OneLedger AI 开发总宪章

> 本项目全程由 AI 协作开发。**任何 AI 会话在修改代码或执行命令前，必须先完整阅读本文件**，并严格遵守以下硬性约束。

---

## 1. 会话启动与任务推进协议

1. **先读后做**：每次新会话启动，先阅读 `AGENTS.md`、`docs/TASKS.md` 与项目记忆 `.ai-memory/`（`INDEX.md`、`handoff.md`）确认当前进度、约定与已知坑点，禁止凭记忆编造表结构、接口路径或目录结构。
2. **小步收敛推进**：一期 `M0–M14`（87/87）已全部完成；日常演进按单一需求或缺陷（`FEAT-*` / `BUG-*` / `UI-*` / `PERF-*`）小步推进，禁止借机大范围重构无关模块。
3. **文档先行与必同步红线（SSOT）**：
   - `docs/PRD.md` — 产品边界与业务口径
   - `docs/ARCHITECTURE.md` — 系统架构、行情、离线缓存、快照与 QDII 算法
   - `docs/DATABASE.md` — PostgreSQL 16 表结构与约束（当前 15 张核心表）
   - `docs/API_SPEC.md` — `/api/v1` OpenAPI 契约
   - `docs/UI_SPEC.md` — 桌面端 Web 统一液态玻璃主题 Token、组件选型、四大视图与关键弹窗规范
   - `docs/MOBILE_SPEC.md` — 二期 Flutter 移动端产品边界、光学玻璃与主题工作室规范、逐页布局、自动记账架构与 `P2-M0 ~ P2-M6` 里程碑
   - `docs/brand-guidelines.md` — 品牌标识、色彩对比度与视觉准则
   - 若实现中确需调整表字段、接口或架构，**必须先更新对应文档，再改代码**，保持文档与代码 100% 一致。
   - **每次代码改动（功能、UI/布局、架构/调度、接口/Schema、Bug 修复）在汇报完成或执行 `git commit` 前，必须按下方映射同步更新所有受影响文档，严禁“只改代码不改文档”**：

   | 变更类型 | 必同步文档 |
   | :--- | :--- |
   | 任意功能 / 优化 / Bug 修复 | `docs/TASKS.md`（补充任务/BUG/UI/PERF 条目 + 底部「进度变更日志」） |
   | UI 布局、组件、交互或样式规范变更 | `docs/UI_SPEC.md`（涉及品牌/Token 同步 `docs/brand-guidelines.md`） |
   | 接口路径、请求/响应字段或业务口径变化 | `docs/API_SPEC.md` + 重导 `docs/openapi.json` + `npm run api:gen` 更新 `schema.d.ts` |
   | 数据库表结构、索引或约束变更 | `docs/DATABASE.md` + Alembic 迁移脚本 |
   | 系统架构、行情源、缓存、估值、快照或调度变更 | `docs/ARCHITECTURE.md` |
   | 对外特性、部署方式或环境变量变更 | `README.md` / `.env.example` / `docs/PRD.md` |
4. **完成后必记进度**：只有在通过第 6 节的验收门禁后，才允许更新 `docs/TASKS.md` 对应条目状态与底部**进度变更日志**。

---

## 2. 技术栈锁定与依赖红线

- **一期锁定栈**：
  - 后端：Python 3.12 + FastAPI + SQLAlchemy 2 (Async) + Alembic + APScheduler + PostgreSQL 16（15 张核心表，含 `market_quote_cache`）+ `uv` + `httpx`
  - 前端：Next.js 15 (App Router, React 19, TypeScript 5.8) + Tailwind CSS v4 + `shadcn/ui`（Radix `dialog` / `popover` / `select` / `tooltip`）+ `react-day-picker` + `date-fns` + `sonner` + `lucide-react` + 自研纯 SVG 图表与复用组件（`UiSelect`、`CategoryCascader`、`SegmentedControl`、`DatePicker` / `DateTimePicker` / `MonthPicker`、`ChartTooltipProvider`、`RollingNumber`）
  - 部署：Docker Compose（`postgres` + `api` + `web` 三容器，镜像构建模式）
- **禁止擅自加栈**：
  - 严禁未经用户明确批准引入 Redis、Celery、Kafka 等重型中间件。
  - 严禁引入第二套主 JS 动效引擎（本项目唯一主 JS 动效引擎为 **GSAP**，禁止再装 `framer-motion` / `motion` / `three` / `ogl`）。
  - 严禁引入第二套 UI 组件库（如 `antd`、`mui`、`chakra-ui`）、`next-themes`（主题直接走 `@/lib/theme`）、`moment.js` 或未经批准的重型图表库（当前图表均为纯 SVG + 语义 CSS 变量）。
- **二期 Flutter 移动端锁定栈（`mobile/`，详见 `mobile/AGENTS.md` 与 `docs/MOBILE_SPEC.md`）**：
  - Flutter（Dart `^3.11`，本机已验证 3.50.4 / JDK 17 / Gradle 9.3.1 / AGP 9.1.1）+ `prism_ui`（GPL-3.0，仅个人自用并保留 `assets/licenses/prism_ui-*.txt`）+ `material_ui` + `flutter_riverpod` + `go_router` + `dio` + `drift`（SQLite）+ `flutter_secure_storage` + `local_auth` + `decimal` + `lucide_icons_flutter` + `JetBrains Mono`
  - **反照搬红线**：严禁直接拷贝外部参考项目的主题目录、类名、注释、文案、本机绝对路径或终端/工控色盘（`terminalBg`、`ansiArgb` 等）；所有品牌标识、主题名称与底栏矢量 `Glyph` 必须为 OneLedger 原创。
- **前后端契约零漂移**：后端修改任何 Pydantic Request/Response Schema 后，必须执行 `cd backend && PYTHONPATH=. .venv/bin/python scripts/export_openapi.py` 与 `cd frontend && npm run api:gen`，同步更新 `docs/openapi.json` 和 `frontend/src/lib/api/schema.d.ts`；**严禁前端手动编写平行的业务 interface**。

---

## 3. 金融计算、事务、离线行情与零假数据红线

1. **零 `float` 与本地时区红线**：
   - 后端凡涉及金额、份额、价格、手续费、汇率、盈亏的计算，一律强制使用 Python `Decimal` 与 PostgreSQL `NUMERIC`（法币 `NUMERIC(18, 2)`、份额/价格 `NUMERIC(24, 10)`、汇率 `NUMERIC(18, 8)`）。
   - API 层所有高精度数值以**十进制字符串**序列化；前端财务累加/占比必须使用 `lib/decimal.ts`（`BigInt` 缩放算术）与 `lib/format.ts`（纯字符串千分位格式化），严禁用 JS `Number` 做财务计算。
   - ISO 时间戳展示统一使用 `lib/format.ts` 本地时区格式化工具，严禁对 `occurred_at` 直接 `.slice()`。
2. **账本原子性、重放与快照一致**：
   - 消费流水的增删改必须在同一数据库事务内加行锁（`SELECT ... FOR UPDATE`）原子维护 `accounts.current_balance`，并调用 `sync_daily_snapshots_cash_from_date` 自动回溯同步受影响区间 `[affected_start_date .. today_local]` 的日快照现金/负债/净资产与日支出（不改动投资盈亏与 `tzzb_import` 历史记录）。
   - 修改或删除历史投资流水时，必须按 `occurred_at ASC` 重放该持仓全部事件，重算 `positions` 的 `quantity`、`avg_cost`、`avg_cost_fx`、`realized_pnl` 与 `dividend_total`。
   - 所有写入接口必须支持 `Idempotency-Key` 幂等控制（兼顾防重与二期移动端离线同步）。
   - 收益归因严格采用公布日口径（QDII 为 `next_cn_weekday(trade_date)`）并按用户主时区截断至 `today_local`（禁止写入未来日期快照）；单标的持仓详情状态独立判定，禁止将组合级 `pending_qdii` 透传到 A/港/美股。
3. **离线可用与弱网免阻塞红线**：
   - 常规读接口（`force_refresh=false`）**绝不阻塞等待外网**，毫秒级直读内存缓存 → PostgreSQL `market_quote_cache` → `asset_prices_daily` → 持仓成本兜底，缓存过期仅后台异步单飞刷新。
   - 手动刷新（`force_refresh=true`）受 **5s 总预算**（单源 **2.5s**）约束，通过 `refreshed_at >= request_started_at` 合并重叠并发强刷；`estimate_qdii_quotes_batch` 须跨基金去重并发预取成分股与汇率。
   - 后台调度仅在对应市场开盘时段刷新；收盘（A 股 `>15:05`、港股 `>16:15`、美股 `>20:00`）经 `trade_date == last_close_date` 节假日校验后自动落库 `asset_prices_daily` 并重算当日快照，此后休市与周末保持 **0 外网请求**。
   - 开启 `market_refresh_mode = "manual_only"`（仅手动刷新/离线模式）时，全部后台自动联网与前端定时轮询须静默跳过。
4. **AI 记账安全确认红线**：`/api/v1/ai/parse-text` 与 `/api/v1/ai/parse-image` **严禁直接写库**，只能返回结构化预填草稿，必须经用户前端确认后再调用标准 `/api/v1/transactions` 入账。
5. **严禁假数据冒充完成**：
   - 业务代码中**严禁硬编码 Mock 行情价格、假持仓、假账本或 `TODO: 后续接入` 后汇报已完成**。
   - 若外部免费行情接口受网络/限流/结构变更阻塞，必须如实报告阻塞原因并保持任务为 `[/]`；测试夹具与 Mock 仅允许存在于 `tests/` 目录。

---

## 4. UI 统一液态玻璃主题与桌面端规范

1. **统一视觉主题（Happy Hues #1 × Liquid Glass）**：已由早期三主题（`stripe`/`linear`/`warm`）收敛为**单一液态玻璃主题**（亮色暖瓷白 / 暗色深黑曜石，DOM 固定 `data-theme="linear"` 以兼容后端 `ui_preferences`），禁止重新引入三主题分支；所有页面与图表必须在**亮/暗双模式**及 **CN（红涨绿跌）/ Global（绿涨红跌）** 组合下均具备清晰对比度。
2. **严禁硬编码色值与圆角 + 语义色解耦**：组件与页面代码中禁止写死 `bg-white`、`bg-black`、`text-gray-900`、`#635BFF`、`rounded-lg` 等样式，必须 100% 使用 `globals.css` 语义 CSS 变量（`bg-background`、`bg-surface`、`bg-surface-subtle`、`bg-surface-hover`、`text-foreground`、`text-muted-foreground`、`border-border`、`border-border-strong`、`--primary`、`--income`、`--danger`、`--success`、`--warning`、`--pnl-up/down`、`--radius`）与 `.ol-*` 组件类。日常收入固定用 `--income`，系统错误/删除用 `--danger`，零值用中性前景色，负债用中性前景色 + `−` + `ol-badge-warn`「待还」，禁止与投资涨跌色混用。
3. **金融排版与统一组件复用**：
   - 所有数字金额、股价、涨跌幅必须加 `tabular-nums`；QDII 盘中估值必须清晰标注“**估**”徽标并附来源说明；全站支持顶栏一键隐私隐藏模式（金额替换为 `****`）。
   - 全站分类选择统一复用 `CategoryCascader`（禁止再写扁平 `UiSelect` 分类列表）；表单下拉、日期、月份与时间选择统一复用 Radix 自定义组件（`UiSelect`、`DatePicker`、`DateTimePicker`、`MonthPicker`），禁止回退原生 `<select>` / `date` / `datetime-local`。
   - 顶栏保持三段式液态玻璃胶囊导航（总览 / 统计 / 投资 / 账户 / 记账）与弹性 GSAP 镜头指示器，禁止加回左侧边栏。
4. **桌面端优先与无障碍**：一期前端专注**桌面端 Web（兼容 `1040px` 分屏窄窗）**，不再维护 `<640px` 手机端专用分支（独立手机 App 归二期复用 OpenAPI 契约）；所有动画必须尊重 `prefers-reduced-motion: reduce`；纯图标按钮必须补齐 `aria-label`；弹窗与浮层支持键盘 `Esc` 与清晰 `:focus-visible`。
5. **移动端（Flutter）视觉与去同质化红线（详见 `mobile/AGENTS.md`）**：
   - 底栏锁定方案 C：基于 **`prism.NavigationDock`** 实现真实滑动放大折射液态玻璃底栏，4 个导航槽采用自研矢量 `Glyph`（`总览` / `账本` / `账户` / `设置`），中央槽位留空并叠加独立 `CenterQuickEntryButton`（主色高光 `+` 圆章，无底部小字，与导航键拉开层级），短按弹出抽屉、长按直达自动记账中心，侧边拖过槽位 2 松手保持同一 Key 弹性回弹。
   - 默认旗舰主题「**瓷白薄荷**」（对齐 Web `docs/brand-guidelines.md`：暖瓷白 `#f6efef` / 深黑曜石 `#090a0d` / 薄荷青 `#4fc4cf`），共 **8 组 16 套原创金融双生主题**；顶部/登录/锁屏/隐私遮罩统一使用 `OneLedgerBrandMark`；金融涨跌语义色（CN/Global）独立于强调色锁定。
   - 「外观与材质」页固定顶部实时资产卡 + 真实底栏预览，下方为 3-Tab（`主题配色` / `背景壁纸` / `玻璃材质`）；禁止放回外部参考项目的假控件演示区、彩虹频谱轨道或默认开启的霓虹呼吸边。
   - 登录页不暴露服务器地址；设置页仅 `kDebugMode` 展示 `API_BASE_URL`，Release 版隐藏；Android 明文 HTTP 仅允许配置在 `android/app/src/debug/AndroidManifest.xml`。

---

## 5. 代码卫生、组件防坑与结构规范

- **单文件体积上限**：单个业务模块或前端/移动端源码文件（含 `mobile/lib/**/*.dart`，排除 `*.g.dart` 生成文件）原则上不超过 **400 行**；超过时必须按组件/领域服务拆分为清晰子模块，禁止堆砌巨型 `page.tsx`、`services.py` 或 `screen.dart`。
- **已知组件与移动端防坑**：
  - Radix `SelectItem` 禁止传空字符串 `value=""`，统一经 `UiSelect` 透明映射 `"" ↔ "__OL_EMPTY__"`。
  - `Dialog` / `Sheet` 内的 `Popover` 可滚动区域须加 `onWheel={(e) => e.stopPropagation()}`，防止滚轮被外层锁死。
  - `ChartTooltipProvider` 严禁调用无属性限定的 `gsap.killTweensOf(el)`（会永久销毁 `quickTo` 内部 Tween），须限定为 `gsap.killTweensOf(el, "opacity,autoAlpha,scale")`。
  - Flutter `AuthRefreshInterceptor` 仅在服务端明确返回 `401`/`403` 时清理会话，断网/超时/`5xx` 必须保留本地令牌与只读缓存。
  - Flutter `OutboxSyncService.flushPending()` 必须先调用 `recoverStuckSyncingOutbox()` 复位滞留 `syncing` 记录，退出登录前若有待发账单须弹确认框提醒。
  - Flutter `FloatingGlassDock` 中央 `+` 由 `CenterQuickEntryButton`（原生 `onLongPress` + 震动）叠加于 `prism.NavigationDock` 空占位槽位 2，侧边滑过回弹严禁替换 Widget `Key`，确保折射透镜弹簧动画连续。
- **零垃圾残留**：严禁在仓库中遗留未使用的导入/组件、大段注释死代码、临时调试脚本、`.bak` 文件或测试产物。
- **配置外置**：所有端口、数据库连接串、加密主密钥、备份目标均通过环境变量注入，并提供同步更新的 `.env.example`。

---

## 6. 分级验收门禁 (Definition of Done)

每个改动在汇报完成或提交前，必须全部满足对应门禁：

- **后端验收**：
  1. `cd backend && .venv/bin/ruff check app tests` 0 报错；
  2. `cd backend && .venv/bin/pytest -q` 全部通过（核心金融计算、QDII 三级估值与回补、离线缓存/熔断、收盘落库、CSV 去重、幂等写入必须包含真实边界用例）；
  3. 数据库变更必须附带可正向/回滚执行的 Alembic 迁移脚本。
- **前端验收**：
  1. `cd frontend && npm run typecheck && npm run lint && npm run build` 全部通过；
  2. 涉及 UI 改动时，核对 **Happy Hues #1 × Liquid Glass 亮/暗双模式**、**CN/Global 涨跌色**及**桌面宽屏与 `1040px` 分屏窄窗**排版。
- **移动端验收（`mobile/`）**：
  1. `cd mobile && flutter analyze` 0 问题；
  2. `cd mobile && flutter test` 全部通过；
  3. `cd mobile && flutter build apk --debug` 构建成功；
  4. `mobile/lib` 非生成 Dart 文件全部 `<= 400` 行，且无外部参考项目命名/文案/终端色盘残留。
- **容器生效验证**：Docker Compose 的 `api` / `web` 为镜像构建模式，涉及运行代码改动需本地生效时重建对应容器（`docker compose up -d --build api` / `web`）并确认 `/api/v1/health` 与相关路由返回 HTTP `200`。
- **文档同步门禁（每次必检）**：
  1. 收尾汇报及执行 `git commit` 前，必须对照 `git diff --stat` 与第 1.3 节「变更类型 → 必同步文档」映射表逐项核对并更新全部受影响文档；
  2. 最终回复中须明确列出本次同步的文档文件（若确属纯内部无规格变化重构，也须记入 `docs/TASKS.md` 变更日志或说明其余文档无需修改的原因）。
- **Git 提交规范**：
  - 遵循 **Conventional Commits** 中文描述（`<type>(<scope>): <中文描述>`，如 `feat(记账): ...`、`fix(行情): ...`）。
  - 未经用户明确要求，**不自动执行 `git commit` 或 `git push`**；提交信息中严禁附带 `Co-Authored-By` 等 Agent 署名尾巴；禁止执行 `git push --force`、`git reset --hard`、`git clean -fd` 或删除未备份数据。

---

## 7. 安全与隐私红线

- `.gitignore` 必须永久排除 `.env*`、私钥、数据库备份（`backups/`、`*.dump`、`*.sql.gz`、`*.age`）及个人真实支付宝/微信账单 CSV；`.ai-memory/` 须通过 `.git/info/exclude` 保持本地隐身不入库。
- 日志、异常堆栈与接口错误详情中**严禁打印** `password`、`api_key`、`totp_secret`、`shortcut_token`、`APP_ENCRYPTION_KEY` 等任何敏感字段明文。
- 用户自配的 AI API Key 与 TOTP Secret 落库前必须经服务端 `APP_ENCRYPTION_KEY` 进行 AES-GCM 加密，接口读取时仅返回脱敏状态；`shortcut_token` 仅存 SHA-256 哈希。
