# OneLedger OpenAPI 接口规范 (v1)

> 基础路径：`/api/v1`  
> 契约规范：OpenAPI 3.1（FastAPI 自动导出 `/openapi.json`，前端通过 `openapi-typescript` 生成类型与请求客户端；二期手机 App 直接复用同一契约）

---

## 1. 通用约定

- **认证方式**：
  - Web / 移动端常规请求：`Authorization: Bearer <access_token>`（Web 端 Refresh Token 存 HTTP-only Cookie；原生移动端请求携带 `X-Client-Type: mobile` 请求头时，`/auth/setup`、`/auth/login`、`/auth/totp/verify`、`/auth/refresh` 在响应 JSON 中返回 `refresh_token`，由客户端加密存入系统安全存储 `flutter_secure_storage`；Web 浏览器保持 `refresh_token: null`）。
  - 快捷记账 Webhook 专用入口：`Authorization: Bearer <shortcut_token>`（仅允许访问 `/transactions/shortcut`，适配安卓 `HTTP Shortcuts` / `Tasker` / `MacroDroid` 等）。
- **金额与数值格式**：JSON 响应中所有高精度金额、数量、价格、汇率统一以**十进制字符串**（如 `"12345.67"`、`"0.00452100"`）序列化，避免 JS `Number` 精度丢失。
- **幂等写入**：`POST /transactions`、`POST /transactions/shortcut`、`POST /investments/transactions` 均支持 `Idempotency-Key: <uuid>` 请求头；同一 key 重复提交直接返回首次成功创建的资源（HTTP `200` / `201`），绝不重复入账。
- **统一错误格式**（响应头同时附带 `X-Request-Id`）：
  ```json
  {
    "error": {
      "code": "INSUFFICIENT_PARAMETERS",
      "message": "人类可读的错误说明",
      "details": {},
      "request_id": "a1b2c3d4e5f6"
    }
  }
  ```

---

## 2. 接口清单

### 2.1 鉴权与系统设置
| 方法 | 路径 | 说明 |
| :--- | :--- | :--- |
| `POST` | `/auth/setup` | 首次启动初始化管理员账号（仅当 `users` 表为空时可用） |
| `POST` | `/auth/login` | 邮箱 + 密码登录（若启用 2FA 则返回 `totp_required`） |
| `POST` | `/auth/totp/verify` | 提交 6 位 TOTP 验证码换取正式 Token |
| `POST` | `/auth/refresh` | 刷新 Access Token（同时兼容 Web `HttpOnly Cookie` 与移动端请求体 `{"refresh_token": "..."}` / `X-Refresh-Token` 请求头；轮换旧令牌） |
| `POST` | `/auth/logout` | 吊销当前 Refresh Token（同时兼容 Web `HttpOnly Cookie` 与移动端请求体 `{"refresh_token": "..."}` / `X-Refresh-Token` 请求头） |
| `POST` | `/auth/totp/setup` | 生成 TOTP 二维码密钥并校验开启 |
| `GET` / `PATCH` | `/settings` | 读取/更新主币种、主时区、AI 接口配置（密钥脱敏）、UI 与行情刷新偏好（`linear`/`stripe`/`warm`、明暗、涨跌色、`market_refresh_mode`: `auto` \| `manual_only`） |
| `POST` | `/settings/shortcut-token` | 生成或重置快捷记账 Webhook 专用 Token（仅返回明文一次） |

