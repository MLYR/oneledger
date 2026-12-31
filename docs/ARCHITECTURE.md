# OneLedger 系统架构与技术设计

> 对应版本：v1.0（一期 Web + 后端，二期移动端接口就绪）

---

## 1. 总体架构

一期采用三容器单机 Docker Compose 部署（`web` + `api` + `postgres`），不引入 Redis/Celery 等重型中间件；通过进程内 TTL 缓存 + 单飞锁（Singleflight）保护免费行情源，通过 PostgreSQL 承载账本事务与历史时序快照。

```mermaid
flowchart TB
    subgraph Client["客户端层"]
        web["Next.js Web (桌面端)"]
        shortcuts["安卓自动化 / 快捷记账 Webhook"]
        mobile["二期手机 App (技术栈待定)"]
    end

    subgraph API["FastAPI 后端服务"]
        auth["鉴权与安全 (JWT + TOTP + AES-GCM)"]
        ledger["统一账本引擎 (收支 / 持仓 / 净资产 / 幂等写入)"]
        ai["AI 解析服务 (OpenAI 兼容文本/视觉接口)"]
        quote["行情聚合适配层 (单飞缓存 + 主备降级 + QDII 估值)"]
        sched["定时调度器 (APScheduler: 小时快照 / 日切 / 回补 / 备份)"]
    end

    subgraph Storage["存储与外部源"]
        pg[("PostgreSQL 16")]
        market["免费公开行情源 (A/港/美/基金/币安/外汇)"]
        llm["用户自配 LLM API (DeepSeek / Gemini / OpenAI / Ollama)"]
        backup["自动加密备份 (本地卷 / S3 / R2 / WebDAV)"]
    end

    web --> auth
    shortcuts --> auth
    mobile -.-> auth
    auth --> ledger
    auth --> ai
    auth --> quote
    ai --> llm
    quote --> market
    sched --> quote
    sched --> pg
    sched --> backup
    ledger --> pg
    quote --> pg
```

### 建议目录结构（一期）

```text
OneLedger/
├── README.md
├── docker-compose.yml
├── docs/
│   ├── PRD.md
│   ├── ARCHITECTURE.md
│   ├── DATABASE.md
│   └── API_SPEC.md
├── backend/                     # Python 3.12 + FastAPI
│   ├── alembic/                 # PostgreSQL 数据库迁移
│   ├── app/
│   │   ├── api/v1/              # REST 路由与 OpenAPI Schema
│   │   ├── core/                # 配置、安全(JWT/TOTP/AES-GCM)、日志
│   │   ├── db/                  # SQLAlchemy Async Session & ORM Models
│   │   ├── services/
│   │   │   ├── ledger.py        # 账户余额与收支流水事务引擎
│   │   │   ├── portfolio.py     # 加权平均成本与盈亏/汇率拆解
│   │   │   ├── market/          # 多源行情适配层 & QDII 三级估值引擎
│   │   │   ├── snapshot.py      # 小时/日切快照与净值回补重算
│   │   │   ├── importer.py      # 支付宝/微信 CSV 解析与去重
│   │   │   └── ai_parser.py     # OpenAI 兼容文本/图片记账解析
│   │   └── jobs/                # APScheduler 定时任务（快照/回补/周期账单/备份）
│   └── tests/
└── frontend/                    # Next.js (App Router, TypeScript)
    ├── src/
    │   ├── app/                 # 四大核心视图与设置页
    │   ├── components/          # UI 组件（响应式桌面 + 移动竖屏）
    │   └── lib/api/             # 由 openapi.json 自动生成的 TS 类型与客户端
    └── package.json
```

---

## 2. 行情多源聚合适配层设计

