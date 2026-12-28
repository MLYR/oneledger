# OneLedger 模块化任务拆解与进度追踪

> 适用范围：一期（Web 端 + FastAPI 后端 + PostgreSQL + Docker Compose）  
> 维护规则：每完成或推进一个子任务，必须同步更新对应复选框、顶部**模块进度总览**与底部**进度变更日志**。

## 状态图例

- `[ ]` 待开始
- `[/]` 进行中
- `[x]` 已完成（附完成日期与简要验收说明）
- `[-]` 已延后 / 跳过

---

## 模块进度总览

| 模块编号 | 模块名称 | 依赖 | 进度 | 完成率 | 状态 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **M0** | 工程骨架与开发环境底座 | 无 | `6 / 6` | 100% | 已完成 |
| **M1** | 鉴权、安全与系统设置 | M0 | `6 / 6` | 100% | 已完成 |
| **M2** | 统一账户与消费记账核心 | M1 | `6 / 6` | 100% | 已完成 |
| **M3** | 高效录入（极速记账 / 快捷指令 / CSV / AI） | M2 | `6 / 6` | 100% | 已完成 |
| **M4** | 跨市场免费行情适配层与汇率服务 | M0 | `7 / 7` | 100% | 已完成 |
| **M5** | QDII 三级估值引擎与 T+1/T+2 回补 | M4 | `5 / 5` | 100% | 已完成 |
| **M6** | 投资持仓、加权成本与收益/汇率拆解 | M2, M4, M5 | `6 / 6` | 100% | 已完成 |
| **M7** | 时序快照、每日统计与四大核心看板 | M2, M6 | `6 / 6` | 100% | 已完成 |
| **M8** | UI 三主题系统与响应式体验打磨 | M0, M7 | `7 / 7` | 100% | 已完成 |
| **M9** | 自动加密备份、核心单测与交付验收 | M1–M8 | `6 / 6` | 100% | 已完成 |
| **M10** | 多账户资产管理与投资资金全闭环联动 | M2, M6, M8 | `5 / 5` | 100% | 已完成 |
| **M11** | 持仓账户迁移、误录撤销删除与投资流水编辑 | M6, M10 | `4 / 4` | 100% | 已完成 |
| **M12** | 投资归因修复、持仓全景穿透与每日统计双模块拆分 | M5, M6, M7 | `6 / 6` | 100% | 已完成 |
| **M13** | 全局组件与 GSAP 动效升级、统计/总览/记账深度重构与分类管理 | M8, M12 | `6 / 6` | 100% | 已完成 |
| **M14** | 离线可用与弱网免阻塞缓存架构（PG 持久化 + 批量引擎 + SWR 解耦 + 前端兜底） | M4, M5, M7, M13 | `5 / 5` | 100% | 已完成 |
| **合计** | **一期总计（15 个模块）** | — | **`87 / 87`** | **100%** | **已完成** |

---

## M0：工程骨架与开发环境底座

- [x] **M0-1** 编写根目录 `docker-compose.yml`（`postgres:16-alpine` + `api` + `web`）与 `.env.example`（仅监听 `127.0.0.1`，预留反代 / Tunnel 接入） *(2026-12-15 完成，附 `.gitignore`)*
- [x] **M0-2** 初始化 `backend/`（Python 3.12 + FastAPI + SQLAlchemy Async + Pydantic v2 + `pyproject.toml`）及 `/api/v1/health` 探针 *(2026-12-15 完成，含 `Dockerfile` 与 `APScheduler` 生命周期)*
- [x] **M0-3** 初始化 Alembic 并编写首版迁移脚本，落地 `docs/DATABASE.md` 中的全部 14 张核心表与索引 *(2026-12-15 完成，`0001_initial_schema.py` 含正向/回滚与 ORM 14 表断言单测)*
- [x] **M0-4** 初始化 `frontend/`（Next.js App Router + TypeScript + Tailwind CSS）并安装 `shadcn/ui` 基础配置 *(2026-12-15 完成，含 `components.json`、三主题语义 CSS 变量骨架与 `Dockerfile`)*
- [x] **M0-5** 打通 OpenAPI 契约链：配置 FastAPI `/openapi.json` 导出与前端 `openapi-typescript` 自动生成类型脚本 *(2026-12-15 完成，`docs/openapi.json` → `frontend/src/lib/api/schema.d.ts`)*
- [x] **M0-6** 配置代码规范与基础验证命令（后端 `ruff` / `pytest`，前端 `eslint` / `tsc --noEmit` / `next build`） *(2026-12-15 完成，前后端全量门禁通过)*

---

## M1：鉴权、安全与系统设置

- [x] **M1-1** 实现首次初始化管理员接口 `POST /auth/setup` 与 Argon2id 密码哈希校验 *(2026-12-15 完成，附 `/auth/status`)*
- [x] **M1-2** 实现登录、JWT Access Token（15m）、HTTP-only Refresh Token（30d，存 `refresh_tokens` 表支持吊销）与登出接口 *(2026-12-15 完成，含 Refresh Token 轮换与吊销)*
- [x] **M1-3** 实现可选 TOTP 二次验证（`/auth/totp/setup`、`/auth/totp/confirm`、`/auth/totp/verify`、`/auth/totp/disable`，密钥 AES-GCM 加密入库） *(2026-12-15 完成)*
- [x] **M1-4** 实现 `/settings` 读写接口：主币种（默认 CNY）、主时区、AI 接口配置（AES-GCM 加密存储 + 脱敏返回）、UI 主题偏好（`ui_preferences`） *(2026-12-15 完成)*
- [x] **M1-5** 实现快捷记账 Webhook 长效 Token 生成/重置接口 `/settings/shortcut-token`（仅存 SHA-256 哈希，限定记账写入权限） *(2026-12-15 完成)*
- [x] **M1-6** 完成前端登录页、首次初始化引导页与系统设置页（含三主题切换、2FA 绑定、AI 配置、快捷记账 Token 管理） *(2026-12-15 完成，通过 `api:gen`/`tsc`/`eslint`/`next build`)*

---

## M2：统一账户与消费记账核心

- [x] **M2-1** 实现 7 类账户 CRUD（`cash`/`bank`/`alipay`/`wechat`/`credit_card`/`brokerage_cash`/`exchange_cash`）及归档/余额校准接口 *(2026-12-15 完成，`accounts.py`)*
- [x] **M2-2** 实现两级收支分类树 CRUD 及首次初始化预置常用中英文分类 *(2026-12-15 完成，`categories.py` + `seed_default_categories` 接入 `setup_admin`)*
- [x] **M2-3** 实现收支/转账流水 CRUD（`/transactions`）：同事务行锁原子更新 `accounts.current_balance`，支持跨币种转账汇率与 `Idempotency-Key` 幂等写入 *(2026-12-15 完成，`services/ledger.py` + `transactions.py`)*
- [x] **M2-4** 实现月度总预算与分类预算接口（`/budgets`）及实时已用进度聚合计算 *(2026-12-15 完成，`budgets.py` 支持父分类递归汇总与主时区月切)*
- [x] **M2-5** 实现周期性账单规则（`/recurring-rules`）与 APScheduler 定时自动入账任务（防重复触发） *(2026-12-15 完成，`services/recurring.py` + `scheduler.py` 5 分钟轮询 + 幂等键防重)*
- [x] **M2-6** 实现消费流水多维筛选分页（按时间、账户、分类、标签、关键词）与账户余额对账校验工具 *(2026-12-15 完成，含 `POST /accounts/{id}/reconcile` 校验与可选自动修复)*

---

## M3：高效录入（极速记账 / 快捷指令 / CSV 导入 / AI 记账）

- [x] **M3-1** 实现前端 **3 秒极速手动记账弹窗**（记住常用账户/分类、金额数字输入优化、快捷键呼出） *(2026-12-15 完成，`QuickEntryDialog` 支持 `N`/`Cmd+J` 呼出与 `localStorage` 记忆常用账户分类)*
- [x] **M3-2** 实现快捷记账 Webhook 专用入口 `POST /transactions/shortcut`（支持结构化字段直写与 `raw_text` 模式）并编写安卓 `HTTP Shortcuts` / `Tasker` 配置指南 *(2026-12-15 完成，`imports.py` + `docs/ANDROID_SHORTCUTS.md`)*
- [x] **M3-3** 实现支付宝 / 微信 CSV 账单解析引擎（GBK/UTF-8 BOM 自动识别、表头跳过、不计收支过滤、退款识别与 `dedup_hash` 生成） *(2026-12-15 完成，`services/csv_parser.py` 含双平台边界单测)*
- [x] **M3-4** 实现 CSV 导入预览与批量确认入库接口（`/transactions/import/preview`、`/confirm`）及前端导入向导（重复项高亮提示） *(2026-12-15 完成，`imports.py` + `bulk_import_transactions_atomic` + `CsvImportWizard`)*
- [x] **M3-5** 实现 AI 一句话记账与账单截图识别后端服务（`/ai/parse-text`、`/ai/parse-image`，注入用户活跃账户/分类上下文，严格 JSON 输出且**不写库**） *(2026-12-15 完成，`services/ai_parser.py` + `api/v1/ai.py`)*
- [x] **M3-6** 实现前端 AI 记账入口（结合 `gsap-ai-suggestions`）与**预填确认卡片**，用户核对微调后一键调用 `/transactions` 入账 *(2026-12-15 完成，`AiEntryPanel` + `/ledger` 工作台)*

---

## M4：跨市场免费行情适配层与汇率服务

- [x] **M4-1** 设计 `BaseQuoteProvider` 抽象基类与 `QuoteAggregator` 调度层（进程内 TTL 缓存 + `asyncio.Lock` 单飞防击穿 + 主备降级熔断 + `stale` 标记） *(2026-12-15 完成，`services/market/base.py`)*
- [x] **M4-2** 实现 A 股 / 场内 ETF 行情 Provider（主：东方财富 / AKShare，备：新浪财经）与交易时段休市感知 *(2026-12-15 完成，`services/market/cn_equity.py` 实网实测通过)*
- [x] **M4-3** 实现港股与美股行情 Provider（主：Yahoo Finance / 东方财富，备：Stooq / 新浪港股，支持美股盘前盘后开关） *(2026-12-15 完成，`services/market/hk_us_equity.py`)*
- [x] **M4-4** 实现中国公募基金历史/晚间正式净值 Provider（主：天天基金 / AKShare，备：东方财富） *(2026-12-15 完成，`services/market/cn_fund.py` 实网自动降级验证通过)*
- [x] **M4-5** 实现主流加密货币现货 Provider（主：Binance Spot REST，备：CoinGecko / OKX，7×24 短 TTL） *(2026-12-15 完成，`services/market/crypto.py`)*
- [x] **M4-6** 实现外汇汇率服务（主：ExchangeRate / Yahoo FX，备：东方财富）与每日 00:00 冻结写入 `fx_rates_daily` 定时任务 *(2026-12-15 完成，`services/market/fx.py` + `scheduler.py`)*
- [x] **M4-7** 实现跨市场标的搜索补全接口 `/assets/search` 与分钟级实时缓存报价接口 `/quotes/live` *(2026-12-15 完成，`api/v1/market.py` + `/fx/rates`)*

---

## M5：QDII 三级实时估值引擎与 T+1/T+2 回补

- [x] **M5-1** 建立常见指数型/联接型 QDII 内置映射字典（纳指 100、标普 500、恒生科技、日经 225 等）及 `qdii_valuation_config` 读写接口 `/assets/{id}/qdii-config` *(2026-12-16 完成，`qdii_presets.py` + `api/v1/qdii.py`)*
- [x] **M5-2** 实现 **Tier 1 指数/海外 ETF 映射估值算法**：拉取对应海外标的与汇率涨跌幅，按仓位系数实时计算估算净值（标记 `is_estimated = true`） *(2026-12-16 完成，`qdii_valuation.py` 接入 `/quotes/live`)*
- [x] **M5-3** 实现 **Tier 2 季报前十大重仓股穿透估值算法**：每周定时抓取最新季报重仓股及权重落库，实时加权计算并叠加汇率变动 *(2026-12-16 完成，`qdii_holdings.py` + 周日定时任务与手动刷新接口)*
- [x] **M5-4** 实现 **Tier 3 官方净值回补定时任务**（每日 21:00 / 23:30 / 次日 09:30 / 15:30 轮询最近 5 个交易日正式净值，按实际 `trade_date` 覆盖估算价） *(2026-12-16 完成，`backfill_official_fund_navs` + 4 个调度窗口与快照级联钩子)*
- [x] **M5-5** 实现前端 QDII **“估”徽标 + 估值来源 Tooltip** 及手动指定/微调 QDII 映射标的与仓位系数弹窗 *(2026-12-16 完成，`lib/api/market.ts` + `QdiiEstimateBadge` + `QdiiConfigDialog`，`tsc`/`eslint`/`next build` 全通过)*

---

## M6：投资持仓、加权成本与收益/汇率拆解

- [x] **M6-1** 实现投资事件流水接口 `POST /investments/transactions`：支持双模式（`INITIAL` 快速建档 + `BUY` / `SELL` 增减仓），可选联动扣减/增加对应资金户 *(2026-12-16 完成，`services/portfolio.py` + `api/v1/investments.py`)*
- [x] **M6-2** 实现高频边界事件处理：`DIVIDEND_CASH`（入资金户 + 计入收益）、`DIVIDEND_REINVEST`（红利再投增份额）、`SPLIT`（拆/合股）、`AIRDROP`、`ADJUST` *(2026-12-16 完成，`replay_position_events` 含全边界单测)*
- [x] **M6-3** 实现加权平均成本引擎与历史事件重放重算（编辑/删除历史投资流水时按 `occurred_at ASC` 重算 `positions` 精确状态） *(2026-12-16 完成，`recompute_position_from_db` + `PATCH/DELETE /investments/transactions/{id}`)*
- [x] **M6-4** 实现外币持仓盈亏拆解计算：精准拆算**总浮动盈亏 = 标的本身涨跌贡献 + 汇率波动贡献**，并同步产出当日盈亏与累计已实现盈亏 *(2026-12-16 完成，`compute_pnl_breakdown` 全 `Decimal` 计算)*
- [x] **M6-5** 实现 `GET /positions` 聚合接口（合并当前持仓、实时报价、QDII 估算状态与多维盈亏） *(2026-12-16 完成，`api/v1/investments.py` 集成 QDII 三级估值与汇率折算)*
- [x] **M6-6** 完成前端**投资持仓页**（按市场/账户分组、分钟级自动刷新、盈亏与汇率拆解展开、持仓录入抽屉） *(2026-12-16 完成，`/investments` + `PositionsTable` + `InvestmentTxDrawer`，`tsc`/`eslint`/`next build` 全通过)*

---

## M7：时序快照、每日统计与四大核心看板

- [x] **M7-1** 实现 APScheduler **每小时快照**与**每日 00:00（用户主时区）日切快照**任务，冻结当日汇率并写入 `net_worth_snapshots` *(2026-12-16 完成，`services/snapshot.py` + `scheduler.py`)*
- [x] **M7-2** 实现 `recalculate_daily_snapshot(user_id, date)` 级联重算函数（当 QDII/基金官方净值回补或补录历史流水时自动修正对应日期快照） *(2026-12-16 完成，已接入 `qdii_valuation.py` 并在重算后级联修正次日 `daily_pnl`)*
- [x] **M7-3** 实现剔除净入金/出金干扰的 `daily_pnl` 计算与手动回补接口 `POST /admin/snapshots/backfill` *(2026-12-16 完成，`compute_daily_pnl_net_of_flows` + `api/v1/dashboard.py`)*
- [x] **M7-4** 实现三大聚合看板接口：`/dashboard/today`、`/dashboard/trends?range=`、`/dashboard/expenses?month=` *(2026-12-16 完成，`api/v1/dashboard.py` + `schemas/dashboard.py`)*
- [x] **M7-5** 完成前端**今日总览页 (`/`)**与**每日统计与趋势页 (`/trends`)**（净资产曲线、红绿日历热力图、每日盈亏柱状图、收支 vs 收益对比、点击下钻） *(2026-12-16 完成，`TodayOverview` + `/trends` + `TrendsCharts` 纯 SVG 语义主题图表，`tsc`/`eslint`/`next build` 全通过)*
- [x] **M7-6** 完成前端**消费账本页 (`/ledger`)**（日/月流水、分类占比图、账户与信用卡欠款卡片、月度预算进度条） *(2026-12-16 完成，`ExpenseSummaryPanel` 接入 `/ledger`，支持按月切换与快捷设置总预算)*