### 2.2 账户、分类、预算与周期账单
| 方法 | 路径 | 说明 |
| :--- | :--- | :--- |
| `GET` / `POST` | `/accounts` | 获取账户列表 / 创建账户（现金、银行卡、支付宝、微信、信用卡、证券/交易所资金户） |
| `GET` | `/accounts/summary` | 获取多账户资产聚合视图（含各账户可用资金、关联投资持仓市值、账户总资产、今日盈亏及本月收支流出/流入/笔数 `month_expense_base` / `month_income_base` / `month_tx_count`） |
| `PATCH` / `DELETE` | `/accounts/{id}` | 修改账户信息（含 `sort_order` 与恢复启用 `is_archived: false`）、余额校准（带 `calibrated_balance` 时强制留痕 `account_calibrations` 与 `calibration_note`）；`DELETE` 默认软归档，传 `?permanent=true` 仅允许永久删除已归档账户（拦截活跃持仓与交易所绑定，并反向平移对端转账账户期初余额保证账实守恒） |
| `POST` | `/accounts/{id}/calibrate` | 独立余额校准接口（传入 `target_balance` 与可选 `note`，无变动返回 `400 CALIBRATION_NO_CHANGE`，同事务平移 `initial_balance`、写入 `account_calibrations` 审计记录并同步日快照现金） |
| `GET` | `/accounts/{id}/calibrations` | 查询指定账户的余额校准历史记录（倒序，支持 `?limit=50`，上限 `200`） |
| `GET` | `/accounts/{id}/daily-history` | 获取单账户每日资金历史与日终余额（支持 `start_date` / `end_date`，默认本月并截断至用户主时区当日；返回 `inflow`、`outflow`、`net_change`、`closing_balance`、投资账户离线重放持仓与合约市值 `invest_market_value_base`、`total_asset_base` 及 `total_asset_delta_base`） |
| `POST` | `/accounts/{id}/reconcile` | 校验并可选自动修复账户流水对账余额（`auto_fix=true` 修正差额时同步写入 `source="reconcile_fix"` 校准审计记录） |
| `GET` / `POST` | `/categories` | 获取两级收支分类树（无分类用户自动初始化默认 46 个两级分类，含各分类 `tx_count` 笔数统计） / 新增分类 |
| `POST` | `/categories/seed-defaults` | 幂等补全内置两级默认分类（已存在的用户自定义分类保持不动） |
| `PATCH` / `DELETE` | `/categories/{id}` | 修改或安全删除分类（级联删除子分类并将引用该分类的历史流水及周期规则自动置为未分类） |
| `GET` / `PUT` | `/budgets?month=YYYY-MM` | 获取或设置月度总预算与一级分类预算（排除 `investment_link` 流水并按汇率折算已用进度） |
| `DELETE` | `/budgets/{id}` | 删除指定月度总预算或分类预算 |
| `GET` / `POST` | `/recurring-rules` | 获取或创建周期性账单规则 |
| `PATCH` / `DELETE` | `/recurring-rules/{id}` | 启停、全量编辑（`name`/`tx_type`/`account_id`/`to_account_id`/`category_id`/`amount`/`currency`/`cron_expr`/`is_active`，含转账账户合法性与补执行校验）或删除周期账单 |

### 2.3 消费流水、快捷指令、CSV 导入与 AI 记账
| 方法 | 路径 | 说明 |
| :--- | :--- | :--- |
| `GET` / `POST` | `/transactions` | 筛选分页查询流水（选一级 `category_id` 自动包含子分类，返回全量筛选收支汇总 `filtered_expense_base`/`filtered_income_base`/`filtered_net_base`/`base_currency` 与用户标签列表 `available_tags`） / 新增收支或转账（支持 `Idempotency-Key`） |
| `PATCH` / `DELETE` | `/transactions/{id}` | 修改或删除流水（原子同步账户余额） |
| `POST` | `/transactions/shortcut` | 快捷记账 Webhook 入口（支持传 `text` 走 AI 或传结构化字段直写） |
| `POST` | `/transactions/import/preview` | 上传支付宝 / 微信 CSV，返回解析结果与重复项标记（不写库） |
| `POST` | `/transactions/import/confirm` | 提交确认导入的条目，按 `dedup_hash` 事务批量入库 |
| `POST` | `/ai/parse-text` | AI 一句话记账解析，返回预填交易草稿（不写库） |
| `POST` | `/ai/parse-image` | AI 账单截图识别（Multipart 上传图片），返回预填交易草稿（不写库） |

#### 快捷记账 Webhook 请求示例 (`POST /api/v1/transactions/shortcut`)
```json
{
  "tx_type": "expense",
  "amount": "38.50",
  "currency": "CNY",
  "account_name": "支付宝",
  "category_name": "餐饮",
  "note": "便利店午餐",
  "occurred_at": "2026-12-15T12:15:00+09:00"
}
```
*(若只传 `{"raw_text": "支付宝买了杯咖啡 28"}` 且已配置 AI 接口，可由自动化客户端调用解析并按用户配置决定返回预览或直写。)*