### 2.1 Provider 抽象与容错策略
后端定义统一接口 `BaseQuoteProvider`（`fetch_live_quotes(symbols)`、`fetch_daily_history(symbol, days)`、`search_assets(query)`），通过 `QuoteAggregator` + `market_quote_cache`（PostgreSQL 持久化缓存）+ `quote_sync` 后台刷新器编排：
- **按市场真批量拉取与并发合并**：对支持批量查询的免费源（东财、新浪、腾讯、CoinGecko），`QuoteAggregator` 按市场按批（50–100 支/批，`Semaphore(4)` 并发分片）合并为极少数 HTTP 请求，彻底避免 400+ QDII 成分股拆成单支请求风暴；`QuoteAggregator` 与 `FxService` 通过锁前时间戳（`refreshed_at >= request_started_at`）合并重叠并发的 `force_refresh` 请求，且 `QdiiValuationService.estimate_qdii_quotes_batch` 跨基金去重并发预取成分股与汇率（超时保留已完成 QDII 结果与新鲜汇率落库）；对仅支持单支且易限流的 Yahoo 源，QDII 估值仅在快源权重覆盖不足或高权重缺口时限时补拉，**遇 429 立即熔断 180s 跳过**并复用持久化缓存。
- **读路径彻底解耦（SWR 秒开）**：`/positions`、`/dashboard/today`、`/accounts/summary`、`/positions/{id}/detail` 默认请求 (`force_refresh=false`) **绝不阻塞等待外网行情**，直接毫秒级读取内存缓存 → PostgreSQL `market_quote_cache` → `asset_prices_daily` → 持仓成本兜底；命中过期缓存时仅在后台异步触发单飞合并刷新。仅用户主动触发 `force_refresh=true` 时才前台拉取，且受 **5 秒总超时预算**（单源超时 **2.5s**）约束，超时立即合并已成功部分与缓存返回。
- **主备降级与全局外网退避熔断**：单源超时（默认 2.5s）或连续失败 2 次熔断 180s；全局外网连续不可达时进入指数退避（`30s → 120s → 300s`），断网期间零风暴重试并清晰标记 `stale: true`。
- **休市零请求、收盘日线自动落库与离线开关**：后台行情同步任务仅在对应市场开盘时段每 2 分钟刷新，收盘后补拉 1 次确认收盘价（A 股 `>15:05` / 港股 `>16:15` / 美股 `>20:00`），且在通过 `trade_date == last_close_date` 节假日校验后自动写入 `asset_prices_daily` 并触发当日 `NetWorthSnapshot` 重算，之后**休市与周末全天 0 外网请求**；QDII 实时估值跟随底层市场开盘态；官方正式净值回补采用控频防封双轨调度：全市场日 K/净值兜底精简为 `09:30`（周一至周六）与工作日 `15:30`/`23:30` 三档（消除晚间对已收盘股票的冗余历史拉取）；新增晚间基金增量轮询 `fund_nav_evening_poll`（工作日 `18:00–22:30` 每 30 分钟，仅扫描尚未取得最新官方净值的 `CN_FUND`/`CN_QDII`，全部拿齐即跳过且受外网退避熔断保护，拉取并发上限 2 且单请求间隔 `0.35s`）；`CN_FUND` 官方净值落库后零外网直写 `market_quote_cache`，`CN_QDII` 仅针对受影响滞后标的失效并刷新缓存；用户主动强刷（`force_refresh=true`）在任一 QDII 官方 `nav_date` 滞后时按 2.5s 预算即时检查东财 `lsjz` 补齐；7×24 加密资产独立调度：每日 `08:10`（周一至周日）仅针对活跃 `CRYPTO` 现货回补日 K，每 5 分钟 `exchange_auto_sync` 同步币安合约后本地轻量更新当日（并补封昨日）日快照；周末存在活跃加密权益或盈亏时组合日快照标为 `intraday`（当天）/ `settled`（历史日），同时单标的股票/基金详情抽屉按单标的隔离继续标为 `non_trading`（不稀释单股/单基胜率）；小时/日切快照（`00:01` 同时封存昨日）改为纯读本地持久化缓存与数据库；用户可一键开启 `market_refresh_mode = "manual_only"`（仅手动刷新/离线模式）暂停全部自动联网与前端定时轮询。
- **前端 `localStorage` 只读兜底**：核心看板快照按用户持久化于浏览器 `localStorage`（7 天保留，登出或真实 `HTTP 401` 立即清空），配合 8 秒请求超时与网络异常识别，后端短暂重启或断联时保留当前页面只读视图而不误踢回登录页。