---

## M8：UI 三主题系统与响应式体验打磨

- [x] **M8-1** 落地 `globals.css` 三主题语义变量矩阵（`linear` / `stripe` / `warm` × 亮/暗双模式）与首屏防闪烁主题初始化脚本 *(2026-12-16 完成，补齐 `--chart-1..5` 与 `--warning` 6 组合变量及 `layout.tsx` 防闪烁脚本)*
- [x] **M8-2** 实现涨跌色语义切换（`data-pnl-scheme="cn | global"`）、全局 `tabular-nums` 等宽数字与顶栏一键**隐私隐藏模式**（金额打码 `****`） *(2026-12-16 完成，`ThemeProvider` 全局持久化隐私状态并同步至全站 4 大页面)*
- [x] **M8-3** 集成并主题适配 `PaceUI` 免费区块（`dashboard-stat-1`、`dashboard-table-1`）与唯一 JS 动效引擎 **GSAP**（`gsap-rolling-number`、`gsap-ai-suggestions`） *(2026-12-16 完成，`RollingNumber` 接入今日总览净资产与盈亏主卡，保留后端精确十进制字符串终值)*
- [x] **M8-4** 集成纯 CSS `SpotlightCard-TS-TW`（按主题变量控制聚光灯强度）与纯 CSS 加载器（`pulse-beacon`、`shimmer-line`、`ring-arc`），补齐 `prefers-reduced-motion` 兜底 *(2026-12-16 完成，`SpotlightCard` + `globals.css` 三类纯 CSS 加载器与减弱动效媒体查询)*
- [x] **M8-5** 落地统一图标体系：`lucide`（导航/金融操作）+ `IconPark`（`icon-park-outline` 消费分类轻量 SVG 组件） *(2026-12-16 完成，`CategoryIcon` 覆盖 12 类生活消费分类，统一 `1.75px` 线宽)*
- [x] **M8-6** 完成桌面端固定侧边栏 + `Cmd/Ctrl + K` 全局命令搜索，以及手机浏览器底部 4 Tab 栏 + 居中悬浮“+”极速/AI 记账按钮响应式适配 *(2026-12-16 完成，`AppShell` + `CommandPalette` 接入全局布局)*
- [x] **M8-7** 完成图表组件（净资产曲线、红绿日历、资产环形图）动态绑定三主题 CSS 变量，确保 6 种主题组合下对比度达标 *(2026-12-16 完成，`AllocationDonut` 与 `TrendsCharts` 动态读取 `--chart-1..5` 与 `--pnl-up/down`)*

---

## M9：自动加密备份、核心单测与交付验收

- [x] **M9-1** 实现每日 `03:30` 自动备份任务（`pg_dump --format=custom | gzip` + 可选对称加密 + 本地 30 天滚动保留）与手动备份接口 `POST /admin/backup/now` *(2026-12-16 完成，`services/backup.py` + `api/v1/admin.py` + `scheduler.py` + 容器内置 `postgresql-client`)*
- [x] **M9-2** 实现远程备份同步支持（通过环境变量启用 S3 / Cloudflare R2 / WebDAV 自动上传）及备份恢复脚本验证 *(2026-12-16 完成，AWS SigV4 S3/R2 + WebDAV 上传 + `scripts/restore_backup.py` 实测通过)*
- [x] **M9-3** 编写后端核心金融计算单元测试：加权平均成本、事件重放、标的涨跌 vs 汇率损益拆解、QDII 三级估值与 T+1/T+2 回补、CSV 去重与 `Idempotency-Key` 幂等 *(2026-12-16 完成，`tests/` 8 个测试文件共 44 项全通过)*
- [x] **M9-4** 运行全量工程检查：后端 `pytest` + `ruff` 通过，前端 `tsc --noEmit` + `eslint` + `next build` 通过 *(2026-12-16 完成，前后端全量门禁 0 报错)*
- [x] **M9-5** 端到端冒烟验证（Docker Compose 一键拉起，覆盖初始化 → 建账户 → 手动/CSV/AI 记账 → 录入 A/港/美/基金/QDII/币持仓 → 实时刷新与快照生成 → 三主题亮暗切换） *(2026-12-16 完成，3 容器全部 healthy，`/api/v1/health` 与 4 大页面 200 OK，容器内真实 `pg_dump` + `restore_backup --dry-run` 校验通过)*
- [x] **M9-6** 完善 `README.md` 自托管部署手册（Docker Compose、Caddy/Nginx HTTPS 反代、Tailscale / Cloudflare Tunnel、安卓快捷记账 Webhook 配置） *(2026-12-16 完成)*

---

## M10：多账户资产管理与投资资金全闭环联动

- [x] **M10-1** 实现多账户资产聚合接口 `GET /accounts/summary`（按日常资金/投资资金/负债三组聚合原币种余额、主币种折算余额、活跃持仓市值、账户总资产与今日盈亏）并同步 `docs/API_SPEC.md` 与 OpenAPI 契约 *(2026-12-16 完成，`api/v1/accounts.py` + `schemas/ledger.py`)*
- [x] **M10-2** 完善投资事件与资金账户全闭环联动：`BUY`/`SELL`/`DIVIDEND_CASH` 支持跨币种自动按汇率折算扣增余额、`PATCH` 编辑历史投资流水同事务行锁同步修正关联资金流水与账户余额、允许余额暂时为负 *(2026-12-16 完成，`services/portfolio.py` + `api/v1/investments.py` + `tests/test_accounts_portfolio_link.py`)*
- [x] **M10-3** 完成前端「账户资产」主页面（`/accounts`）及新建/编辑/余额一键校准/归档、账户划转（银证转账与跨币种划转）弹窗 *(2026-12-16 完成，`app/accounts/page.tsx` + `AccountFormDialog` + `AccountTransferDialog`)*
- [x] **M10-4** 实现账户右侧详情抽屉（资产拆解、一键对账、快捷划转/录持仓、持仓明细 / 资金与转账 / 投资流水三 Tab）并升级持仓录入抽屉（`BUY`/`SELL`/`DIVIDEND_CASH` 默认开启资金联动、跨币种折算预览与负余额柔和提示） *(2026-12-16 完成，`AccountDetailDrawer` + `InvestmentTxDrawer`)*
- [x] **M10-5** 接入全局导航与跨页入口（桌面侧边栏与 `Cmd/Ctrl + K` 命令面板新增 `/accounts`、移动端保留底部 4 Tab 并在顶栏补充账户入口、消费账本账户卡直达 `/accounts`）并通过全量工程门禁 *(2026-12-16 完成，后端 `ruff`/`pytest` 47/47 通过，前端 `tsc`/`eslint`/`next build` 全通过)*

---

## M11：持仓账户迁移、误录撤销删除与投资流水编辑

- [x] **M11-1** 实现整仓迁移所属账户接口 `POST /positions/{id}/move-account`（支持与目标账户现有同标的持仓自动合并重放、可选同步搬迁关联资金扣款/回款流水并支持跨币种折算） *(2026-12-16 完成，`services/portfolio.py` + `api/v1/investments.py`)*
- [x] **M11-2** 实现误录整仓撤销删除接口 `DELETE /positions/{id}`（同事务删除全部关联投资流水、回滚对应资金账户余额并物理清理持仓记录） *(2026-12-16 完成，`delete_position_atomic`)*
- [x] **M11-3** 扩展 `PATCH /investments/transactions/{id}` 支持修改 `account_id` 并重放校验新旧双账户持仓（防止迁移买入导致历史卖出超卖）与同步迁移关联资金流水 *(2026-12-16 完成，`update_investment_tx_atomic` + `tests/test_position_management_m11.py`)*
- [x] **M11-4** 完成前端持仓操作菜单（迁移到其他账户弹窗、编辑/查看流水跳转、删除持仓二次确认）与投资流水编辑抽屉模式 *(2026-12-16 完成，`PositionMoveDialog` + `PositionsTable` + `InvestmentTxDrawer` + `/investments`)*

---

## M12：投资归因修复、持仓全景穿透与每日统计双模块拆分

- [x] **M12-1** 修复日切收益错乱与跨日混算：`snapshot.py` 排除 `INITIAL` 建档成本差额、新增 `services/analytics.py` 按公布日结算口径（QDII `next_cn_weekday(trade_date)`）逐品种归因，严禁将 A 股今日盘中与 QDII 昨日净值混加 *(2026-12-17 完成，`tests/test_analytics_m12.py` 全通过)*
- [x] **M12-2** 补全多市场日线历史回补：`SinaCnProvider.fetch_daily_history` + `services/market/history_backfill.py` 覆盖 A/港/美/基金/QDII/加密，接入 `scheduler.py` 与 `/admin/snapshots/backfill` *(2026-12-17 完成，实网补全 `600666`/`600777` 60 日线与 7 只 QDII 净值)*
- [x] **M12-3** 导入历史真实交易日台账：`scripts/import_tzzb_history.py` 清理 12-16 前失真空白快照并导入 `11-19 ~ 12-16` 20 个交易日归因（`12-16` 对齐 `-212.29`、重算 `12-17` 无虚增、保留原账户余额与持仓成本不变） *(2026-12-17 完成)*
- [x] **M12-4** 新增单持仓穿透详情接口 `GET /positions/{id}/detail` 与每日投资统计专口 `GET /dashboard/investment-stats`（同步 `docs/API_SPEC.md`、`docs/openapi.json` 与 `schema.d.ts`） *(2026-12-17 完成)*
- [x] **M12-5** 升级 `/investments` 与 `/` 首页：拆分展示「昨日已结算」与「今日实时/待公布」，新增持仓占比条、搜索/筛选/排序、14 日 Sparkline、回本需涨幅度及 `PositionDetailDrawer` 全景穿透抽屉（含成本基准线走势与单标的月历） *(2026-12-17 完成)*
- [x] **M12-6** 重构 `/trends` 彻底拆分为「投资统计」（交割卡+双品类归因+走势/周期统计+自然月 7 列收益日历+每日台账+品种累计归因）与「收支统计」（月度收支+消费热力日历下钻+6 月趋势+分类占比） *(2026-12-17 完成)*

---

## M13：全局组件与 GSAP 动效升级、统计/总览/记账深度重构与分类管理

- [x] **M13-1** 落地 `/ui-foundry`（`shadcn/ui` Radix `popover`/`calendar`/`select`/`dialog`/`sheet`/`tooltip`/`sonner` + `CSS Loaders glowing-ring`）并构建全局 GSAP 动效库（`lib/motion.ts`、`ChartTooltipProvider` `quickTo` 浮窗、滑块 `SegmentedControl`、首屏滚数 `RollingNumber`），替换全站 15 处原生 `<select>` 与 `date`/`month`/`datetime-local` 输入框 *(2026-12-17 完成)*
- [x] **M13-2** 统一顶栏导航与全站文案为「总览 / 统计 / 投资 / 账户 / 记账」；升级右上角及 `⌘J`「记一笔」为双模式弹窗（`日常记账 | 投资持仓` 并按当前路由智能默认，支持常用分类预填） *(2026-12-17 完成)*
- [x] **M13-3** 深度重构 `/trends`（「统计」）：「投资统计 | 收支统计」右上角吸顶固定；投资统计参考「投资账本」落地 4-KPI 三色条、1.25fr:1fr 交割聚光灯与 20 日快切色带、GSAP `Flip` 双向瀑布流；全站 SVG 图表统一接入 `useChartTooltip()` 浮窗与线条/柱体/环形动画 *(2026-12-17 完成)*
- [x] **M13-4** 扩展后端 `GET /dashboard/expenses` 支持单日与任意自定义起止区间（`start_date`/`end_date`）、环比、二级子分类、支付账户分布、Top 10 大额消费、工作日/周末消费习惯与剩余日均可用额度；重构前端收支统计面板 *(2026-12-17 完成)*
- [x] **M13-5** 丰富 `/`（「总览」）与 `/ledger`（「记账」）：`GET /dashboard/today` 返回 30 日快照走势、本月财务脉搏卡、账户与负债快照及近 10 笔流水；`/ledger` 重构为 `账单流水 | 月度预算 | 周期账单` 3-Tab 工作台，AI 与 CSV 收纳进 Dialog/Sheet，新增按日时间轴、`BigInt` 筛选合计、快捷分类条与流水编辑 *(2026-12-17 完成)*
- [x] **M13-6** 修复存量账号消费分类为空问题并上线分类增删管理：`GET /categories` 首访自动初始化 12 组大类+32 个子分类、`POST /categories/seed-defaults` 补全缺失默认分类、`DELETE /categories/{id}` 自动将关联流水/周期规则置为未分类；`/settings` 新增两级分类树管理与删除影响确认弹窗 *(2026-12-17 完成)*

---

## M14：离线可用与弱网免阻塞缓存架构（PG 持久化 + 批量引擎 + SWR 解耦 + 前端兜底）

- [x] **M14-1** 同步 SSOT 文档、新增 PostgreSQL `market_quote_cache` 持久化表与可回滚 Alembic 迁移、扩展 `ui_preferences.market_refresh_mode` 与响应缓存状态元信息并同步 OpenAPI 契约 *(2026-12-18 完成，`0002_market_quote_cache.py` + `docs/openapi.json` + `schema.d.ts`)*
- [x] **M14-2** 重构 `QuoteAggregator` 真批量拉取（50–100 支/批）、单源 2.5s 超时、Yahoo 429 立即熔断与高权重缺口补拉及全局外网指数退避熔断器 *(2026-12-18 完成)*
- [x] **M14-3** 改造读路径彻底 SWR 秒开、5 秒手动刷新超时预算、跨日缓存不误算今日盘中盈亏、休市零请求后台调度与离线写入防阻塞修复 *(2026-12-18 完成，`quote_cache.py`/`quote_sync.py`/`quote_scheduler.py`)*
- [x] **M14-4** 解除 `/trends` 与 `fetchPositions` 耦合、升级前端 `localStorage` 7 天双层缓存 + 8 秒请求超时 + 后端失联保留只读态（不误踢登录）+ 顶栏/设置「仅手动刷新（离线模式）」交互 *(2026-12-18 完成)*
- [x] **M14-5** 补齐离线/熔断/批量/休市零请求单测并通过全量后端/前端门禁与 Docker 实机验收 *(2026-12-18 完成，后端 `ruff` 0 报错、`pytest` 75 passed、前端 `tsc`/`eslint`/`next build` 全通过，Docker `api`/`web` 重建后 `market_quote_cache` 落库 398 条、6 路由 HTTP 200)*

---

## 二期：Flutter 移动端（`mobile/`，详见 `docs/MOBILE_SPEC.md`）