### 2.4 投资标的、持仓与 QDII 配置
| 方法 | 路径 | 说明 |
| :--- | :--- | :--- |
| `GET` | `/assets/search?q=&asset_class=` | 跨市场搜索 A 股、港股、美股、公募基金、QDII、加密货币 |
| `GET` | `/positions` | 获取持仓列表（默认 `force_refresh=false` 毫秒级直读内存+PostgreSQL `market_quote_cache` 零外网阻塞并异步触发后台刷新；`force_refresh=true` 设 5s 总超时预算、超时部分自动回退缓存；仅活跃持仓请求外网行情，**已清仓标的的 `realized_pnl`/`dividend_total` 始终计入 `summary.total_realized_pnl`/`total_dividend`**；`include_closed=true` 时在 `items` 追加 `is_closed=true` 记录（不计入 `total_mv`），全部项附 `is_closed`、`round_count`、`closed_at`、`current_round_start_date` 轮次元数据，以及 `quote_cache_status`、`stale_quote_count`、`quotes_updated_at`、`market_refresh_mode`、`refresh_timed_out`；股票收盘后返回 `live_status="closed"` 且保留非空 `live_pnl_base` 代表当日已收盘盈亏，`live_pnl_base=null` 代表盘前/周末待开盘） |
| `GET` | `/positions/{id}/detail` | 单一持仓全景穿透详情（基础信息、回本涨幅/安全垫、本轮持有天数 `current_round_holding_days`/`current_round_start_date`/`round_count`、已清仓时以各轮累计投入为总收益率分母、含成本基准线价格/净值走势、单品种逐日盈亏走势与月历、**分轮战绩列表 `rounds: PositionRoundOut[]`（清仓归零闭合当前轮，迟到现金分红并入上一闭合轮，复买开启新轮）** 与交易流水；单标的结算状态独立判定，非 QDII 不继承组合级 `pending_qdii`，自动叠加当日实时/收盘盈亏并在胜率统计中排除 `non_trading`/`pending_qdii`） |
| `POST` | `/positions/{id}/move-account` | 将指定持仓迁移至其他账户（自动合并同标的持仓重算加权均价，可选同步搬迁关联扣款/回款流水） |
| `DELETE` | `/positions/{id}` | 撤销误录持仓（同事务删除全部关联投资流水、回滚资金户余额并移除持仓记录） |
| `GET` / `POST` | `/investments/transactions` | 查询投资变动流水 / 录入 `INITIAL`、`BUY`、`SELL`、`DIVIDEND_CASH`、`DIVIDEND_REINVEST`、`SPLIT`、`AIRDROP`、`ADJUST` |
| `PATCH` / `DELETE` | `/investments/transactions/{id}` | 编辑（含修改所属账户）或删除历史投资记录（自动重放重算持仓加权均价与关联资金户余额） |
| `GET` / `PUT` | `/assets/{id}/qdii-config` | 查看（支持 `?force_refresh=true`）或手动配置 QDII 估值模式（`proxy_index` / `top10_holdings` / `auto`）、映射标的、仓位系数与汇率对；返回 `top10_holdings` 时实时附加各成分股最新/收盘价（`latest_price`）、昨收价（`prev_close`）、涨跌幅（`change_pct`）、币种（`currency`）、交易日（`trade_date`）、占比百分比（`weight_pct`）、估值贡献（`contribution_pct`）及 Tier 2 汇总指标（`top10_weight_sum`、`top10_covered_count`、`top10_weighted_change_pct`、`top10_estimated_equity_pct`） |
| `POST` | `/assets/{id}/qdii-config/refresh-top10` | 立即抓取并落库该 QDII 基金最新季报前十大重仓股及权重，并返回附带最新成分股报价的完整配置 |
| `POST` | `/assets/qdii/backfill` | 手动触发最近 N 个交易日公募基金 / QDII 官方正式净值回补并级联修正快照标志 |