| 资产类别 | 主免费源 | 备用免费源 | 盘中缓存 TTL | 备注 |
| :--- | :--- | :--- | :--- | :--- |
| `CN_STOCK` (A股/场内ETF) | 新浪财经 (批量) | 东方财富 | 30s | 交易日 09:15–15:05 刷新 |
| `HK_STOCK` (港股) | 新浪港股 (批量) | 东方财富 / Yahoo Finance | 30s | 交易日 09:00–16:15 刷新 |
| `US_STOCK` (美股) | 腾讯美股 (批量) | Yahoo Finance / Stooq | 30s | 支持可选盘前/盘后报价 |
| `CN_FUND` (公募基金) | 天天基金 / AKShare | 东方财富净值接口 | 5m | 工作日 `18:00–22:30` 每 30 分钟仅轮询未出净值标的（拿齐即跳过） |
| `CN_QDII` (QDII 基金) | **自研三级估值引擎** | 官方 T+1/T+2 净值 | 60s | 见第 3 节 |
| `CRYPTO` (主流币现货) | Binance Spot REST | CoinGecko / OKX | 15s | 7×24 小时报价，自动折算主币种 |
| `FX` (外汇汇率) | ExchangeRate / Yahoo FX | 东方财富外汇 | 5m | 每日 00:00 冻结写入 `fx_rates_daily` |

---

## 3. QDII 基金三级估值与 T+1/T+2 自动回补

### 3.1 盘中实时估值引擎
当请求 `CN_QDII` 标的的实时报价时，按以下优先级计算估算净值（返回 `is_estimated = true`，前端显示“估”徽标）：

1. **Tier 1：跟踪指数 / 海外 ETF 映射（优先，适合指数型/联接型 QDII）**
   - 读取 `qdii_valuation_config` 中的 `proxy_symbol`（如 `QQQ` / `^NDX` / `NQ=F` / `SPY` / `HSTECH`）、`equity_ratio`（股票仓位系数，默认 `0.90`～`0.95`）和 `fx_pair`（如 `USDCNY` / `HKDCNY`）。
   - 计算公式：
     $$r_{\text{est}} = r_{\text{proxy}} \times \text{equity\_ratio} + r_{\text{fx}}$$
     $$P_{\text{est}} = P_{\text{last\_nav}} \times (1 + r_{\text{est}})$$
   - 系统内置常见主流指数型 QDII 映射字典，同时允许用户在持仓设置中手动指定或调整映射标的与仓位。

2. **Tier 2：季报前十大重仓股穿透（自动降级，适合主动管理型 QDII）**
   - 后台每周自动拉取该基金最新季报披露的前十大重仓股及权重，缓存至 `qdii_valuation_config.top10_holdings`。
   - 仅当新鲜成分股（`trade_date > nav_date`）覆盖已解析持仓权重的 **`≥ 50%`** 时才激活 Tier 2（防止美股未开盘时仅凭少量 A/港股提前覆盖刚公布的官方净值）；汇率涨跌幅基准严格按该基金 `nav_date` 取 `fx_rates_daily` 中 `rate_date <= nav_date` 的最近一条记录。
   - 实时批量获取重仓股的涨跌幅 $r_i$，按权重 $w_i$ 归一化加权并叠加汇率涨跌幅：
     $$r_{\text{est}} = \left(\frac{\sum_{i=1}^{10} w_i \cdot r_i}{\sum_{i=1}^{10} w_i}\right) \times \text{equity\_ratio} + r_{\text{fx}}$$

3. **Tier 3：官方净值回补（最终校准）**
   - 若无法映射且暂无重仓数据，则回退展示最近一期官方净值并标注 `nav_date`。