- [x] **P2-M0** 环境、后端移动端 Refresh Token 契约扩展与 `mobile/` Flutter 工程骨架（含代码配置注入后端地址，登录页不暴露 URL） *(2026-12-24 完成：Flutter 升级至 3.50.4 / Dart 3.14.4、配置 JDK 17 + Gradle 9.3.1 + AGP 9.1.1；后端恢复移动端 Refresh Token 契约并通过 `ruff` / `pytest` 107 passed + OpenAPI/TS 同步；落地 `mobile/lib/core/config/app_config.dart` 与 `env.example.json`)*
- [x] **P2-M1** 视觉底座与「外观与材质」（保留 `prism_ui` GPU 折射引擎并移植方案 C `prism.NavigationDock` 真实滑动放大折射底栏；去外部项目残留，落地 `OneLedgerBrandMark`、8 组 16 套原创金融双生主题与顶部预览 3-Tab 外观页） *(2026-12-25 收口完成：补齐 `prism_ui` GPL 许可声明；清理全部外部命名/42 套终端色盘/彩虹轨道/假交互控件；默认旗舰「瓷白薄荷」对齐 Web `docs/brand-guidelines.md`；5 槽自研矢量 `Glyph`（`总览` / `账本` / `记一笔` / `账户` / `设置`）+ 中央弹性回弹与无侵入长按；全部非生成 Dart 文件 `<= 400` 行)*
- [x] **P2-M2** 网络层（`Dio` 自动续期 + 弱网保会话 + `Idempotency-Key`）、`Drift` 本地读缓存与 Outbox 崩溃恢复、`decimal` 工具、登录/2FA、指纹解锁与隐私遮罩 *(2026-12-25 收口修复：401 刷新遇断网/超时/5xx 保留本地令牌与只读缓存；Outbox 补发前自动恢复滞留 `syncing` 条目且计数含 `syncing`、回前台自动静默补发、登出前若有待发账单弹确认框；新增多任务切换隐私遮罩、登录邮箱异步回填、Android 应用名改为 `OneLedger`、仅 `debug/AndroidManifest.xml` 放行明文 HTTP、设置页 Release 隐藏 `API_BASE_URL`；清理壳层过时 M1/M2 文案并固化 `AGENTS.md` / `mobile/AGENTS.md`)*
- [x] **P2-M3** 总览（首页/总览/投资/收支 4 子页 + 完整周跨月日历 + 纯曲线 + 分类环形图下钻）、记账全功能（周块→天块时间轴/预算/周期规则）与中央 `+` 手动记一笔 *(2026-12-27 代码与单测完成：顶栏动态左上角标题、首页含近期 5 笔流水、纯 Flutter `CustomPainter` 曲线与环形图、纯 `Decimal` 计算键盘与离线 Outbox；待 `verifier` 完成 APK 构建验收)*
- [x] **P2-M4** 投资持仓（`股票 | 基金 | 虚拟货币 | 合约` 紧凑 5 列列表 + 全屏持仓详情与 QDII 配置）、币安合约全维度明细与历史、多账户全功能（全屏账户详情/范围/日历/余额曲线）与支付宝/微信 CSV 导入 *(2026-12-27 代码与单测完成：余额趋势暂按当前余额+流水 `Decimal` 逆推、CSV 文件通过 `com.oneledger/file_picker` 通道调系统选择器并支持粘贴兜底；待 `verifier` 完成 APK 构建验收)*
- [x] **P2-M5** Android 屏幕监控自动记账原生引擎（`MethodChannel + EventChannel` + Kotlin 无障碍服务 + 通知栏监听 + 本地规则引擎 + 悬浮窗 1 秒确认，首批微信/支付宝/银行云闪付） *(2026-12-27 代码与单测完成：同步修复 `detectDirection` 子串误判 `'支付宝'`/`'微信支付'`/`'收款方'` Bug；真机无障碍/通知栏/悬浮窗联调及 Gradle 编译待 `verifier` 与实机验收)*
- [x] **P2-M6** 设置与运维全对等（交易所连接管理、偏好设置、2FA 管理、快照回补、加密备份）与全量回归 *(2026-12-27 代码与单测完成：对齐真实后端 `POST /exchanges/connections/test-credentials` 与 `POST /auth/totp/disable` 无密码契约；Release 正式签名与真机验收待用户确认)*
- [x] **FEAT-10** 移动端自托管应用内检查更新、进度下载安装与固定正式签名证书 *(2026-12-27 完成：新增 `./releases:/releases` 挂载、`MOBILE_RELEASES_DIR` 与 `GET /app/releases/latest` + `/download` 鉴权防穿越接口；Android 接入 `key.properties` 长期正式签名、`FileProvider` + `REQUEST_INSTALL_PACKAGES` + `AppUpdateBridge.kt` SHA-256 校验安装；Flutter 新增 `/settings/update` 全屏页与 `scripts/publish_mobile_release.sh` 一键发版脚本；同步 OpenAPI/TS 契约与全套文档)*
- [x] **FEAT-11** 全栈系统日志、全链路追踪与跨端诊断闭环（后端 JSONL 轮转 + `system_logs` 轻量表 + 在线临时 `DEBUG` + Web/移动端内置日志页与崩溃补传） *(2026-12-28 完成：Docker 三容器补齐 `json-file` 轮转与 `./logs:/logs` 挂载；新增 `0006_system_logs` 迁移（20 → 21 表及全量中文备注）、`core/logging.py`/`log_redaction.py`/`middleware.py`、`services/system_logs*.py`、`api/v1/logs.py` 6 个接口与定时任务执行台账/自动清理；Web 端接入全局异常静默上报、`#request_id` 错误关联、顶栏未读错误红点及设置页「系统日志与诊断」；Flutter 端接入全局崩溃捕获、2MB 双文件轮转、离线待上报队列、Dio 诊断拦截与「系统诊断与日志」双 Tab 页；三端全量单测、构建与 Docker 实库验收全通过)*

---

## 问题与 BUG 修复记录 (Bug & Issue Log)