### 2.5 行情刷新、四大看板与运维
| 方法 | 路径 | 说明 |
| :--- | :--- | :--- |
| `GET` | `/quotes/live` | 获取用户所有持仓标的的分钟级缓存最新价（含 QDII 估算标识 `is_estimated` 与 `stale` 状态） |
| `GET` | `/dashboard/today` | **今日总览**：默认零外网阻塞直读本地缓存与数据库，返回全资产汇总、昨日已结算与今日实时/待公布盈亏（`today_pnl_pct` 分母纳入活跃币安合约净权益防周末误报 `-100%`）、`top_movers`（含 `position_id` 与 `live_pnl_base`）、近 30 日走势 `recent_points`、本月财务脉搏 `month_pulse`、核心账户快照、近期收支（含 `account_id`/`to_account_id`/`category_id` 供端侧直开详情）、周期账单与预算预警、资产大类占比及行情缓存状态元信息 |
| `GET` | `/dashboard/trends?range=30d` | **每日统计（总资产 / 投资向）**：支持 `range` 或自定义 `start_date`/`end_date`（`end_date` 按主时区截断至 `today_local`）；`TrendPointOut` 含 `daily_income`（当日非投资联动收入）、`net_worth_delta`（较前完整净资产日变动）与 `crypto_pnl`（当日加密现货 + 合约合计盈亏），`PeriodSummaryItem` 含 `crypto_pnl`，`DailyHoldingPnlItem.category` 支持 `stock` / `fund` / `crypto`，支撑交易日交割、股票/基金/加密三类归因分项、逐品种盈亏明细、总资产日历与三维度资产走势曲线（总资产 / 投资总资产 / 资金账户总资产） |
| `GET` | `/dashboard/investment-stats?range=all` | **每日统计 · 投资统计专口**：支持 `range`（`7d` / `30d` / `90d` / `ytd` / `all`）或自定义 `start_date`/`end_date`（按主时区截断至 `today_local`，`end_date < start_date` 返回 `400`），完整返回交易日交割点（含 `daily_income`/`net_worth_delta`）、逐日品种归因 `items`、累计收益率、净值指数（基准 1000）、胜率/最大回撤/盈亏比、按日/周/月/年周期聚合及品种累计归因排行（`holding_attribution` 仅保留当前选定区间实际产生盈亏变动的持仓，剔除休市零盈亏持仓） |
| `GET` | `/dashboard/expenses` | **每日统计 · 收支统计专口**：支持 `range=all`（全历史汇总，跳过 366 天上限，超 5 年窗口仅保留有流水日及近 365 天逐日序列且环比返回 `null`）、`month=YYYY-MM` 或自定义 `start_date`/`end_date`（含单日查询），返回纯记账支出/收入/净结余/储蓄率、上一同等周期环比变化、一级+二级分类占比、支付账户分布、每日收支双向序列、大额消费 Top 10、消费习惯画像及月度预算日均可用额度 |
| `POST` | `/admin/snapshots/backfill` | 手动触发指定日期范围的多市场日线行情（A/港/美/基金/QDII/币）拉取与历史快照重算 |
| `POST` | `/admin/backup/now` | 立即执行一次数据库加密备份并返回备份状态 |
| `GET` | `/admin/backups` | 按修改时间倒序查询本地加密备份文件列表 |
| `GET` | `/admin/logs` | **仅限 Web 端**（移动端 `X-Client-Type: mobile` 返回 `403 WEB_ONLY_LOG_ACCESS`）；分页筛选查询系统日志，默认 `scope=all` 按 `source`（`backend`/`web`/`mobile`/`scheduler`）精准直查对应物理分仓（`api.jsonl`/`web.jsonl`/`mobile.jsonl`/`scheduler.jsonl`），支持 `client_type`（`web`/`mobile` 按调用方筛选 API 请求）、`method`/`status_group`/`has_sql`/`include_health`/`include_log_queries` 筛选并返回完整脱敏请求参数、响应体与逐条执行 SQL；传 `scope=events` 查询 DB 30 天关键告警 |
| `GET` | `/admin/logs/summary` | **仅限 Web 端**（移动端返回 `403`）；获取近 24h 未读错误数（用于 Web 顶栏终端图标红点）、最近定时任务执行摘要、当前日志级别与临时 `DEBUG` 剩余倒计时、四应用可下载日志文件清单 |
| `POST` | `/admin/logs/acknowledge` | **仅限 Web 端**（移动端返回 `403`）；将当前用户错误日志已读游标推进至当前时刻（零行锁清空红点） |
| `POST` | `/admin/logs/client` | 接收 Web 端与 Flutter 移动端单条/批量诊断或请求日志上报（全量脱敏路由写入 `web.jsonl`/`mobile.jsonl`，仅 `WARNING+` 或 `persist_db=true` 入库 DB；移动端允许上报，仅禁止回查服务端日志） |
| `POST` | `/admin/logs/debug-mode` | **仅限 Web 端**（移动端返回 `403`）；免重启临时开启或关闭后端 `DEBUG` 日志级别并联动放开 `httpx` 外网请求日志（`duration_minutes` 默认 30、上限 120，到期自动回落） |
| `GET` | `/admin/logs/download` | **仅限 Web 端**（移动端返回 `403`）；安全下载宿主机 `/logs` 下已脱敏的原始四应用日志（`api.jsonl`/`web.jsonl`/`mobile.jsonl`/`scheduler.jsonl` 及其轮转文件，防路径穿越） |
| `GET` | `/app/releases/latest?platform=android` | 查询最新已发布的自托管移动端安装包元信息（`version_name`/`version_code`/`file_size`/`sha256`/`changelog`/`published_at`；无发布返回 `404 RELEASE_NOT_FOUND`） |
| `GET` / `HEAD` | `/app/releases/download?platform=android` | 流式下载/探测最新已发布的 Android APK（`application/vnd.android.package-archive`，512 KiB 分块流式读取；支持 `Accept-Ranges: bytes`、强 `ETag: "<sha256>"`、`Range` / `If-Range` 断点续传返回 `206 Partial Content` 或 `416 Range Not Satisfiable`，`If-Range` 不匹配自动回退 `200` 全量流，附 `X-Release-Sha256`、`Content-Disposition` 响应头，复用 JWT 鉴权） |
| `GET` | `/health` | 容器健康检查（数据库连接与调度器存活状态） |