### 3.2 晚到净值自动回补与历史重算
- **定时轮询窗口（控频防封双轨）**：1）全市场日 K/净值兜底限定工作日 `09:30`、`15:30`、`23:30` 及周六 `09:30`（用户主时区），并发上限 `2`、请求间隔 `0.35s`，避免突发脉冲；2）晚间增量轮询 `fund_nav_evening_poll` 在工作日 `18:00–22:30` 每 30 分钟触发，仅拉取尚未达到 `expected_latest_fund_nav_date` 的滞后 `CN_FUND`/`CN_QDII`（拿齐或处于外网退避熔断期时 0 外网请求）；新净值写入后，`CN_FUND` 直接由已落库日线同步写入 `market_quote_cache`，`CN_QDII` 仅失效并刷新受影响滞后标的。
- **强刷滞后净值兜底**：`force_refresh=true` 检测到任意持仓 QDII 官方 `nav_date < expected_latest_qdii_nav_date` 时，在预算内并发直连东财 `lsjz` 检查最新官方净值并触发快照重算。
- **按实际交易日落库**：QDII 官方净值通常滞后 T+1 或 T+2，写入 `asset_prices_daily` 时严格以官方净值对应的 **`trade_date`** 为主键，将 `is_estimated` 置为 `FALSE`。
- **级联重算快照**：一旦检测到某 `trade_date` 的价格由 `is_estimated=TRUE` 转为 `FALSE`（或净值发生修正），自动调用 `recalculate_daily_snapshot(user_id, trade_date)` 重算该日 `net_worth_snapshots` 的 `invest_total`、`net_worth`、`daily_pnl` 与 `has_estimated` 标志，保证历史曲线 100% 准确。

---

## 4. 收益核算与汇率损益拆解

### 4.1 加权平均成本更新规则
所有数值使用 `Decimal` 计算：
- **`INITIAL` / `BUY`**：
  - 新数量 $Q' = Q + \Delta Q$
  - 新加权均价（含手续费）：
    $$\text{avg\_cost}' = \frac{Q \cdot \text{avg\_cost} + \Delta Q \cdot P_{\text{buy}} + \text{fee}}{Q'}$$
  - 新建仓加权汇率：
    $$\text{avg\_cost\_fx}' = \frac{Q \cdot \text{avg\_cost} \cdot \text{avg\_cost\_fx} + (\Delta Q \cdot P_{\text{buy}} + \text{fee}) \cdot FX_{\text{tx}}}{Q \cdot \text{avg\_cost} + \Delta Q \cdot P_{\text{buy}} + \text{fee}}$$
- **`SELL`**：
  - 持仓均价与建仓汇率不变，数量减少 $Q' = Q - \Delta Q$；
  - 已实现盈亏累加：$\Delta \text{realized} = \Delta Q \cdot (P_{\text{sell}} - \text{avg\_cost}) - \text{fee}$。
- **`DIVIDEND_CASH`**：不改持仓均价，累加 `dividend_total`，可选在对应资金户生成一笔 `income` 流水。
- **`DIVIDEND_REINVEST` / `AIRDROP`**：数量增加，按 `unit_price = 0`（或除息净值）摊薄均价。
- **`SPLIT`**：按拆股比例调整 `quantity` 与 `avg_cost`，总成本不变。

### 4.2 标的涨跌 vs 汇率损益拆解
对任意外币持仓，当前主币种市值 $V = Q \cdot P_{\text{now}} \cdot FX_{\text{now}}$，主币种成本 $C = Q \cdot \text{avg\_cost} \cdot \text{avg\_cost\_fx}$：
- **总浮动盈亏**：$\Delta V = V - C$
- **标的涨跌贡献**：$\Delta V_{\text{asset}} = Q \cdot (P_{\text{now}} - \text{avg\_cost}) \cdot \text{avg\_cost\_fx}$
- **汇率波动贡献**：$\Delta V_{\text{fx}} = Q \cdot P_{\text{now}} \cdot (FX_{\text{now}} - \text{avg\_cost\_fx})$

### 4.3 每日盈亏剔除资金进出干扰
每日投资盈亏（`daily_pnl`）按“当日市值变化 − 当日净入金（买入总额 − 卖出总额）+ 当日现金分红”计算，确保加仓/减仓不会让每日收益柱状图出现虚假暴涨暴跌。

---

## 5. AI 记账、安全与自动备份设计