- [x] **BUG-1** 未登录访问 `/` 及受保护页面时仍渲染侧边栏并停留引导卡片，未直接跳转登录页 *(2026-12-16 修复：在 `AppShell` 落地全局登录态守卫，未登录自动按初始化状态跳转 `/setup` 或 `/login?next=...` 且不渲染侧边栏；`auth.ts` 补齐 `refreshSession` 单飞锁与全局 401 事件派发；登录后支持按 `next` 参数回跳，移除首页未登录引导卡)*
- [x] **BUG-2** 投资持仓页打开“录入持仓”抽屉填写过程中，每隔 60 秒会自动重置回“买入”并清空全部已输入内容 *(2026-12-16 修复：根因是 `/investments` 60 秒自动刷新重新拉取 `accounts` 产生新数组引用，触发 `InvestmentTxDrawer` 依赖 `activeAccounts` 的 `useEffect` 重置表单；改为 `wasOpenRef` 仅在抽屉由关闭→打开瞬间初始化一次，并同步加固 `QuickEntryDialog` 与 `AccountTransferDialog`)*
- [x] **BUG-3** 搜索公募/QDII 基金 `012922` 等代码时返回空结果 *(2026-12-16 修复：根因是东方财富 `FundSearchAPI.ashx` 响应中混入 `CATEGORY=1000` 期权条目且其 `FundBaseInfo` 为 `null`，原代码 `item.get("FundBaseInfo", {}).get("FTYPE")` 抛出 `AttributeError` 导致整批搜索被吞掉返回空；现过滤非基金条目并对 `FundBaseInfo` 做 dict 安全判空，已通过实网与单元测试验证)*
- [x] **BUG-4** 在 `/accounts` 账户详情抽屉内点击「编辑 / 校准余额」或「划转 / 银证转账」时，弹出的对话框被抽屉自身遮罩层盖住无法操作 *(2026-12-16 修复：根因是 `AccountDetailDrawer` 与 `AccountFormDialog`/`AccountTransferDialog` 同为 `z-50` 且抽屉 DOM 渲染顺序在弹窗之后；调整抽屉层级为 `z-40` 并前置渲染，二级弹窗提升为 `z-[60]`，同时增加 `suspended` 防止 `Esc` 误关外层抽屉)*
- [x] **BUG-5** 登录成功后刷新浏览器页面会重新跳回登录页 *(2026-12-16 修复：根因是浏览器通过 `localhost:3000` 访问，而前端默认请求 `127.0.0.1:8000/api/v1`，二者属于跨站（Cross-Site），导致 `SameSite=Lax` 的 `HttpOnly` Refresh Token Cookie 在页面刷新后调用 `/auth/refresh` 时被浏览器拦截不发送；在 `frontend/src/lib/api/client.ts` 新增 `getApiBaseUrl()` 自动对齐本地回环主机名 `localhost`/`127.0.0.1` 保持同站)*
- [x] **PERF-1** `/accounts`、`/investments`、`/` 切页加载慢（1~2.5 秒且闪现 `0.00`） *(2026-12-16 优化：1）`QdiiValuationService` 新增 60s 估算结果缓存 + 30m 官方净值内存缓存（单飞防击穿 + 配置更新/回补时主动失效）与 `estimate_qdii_quotes_batch` 批量查库+并发拉取，彻底消除 7 只 QDII 串行外网请求 ~1.1s 瓶颈；2）`list_positions` 各市场行情与汇率改为 `asyncio.gather` 并发，熔断阈值调优为 `2 次/180s` 避免反复等待断连主源；3）前端新增轻量内存 SWR 缓存 `lib/api/cache.ts` 并移除 `/accounts` 冗余 `listAccounts` 请求，切页秒开不闪 `0.00`)*
- [x] **UI-1** 全站 UI 视觉重设计与顶部胶囊导航栏改版 *(2026-12-16 完成：参照 Local Tools Hub 视觉规范移除左侧边栏，重构为顶部三段式磨砂胶囊导航栏 `.ol-hub-bar` + GSAP 滑动药丸指示器 + `Alt+1~5` 快捷键切页；全面升级三主题亮暗双模式层级变量 `--surface-subtle`/`--border-strong`/`--header-bg`/`--accent-soft` 与柔和多层阴影；重构 `/`、`/accounts`、`/investments`、`/trends`、`/ledger` 统一 `1220px` 宽屏画布、Hero 顶栏、柔和图标盒与指标槽卡片)*
- [x] **UI-2** 基于 Impeccable 审查的全站设计系统收口与交互修复 *(2026-12-16 完成：1）新增独立 `--danger`/`--success` 语义 Token 彻底解耦行情涨跌色，修复登录/初始化页 CN 模式下报错变绿与全站删除/负债/超预算色错位；2）拉开三套主题几何个性：`Stripe` 升级为默认蓝灰浮起大圆角风、`Linear` 回归锐利 6px 无影线框风、`Warm` 保留奶油暖沙大圆角风；3）顶栏右侧精简至高频 4 键并将 `QuickEntryDialog` 提升至 `AppShell` 全局一键呼出（`⌘J` + 手机端右下角悬浮 `+`）；4）修复持仓表 `overflow-hidden` 裁切末行菜单、全站替换为统一 `ConfirmDialog` 与可关闭自动消隐 `NoticeBanner`、统一剩余 70% 表面至 `.ol-surface-card`/`.ol-metric-well`/`.ol-dialog-panel` 并补齐全局 `:focus-visible` 焦点环、账户卡片键盘访问、移动端收益日历 4 列适配与滚动条/选中态主题化)*
- [x] **BUG-6** 在主页（顶栏或 `⌘K` 命令面板）将主题切换为非 `warm` 后，点击右上角设置齿轮进入 `/settings` 会被重置回 `warm` 主题 *(2026-12-16 修复：根因是 `ThemeProvider.setPrefs` 此前仅写 `localStorage` 未同步 `PATCH /api/v1/settings`，导致进入 `/settings` 调用 `GET /api/v1/settings` 时被服务端旧 `ui_preferences` 覆盖；现改造 `ThemeProvider.setPrefs` 在已登录状态下自动串行持久化至后端，并在 `SettingsPage.loadSettings` 拉取前等待 `waitForPendingPrefsSync()` 且按版本号 `hydratePrefs` 防止过期响应覆盖本地新选择)*
- [x] **UI-3** 基于 `/brand`、`/banner-design`、`/design` 与 `/design-system` 规范完成全站品牌化与设计系统治理 *(2026-12-17 完成：1）建立 `docs/brand-guidelines.md` 并同步 `docs/UI_SPEC.md`；2）重构 `globals.css` 为 Primitive→Semantic→Component 三层 Token 架构，将 `.ol-*` 类全部迁入 `@layer components` 修复手机端顶栏重复按钮与 Tailwind 工具类覆盖问题，修复 `linear`/`warm`/暗色危险按钮 WCAG AA 对比度并补齐 `--overlay-scrim` 与 `--banner-*` 语义变量；3）新增纯字符串千分位格式化工具 `lib/format.ts`、定制矢量标识 `BrandMark` + `icon.svg`、`SegmentedControl`、`EmptyState` 与 `PageBanner`，重构 `/` Hero 财富横幅、修复 `NetWorthCurveChart` 宽度留白与 7 列收益日历截断；4）补全 `/ledger` 隐私打码、`/settings` 实时主题微缩预览与 `/login`/`/setup` 品牌门户首卡，拆分 `investments` 与 `accounts` 子组件使重构页面均 <= 400 行)*
- [x] **BUG-7** 统计页面出现 `2026-12-18`（明天）的快照数据，且收支「本月」序列包含未来日期 *(2026-12-17 修复：根因是 `trigger_snapshot_recalc_for_bars` 将 17 日交易顺延为 QDII 公布日 `next_cn_weekday(12-17) = 12-18` 时上限误写了 `datetime.now(UTC).date() + timedelta(days=1)`，且 `recalculate_daily_snapshot` 未拦未来日期，导致 15:30 收盘回补任务写入了 `2026-12-18` 空快照；现全链路在写入端（`snapshot.py`、`history_backfill.py`、`backfill_snapshots`）与查询端（`dashboard.py`、`position_detail.py`、`expense_analytics_helpers.py`、`date-picker-presets.ts`、`expense-stats-panel.tsx`）统一按用户主时区 `today_local` 截断并清理实库多余的 1 条 `2026-12-18` 快照；新增回归单测，后端 `ruff` 0 报错、`pytest` 67/67 通过，前端构建与实库复验全部截断至 `2026-12-17`)*
- [x] **BUG-8** 全局图表悬浮框跨页残留及「走势与周期统计」图表对齐「投资账本」 *(2026-12-17 完成：1）在 `ChartTooltipProvider` 接入 `usePathname()` 路由变化、全局 `scroll`/`pointerdown`/`keydown`/`blur`/`visibilitychange` 与 `useChartTooltip` 卸载自动 `hideTooltip()`，彻底消除切页悬浮框残留；2）删除 `InvestmentDrawdownChart`（区间动态回撤走势），按「投资账本」布局重构 `InvestmentSvgCurve`（三线累计盈亏/收益率/总净资产 + GSAP 描边 + 十字准星）、`InvestmentDailyBarChart`（零轴对称 5 刻度 + `scaleY`）、`InvestmentGroupedPeriodBarChart`（周/月/年三柱分组对比）与 `InvestmentPeriodCharts`（1.15:1 双图、含盘中切换、4 格分隔 KPI 与可排序周期表）)*
- [x] **UI-4** 首页与收支统计 `/impeccable` 空间布局重构及全站 6 页 GSAP 开屏动效补齐 *(2026-12-17 完成：1）巩固 `RollingNumber` 首帧零闪烁与 `signed` 增量滚动、`MiniSparkline` GSAP `strokeDashoffset` 描边动画，并在 `/`、`/investments`、`/accounts`、`/ledger`、`/settings` 全面补齐卡片交错入场、数值滚动与进度条生长动效；2）重构 `/`（总览）：合并状态预警/快捷操作与本月脉搏为单卡分隔栏、去除嵌套卡片、主趋势图与大类环形图改为 `7:5` 并排布局并修复 `viewBox` 留白与智能默认展示 21 日「累计收益」曲线、持仓异动与账户快照 `6:6` 并排；3）重构 `/trends` 收支统计：`7:5` 趋势柱图与分类环形图并排、将「日均支出」图例移出绘图区消除压字、默认自动选中最近有消费日填充下钻明细、`6:6` 预算与支付渠道、`5:7` 消费习惯与 Top 10 排行；4）去除 Hero 卡片装饰网格底纹使 `impeccable detect` 返回 `[]`、`tsc`/`eslint`（0 警告）/ `next build` 全通过，Docker `web` 重建且 6 路由实测 HTTP `200`)*
- [x] **BUG-9** 修复盘前股票列表将昨日盈亏错记为今日实时收益的问题 *(2026-12-18 完成：1）`backend/app/services/market/cn_equity.py` 与 `hk_us_equity.py` 新增 `parse_eastmoney_trade_date`，为 `EastMoneyCnProvider`/`EastMoneyHkProvider` 接入 `f124` 交易日解析，且在盘前/节假日 `f2='-'` 回退 `f18` 昨收时不采信 `f124` 心跳日期；2）`backend/app/services/analytics.py` 新增 `resolve_equity_live_state`，在周末/开盘前（`CN_STOCK` 09:15 前、`HK_STOCK` 09:00 前）或无当日涨跌成交数据时返回 `("closed", prior_date, False)`；3）`backend/app/api/v1/investments.py` 与 `backend/app/services/snapshot.py` 接入 `resolve_equity_live_state`，盘前不再把昨收/今日清零误归为 `today_live_pnl` 与 `today_live_count`；4）前端 `positions-table.tsx`、`positions-totals.tsx`、`position-detail-drawer.tsx`、`today-overview.tsx`、`investments-summary.tsx` 对 `live_status="closed"` 展示 `<last_date> 收盘` 与 `待开盘` 徽标；5）`ruff check .` 0 报错、`pytest` 69 passed、前端 `tsc`/`eslint`/`next build` 全通过，Docker `api`/`web` 重建并于 `2026-12-18 09:10:57+08:00` 实测 `list_positions` 返回 `600666`/`600777` 为 `date=2026-12-17, status=closed, y=-30.00/-8.00, live=None`、`/` `/investments` `/trends` HTTP `200`)*
- [x] **BUG-10** 修复持仓详情收益日历悬浮偶发失效及抽屉打开后整页间歇闪烁的问题 *(2026-12-18 完成：1）`frontend/src/components/ui/chart-tooltip.tsx` 新增 `visibleRef`/`hasAnimatedInRef`/`isTooltipVisible()`，改为在 `showTooltip` 中直接调度 GSAP 显隐、移除 `setVisible` 更新器副作用及 `useEffect([visible])` 状态竞态（消除快速滑过相邻日期格 `hideTooltip`+`showTooltip` 同批触发后 `opacity: 0` 卡死问题），并用 `useLayoutEffect([payload, visible])` 依据实际宽度做边界二次校准；2）`frontend/src/components/trends/monthly-pnl-calendar.tsx` 抽出 `buildCellTooltip` 并在 `onMouseMove` 判定 `!isTooltipVisible()` 自动重激活，解决点击或抽屉惯性滚动关闭浮窗后悬停不恢复的问题；3）`frontend/src/app/globals.css` 与 `position-detail-drawer.tsx` 将抽屉经 `createPortal(..., document.body)` 挂载、分离无 `backdrop-filter` 的 `.ol-drawer-scrim` 遮罩、打开时通过 `body[data-drawer-open="true"]` 锁滚动并暂停顶栏 `.ol-pulse-beacon::after` 无限循环动画且 `useMemo` 稳定图表数组；4）`tsc --noEmit`、`eslint`（0 警告）、`next build`（12 路由）及单文件行数（313/391/397 行）全部通过，Docker `web` 重建并经 `ego-browser` 在 `/trends` 抽屉实测连滑 6 个日历格/点击后微移/滚轮滚动后均稳定显示且关闭抽屉完全恢复、`EVENTS=[]` 零报错)*
- [x] **UI-5** 统一视觉主题升级为 Happy Hues #1 × Liquid Glass、高对比度玻璃弹窗与总览双卡等高对齐 *(2026-12-21 完成，`9f63530`：1）收敛原三套主题（`stripe`/`linear`/`warm`）为单一 Happy Hues #1 × Liquid Glass 主题（浅色 `#f6efef`/`#fffffe`/`#181818`、深色深曜黑 `#090a0d`、主色 `#4fc4cf`、辅色 `#994ff3` 与 `#fbdd74`），保留后端 `ui_preferences.theme="linear"` 兼容；2）`globals.css` 与 `app-shell.tsx` 落地 `5px` 低磨砂清透玻璃卡片、双层高光折射描边、弹性胶囊按钮、GSAP `back.out(1.25)` 透镜导航与全站所有卡片（`.ol-surface-card`/`.ol-hero-banner`）全局事件委托鼠标随动折射光效；3）优化浅/深色弹窗遮罩（浅色轻柔蒙层 `rgba(24,24,24,0.22)`）与高清晰度 `.ol-dialog-panel`/`.ol-input`/圆形玻璃关闭按钮，消除浅色弹窗透灰问题；4）移除 `/settings` 与 `⌘K` 命令面板旧三主题入口，修复总览页「持仓异动 Top 5」与「核心账户与负债快照」`items-stretch` 等高对齐；前端 `tsc --noEmit`、`eslint .` 与 `next build`（12 路由）全通过)*
- [x] **BUG-11** 修复周末与跨日旧 QDII/基金估算缓存误写入每日快照导致月度日历周末出现「盘中」盈亏的问题 *(2026-12-21 完成：1）`backend/app/services/snapshot.py` 在 `_compute_day_attribution_from_events` 接入 `user_tz` 与 `is_quote_from_current_day`，对 `CN_QDII` / `CN_FUND` 补充工作日校验（`weekday() < 5`）与跨日旧缓存过滤，周末归为 `non_trading`（`0.00`）、工作日跨日旧缓存归为 `pending_qdii`；2）`backend/app/api/v1/investments.py` 同步为持仓实时状态补上基金周末休市归 `closed` 防护；3）重算清理实库 `2026-12-19`、`2026-12-20`（→ `non_trading`）与 `2026-12-21`（→ `pending_qdii`）三条脏快照并补充回归单测)*
- [x] **BUG-12** 补记/编辑/删除/批量导入历史记账流水时自动回溯同步历史日快照的现金、负债、净资产与日支出 *(2026-12-21 完成：1）`backend/app/services/snapshot.py` 新增 `sync_daily_snapshots_cash_from_date`，在同事务内按日倒推受影响区间 `[affected_start_date .. today_local]` 的已有日快照现金/负债余额、总净资产与 `daily_expense`，严禁改动 `invest_total`/`daily_pnl`/`settlement_status` 并跳过 `tzzb_import` 保护记录；2）`backend/app/services/ledger.py` 在 `create_transaction_atomic`、`update_transaction_atomic`、`delete_transaction_atomic` 与 `bulk_import_transactions_atomic` 接入自动同步；3）新增回归单测，后端 `ruff` 0 报错、`pytest` 77/77 通过，Docker `api` 重建验收通过)*
- [x] **UI-6** 桌面端 Web 语义色与布局治理及移动端前端代码清理 *(2026-12-18 / 2026-12-21 完成，`1202736`、`dab5d02`：新增 `--income` 青色与中性负债/「待还」徽标解耦 CN 红绿双义、累计收益曲线零轴分色、持仓表列宽与两钮收口、顶栏实时行情胶囊 `MarketHealthPill`、设置页分区跳转与 Token 重置确认、路由级 `error.tsx`、清理 `<640px` 手机端专用前端分支改由二期独立技术栈复用后端 API；收支统计「分类支出占比」将 `可下钻` 徽标收口至标题侧并统一消费热力日历至 `.ol-nw-cell` 样式)*
- [x] **PERF-2** 行情并发分片批量拉取、强制刷新单飞复用时间戳（`refreshed_at`）、QDII 估值链路与新浪/腾讯主源优先级优化 *(2026-12-21 完成，`b65b980`：`base.py`/`fx.py`/`qdii_valuation.py`/`quote_sync.py`/`registry.py` + `test_offline_cache_m14.py` 扩展，后端单测增至 82 passed)*
- [x] **FEAT-1** 周期账单规则支持全量编辑（类型/转出转入账户/分类/币种/金额/Cron/启停）与转账账户合法性及补执行校验 *(2026-12-21 完成，`e838229`：`budgets.py`/`schemas/ledger.py`/`services/recurring.py`/`ledger-recurring-dialog.tsx` + `test_ledger_core.py`，修复 `budgets.py` E501 后 `ruff` 0 报错)*
- [x] **FEAT-2** 统计页新增「总资产」主视角：日历视图与三维度走势曲线 *(2026-12-21 完成，`a64e003`、`3faae75`：后端 `TrendPointOut` 补充 `daily_income` 与 `net_worth_delta` 并同步 OpenAPI 契约；前端上线「总资产日历 + 三维度走势曲线（总资产 / 投资总资产 / 资金账户总资产）+ 单日全资产明细」，走势图采用 `ResizeObserver` 满宽自适应 `340px` SVG、紧凑 5 刻度纵轴与点击日期联动下钻)*
- [x] **BUG-13** 修复全局 `ChartTooltip` 悬停浮窗锁死在首次坐标、走势图闪烁及白天模式日历对比度问题 *(2026-12-21 完成，`3faae75`：根因是 GSAP 3.15.1 在 140ms `quickTo` 缓动中途调用无属性限定 `gsap.killTweensOf(el)` 永久销毁内部 Tween，改为属性限定 `gsap.killTweensOf(el, "opacity,autoAlpha,scale")` + `quickTo(v, v)` 瞬移 + `hoverIdxRef` 防重复触发 + 空日期格 `<div aria-disabled="true" onMouseEnter={hideTooltip}>`；新增 `.ol-nw-cell` / `.ol-nw-cell-empty` / `.ol-nw-cell-blank` 绑定 `--border-strong` 与 `--surface-hover`，并将悬浮框「现金 / 投资 / 负债」拆分为保留两位小数的独立 3 行，去除「万」单位)*
- [x] **BUG-14** 修复 A/港/美股收盘后仍标「盘中」、单标的月历误透传组合级 `pending_qdii` 显示 `待公布 0.00` 及收盘日线未自动落库的问题 *(2026-12-21 完成，`4dab785`：`resolve_equity_live_state` 补齐收盘阈值 A 股 `>15:05` / 港股 `>16:15` / 美股 `>20:00` 返回 `("closed", trade_date, True)` 保留当日盈亏；`position_detail.py` 独立按单标的日线与当日实时态计算状态并剔除 `non_trading`/`pending_qdii` 对胜率的稀释；`quote_sync.py` 收盘且通过节假日校验后自动落库 `asset_prices_daily` 并重算当日快照；`TopMoverItem` 补充 `live_pnl_base` 并同步 OpenAPI 与 4 处前端组件；后端 `ruff` 0 报错、`pytest` 84/84 通过，前端全门禁通过且 `api`/`web` 实测 `600666`/`600777` 生效)*
- [x] **FEAT-3 / UI-7** 全站记账分类升级为二级联动下拉并按 `/impeccable` Operate 规范重构「极速记一笔」弹窗布局 *(2026-12-21 完成，`0fda4d8`：新增统一组件 `CategoryCascader` 替换全站 6 处分类选择入口（极速记一笔、编辑流水、AI 草稿、周期账单、CSV 导入、流水筛选栏），支持左栏悬停/聚焦/点击展开子类、不细分直选父级与弹窗内独立滚动；重构 `QuickEntryDialog` 为 4 区紧凑布局（单行顶栏+内嵌模式切换、货币/方向前缀焦点金额舞台、两栏账户/分类与全宽备注、底部 compact 时间胶囊+操作栏）；为 `SegmentedControl` 增加 `fullWidth` 消除右侧空胶囊（同步统一 `QuickInvestmentForm`），并将 `DateTimePicker` 时/分下拉放宽至 `w-[88px]` 修复截断；`impeccable detect` 0 缺陷、前端 `tsc`/`eslint`/`next build` 通过并重建 `web` 验证 HTTP 200)*
- [x] **UI-8** 投资统计「每日台账」默认隐藏休市日（`non_trading`）数据 *(2026-12-21 完成：`DailyLedgerTable` 过滤 `settlement_status === "non_trading"` 并清理死分支，`InvestmentStatsPanel` 同步将「每日台账」Tab 计数改为仅统计非休市交易日；`npm run typecheck`/`lint`/`build` 全通过，Docker `web` 重建后 `/trends` 返回 HTTP 200)*
- [x] **FEAT-4 / UI-9** 账户页 (`/accounts`) 与记账页 (`/ledger`) 阶段 A + 阶段 B 全面升级 *(2026-12-21 完成：1）后端零改表增强：`AccountSummaryItem` 增本月流出入与笔数、`TransactionPageOut` 增全量筛选收支汇总与 `available_tags` 且选一级分类递归命中子分类、`budgets.py` 新增 `DELETE /budgets/{id}` 并排除 `investment_link` 流水/按汇率折算；重导 `docs/openapi.json` 与 `schema.d.ts`；2）新增 `TagInput` 与全量预填 `OpenQuickEntryDetail` 接入 `QuickEntryDialog` 与 `LedgerTxEditDialog`；3）账户页重塑：4-KPI 副指标 + 三色资产结构条、`AccountChannelBadge` 渠道图标、统一 3 段等高卡片（资产权重/额度进度条、快捷记账/划转/录持仓/一键还款/校准、组内排序与归档恢复）、Radix `Dialog` 结晶玻璃弹窗与自适应详情抽屉；4）记账页重塑：顶部 `+ 记一笔`、自然月快切与全部历史切换、`LedgerPulseStrip` 月度脉搏条、左 8 : 右 4 双栏工作台（`LedgerFilterBar` `#tag` + 全量合计、`LedgerTimeline` 右对齐修正/文案去重/再来一笔、`LedgerSidebar` 2×4 快捷记账/预算/Top 5 联动筛选/到期周期账单）、一级分类预算增删改与周期账单现金流估算/立即记一笔)*
- [x] **UI-10** 记账页时间轴底部分页（`20 / 30 / 50` 切换）与点击流水右侧详情抽屉 *(2026-12-21 完成：新增 `LedgerTxDetailDrawer` 展示跨币种汇率、完整多行备注、发生/记录时间、来源、`#tag` 点击筛选、投资联动提示及「再来一笔 / 编辑 / 删除」安全关闭后弹层操作；升级 `LedgerTimeline` 顶部条数范围与 `20 / 30 / 50` 切换、整行点击开抽屉及底部首页/上下页/智能页码分页栏与平滑回顶；`app/ledger/page.tsx` 精简至 <= 350 行；实机验收同时修复 `SheetContent` 使用 `bg-surface` 导致的半透明透字缺陷，统一接入 `--dialog-glass-bg` 与 `--dialog-blur`)*
- [x] **UI-11** 全站右滑抽屉结晶玻璃统一（零透字 + 滑入动画）与刷新/路由丝滑动效体系 *(2026-12-21 完成：1）`globals.css` 新增 `.ol-drawer-panel`、`.ol-refresh-bar` / `.ol-refresh-bar-runner` 及 `ol-drawer-in`/`ol-fade-in`/`ol-refresh-slide` 关键帧（全部兼容 `prefers-reduced-motion`），统一 `AccountDetailDrawer`、`PositionDetailDrawer`、`InvestmentTxDrawer` 与 `Sheet` 右滑抽屉消除透字；2）`motion.ts` 新增 `animatePageEnter` 与 `animateRefreshSettle`，`market-status.ts` 新增全局刷新活动引用计数，`AppShell` 挂载顶栏 `RefreshProgressBar`、升级带 `BrandMark` 呼吸载入卡与路由切换浮现；3）五大主视图统一接入刷新光带、柔和降透与落位反馈，修复 `/ledger` 刷新/筛选/翻页整页 `useGsapStagger` 硬闪并将 `/accounts` 初始加载升级为 `.ol-shimmer-line` 骨架占位)*
- [x] **UI-12** 记账页左右双栏桌面端像素级等高与账单时间轴内部独立滚动 *(2026-12-21 完成：`app/ledger/page.tsx` 双栏改为 `lg:min-h-[640px]` + 左侧 `lg:relative`/`lg:absolute lg:inset-0` 锚定右侧高度，`LedgerSidebar` 末卡 `flex-1` 齐底，`LedgerTimeline` 中间列表 `lg:overflow-y-auto` 独立滚动且头尾分页栏固定常驻，切页优先滚回列表顶部)*
- [x] **BUG-16** 修复全站所有曲线/柱状/日历图悬浮框“一闪而过 + 永久失效”（GSAP 3.15.1 僵尸 Tween） *(2026-12-22 完成：定位根因为 `chart-tooltip.tsx` 对 `quickTo` 目标混用 `gsap.fromTo` 与属性过滤 `gsap.killTweensOf(el, "opacity,autoAlpha,scale")`，同帧多次打断后 `gsap.globalTimeline` 遗留 `totalTime: 0` 僵尸 Tween 每帧强写 `opacity: 0; visibility: hidden; scale(0.96)`；现重构为外层 `posRef` 专责 `quickTo(x/y)` 定位 + 内层声明式 CSS `opacity/scale/visibility` 显隐过渡，彻底根除并经原红灯 `down -> move -> down -> move` 用例与全视角实机转绿验收)*
- [x] **BUG-17** 修复收支统计与全站 `DateRangePicker`/`DatePicker` 日历左右切月按钮被遮挡失效的问题 *(2026-12-22 完成：`calendar.tsx` 为 `month_caption` 加 `pointer-events-none`、为 `nav` 加 `z-10` 并补 `cursor-pointer`；`date-picker.tsx` 为单日/区间选择器改为受控 `displayMonth`（`month`/`onMonthChange`），经 `ego-browser` 实测连续左右切月生效)*
- [x] **FEAT-5 / UI-13** 投资统计重构为多持仓种类分色可横移堆叠柱状图、统一时间范围工具栏并升级全站柱状图整列悬停热区 *(2026-12-22 完成：1）后端 `/dashboard/investment-stats` 与 `/dashboard/trends` 扩展可选 `start_date`/`end_date`（按主时区截断至 `today_local`，校验 `end < start` 返回 `400`），重导 OpenAPI 与 `schema.d.ts` 并补回归单测（`pytest` 91 passed）；2）新增 `DayStackedPnlChart` 替代原「股票 vs 基金」横向条与 20 日色带，按 `asset_class` 6 色双向堆叠并固定左 Y 轴+横向滚动；3）投资统计顶部工具栏与收支统计完全统一并与总资产全量数据解耦；4）全站 5 处柱状图（投资单日/周期、总览每日盈亏、单标的盈亏、收支趋势）全部升级为整列全高透明悬停热区)*
- [x] **UI-14** 日期区间选择器连续胶囊带/2-click 交互重塑与全站统计图色板统一收敛 *(2026-12-22 完成：1）`globals.css` 重塑 `--chart-1..5` 柔和金融色系（去红绿撞车）、提升亮色 `--dialog-glass-bg` 遮蔽清晰度并新增 `.ol-cal-*` 无缝连续区间胶囊带样式；2）`calendar.tsx` 改用 `.ol-cal-*` 语义类修复 `react-day-picker` v9 整段实心块缺陷，`date-picker.tsx` 重构 `DateRangePicker` 为丝滑 2-click 草稿流（首点不触发重载）+ 悬停实时区间预览 + 预设高亮 + 底部状态脚栏；3）新建 `lib/chart-palette.ts` SSOT，全站 10+ 处统计图按同一语义色统一映射（A股/总资产/支出=`--chart-1`、QDII/投资=`--chart-2`、资金/公募/均值=`--chart-3`、美股=`--chart-4`、港股=`--chart-5`、收入/加密=`--income`）)*
- [x] **FEAT-6** 币安只读 API 自动同步与统一账户 / 合约持仓模块（方案 A） *(2026-12-22 完成：1）新增 3 张核心表（15 → 18 表）与 Alembic `0003_exchange_sync_and_futures` 迁移：`exchange_connections`（AES-GCM 加密密钥、PM/经典模式、权限审计与权益缓存）、`exchange_futures_positions`、`exchange_daily_pnl`；2）稳定币（`USDT`/`USDC`/`FDUSD`/`TUSD`/`BUSD`/`DAI`）在 `fx.py`/`snapshot.py` 归一化为 `USD` 查汇率，`BinanceSpotProvider` 升级批量报价；3）落地 `services/exchange/`（拆分 `binance_types`/`binance_client`/`spot_sync`/`sync_service`/`aggregation`）：四钱包合并自动跳过 Simple Earn `LD*` 凭证（不误杀 `LDO`），稳定币校准绑定 `exchange_cash`，粉尘过滤 `$1`，清仓重进恢复成本均价、持仓校准保留手改 `avg_cost`，局部钱包/单边合约故障保护防误清，PM `actualEquity` 整体入 `CRYPTO_FUTURES` 且 COIN-M 按币种现价折算 USD，每日盈亏排除划转干扰；4）新增 `/api/v1/exchanges/*` 与每 5 分钟调度（尊重 `manual_only`），融合 `/positions`、`/accounts/summary`、`/dashboard/today`、`net_worth_snapshots` 并重导 OpenAPI 与 `schema.d.ts`；5）前端新增 `--chart-6`、`lib/api/exchanges.ts`、设置页「交易所同步」分区与配置弹窗、投资页「合约持仓」Tab 与总市值副标、账户页快捷入口及总览环形图配色；`ruff` 0 报错、`pytest` 101 passed、前端 `typecheck`/`lint`/`build` 全通过，Docker `api`/`web` 重建生效、`alembic` 升至 `0003`、`ego-browser` 亮/暗双模式与 `1040px` 窄窗验收通过)*
- [x] **FEAT-7** 币安合约全维度明细、详情抽屉与历史买卖成交 / 资金费率流水持久化 *(2026-12-22 完成：1）新增 2 张核心表（18 → 20 表）与可逆 Alembic `0004_exchange_futures_history` 迁移：`exchange_futures_positions` 扩充 7 项明细字段（保证金/维持保证金/盈亏平衡价/挂单占用/委买委卖名义/仓位更新时间），新建 `exchange_futures_trades` 与 `exchange_futures_incomes`；2）拆分 `binance_history_client.py`、`history_sync.py` 与 `history_queries.py`：`/papi/v1/um/account` 合并仓位官方明细，UM 成交按 7 天切片回溯最近 28 天（CM 按活跃 `symbol` 逐对拉取避免 `-1102`），流水回溯最近 30 天并基于 `MAX - 5m` 增量 `ON CONFLICT DO NOTHING` 持久化；3）新增 `GET /exchanges/futures/trades` 与 `/incomes`（含 `symbols` 筛选与汇总指标），重导 OpenAPI 与 `schema.d.ts`；4）前端新增 `FuturesPositionDrawer`（12 格全维度指标 + 品种历史双 Tab）与 `FuturesHistoryPanel`（筛选/汇总/中文动作映射/分页），升级 `FuturesPositionsPanel` 3 子视图与全维度开仓表；`ruff` 0 报错、`pytest` 102 passed、前端全门禁通过，实盘同步回溯 164 笔成交与 524 笔流水落库，两处净权益精确一致 `4,868.59 CNY`，`ego-browser` 实机验收通过)*