### 2.6 交易所同步与合约持仓 (`/exchanges/*`)
| 方法 | 路径 | 说明 |
| :--- | :--- | :--- |
| `GET` / `POST` | `/exchanges/connections` | 列出当前用户交易所连接（仅返回脱敏 `api_key_masked`）/ 创建币安连接（支持缺省自动创建 `exchange_cash` 账户与 `sync_now=true`） |
| `PATCH` / `DELETE` | `/exchanges/connections/{connection_id}` | 修改连接配置（密钥留空不变）/ 删除连接（级联删合约仓位与日收益，保留历史账户与现货流水） |
| `POST` | `/exchanges/connections/test-credentials` | 保存前直测币安连通性与 `apiRestrictions` 权限体检 |
| `POST` | `/exchanges/connections/{connection_id}/test` | 复测已存连接权限与连通性并更新 `api_permissions` |
| `POST` | `/exchanges/connections/{connection_id}/sync` | 立即同步单个连接（四钱包合并去重 + 稳定币校准 + 现货数量校准/清仓 + PM/经典合约与每日盈亏） |
| `POST` | `/exchanges/sync-all` | 立即同步当前用户全部交易所连接 |
| `GET` | `/exchanges/futures` | 返回全部统一账户/合约聚合指标、各连接风险率 `uniMMR`/`accountStatus`、抵押与借币明细及 UM/CM 开仓全维度明细（含占用保证金、维持保证金、`roe_pct`、`break_even_price`、挂单占用、委买/委卖名义与仓位更新时间） |
| `GET` | `/exchanges/futures/trades` | 分页筛选查询持久化合约买卖成交历史（支持 `connection_id`/`symbol`/`side`/`start_date`/`end_date`，返回成交汇总与 `symbols` 筛选项） |
| `GET` | `/exchanges/futures/incomes` | 分页筛选查询持久化合约资金费率、已实现盈亏、手续费与划转流水（支持 `connection_id`/`symbol`/`income_type`/`start_date`/`end_date`，返回区间净额汇总与 `symbols` 筛选项） |

> **聚合扩展说明**：`/positions` 新增向后兼容汇总字段 `futures_equity_base`、`futures_unrealized_pnl_base`、`futures_today_pnl_base`、`futures_position_count`，并在 `allocation_by_class` 与 `/dashboard/today` 大类占比中增列 `CRYPTO_FUTURES`（`加密合约 / 统一账户`）；`/accounts/summary` 将合约净权益并入对应 `spot_account_id` 账户指标。