### 5.1 AI 一句话 / 截图记账流水线
1. 设置页配置 OpenAI 兼容接口（`base_url`、`api_key`、`text_model`、`vision_model`），`api_key` 使用环境变量 `APP_ENCRYPTION_KEY` 通过 AES-GCM 加密后入库，接口返回时脱敏为 `sk-****xxxx`。
2. 调用 `/api/v1/ai/parse-text` 或 `/api/v1/ai/parse-image` 时，后端将用户当前的活跃账户列表、两级分类列表与当前日期作为上下文，以 JSON Schema 约束返回结构化草稿。
3. 后端**绝不自动写库**；前端展示预填确认卡片，用户确认后携带 `Idempotency-Key` 调用标准 `/api/v1/transactions` 入账。

### 5.2 安全与部署
- **认证体系**：密码采用 Argon2id 哈希；短期 JWT Access Token（15 分钟）+ HTTP-only Refresh Token（30 天，支持登出吊销）；可选启用 TOTP 二次验证。
- **快捷记账 Webhook 安全**：面向安卓 `HTTP Shortcuts` / `Tasker` / `MacroDroid` 等自动化工具，使用用户手动生成的独立长效 Bearer Token（仅授予记账写入权限，数据库仅存 SHA-256 哈希，支持随时重置）。
- **安全 GZip 响应压缩（`PERF-4`）**：`backend/app/main.py` 在 `RequestLoggingMiddleware` 外层、`CORSMiddleware` 内层挂载 `_SafeGZipMiddleware(minimum_size=500)`，自动压缩全部常规 JSON 响应（如 `openapi.json` 由 `173,251 B` 降至 `21,183 B`，缩减约 `87.8%`），同时显式绕过 `/api/v1/app/releases/download`、`/api/v1/admin/logs/download` 及任意带 `Range` 头的分片请求，零破坏断点续传与访问日志明文采集。
- **网络暴露**：Docker Compose 默认仅监听本机回环地址（`127.0.0.1`），推荐配合 Caddy / Nginx 反代 HTTPS，或直接挂载 Tailscale / Cloudflare Tunnel 零端口暴露访问。
- **每日自动加密备份**：APScheduler 每日 `03:30` 执行 `pg_dump --format=custom | gzip` 并可选通过 `age` / `openssl` 对称加密，本地卷保留最近 30 天滚动备份；配置对应环境变量后自动通过 `rclone` / boto3 同步至 S3、Cloudflare R2 或 WebDAV。

---

## 6. 币安只读 API 同步与统一账户 / 合约聚合

- **只读与密钥保护**：`api_key`、`api_secret` 仅通过 `APP_ENCRYPTION_KEY` 以 AES-GCM 加密写入 `exchange_connections`，接口永远只返回脱敏后的 `api_key_masked`；所有签名请求（HMAC-SHA256）日志与错误消息严禁打印明文密钥或签名。连通性测试调用 `/sapi/v1/account/apiRestrictions` 审计权限，发现误开提现/内部划转/现货交易即触发红色安全警告。
- **四钱包防重算口径**：按 `spot + funding + simple_earn (flexible + locked)` 合并币种数量。当开启理财同步时，自动跳过现货余额中 `LD*`（活期理财占位凭证）以避免资产翻倍。
- **稳定币与现货归属**：稳定币（`USDT`/`USDC`/`FDUSD`/`TUSD`/`BUSD`/`DAI`）在 `fx.py`/`snapshot.py` 统一归一化为 `USD` 查汇率，并折算校准到绑定的 `exchange_cash` 账户余额；非稳定币按估值 `>= dust_threshold_usd`（默认 `$1.00`）写入绑定账户 `CRYPTO` 持仓（首次 `INITIAL` 按市价建档，后续仅 `ADJUST` 数量且 `unit_price=0` 完整保留手改 `avg_cost`；卖光或低于阈值自动归零，绝不触碰其他账户）。
- **统一账户 (PM) 与合约净权益**：统一账户模式走 `papi.binance.com`，按官方 `actualEquity`（自动扣借币、不折减抵押率）整体计入「加密合约 / 统一账户 (`CRYPTO_FUTURES`)」；经典模式汇总 `fapi`/`dapi` 保证金余额（COIN-M 按币种现价折算 USD）。`/positions`、`/accounts/summary`、`/dashboard/today` 与 `net_worth_snapshots` 统一经 `services/exchange/aggregation.py` 融合，零重复计算。
- **划转免疫每日盈亏与历史持久化**：每日合约盈亏从 `/papi/v1/um|cm/income`（或经典 `/fapi`/`/dapi`）仅统计 `REALIZED_PNL`、`FUNDING_FEE`、`COMMISSION`（明确排除 `TRANSFER` / `INTERNAL_TRANSFER`），叠加 `(当日未实现盈亏 - 昨日未实现盈亏)`，并入 `exchange_daily_pnl` 与 `net_worth_snapshots`。历史买卖成交（`exchange_futures_trades`）与资金流水（`exchange_futures_incomes`）采用 7 天切片回溯（首次成交 28 天、流水 30 天）+ 后续基于 `MAX(timestamp) - 5m` 增量 `ON CONFLICT DO NOTHING` 永久落库；CM 币本位 `userTrades` 仅按活跃合约 `symbol` 逐对拉取以避开 `-1102`，任一历史接口失败仅记 warning 不影响主持仓同步。
- **调度与降级**：APScheduler 每 5 分钟自动同步（受全局 `market_refresh_mode="manual_only"` 及单连接 `auto_sync_enabled` 约束），复用 `MARKET_PROXY_URL`（支持单连接覆盖）；子钱包局部失败记 `partial` 保留成功项，全局失败记 `error` 保留历史持仓不清空。