---

## 进度变更日志 (Progress Log)

| 日期 | 任务编号 | 变更内容 / 验收记录 |
| :--- | :--- | :--- |
| 2026-12-15 | `DOCS` | 完成全套设计与规划文档：`AGENTS.md`、`README.md`、`docs/PRD.md`、`docs/ARCHITECTURE.md`、`docs/DATABASE.md`、`docs/API_SPEC.md`、`docs/UI_SPEC.md`、`docs/TASKS.md` |
| 2026-12-15 | `M0-1 ~ M0-6` | 完成 M0 工程底座：Docker Compose + FastAPI/Alembic 14 表迁移 + Next.js/Tailwind v4 三主题骨架 + OpenAPI TS 契约链；`ruff`/`pytest`/`tsc`/`eslint`/`next build` 全通过 |
| 2026-12-15 | `M1-1 ~ M1-6` | 完成 M1 鉴权、安全加密与系统设置（含文档快捷记账 Webhook 适配安卓措辞修正）；后端 `ruff`/`pytest` 7/7 通过，前端 `api:gen`/`tsc`/`eslint`/`next build` 全通过 |
| 2026-12-15 | `M2-1 ~ M2-6` | 完成 M2 统一账户、两级分类树与预置种子、行锁原子流水与跨币种转账、月度预算进度、周期账单调度与账户对账校验；后端 `ruff`/`pytest` 12/12 通过，OpenAPI 契约与前端全量构建通过 |
| 2026-12-15 | `M3-1 ~ M3-6` | 完成 M3 高效录入全模块：3 秒极速记账弹窗、快捷记账 Webhook 与安卓配置指南、支付宝/微信 CSV 解析与去重批量导入向导、AI 文本/截图解析与 GSAP 预填确认卡片；后端 `ruff`/`pytest` 17/17 通过，OpenAPI 契约与前端 `tsc`/`eslint`/`next build` 全通过 |
| 2026-12-15 | `M4-1 ~ M4-7` | 完成 M4 跨市场免费行情适配层与汇率服务：单飞 TTL 缓存与主备熔断调度器、A/港/美/公募基金/加密货币多源 Provider、外汇汇率与 00:00 冻结调度、`/assets/search` & `/quotes/live` & `/fx/rates`；后端 `ruff`/`pytest` 23/23 通过 + 实网行情冒烟通过 + OpenAPI 契约同步 |
| 2026-12-16 | `M5-1 ~ M5-4` | 完成 M5 后端 QDII 三级估值引擎与 T+1/T+2 回补：内置预设字典与 `/assets/{id}/qdii-config` 接口、Tier 1 指数映射、Tier 2 季报前十大重仓股穿透与周度刷新、Tier 3 官方净值 4 窗口定时回补与快照钩子；后端 `ruff`/`pytest` 29/29 通过 + OpenAPI 契约同步 |
| 2026-12-16 | `M5-5` | 完成 M5 前端 QDII “估”徽标 + 估值来源 Tooltip（`QdiiEstimateBadge`）及手动指定/微调映射标的、仓位系数与季报重仓刷新弹窗（`QdiiConfigDialog`）；前端 `tsc`/`eslint`/`next build` 全通过，M5 模块 5/5 闭环 |
| 2026-12-16 | `M6-1 ~ M6-5` | 完成 M6 后端投资持仓与收益拆解核心：8 类投资事件流水与资金户原子联动、加权平均成本与 `occurred_at ASC` 重放引擎、标的涨跌 vs 汇率损益精确拆解、`/positions` 实时聚合接口；后端 `ruff`/`pytest` 35/35 通过 + OpenAPI 契约同步 |
| 2026-12-16 | `M6-6` | 完成 M6 前端投资持仓页（`/investments`，按市场/账户分组、60 秒刷新、标的/汇率盈亏拆解、8 类事件录入抽屉、接入 QDII 估徽标与配置弹窗），并修正 `market.ts` / `investments.ts` 改用 `authedFetch`；前端 `tsc`/`eslint`/`next build` 全通过，M6 模块 6/6 闭环 |
| 2026-12-16 | `M7-1 ~ M7-4` | 完成 M7 后端时序快照与三大聚合看板接口：小时/用户主时区 00:00 日切快照、历史交易回放与次日 `daily_pnl` 级联重算、剔除净入金干扰的 `daily_pnl` 与 `/admin/snapshots/backfill`、`/dashboard/today` & `/trends` & `/expenses`；后端 `ruff`/`pytest` 39/39 通过 + OpenAPI 契约同步 |
| 2026-12-16 | `M7-5 ~ M7-6` | 完成 M7 前端三大核心看板：今日总览 `/`（总净资产/当日盈亏/大类占比/Top 5 异动含 QDII 估徽标/今日消费）、每日统计 `/trends`（净资产面积曲线、红绿收益日历、月度收益 vs 消费对比、日期下钻与一键回补）、消费账本 `/ledger`（月度收支、分类占比、账户与信用卡欠款卡片、预算进度条）；前端 `tsc`/`eslint`/`next build` 全通过，M7 模块 6/6 闭环 |
| 2026-12-16 | `M8-1 ~ M8-7` | 完成 M8 UI 三主题与响应式打磨：补齐 6 组合 `--chart-1..5` 与纯 CSS 加载器（`pulse-beacon`/`shimmer-line`/`ring-arc`）及 `prefers-reduced-motion` 兜底、全局持久化隐私打码、GSAP `RollingNumber`、`SpotlightCard`、`CategoryIcon` SVG、`AppShell`（桌面侧边栏 + `Cmd/Ctrl+K` 命令面板 + 移动端底部 4 Tab 与居中悬浮“+”）、`AllocationDonut` 资产环形图；前端 `tsc`/`eslint`/`next build` 全通过，M8 模块 7/7 闭环 |
| 2026-12-16 | `M9-1 ~ M9-6` | 完成 M9 自动加密备份与最终验收：每日 `03:30` `pg_dump`+gzip+AES-256-GCM 备份与 30 天滚动保留、S3/R2（SigV4）与 WebDAV 远程上传、`restore_backup.py` 校验恢复脚本、完善 `README.md` 自托管部署手册；后端 `ruff`/`pytest` 44/44 通过、前端 `tsc`/`eslint`/`next build` 全通过、Docker Compose 三容器拉起与真实 `pg_dump` 冒烟通过，一期 61/61 全部闭环 |
| 2026-12-16 | `M10-1 ~ M10-5` | 完成 M10 多账户资产管理与投资资金全闭环联动：新增 `GET /accounts/summary` 合并可用资金与持仓市值、支持跨币种投资联动折算与 `PATCH` 历史投资流水同步修正资金户余额、落地 `/accounts` 页面与详情抽屉/账户表单/银证划转弹窗、升级 `InvestmentTxDrawer` 默认联动与负余额柔和提示并接入全局导航；后端 `ruff`/`pytest` 47/47 通过，OpenAPI 契约与前端 `tsc`/`eslint`/`next build` 全通过（一期 66/66 闭环） |
| 2026-12-16 | `BUG-1` | 修复未登录访问受保护页面时暴露侧边栏并停留引导卡的问题：`AppShell` 接入全局路由鉴权守卫自动跳转 `/login`（或未初始化时 `/setup`），`auth.ts` 补齐 `refreshSession` 单飞锁与 401 全局事件，登录后支持 `next` 回跳；前端 `tsc`/`eslint`/`next build` 全通过 |
| 2026-12-16 | `BUG-2 ~ BUG-3` | 修复录入持仓抽屉被 60 秒自动刷新清空重置回“买入”的 BUG（`wasOpenRef` 仅在打开瞬间初始化，同步加固记账与划转弹窗），并修复东方财富基金搜索因混入 `FundBaseInfo: null` 期权条目抛异常导致 `012922` 等基金搜不到的问题；后端 `ruff`/`pytest` 48/48 通过，前端全量构建与实网搜索验证通过 |
| 2026-12-16 | `BUG-4` | 修复 `/accounts` 详情抽屉内打开编辑/划转弹窗被抽屉遮罩层盖住的层级遮挡问题（抽屉降为 `z-40` 且前置渲染，二级弹窗升为 `z-[60]` 并增加 `Esc` 防穿透）；前端 `tsc`/`eslint`/`next build` 与 Docker `web` 容器重建验证通过 |
| 2026-12-16 | `BUG-5` | 修复登录后刷新页面跳回登录页的问题：`frontend/src/lib/api/client.ts` 自动对齐本地 `localhost`/`127.0.0.1` 回环主机名，避免跨站导致 `SameSite=Lax` Refresh Token Cookie 丢失；前端全量构建与 Docker `web` 容器重建验证通过 |
| 2026-12-16 | `M11-1 ~ M11-4` | 完成 M11 持仓纠错与流水编辑闭环：新增 `POST /positions/{id}/move-account`（同标的合并重放与关联资金搬迁）、`DELETE /positions/{id}`（撤销误录回滚余额）、`PATCH /investments/transactions/{id}` 修改账户双边重放校验；前端持仓表补充更多菜单（迁移/编辑查看流水/删除）与流水编辑抽屉；后端 `ruff`/`pytest` 52/52 通过，前端全量构建与 Docker 容器重建通过 |
| 2026-12-16 | `PERF-1` | 端到端页面加载性能优化：QDII 估值服务补齐 60s 报价与 30m 官方净值进程内单飞缓存及批量并发估值、`list_positions` 多市场与汇率全并发、熔断阈值调优，前端落地内存 SWR 缓存并去除 `/accounts` 冗余请求；热请求从 ~1100ms 降至 ~10ms，切页秒开不闪 `0.00` |
| 2026-12-16 | `UI-1` | 参照 Local Tools Hub 重设计全站 UI 与顶部导航栏：移除左侧固定侧边栏，落地顶部三段式磨砂胶囊导航栏（GSAP 滑动指示器 + `Alt+1~5` 切页 + 右侧紧凑工具按钮组），升级三主题亮暗表面层级与卡片阴影、柔和图标盒及内嵌指标槽；同步更新 `docs/UI_SPEC.md`，前端全量构建与 Docker `web` 容器重建通过 |
| 2026-12-16 | `UI-2` | 完成 Impeccable 审查项（`F1–F10` + `F12`）全量打磨：解耦独立 `--danger`/`--success` 系统状态色与行情涨跌色、拉开 `Stripe`（默认现代浮起）/ `Linear`（锐利线框）/ `Warm`（温润手账）三主题几何个性、顶栏精简并提升 `QuickEntryDialog` 为全局一键弹窗（含手机右下角悬浮 `+`）、修复持仓表末行菜单裁切、落地统一 `ConfirmDialog`/`NoticeBanner` 与全局 `:focus-visible` 无障碍收口；前端全量构建与 Docker `web` 容器重建验证通过 |
| 2026-12-16 | `BUG-6` | 修复在主页通过顶栏或 `⌘K` 切换主题后点击右上角设置齿轮被回滚为服务端旧主题（如 `warm`）的问题：`ThemeProvider.setPrefs` 统一自动持久化 `PATCH /settings` 并串行排队，`/settings` 拉取前先 `waitForPendingPrefsSync()` 并按版本号 `hydratePrefs` 防覆盖；前端全量构建与 Docker `web` 容器重建验证通过 |
| 2026-12-17 | `UI-3` | 按 `/brand`、`/banner-design`、`/design`、`/design-system` 规范完成全站品牌化与设计系统治理：`docs/brand-guidelines.md` + 三层 Token 架构 + `@layer components` 修复 + WCAG AA 对比度修正 + 首页 Hero 财富横幅与图表修复 + 千分位纯字符串格式化 + 定制 `BrandMark`/`icon.svg` + 实时主题预览与统一空状态/分段组件；`validate-tokens` 0 违规、`tsc`/`eslint`/`next build` 全通过、Docker `web` 容器重建与 `ego-browser` 6 页面×6 主题及 `375px` 移动端实机验收通过 |
| 2026-12-17 | `M12-1 ~ M12-6` | 完成投资归因修复、持仓全景穿透与每日统计双模块拆分：修复 `INITIAL` 建档误算流入与跨日混算、按公布日口径逐品种归因并导入 `11-19 ~ 12-16` 20 个真实交易日与 260 条多市场日线；上线 `GET /positions/{id}/detail`（含回本涨幅/安全垫、成本线走势与单标的月历）与 `/dashboard/investment-stats`；首页聚焦全资产汇总、`/trends` 彻底拆分为「投资统计」（交割/周期/自然月日历/每日台账/累计归因）与「收支统计」；后端 `ruff`/`pytest` 57/57 通过、前端 `validate-tokens`/`tsc`/`eslint`/`next build` 全通过、Docker `api`+`web` 重建与 `ego-browser` 桌面+375px 移动端实机验收通过 |
| 2026-12-17 | `M13-1 ~ M13-6` | 完成全站交互组件与深度视图重构：安装 `shadcn/ui` Radix 套件、构建 `lib/motion.ts` GSAP 编排与 `ChartTooltipProvider` 全局 `quickTo` 浮窗、全站替换为自定义日期/区间/月份/下拉选择器、顶栏导航统一为「总览 / 统计 / 投资 / 账户 / 记账」、双模式「记一笔」（记账/录持仓）；重构 `/trends`（右上角吸顶切换、投资 4-KPI+Flip 瀑布+20 日色带、收支单日/自定义区间+环比+二级下钻+习惯画像）、丰富 `/`（本月脉搏+30 日趋势+账户快照+最近流水）与 `/ledger`（3-Tab 时间轴+筛选合计+周期规则 CRUD+编辑/AI/CSV 弹层），上线 `/settings` 两级分类管理并修复存量账号自动初始化（实库 12 大类+32 子类共 44 项）；后端 `ruff`/`pytest` 66/66 通过、前端 `tsc`/`eslint`/`next build` 全通过、Docker `api`+`web` 重建并完成实时数据库接口与 6 路由 HTTP 200 验收 |
| 2026-12-17 | `BUG-7` | 修复统计页面出现未来日期（`2026-12-18`）数据的问题：修正 `history_backfill.py` 跨日 QDII 公布日回补上限错误（`+ timedelta(days=1)` → 按用户 `timezone` 计算 `today_local` 严格截断），在 `snapshot.py` 写入、`dashboard.py`/`position_detail.py` 读取、`expense_analytics_helpers.py` 日序列与前端 `thisMonth` 预设全面卡死在 `today_local`，清理实库 1 条 `2026-12-18` 脏快照；新增回归测试，`ruff` 0 报错、`pytest` 67/67 通过、前端 `tsc`/`eslint`/`next build` 全通过，Docker `api`+`web` 重建且实库复验所有统计最大日期均为 `2026-12-17` |
| 2026-12-17 | `BUG-8` | 修复图表悬浮框切换路由残留并复刻「投资账本」走势与周期统计面板：升级 `chart-tooltip.tsx`（路由/全局点击滚动失焦/组件卸载自动收起）、移除 `InvestmentDrawdownChart`，重写 `InvestmentSvgCurve`（三线累计+GSAP描边+十字准星）、`InvestmentDailyBarChart`/`InvestmentGroupedPeriodBarChart`（周/月/年三柱分组）与 `InvestmentPeriodCharts`（1.15:1 双图+含盘中切换+4格KPI+可排序周期表）；`tsc`/`eslint`（0 警告）/ `next build` 全通过与 Docker `web` 容器重建验证 |
| 2026-12-17 | `UI-4` | 完成首页与收支统计 `/impeccable` 布局优化及全站 GSAP 开屏动效补齐：`RollingNumber` 首帧零闪烁+`MiniSparkline` 描边动画全站接入 `/`、`/investments`、`/accounts`、`/ledger`、`/settings`；`/` 合并脉搏预警卡并改为 `7:5` 走势/占比 + `6:6` 异动/账户；收支统计改为 `7:5` 走势/分类占比（消除日均字样重叠与左右留白）、自动下钻最近活跃消费日并重排 `6:6`/`5:7`；`impeccable detect` 0 问题、`tsc`/`eslint`/`next build` 全通过、Docker `web` 重建且 6 路由实测 HTTP `200` |
| 2026-12-18 | `BUG-9` | 修复盘前股票列表将昨日盈亏错记为今日实时收益的问题：`cn_equity.py` / `hk_us_equity.py` 新增 `parse_eastmoney_trade_date` 并在 `f2='-'` 回退 `f18` 时忽略 `f124` 盘前心跳日期，`analytics.py` 新增 `resolve_equity_live_state` 在开盘前/周末/休市无成交时统一判为 `closed`（不计入 `live_pnl_base` 与 `today_live_count`），`investments.py` 与 `snapshot.py` 接入该判定，前端持仓表/小计/抽屉/总览/摘要页展示 `<last_date> 收盘` 与 `待开盘`；`ruff` 0 报错、`pytest` 69 passed、前端全门禁通过、`api`/`web` 容器重建并于 `09:10:57 CST` 实测 `600666`/`600777` 返回 `closed`/`2026-12-17`/`None` |
| 2026-12-18 | `BUG-10` | 修复持仓详情收益日历悬浮偶发失效与抽屉打开后整页间歇闪烁：`chart-tooltip.tsx` 用 `visibleRef`/`hasAnimatedInRef`/`useLayoutEffect` 消除滑过相邻格时同步 `hideTooltip`+`showTooltip` 竞态并增加 `isTooltipVisible()`，`monthly-pnl-calendar.tsx` 补齐 `onMouseMove` 失活自恢复，`globals.css`+`position-detail-drawer.tsx` 改用 `createPortal` + 纯色 `.ol-drawer-scrim`（去全屏 `backdrop-filter`）、暂停后台 `.ol-pulse-beacon::after` 脉动并 `useMemo` 稳定图表数据；`tsc`/`eslint`/`next build`（12 路由）通过、Docker `web` 重建，`ego-browser` 实测连滑 6 格、点击/滚轮后悬浮恢复及抽屉开关零控制台报错 |
| 2026-12-18 | `M14-1 ~ M14-5` | 落地离线可用与弱网免阻塞缓存架构：新增 PostgreSQL `market_quote_cache` 持久化表与 `0002_market_quote_cache` 迁移、重构 `QuoteAggregator` 真批量拉取（50–100 支/批）+ 单源 2.5s 超时 + Yahoo 429 瞬时熔断 + 全局外网指数退避熔断、改造读路径 SWR 秒开 + 5s 手动刷新超时预算 + 休市零外网请求调度、解除 `/trends` 与 `fetchPositions` 耦合、前端升级 7 天 `localStorage` 双层只读缓存 + 8s 超时 + 后端失联保留只读态及顶栏/设置「仅手动刷新（离线模式）」开关；后端 `ruff` 0 报错、`pytest` 75 passed，前端 `tsc`/`eslint`/`next build` 全通过，Docker `api`/`web` 重建后 `market_quote_cache` 落库 398 条、6 路由 HTTP 200 |
| 2026-12-21 | `UI-5` | 升级全站视觉主题为统一 Happy Hues #1 × Liquid Glass（`9f63530`）：收敛三主题为单一亮/暗双模式（浅色 `#f6efef`/`#fffffe` + 主色 `#4fc4cf`、深色深曜黑 `#090a0d` 玻璃），落地 `5px` 低磨砂清透折射卡片、全站卡片全局事件委托随动光晕、弹性胶囊按钮与 GSAP `back.out(1.25)` 透镜导航、高对比度亮面玻璃弹窗与总览「持仓异动 Top 5 / 核心账户快照」双卡等高对齐；前端 `tsc`/`eslint`/`next build`（12 路由）全通过 |
| 2026-12-21 | `BUG-11 ~ BUG-12` | 修复周末及跨日旧 QDII/基金估算缓存误写入每日快照问题（`snapshot.py` 接入 `user_tz`、`weekday() < 5` 与 `is_quote_from_current_day`，`investments.py` 补齐基金周末休市防护，并清理重算实库 `12-19`/`12-20`/`12-21` 三条脏快照）；同步落地历史记账自动回溯快照机制（`sync_daily_snapshots_cash_from_date` 接入流水新增/编辑/删除/批量导入原子事务，精准重算现金/负债/净资产与日支出且不动投资盈亏与 `tzzb_import` 历史）；新增 2 组回归单测，后端 `ruff` 0 报错、`pytest` 77/77 通过，Docker `api` 重建并健康验证通过 |
| 2026-12-18 | `UI-6` | 桌面端 Web 语义色与布局治理（`1202736`）：新增 `--income` 青色与中性负债/「待还」徽标、累计收益曲线零轴分色、统一本地时区格式化与 `tx.source` 中文映射、持仓表列宽与两钮收口、顶栏实时行情胶囊 `MarketHealthPill`、设置页分区跳转与 Token 重置确认、路由级 `error.tsx` 并清理 `<640px` 手机端专用前端分支；`tsc`/`eslint`/`next build` 全通过 |
| 2026-12-21 | `PERF-2` | 优化行情并发分片批量拉取、强制刷新单飞复用时间戳 `refreshed_at`、QDII 估值链路与新浪/腾讯主源优先级（`b65b980`），扩展 `test_offline_cache_m14.py` 并同步 `docs/ARCHITECTURE.md` |
| 2026-12-21 | `FEAT-1` | 周期账单规则支持全量编辑（类型/转出转入账户/分类/币种/金额/Cron/启停）及转账账户与补执行校验（`e838229`）；修复 `budgets.py` 2 处 E501 后 `ruff` 0 报错、`pytest` 82 passed |
| 2026-12-21 | `FEAT-2 / BUG-13` | 统计页新增「总资产」主视角并同步 OpenAPI 契约（`a64e003`、`3faae75`）：`TrendPointOut` 补充 `daily_income` 与 `net_worth_delta`；上线「总资产日历 + 三维度走势曲线（`ResizeObserver` 满宽 `340px` SVG）+ 单日全资产明细」；修复 `ChartTooltip` GSAP `quickTo` 锁死与走势图闪烁、亮色日历块描边对比度（`.ol-nw-cell` 系列）及悬浮框现金/投资/负债独立 3 行两位小数展示 |
| 2026-12-21 | `UI-6` | 收支统计视觉收口（`dab5d02`）：将「分类支出占比」的 `可下钻` 徽标由逐行移至标题旁单一徽标，并统一消费热力日历至 `.ol-nw-cell` / `.ol-nw-cell-empty` / `.ol-nw-cell-blank` 样式；`tsc`/`eslint`/`next build`（12 路由）及亮/暗双模式 `ego-browser` 实测通过 |
| 2026-12-21 | `BUG-14` | 修复股票收盘状态判定、单标的日历待公布误标及收盘日线自动落库（`4dab785`）：补齐 `resolve_equity_live_state` 收盘边界、`position_detail.py` 隔离组合级 `pending_qdii` 与胜率剔除、`quote_sync.py` 收盘日线入库与快照自动重算、`TopMoverItem.live_pnl_base` 契约同步及 4 处前端组件适配；后端 `ruff` 0 报错、`pytest` 84/84 通过、前端全门禁通过，Docker `api`/`web` 实测 `600666`/`600777` 生效 |
| 2026-12-21 | `FEAT-3 / UI-7` | 新增 `CategoryCascader` 二级联动分类下拉（统一替换 6 处入口）、按 `/impeccable` Operate 规范重构 `QuickEntryDialog` 弹窗布局、`SegmentedControl` 新增 `fullWidth` 等宽模式并修复 `DateTimePicker` 时/分下拉截断（`0fda4d8`）；`impeccable detect` 0 缺陷、前端 `tsc`/`eslint`/`next build` 通过，Docker `web` 重建后 `/` 与 `/ledger` 返回 HTTP 200 |
| 2026-12-21 | `DOCS` | 全面刷新 `AGENTS.md`（去除已淘汰的三主题/`375px` 手机分支约束，对齐 Happy Hues #1 × Liquid Glass、桌面端优先、离线 SWR/收盘落库红线、组件防坑、中文提交规范与代码变更必同步文档硬门禁），并同步 `docs/TASKS.md`、`docs/API_SPEC.md`、`docs/ARCHITECTURE.md`、`docs/UI_SPEC.md` 与 `README.md` |
| 2026-12-21 | `UI-8` | 投资统计「每日台账」默认隐藏 `non_trading` 休市行并同步 Tab 交易日计数，更新 `docs/UI_SPEC.md` 与 `docs/TASKS.md`；前端 `typecheck`/`lint`/`build` 全通过，Docker `web` 重建后 `/trends` 与 `/api/v1/health` 返回 HTTP 200 |
| 2026-12-21 | `FEAT-4 / UI-9` | 完成账户页 (`/accounts`) 与记账页 (`/ledger`) 阶段 A + 阶段 B 全面升级：后端零改表增强 `/accounts/summary`（当月收支/笔数）、`/transactions`（一级分类递归 + 全量筛选汇总 + `available_tags`）与 `/budgets`（汇率折算 + 排除 `investment_link` + `DELETE /budgets/{id}`），重导 OpenAPI 与 TS 契约；前端新增 `TagInput`、`AccountChannelBadge`、`AccountCard`、`AccountsModals`、`LedgerPulseStrip`、`LedgerSidebar`、`BudgetCategorySection`、`LedgerToolbar` 并升级账户弹窗至 Radix `Dialog`；同步 `docs/API_SPEC.md`、`docs/UI_SPEC.md`、`docs/TASKS.md`，后端 `ruff` 0 报错、`pytest` 87 passed，前端 `typecheck`/`lint`/`build` 全通过，Docker `api`/`web` 重建验收 |
| 2026-12-21 | `UI-10` | 新增记账流水右侧详情抽屉 `LedgerTxDetailDrawer` 并升级 `LedgerTimeline` 底部分页栏（`20 / 30 / 50` 切换 + 首页/上下页/智能页码 + 平滑回顶）；精简 `app/ledger/page.tsx` 至 350 行内，同步 `docs/UI_SPEC.md` 与 `docs/TASKS.md` |
| 2026-12-21 | `UI-11` | 全站右滑抽屉统一为 `.ol-drawer-panel` 高不透明结晶玻璃并带滑入动效（修复 `AccountDetailDrawer`/`PositionDetailDrawer`/`InvestmentTxDrawer` 透字），新增顶栏 `RefreshProgressBar` 全局流光进度带、`AppShell` 载入卡与 GSAP 路由进场、五大主视图刷新落位动效及消除 `/ledger` 刷新/筛选硬闪；同步 `docs/UI_SPEC.md` 与 `docs/TASKS.md` |
| 2026-12-21 | `UI-12` | 记账页桌面端左右双栏（`8:4`）像素级等高齐底，账单时间轴改为内部独立细滚动条且头尾分页栏固定常驻、切页优先滚回列表顶部，窄窗自然降级；同步 `docs/UI_SPEC.md` 与 `docs/TASKS.md` |
| 2026-12-22 | `BUG-16` | 根治全站图表悬浮框一闪而过且永久失效缺陷（GSAP 3.15.1 `fromTo` + 属性过滤 `killTweensOf` 产生永生僵尸 Tween）：`ChartTooltipProvider` 重构为外层 `posRef`（仅 `quickTo(x/y)`）+ 内层 CSS 声明式显隐双层解耦；同步 `docs/UI_SPEC.md` 与 `docs/TASKS.md`，通过前端全门禁与原红灯脚本实机转绿验收 |
| 2026-12-22 | `FEAT-5 / UI-13 / BUG-17` | 修复 `Calendar` 左右切月被 `month_caption` 遮挡及受控 `displayMonth`；扩展后端 `/dashboard/investment-stats` 与 `/trends` 支持 `start_date`/`end_date` 并重导 OpenAPI 契约（`pytest` 91 passed）；上线 `DayStackedPnlChart` 多持仓种类分色双向堆叠可横移柱图（移除股/基横向条）、统一投资统计与收支统计时间范围工具栏，并将全站 5 处柱状图升级为整列全高悬停热区；同步 `docs/API_SPEC.md`、`docs/UI_SPEC.md`、`docs/TASKS.md` |
| 2026-12-22 | `UI-14` | 重塑 `Calendar` & `DateRangePicker`（`.ol-cal-*` 无缝连续区间胶囊带、2-click 草稿流、悬停实时预览与预设高亮），并收敛 `--chart-1..5` 柔和色板、新建 `lib/chart-palette.ts` 统一全站统计图语义配色（消除红绿撞车与同概念异色），同步 `docs/UI_SPEC.md` 与 `docs/TASKS.md` |
| 2026-12-21 | `BUG-15` | 修复 QDII 晚间净值回补盲窗与 `012922` 盘后误切 Tier 2 估值：`scheduler.py` 增补工作日 `18:00/19:30/20:30/22:00` 净值回补窗口并在落库后立即失效缓存及刷新 `market_quote_cache`；`quote_sync.py` 在 `force_refresh=true` 时按 `expected_latest_qdii_nav_date` 预算内补查东财 `lsjz`；`qdii_valuation.py` 将 `TIER2_MIN_WEIGHT_COVERAGE` 提至 `0.50` 防止跨市场少量新鲜股提前覆盖官方净值，并修复 `fx_prev_map` 按基金 `nav_date` 过滤汇率基准；`investments.py`/`today_pulse.py` 避免当日已结算 Tier 3 QDII 重复计入今日实时或覆写月度盈亏，前端结算卡片/列头统一适配「今日/最新已结算」；同步 `docs/ARCHITECTURE.md`、`docs/UI_SPEC.md` 与 `docs/TASKS.md` |
| 2026-12-22 | `UI-15` | 统一投资事件类型中文展示：在 `frontend/src/lib/format.ts` 新增 `formatInvestmentEventType`（`INITIAL` →「快速建档」等 8 类事件），替换 `PositionTxList`、`InvestmentHistoryTable`、`InvestmentDeleteDialog` 与 `AccountDetailDrawer` 的裸英文枚举；同步 `docs/TASKS.md` |
| 2026-12-22 | `FEAT-6` | 落地币安只读 API 自动同步与统一账户 / 合约持仓模块（方案 A）：新增 `0003_exchange_sync_and_futures` 迁移（15 → 18 表）、稳定币汇率归一化与现货批量报价、`services/exchange/` 拆分模块（含 `LD*` 去重保 `LDO`、清仓重进恢复成本均价、子钱包与单边合约局部失败防误清、COIN-M 折算与划转免疫每日盈亏）、`/api/v1/exchanges/*` 与 5 分钟调度、看板/持仓/账户/快照零重算融合、OpenAPI/TS 契约重导及设置/投资/账户/总览 UI 联动；同步 `docs/PRD.md`、`docs/DATABASE.md`、`docs/ARCHITECTURE.md`、`docs/API_SPEC.md`、`docs/UI_SPEC.md`、`docs/TASKS.md`；`ruff` 0 报错、`pytest` 101 passed，前端 `typecheck`/`lint`/`build` 全通过，Docker `api`/`web` 重建与 `ego-browser` 亮/暗双模式及 `1040px` 验收通过 |
| 2026-12-22 | `BUG-18` | 修复币安测试连通性与同步 8 秒前端超时截断及报错吞没：为 `exchanges.ts` 测试/创建/同步请求放宽 `timeoutMs: 30_000`，对话框与分区捕获 `isNetworkError` 透出真实超时/断联原因并更新代理占位符为 `7897`；后端 `test_binance_credentials` 收紧为 `6.0s` 并在未配代理超时/断联时直接附代理配置指引；同步 `docs/TASKS.md` |
| 2026-12-22 | `BUG-19` | 修复账户详情抽屉漏显币安合约持仓、汇率口径偏差与已成功连接 `-2015` 误报：新增 `AccountFuturesList` 在 `AccountDetailDrawer` 同步拉取并展示绑定连接的合约净权益与逐笔 UM/CM 仓位（合并持仓计数）；`/api/v1/exchanges/futures` 优先读取 `get_fx_service().get_cached_rate` 与 `/positions` 对齐实时汇率；`build_security_warnings` 在 `sync_ok=True` 时抑制 `-2015` 预判误导提示；同步 `docs/TASKS.md` |
| 2026-12-22 | `FEAT-7` | 上线币安合约全维度明细、详情抽屉与历史买卖成交 / 资金费率流水持久化：新增 `0004_exchange_futures_history` 迁移（18 → 20 表）、`binance_history_client.py`/`history_sync.py`/`history_queries.py`、`/exchanges/futures/trades` 与 `/incomes` 接口、重导 OpenAPI 与 `schema.d.ts`；前端上线 `FuturesPositionDrawer`、`FuturesHistoryPanel` 与 3 子视图全维度开仓表；同步 `docs/DATABASE.md`、`docs/API_SPEC.md`、`docs/ARCHITECTURE.md`、`docs/UI_SPEC.md`、`docs/TASKS.md`；`ruff` 0 报错、`pytest` 102 passed、前端全门禁通过，实盘同步回溯 164 笔成交 + 524 笔流水并经 `ego-browser` 验收通过 |
| 2026-12-23 | `BUG-20` | 修复总资产曲线 `12-21`/`12-23` 两处假深坑：`snapshot.py` 禁止未通过 `same_day_quote` 的 `CN_QDII`/`CN_FUND` 估算价回退写入 `mv_price`（改回退官方 `bars_map`），并新增 `_account_active_on_date` 在历史重算与流水回溯中保留归档日之前已存在的归档账户余额；补齐 2 组回归单测，重算实库 `12-21`/`12-23` 日快照并同步 `docs/TASKS.md` |
| 2026-12-23 | `FEAT-8` | 投资统计全链路补齐「加密资产」独立分项（统一涵盖加密现货 `CRYPTO` 与合约 `CRYPTO_FUTURES`）：`classify_holding_category` 独立归类 `crypto`，`snapshot.py` 汇总 `crypto_pnl = crypto_spot_pnl + fut_pnl`（不与 `stock_pnl` 混算），`TrendPointOut`/`PeriodSummaryItem` 透出 `crypto_pnl`、`DailyHoldingPnlItem.category` 扩展 `crypto` 并重导 OpenAPI 与 `schema.d.ts`；`DailyLedgerTable`、`InvestmentPeriodSummary`、`InvestmentSvgCurve`（四线）、`InvestmentGroupedPeriodBarChart`（四柱）、`InvestmentDailyBarChart` 浮窗及 `DayHoldingWaterfall`（`加密`/`币`）全部接入（统一 `--chart-1`/`--chart-2`/`--chart-6`），堆叠图与占比环仍保留现货与合约细粒度切片；同步 `docs/API_SPEC.md`、`docs/UI_SPEC.md`、`docs/TASKS.md` |
| 2026-12-23 | `BUG-21` | 修复当日加仓/减仓后持仓页「今日实时」虚增盈亏的问题：`portfolio.py` 新增 `compute_flow_adjusted_today_pnl` 按期初股数 × `(现价 - 昨收)` + 当日买入 × `(现价 - 买入价) - 费` + 当日卖出修正项核算并重算有效当日收益率，`investments.py` 接入当日交易流水并顺手修正 `snapshot.py` 盘中部分卖出双算公式；`positions-table.tsx` 持仓均价显示纯字符串四舍五入至最多 4 位小数防折行；补充回归单测并同步 `docs/TASKS.md` |
| 2026-12-26 | `FEAT-9 / BUG-22` | 实现 7×24 加密资产与工作日股/基的周末分层隔离结算：`snapshot.py` 新增 `resolve_weekend_crypto_settlement_status`（周末存在活跃加密权益/盈亏时组合日快照升格为 `intraday`/`settled` 不再被 `non_trading` 隐藏，无加密时仍保持 `non_trading`）并在 `00:01` 日切同步封存昨日快照；`position_detail.py` 为非 `CRYPTO` 标的周末无日线强保 `non_trading` 防稀释单标的胜率；`exchange/sync_service.py` 同步后自动刷新当日并补封昨日日快照；`scheduler.py`/`history_backfill.py` 新增每日 `08:10` 仅限活跃 `CRYPTO` 现货的独立日 K 回补（股/基周末仍 0 请求）；补充 2 组回归单测，重算实库 `12-25`/`12-26` 并同步 `docs/ARCHITECTURE.md` 与 `docs/TASKS.md` |
| 2026-12-24 | `P2-M0 ~ P2-M1` | 启动二期 Flutter 移动端（`mobile/`）：编写 `docs/MOBILE_SPEC.md` 并同步 `AGENTS.md`/`docs/API_SPEC.md`/`docs/TASKS.md`；升级本机 Flutter 至 3.50.4（JDK 17 + Gradle 9.3.1 + AGP 9.1.1），恢复后端移动端 Refresh Token 契约（`ruff` 0 报错、`pytest` 107 passed，重导 `docs/openapi.json` 与 `schema.d.ts`）；搭建 `mobile/` 视觉底座（`prism_ui` + `material_ui` + `JetBrains Mono` + `lucide_icons_flutter` + 8 组 16 套亮暗双生预设 + OLED 纯黑 + 独立金融语义色 + 4 Tab「主题与材质工作室」+ 悬浮 4-Tab 与中央 `+` 底栏）；并将底栏重构为 `总览` / `账本[记账·投资]` / `+` / `账户` / `设置`（顶栏仅保留隐私脱敏眼）；`flutter analyze` 0 问题、`flutter test` 2/2 通过、`flutter build apk --debug` 构建成功 |
| 2026-12-24 | `P2-M2` | 完成移动端网络层、本地库与登录安全：`MoneyUtils` 纯 `Decimal` 金融精度与格式化工具、`flutter_secure_storage` 加密会话存储、`local_auth` + `FlutterFragmentActivity` 生物识别锁、`Dio` 单飞 401 续期与 `Idempotency-Key` 拦截器、`Drift` 本地 SQLite（读缓存/离线 Outbox/自动记账规则三表）与 `OutboxSyncService` 静默补发、登录/首次初始化/TOTP 2FA 页（无服务器地址输入框）、指纹锁屏与 `go_router` 全局守卫、顶栏待同步胶囊及设置页安全/缓存/退出登录联动；`flutter analyze` 0 问题、`flutter test` 12/12 通过、`flutter build apk --debug` 构建成功 |
| 2026-12-25 | `P2-M1/M2 收口` | 保留 `prism_ui` 折射引擎（补齐 GPL 许可声明）并移植方案 C `prism.NavigationDock` 真实滑动放大折射底栏（4 导航槽自研 `Glyph` + 中央独立主色高光 `+` 圆章 `CenterQuickEntryButton` 与长按自动记账入口）；移除设置页与「外观与材质」重复的「涨跌色语义」卡片；壁纸遮罩与卡片表面不透明度范围均放开至 `0%–100%`（默认均为 `25%`）并移除底层隐性下限夹取；修复低不透明度（<20%）+ 壁纸下卡片文字极性翻转变白/变黑缺陷；移除主题配色页强调色 Hex 输入框与「应用」按钮（仅保留色相圆环、色块与「跟随主题」）；彻底清理外部参考项目命名/注释/42 套终端色盘/彩虹轨道/假控件，落地 `OneLedgerBrandMark`、8 组 16 套原创金融双生主题（默认旗舰「瓷白薄荷」）、顶部实时预览 + 3-Tab「外观与材质」页；修复弱网/5xx 刷新误踢登录、Outbox `syncing` 崩溃恢复与前台自动补发、登出前待同步确认、多任务隐私遮罩、登录邮箱异步回填、Android `OneLedger` 应用名与 Debug-only 明文 HTTP、Release 隐藏 `API_BASE_URL`；全部非生成 Dart 文件拆分至 `<= 400` 行；新建 `mobile/AGENTS.md` 并同步 `AGENTS.md` / `docs/MOBILE_SPEC.md` / `docs/TASKS.md` |
| 2026-12-25 | `DOCS` | 新增 `mobile/README.md` 面向新手的 Flutter 开发与调试指南（环境检查、后端启动与重建、`env.local.json` 按模拟器/真机切换后端地址、`adb reverse` 真机调试与无线调试、常用命令速查、请求超时/旧原生包残留/移动端刷新令牌等常见问题排查），并在根 `README.md` 文档索引补充入口 |
| 2026-12-25 | `DOCS` | 在 `mobile/README.md` 增补「6.1 改了代码怎么更新到手机（热部署）」小节：区分热重载 / 热重启 / 必须重新安装（依赖、资源、dart-define、原生代码）的场景与命令 |
| 2026-12-27 | `P2-M3 ~ P2-M6` | 完成二期 Flutter 移动端 Wave 1~3 全功能落地与壳层集成：同步 `docs/MOBILE_SPEC.md` V2 原型定稿；新建 `shared/` 通用模块（日期范围栏、完整周跨月日历、纯 `Decimal` `CustomPainter` 折线图与分类环形图）与 `shell_state.dart` 动态顶栏标题；上线总览 4 子页、记账（周块可折叠→天块→明细/预算/周期/CSV 导入/`QuickEntryKeypad` 离线 Outbox）、投资（股票/基金/虚拟货币/合约紧凑 5 列列表 + 全屏持仓详情与 QDII 配置）、账户（分组与全屏账户详情）、Android 自动记账双通道原生服务与规则引擎（修复 `detectDirection` 剔除 `'支付宝'`/`'微信支付'`/`'收款方'` 防误判）、设置与运维（币安连接、偏好、2FA、快照回补、备份）；注册全部二级路由并补齐 4 套单测（`date_range_and_grouping_test`/`auto_rule_engine_test`/`investments_accounts_test`/`widget_test` 扩充）；`flutter analyze` 0 问题、`flutter test` 25/25 通过，全部非生成 Dart 文件 `<= 400` 行；APK 构建、真机权限联调与 Release 正式签名待后续验收确认 |
| 2026-12-27 | `P2-M4 / M6 决策定稿` | 落实用户对 5 项暂定架构决策的确认（维持 `MethodChannel + EventChannel`、原生 CSV 选择器、默认 Release 签名与真实 2FA 关闭接口）：1）后端新增 `GET /api/v1/accounts/{account_id}/daily-history` 离线单账户每日历史专口（含投资账户持仓与合约市值重放、未来日期截断、400/404 校验与 3 项回归单测），同步 `docs/API_SPEC.md`、`docs/openapi.json`、`frontend/src/lib/api/schema.d.ts` 并重建 Docker `api` 容器；移动端账户详情切换至该接口（日历跨月格自动扩展查询区间）；2）移动端引入 `fl_chart 1.3.2` 重构 `OpticalLineCurveChart` 与 `OpticalDonutChart`（保留纯 `Decimal` 边界与隐私打码），更新 `docs/MOBILE_SPEC.md` 与 `investments_accounts_test.dart` |
| 2026-12-27 | `UI-MOBILE-POLISH` | 按 `/impeccable` Operate 规范完成移动端全页面打磨：补齐 `optical_theme_material.dart` 全局 `input`/`snackBar`/`chip`/`switch`/`divider` 主题 Token 并清除 `theme_studio_screen.dart` 硬编码 `Colors.white`；新建 `shared/optical_state_widgets.dart` + `optical_skeleton_view.dart`（统一 `formatFriendlyError`、`OpticalIconBadge`、`OpticalFilterPill`、`OpticalSectionLabel`、遵循 `motionOff` 的骨架屏、错误重试卡与空状态卡）；打磨跨月日历（拆分 `cross_month_calendar_tile.dart`、新增今日高亮、`40dp` 切月热区与自适应 `minHeight: 54`）、日期栏（`32dp` + 震动反馈）、曲线图（`compact` 模式）与环形图（防裁切与 `inkOnCard` 对比度）；升级 `QuickEntryKeypad`（`48dp` + 震动）与 `SettingsTab`（三组层级 + 拆分 `settings_rows.dart` + `Wrap` 防窄屏溢出）；将总览 4 视图、账本 3 视图、投资/持仓详情（9 项指标改细线 3×3 矩阵零嵌套）、账户/详情（区间统计改无框细线 3 列）、自动记账、币安连接与运维工具页全部接入统一状态组件与防溢出适配；新增 `ui_polish_regression_test.dart`（360dp × 1.3× 字体缩放 + 暗色/25% 壁纸模式），实测拦截并修复日历单元格与首页 `_PnlSplitLine` 溢出；残留扫描干净、全部非生成 Dart 文件 `<= 400` 行、`flutter analyze` 0 问题、`flutter test` 30/30 通过 |
| 2026-12-27 | `BUG-23 / UI-MOBILE-2` | 真机反馈 14+ 项全链路修复与体验优化：1）后端修复周末仅合约活跃时 `today_pnl_pct` 分母漏加 `futures_equity_base` 导致的 `-100%`（新增 `test_dashboard_today_pct.py`，114 passed），并补齐 `TopMoverItem.position_id` 与 `RecentTxItem` 的 `account_id`/`to_account_id`/`category_id`，重导 OpenAPI/TS 契约并重建 Docker `api`（health=200）；2）设置页「偏好设置」「2FA」升级为独立全屏页（`/settings/preferences`、`/settings/totp`），删除旧底栏抽屉，全部保留业务抽屉统一走 `showOpticalBottomSheet(useRootNavigator: true)` + `opticalSheetBottomPadding` 防系统导航/底栏遮挡；3）新建居中日历弹窗 `optical_calendar_dialog.dart` 替换全站 `showDateRangePicker`/`showDatePicker`，日期预设精简为 `本月 | 上月 | 自定义`；4）隐藏账本 `CSV导入` 按钮；修复首页资产分布条、预算条与账户结构条 `ColoredBox` 零高度塌陷；首页 Hero 去掉内嵌曲线改为展示**今日支出**与**今日投资收益**，近期流水支持点开详情抽屉，持仓异动优先直达持仓详情；5）曲线图悬浮窗精确显示两位小数（不缩写 `w`/`k`）；资产总览日快照新增当日投资/支出/收入三列；跨月日历支持左右滑动切换月份动画与紧间距满宽显示；投资日历仅展示非零收益持仓与分类；修复 `币安主账户` 误跳股票首页（直达 `投资 → 合约` 子页）并在 `AppShell` 落地 `PopScope` + 导航历史栈逐级返回防退桌面；同步 `docs/API_SPEC.md`/`docs/MOBILE_SPEC.md`/`docs/TASKS.md` |
| 2026-12-27 | `DOCS / CHORE` | 完成全仓中文注释补齐与 PostgreSQL 20 表 262 列中文备注落库（`backend/alembic/versions/0005_chinese_table_and_column_comments.py`，Revision ID `0005_chinese_comments` 适配 `alembic_version.version_num VARCHAR(32)` 限长，并新增 ORM/迁移一致性与长度 `<= 32` 防回归单测；同步 `docs/DATABASE.md` 20 表中文总览与字段备注）：覆盖扫描 `backend/app` 75/75、`backend/scripts` 3/3、`frontend/src` 138/138、`mobile/lib` 159/159、`mobile/kotlin` 5/5 全部含中文注释（0 零中文文件、0 受保护文件改动、mobile 最大 397 行）；后端 `ruff check` 0 报错、`pytest -q` 113 passed（1 warning）、OpenAPI 零漂移；实库验证 `0005` downgrade/upgrade 无损可逆且 PG 系统目录 20/20 表与 262/262 列均为中文备注；前端 `typecheck`/`lint`/`build`（12/12 路由）通过；Docker `api`（`/api/v1/health` 200）与 `web`（`http://127.0.0.1:3000` 200）重建生效；移动端 `flutter analyze` 0 问题、`flutter test` 30/30 通过、`flutter build apk --debug` 构建成功 |
| 2026-12-27 | `FEAT-10` | 落地移动端自托管应用内检查更新与固定正式签名：后端新增 `app_releases.py`（`GET /app/releases/latest` 与 `/download` 复用 JWT、严格校验文件名与 SHA-256、流式下载 `application/vnd.android.package-archive`），`docker-compose.yml` 挂载 `./releases:/releases`，`.gitignore` 排除 `releases/`、`key.properties`、`*.jks`/`*.keystore`；Android 生成长期证书 `~/.oneledger/oneledger-release.jks`（`build.gradle.kts` 优先正式签名、缺失回退 debug），新增 `oneledger_file_paths.xml`、`REQUEST_INSTALL_PACKAGES`、`FileProvider` 与 `AppUpdateBridge.kt`；Flutter 新增 `features/update/`（`app_update_models`/`channel`/`controller`/`screen`/`cards` 均 <= 400 行）、`/settings/update` 路由与设置页入口、以及 `scripts/publish_mobile_release.sh` 一键发版脚本；同步 `docs/API_SPEC.md`、`docs/openapi.json`、`schema.d.ts`、`docs/MOBILE_SPEC.md`、`mobile/README.md`、`README.md` 与 `docs/TASKS.md`；后端 `ruff` 0 报错、`pytest` 119 passed，前端 `typecheck`/`lint`/`build` 全通过，移动端 `flutter analyze` 0 问题、`flutter test` 36/36 passed、`flutter build apk --debug` 成功 |
| 2026-12-28 | `FEAT-11` | 落地全栈系统日志、全链路 `X-Request-Id` 追踪与三端诊断闭环：1）基础设施与后端：为 `docker-compose.yml` 三容器配置 `json-file` 轮转并挂载 `./logs:/logs`（`.gitignore` 排除 `logs/`），新增 `0006_system_logs` 可逆迁移（`system_logs` 第 21 表 + `users.logs_acknowledged_at` 已读游标，全量 PostgreSQL 中文备注），实现 `core/logging.py` + `core/log_redaction.py`（stdout + `/logs/api.jsonl` 轮转 + 强制脱敏 + 在线 30m 临时 `DEBUG` 自动回落 + `WARNING+` 异步 DB 转发）、`core/middleware.py`（12 位 `X-Request-Id`、慢请求 `>1.5s` 告警、统一 500 堆栈捕获）、`scheduler.py` 任务执行台账与每日 `03:45` 日志清理、登录/备份审计埋点及 `/api/v1/admin/logs*` 6 个接口（含防路径穿越原始下载），重导 `docs/openapi.json` 与 `schema.d.ts`；2）Web 端：`ApiError` 透传 `requestId`、`error.tsx` 与全局 `window.error`/`unhandledrejection` 去重节流静默上报、顶栏设置按钮近 24h 未读错误红点、`#sec-logs`「系统日志与诊断」分区（概览、定时任务台账、标已读、临时 DEBUG 开关、鉴权下载、多维检索与脱敏堆栈展开）；3）Flutter 移动端：`main.dart` 接入 `runZonedGuarded`/`FlutterError.onError`/`PlatformDispatcher.onError`，实现 `AppLogger`（2MB 双文件脱敏轮转 + 严重错误离线队列）与 `ClientLogReporter`（回前台静默补传 + 一键上传近 200 条）、`DiagnosticLogInterceptor`、`ApiException` 优先解析 `error.request_id`、`Outbox`/`AppUpdate`/`AutoBookkeeping` 诊断埋点、设置页未读红点与 `/settings/logs`「系统诊断与日志」双 Tab 全屏页；全部新建/改动源码文件 `<= 400` 行并补齐中文注释，同步 `docs/DATABASE.md`/`docs/ARCHITECTURE.md`/`docs/API_SPEC.md`/`docs/UI_SPEC.md`/`docs/MOBILE_SPEC.md`/`README.md`/`.env.example`/`docs/TASKS.md`；验收：后端 `ruff` 0 错/`pytest` 125 passed，前端 `typecheck`/`lint`/`build`（12 路由）通过，移动端 `flutter analyze` 0 问题/`flutter test` 39/39 passed/`flutter build apk --debug` 成功，Docker `api`/`web` 重建生效（`/api/v1/health` 200 含 `x-request-id`、`/settings` 200、`logs/api.jsonl` 正常落盘、实库 `alembic_version=0006_system_logs` 且 11 列+1 列中文备注完整） |
| 2026-12-28 | `FEAT-12 / BUG-24 / UI-MOBILE-3` | 落地 9 项移动端体验打磨 + 账户校准审计留痕 + 归档账户永久删除 + Android 无障碍三重校验修复：1）后端与契约：新增第 22 张表 `account_calibrations` 及可逆迁移 `0007_account_calibrations`（全量中文表/列备注），新建 `services/account_maintenance.py`（`POST /accounts/{id}/calibrate`、`GET /accounts/{id}/calibrations`、`PATCH`/`reconcile?auto_fix=true` 自动留痕、`DELETE /accounts/{id}?permanent=true` 仅删已归档账户并拦截活跃持仓/交易所绑定、反向平移对端转账期初余额保账实守恒），`GET /dashboard/expenses?range=all` 跳过 366 天上限（超 5 年压缩逐日序列且环比置空），`analytics.py` 过滤 `holding_attribution` 中选定区间零盈亏持仓；重导 `docs/openapi.json` 与 `schema.d.ts`；2）Android 原生：`OneLedgerAccessibilityService`/`OneLedgerNotificationService` 增加实时 `isConnected` 标志与 `permission_changed` 事件推送，`AutoBookkeepingBridge.kt` 升级三重权威权限检测（实时标志 + `AccessibilityManager`/`NotificationManagerCompat` + 容错 `Settings.Secure`），`AutoBookkeepingScreen` 回前台后立即并按 `350ms`/`900ms` 延迟复检兼容国产 ROM；3）Flutter 移动端：`OpticalTheme(isOverlay: true)` + `OpticalSurfaceCard` 弹窗高不透明磨砂底面（`0.94`/`0.96` + `BackdropFilter` + 加深遮罩），移除全站顶栏右上角隐私眼睛并移入「设置 → 偏好与安全 → 隐私隐藏模式」，统计 3 子页右上角新增「日历 / 曲线」紧凑玻璃切换并移除页内切换条，日期栏新增 `全部 / 当日 / 昨日`（`all` 切月零请求），`CrossMonthCalendar` 增加 `AnimatedSize` + 顶部 2px 静默进度条（非加载卸载防闲置帧）并保持 4 个统计页/账户详情页重载不卸载杜绝切月闪屏，持仓盈亏排行标注区间并防御性滤零，账户表单增加校准差额与原因留痕、账户详情新增「校准记录」卡、归档账户支持二次确认永久删除；同步 `docs/DATABASE.md`/`docs/API_SPEC.md`/`docs/MOBILE_SPEC.md`/`docs/TASKS.md`；验收：后端 `ruff` 0 错/`pytest` 131 passed、`api` 容器重建且 `alembic` `0007_account_calibrations (head)`、`/api/v1/health` 200，前端 `tsc --noEmit` 通过，移动端 `flutter analyze` 0 问题/`flutter test` 42/42 passed、全 Dart 文件 `<= 400` 行、`app-debug.apk`/`app-release.apk` 构建成功 |
| 2026-12-28 | `FEAT-11-V2` | 全栈日志升级为默认「全量实时日志流」（覆盖每一次 HTTP 请求与全部级别）：1）后端：`core/logging.py` 补齐 JSONL 全量 `source`/`category`/`context` 并在开启临时 `DEBUG` 时联动放开 `httpx` 外网请求日志，`core/middleware.py` 全量记录每次 HTTP 请求（含方法、路径、脱敏查询串、状态码、毫秒耗时、响应字节数、来源端、客户端 IP、UA 与 4xx/5xx 业务错误码），新增 `services/system_logs_files.py` 倒序扫描宿主机 `api.jsonl*`（默认 `GET /admin/logs?scope=all`，支持 `include_health`/`include_log_queries` 降噪开关，客户端上报同步镜像至 JSONL，保留 `scope=events` 查 DB 30 天关键告警），重导 `docs/openapi.json` 与 `schema.d.ts`；2）Web 端：新增 `system-logs-filter-bar.tsx`，`#sec-logs` 默认展示「全量实时日志」并支持「实时刷新 (3s)」、HTTP 方法/状态码/耗时/IP 胶囊直显及一键切换「关键告警（DB 30 天）」；3）Flutter 移动端：`DiagnosticLogInterceptor` 升级为记录每一次 API 请求（含 2xx 与查询参数），服务端日志 Tab 默认切换 `scope=all` 全量实时视图；同步 `docs/API_SPEC.md`/`docs/ARCHITECTURE.md`/`docs/UI_SPEC.md`/`docs/MOBILE_SPEC.md`/`docs/TASKS.md`；验收：后端 `ruff` 0 错/`pytest` 132 passed，前端 `typecheck`/`lint`/`build`（12 路由）全通过，移动端 `flutter analyze` 0 问题/`flutter test` 42/42 passed/`flutter build apk --debug` 成功，Docker `api`/`web` 重建后 `/api/v1/health` 与 `/settings` 均 HTTP 200 且 `logs/api.jsonl` 已落盘完整请求明细 |