---

## 7. 全栈日志与诊断闭环架构

### 7.1 混合分层存储（零外部重型中间件）
1. **Docker 容器层**：`postgres` / `api` / `web` 统一配置 `json-file` 日志轮转（`max-size: 10m`, `max-file: 3`），防止长期运行撑爆磁盘；`api` 容器挂载宿主机 `./logs:/logs`（`.gitignore` 排除 `logs/`）。
2. **后端四应用物理分仓文件层**：`backend/app/core/logging.py` 通过 `AppRoutingFileHandler` 将日志按来源端物理分仓写入 `/logs/api.jsonl`（API 端）、`/logs/web.jsonl`（Web 端）、`/logs/mobile.jsonl`（移动端）与 `/logs/scheduler.jsonl`（后台任务），各自独立 10MB / 14 天轮转，互不挤占；`backend/app/core/middleware.py` 旁路采集脱敏后的 Query 参数、安全请求头、Request Body（<=8KB）与 Response Body（<=16KB），联动 `backend/app/core/sql_trace.py`（SQLAlchemy 事件监听 + `compiled_parameters` 具名参数脱敏）收集单次请求执行的全部 SQL 与逐条耗时。
3. **后端数据库层**：PostgreSQL 新增轻量表 `system_logs`（默认保留 `LOG_DB_RETENTION_DAYS=30` 天，随每日定时任务清理）。仅入库 `WARNING`/`ERROR`/`CRITICAL`、定时任务执行台账、慢请求（`>1500ms`）、安全与运维审计、外部行情/交易所/AI 失败降级及客户端上报；普通 `GET 200` 与 `/api/v1/health` 不入库。写库通过独立会话且异常降级至文件，绝不阻塞或污染业务事务。

### 7.2 全链路追踪、在线临时 DEBUG 与脱敏红线
- **Request ID 透传**：HTTP 请求中间件为每次请求生成或透传 12 位 `X-Request-Id` 并注入 `contextvars`，附加至响应头、全部后端日志及统一错误响应体 `error.request_id`；Web 与移动端报错界面展示可复制短 `#request_id`。
- **在线临时 DEBUG 与端侧访问边界**：`POST /api/v1/admin/logs/debug-mode` 支持免重启容器临时开启 `app` 级别 `DEBUG` 并同步放开 `httpx` 外网请求日志（默认 30 分钟、上限 120 分钟），到期后自动回落至默认级别并记录审计日志；服务端日志的查看、摘要、已读确认、临时 DEBUG 与下载接口（除 `/admin/logs/client` 上报外）均严格限制**仅 Web 端可访问**（服务端拦截 `X-Client-Type: mobile` 返回 `403 WEB_ONLY_LOG_ACCESS`）。Web `/logs` 控制台默认直查 `scope=all` 全量实时 JSONL 日志流，同时保留 `scope=events` 30 天 DB 关键事件检索。
- **强制脱敏过滤器**：`RedactingFilter` 在写入 stdout、JSONL 文件与数据库三路出口前强制打码 `password`、`api_key`、`api_secret`、`totp_secret`、`shortcut_token`、`APP_ENCRYPTION_KEY`、`jwt_secret_key`、`refresh_token`、`access_token`、`Authorization`、`Cookie`、`passphrase` 等键名及 Bearer/JWT 凭据片段。

### 7.3 客户端采集与未读错误提醒
- **Flutter 移动端**：`main.dart` 接入 `FlutterError.onError` / `PlatformDispatcher.instance.onError` / `runZonedGuarded`，`Dio` 增加轻量 `DiagnosticLogInterceptor`，并覆盖路由切页、Outbox 离线补发、自动记账与自托管应用更新关键节点。本机落盘双文件轮转日志（共上限 `2MB`），通过 `ClientLogReporter` 5 秒防抖自动静默同步至 `POST /api/v1/admin/logs/client` 供 Web 端排查；移动端设置页「本机诊断日志」（`/settings/logs`）**仅展示当前手机本机日志**（按级别筛选、复制全文、手动上传至服务端、清空），不展示也不请求任何服务端日志。
- **Web 端**：`error.tsx` 与全局 `window.error`/`unhandledrejection` 去重节流后静默上报至 `/api/v1/admin/logs/client`；Web 顶栏终端图标基于用户级已读游标 `users.logs_acknowledged_at` 展示近 24h 未读错误红点，打开独立控制台 `/logs` 可一键标为已读（零批量行锁）。

### 7.4 日志轮转、保留周期与自动清理策略
系统采用四层自动轮转与每日定时清理机制，无需人工维护，避免长期运行撑爆磁盘：

| 层级 | 上限与保留周期 | 触发时机 | 实现位置 |
| :--- | :--- | :--- | :--- |
| **Docker 容器控制台日志**（`postgres` / `api` / `web`） | `json-file` 单份 `10MB`、最多 `3` 份（单容器 `≤ 30MB`，三容器合计 `≤ 90MB`） | 写入时 Docker 自动覆盖 | `docker-compose.yml` |
| **宿主机 `./logs/*.jsonl` 四应用分仓**（`api` / `web` / `mobile` / `scheduler`） | 单文件满 `LOG_FILE_MAX_BYTES`（默认 `10MB`）自动轮转，每仓最多 `LOG_FILE_RETENTION_DAYS`（默认 `14`）份旧档；超期轮转旧档按修改时间自动删除（当前活跃 `*.jsonl` 保留） | 写入时实时轮转 + 每日 `03:45`（`Asia/Shanghai`）定时清理 | `backend/app/core/logging.py`、`backend/app/jobs/scheduler.py` |
| **PostgreSQL `system_logs` 表**（告警/错误/慢请求/任务台账/审计） | 保留 `LOG_DB_RETENTION_DAYS` 天（默认 `30` 天），超期按 `created_at` 自动 `DELETE` | 每日 `03:45`（`Asia/Shanghai`）定时任务 `daily_log_retention_cleanup` | `backend/app/services/system_logs.py`、`backend/app/jobs/scheduler.py` |
| **Flutter 移动端本机日志** | 双文件轮转（`mobile_logs.jsonl` + `.1`，`1MB × 2 ≤ 2MB`），内存环上限 `300` 条，离线待上报队列 `pending_log_uploads.jsonl` 上限 `100` 条（上报成功即移除，超限按 FIFO 丢弃最旧）；另支持页内一键清空 | 写入时实时轮转/覆盖 + 手动清空 | `mobile/lib/core/logging/app_logger.dart` |

- **环境变量调优**：在根目录 `.env` 调整 `LOG_FILE_MAX_BYTES`（默认 `10485760`）、`LOG_FILE_RETENTION_DAYS`（默认 `14`）、`LOG_DB_RETENTION_DAYS`（默认 `30`）与 `LOG_SLOW_REQUEST_MS`（默认 `1500`）后，执行 `docker compose up -d api` 即可生效。
