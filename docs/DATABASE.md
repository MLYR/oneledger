# OneLedger 数据库设计 (PostgreSQL 16)

> 精度约定：
> - 法币金额统一使用 `NUMERIC(18, 2)`
> - 持仓份额、单价、加密货币价格统一使用 `NUMERIC(24, 10)`
> - 外汇汇率统一使用 `NUMERIC(18, 8)`
> - 所有时间戳统一使用 `TIMESTAMPTZ`（UTC 存储，按用户 `timezone` 展示与日切）
>
> 备注落库约定：
> - 迁移脚本 `0005_chinese_table_and_column_comments.py`（Revision ID：`0005_chinese_comments`，限长 `<= 32` 字符以适配 `alembic_version.version_num`）为前 **20 张核心表**与 **262 个物理列**写入 PostgreSQL 中文 `COMMENT`；后续新增迁移（`0006_system_logs` 新增 `system_logs` 与 `users.logs_acknowledged_at`，`0007_account_calibrations` 新增 `account_calibrations`）同步在迁移中落库表/列中文备注，使全部 **22 张核心表**具备完整中文备注。
> - 数据迁移 `0008_category_sub_icons.py`（零表结构变更，可逆）：仅将仍沿用父级默认 `icon` 的二级分类记录升级为「洞见账」方向 C 专属细分图标键（如 `breakfast`、`coffee`、`car`、`haircut`、`dividend` 等），不覆盖用户自定义图标。
> - 回滚（`downgrade()`）可 100% 无损可逆回滚。
> - `backend/tests/test_health_and_schema.py` 强制校验 SQLAlchemy ORM `comment` 与迁移脚本中文备注 100% 一致。

---

## 0. 22 张核心表中文表名总览

| 物理表名 | 中文表名 | 所属域 | 核心用途 |
| :--- | :--- | :--- | :--- |
| `users` | 用户表 | 用户与安全配置 | 存储管理员账号、认证密钥、主币种、主时区及界面与AI配置偏好 |
| `refresh_tokens` | 刷新令牌表 | 用户与安全配置 | 存储Web与移动端长效登录会话令牌哈希、过期与吊销时间 |
| `accounts` | 资金账户表 | 统一账户与消费记账 | 统一管理现金、银行卡、支付宝、微信、信用卡、券商及交易所资金账户 |
| `account_calibrations` | 账户余额校准审计记录表 | 统一账户与消费记账 | 持久化每次手动余额校准与自动对账修正前后的余额、差额、来源与备注 |
| `categories` | 收支分类表 | 统一账户与消费记账 | 维护支持两级父子层级的日常支出与收入分类树 |
| `transactions` | 日常收支与转账流水表 | 统一账户与消费记账 | 记录消费、收入、跨币种转账及导入去重与幂等凭据 |
| `budgets` | 月度预算表 | 统一账户与消费记账 | 按自然月配置全局总预算或指定分类预算上限 |
| `recurring_rules` | 周期性自动记账规则表 | 统一账户与消费记账 | 按Cron计划定时自动生成固定收支或转账流水 |
| `assets` | 投资标的主数据表 | 投资与持仓 | 维护A股、港股、美股、公募基金、QDII及加密货币标准化代码与元数据 |
| `qdii_valuation_config` | QDII基金实时估值配置表 | 投资与持仓 | 配置代理指数/ETF、仓位系数、汇率对与季报前十大重仓股 |
| `positions` | 用户投资持仓汇总表 | 投资与持仓 | 按用户、资金账户与标的聚合当前份额、加权成本与累计盈亏 |
| `investment_transactions` | 投资交易事件流水表 | 投资与持仓 | 记录建档、买卖、分红、红利再投、拆合股、空投与校准等事件 |
| `market_quote_cache` | 跨市场实时行情持久化缓存表 | 行情汇率与快照 | 缓存最新行情与QDII估值供离线秒开与弱网兜底 |
| `asset_prices_daily` | 标的每日收盘价与净值历史表 | 行情汇率与快照 | 按实际交易日存储官方收盘价、基金净值或盘中估算价 |
| `fx_rates_daily` | 每日外汇汇率历史表 | 行情汇率与快照 | 按日冻结货币对汇率用于实时估值与历史快照折算 |
| `net_worth_snapshots` | 资产净值时序快照表 | 行情汇率与快照 | 按小时与用户主时区日切记录总资产、负债、盈亏及资产拆分明细 |
| `exchange_connections` | 交易所只读API连接与账户快照表 | 交易所同步与合约 | 存储加密API凭证、同步配置与最新权益保证金概览 |
| `exchange_futures_positions` | 交易所合约当前持仓表 | 交易所同步与合约 | 记录UM/CM合约多空仓位、杠杆、强平价与保证金占用明细 |
| `exchange_daily_pnl` | 交易所每日权益与合约盈亏快照表 | 交易所同步与合约 | 按日汇总实际权益、已实现/未实现盈亏、资金费与手续费 |
| `exchange_futures_trades` | 交易所合约历史成交明细表 | 交易所同步与合约 | 持久化逐笔开平仓成交价、数量、已实现盈亏与手续费 |
| `exchange_futures_incomes` | 交易所合约资金流水与费用明细表 | 交易所同步与合约 | 持久化已实现盈亏、资金费率、手续费及划转等损益流水 |
| `system_logs` | 系统日志与诊断事件表 | 系统日志与诊断 | 持久化服务端异常堆栈、定时任务台账、安全运维审计、外部依赖降级与客户端上报诊断事件 |

---

## 1. 用户与安全配置

```sql
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 用户表：存储管理员账号、认证密钥、主币种、主时区及界面与AI配置偏好
CREATE TABLE users (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(), -- 用户主键UUID
    email               VARCHAR(255) UNIQUE NOT NULL,               -- 登录邮箱，全局唯一
    password_hash       TEXT NOT NULL,                              -- Argon2id密码哈希
    totp_secret_enc     TEXT,                                       -- TOTP双因素密钥密文（AES-GCM加密）
    totp_enabled        BOOLEAN NOT NULL DEFAULT FALSE,             -- 是否启用TOTP双因素认证
    base_currency       VARCHAR(10) NOT NULL DEFAULT 'CNY',         -- 默认汇总主币种代码，默认CNY
    timezone            VARCHAR(64) NOT NULL DEFAULT 'Asia/Shanghai', -- 主时区IANA标识，用于本地展示与日切
    ai_config_enc       JSONB,                                      -- AI记账配置JSON（含base_url、AES-GCM加密api_key_enc与文本/视觉模型名）
    ui_preferences      JSONB NOT NULL DEFAULT '{"theme":"linear","color_mode":"dark","pnl_color_scheme":"cn","market_refresh_mode":"auto"}'::jsonb, -- 界面偏好JSON（theme、color_mode、pnl_color_scheme及market_refresh_mode）
    shortcut_token_hash TEXT,                                       -- 快捷记账Webhook专用令牌SHA-256哈希
    logs_acknowledged_at TIMESTAMPTZ,                               -- 用户最近一次确认系统错误日志已读的时间（UTC TIMESTAMPTZ）
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),         -- 创建时间（UTC TIMESTAMPTZ）
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()          -- 最后更新时间（UTC TIMESTAMPTZ）
);

-- 刷新令牌表：存储Web与移动端长效登录会话令牌哈希、过期与吊销时间
CREATE TABLE refresh_tokens (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),     -- 刷新令牌主键UUID
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    token_hash      VARCHAR(64) UNIQUE NOT NULL,                    -- 刷新令牌SHA-256十六进制哈希，全局唯一
    expires_at      TIMESTAMPTZ NOT NULL,                           -- 令牌过期时间（UTC TIMESTAMPTZ）
    revoked_at      TIMESTAMPTZ,                                    -- 令牌吊销时间（UTC TIMESTAMPTZ），为空表示有效
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()              -- 创建时间（UTC TIMESTAMPTZ）
);
```

---

## 2. 统一账户与消费记账域

```sql
-- 资金账户表：统一管理现金、银行卡、支付宝、微信、信用卡、券商及交易所资金账户
CREATE TABLE accounts (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),     -- 资金账户主键UUID
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    name            VARCHAR(100) NOT NULL,                          -- 账户显示名称
    account_type    VARCHAR(32) NOT NULL,                           -- 账户类型：cash/bank/alipay/wechat/credit_card/brokerage_cash/exchange_cash
    currency        VARCHAR(10) NOT NULL DEFAULT 'CNY',             -- 账户记账币种代码，默认CNY
    initial_balance NUMERIC(18, 2) NOT NULL DEFAULT 0,              -- 期初余额NUMERIC(18,2)，信用卡欠款记负数
    current_balance NUMERIC(18, 2) NOT NULL DEFAULT 0,              -- 当前余额NUMERIC(18,2)，随流水事务加行锁原子维护
    credit_limit    NUMERIC(18, 2),                                 -- 信用额度NUMERIC(18,2)，仅credit_card账户使用
    is_archived     BOOLEAN NOT NULL DEFAULT FALSE,                 -- 是否已归档，归档后保留历史快照但不计入活跃列表
    sort_order      INT NOT NULL DEFAULT 0,                         -- 界面展示排序权重，数值越小越靠前
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),             -- 创建时间（UTC TIMESTAMPTZ）
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()              -- 最后更新时间（UTC TIMESTAMPTZ）
);
CREATE INDEX idx_accounts_user ON accounts(user_id) WHERE NOT is_archived;

-- 收支分类表：维护支持两级父子层级的日常支出与收入分类树
CREATE TABLE categories (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),     -- 收支分类主键UUID
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    parent_id       UUID REFERENCES categories(id) ON DELETE SET NULL, -- 父级分类ID，外键关联categories.id，为空表示一级分类
    name            VARCHAR(64) NOT NULL,                           -- 分类名称
    flow_type       VARCHAR(16) NOT NULL CHECK (flow_type IN ('expense', 'income')), -- 收支方向：expense支出/income收入
    icon            VARCHAR(64),                                    -- 分类图标标识名（如Lucide图标键）
    sort_order      INT NOT NULL DEFAULT 0,                         -- 同级分类展示排序权重，数值越小越靠前
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()              -- 创建时间（UTC TIMESTAMPTZ）
);
CREATE INDEX idx_categories_user_flow ON categories(user_id, flow_type, parent_id);

-- 日常收支与转账流水表：记录消费、收入、跨币种转账及导入去重与幂等凭据
CREATE TABLE transactions (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),     -- 流水主键UUID
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    tx_type         VARCHAR(16) NOT NULL CHECK (tx_type IN ('expense', 'income', 'transfer')), -- 流水类型：expense支出/income收入/transfer转账
    account_id      UUID NOT NULL REFERENCES accounts(id),          -- 源资金账户ID，外键关联accounts.id
    to_account_id   UUID REFERENCES accounts(id),                   -- 转入目标账户ID，外键关联accounts.id，仅transfer非空
    category_id     UUID REFERENCES categories(id),                 -- 收支分类ID，外键关联categories.id，转账可为空
    amount          NUMERIC(18, 2) NOT NULL CHECK (amount > 0),     -- 源账户流水金额NUMERIC(18,2)，恒大于0
    currency        VARCHAR(10) NOT NULL,                           -- 源账户流水币种代码
    to_amount       NUMERIC(18, 2),                                 -- 跨币种转账目标入账金额NUMERIC(18,2)
    fx_rate_used    NUMERIC(18, 8),                                 -- 跨币种转账实际折算汇率NUMERIC(18,8)
    occurred_at     TIMESTAMPTZ NOT NULL,                           -- 交易实际发生时间（UTC TIMESTAMPTZ）
    note            TEXT,                                           -- 备注或商户摘要说明
    tags            TEXT[] NOT NULL DEFAULT '{}',                   -- 自定义标签字符串数组
    source          VARCHAR(32) NOT NULL DEFAULT 'manual',          -- 记录来源：manual/shortcut/csv_alipay/csv_wechat/ai_text/ai_image/recurring/investment_link
    dedup_hash      VARCHAR(64),                                    -- CSV账单导入去重指纹哈希，同用户下唯一
    idempotency_key VARCHAR(128),                                   -- 客户端幂等写入键（含移动端离线同步防重），同用户下唯一
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),             -- 创建时间（UTC TIMESTAMPTZ）
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),             -- 最后更新时间（UTC TIMESTAMPTZ）
    UNIQUE (user_id, dedup_hash),
    UNIQUE (user_id, idempotency_key)
);
CREATE INDEX idx_tx_user_time ON transactions(user_id, occurred_at DESC);
CREATE INDEX idx_tx_user_account ON transactions(user_id, account_id, occurred_at DESC);
CREATE INDEX idx_tx_user_category ON transactions(user_id, category_id, occurred_at DESC);

-- 月度预算表：按自然月配置全局总预算或指定分类预算上限
CREATE TABLE budgets (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),     -- 预算主键UUID
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    category_id     UUID REFERENCES categories(id) ON DELETE CASCADE, -- 绑定分类ID，外键关联categories.id（级联删除），为空表示月度总预算
    year_month      CHAR(7) NOT NULL,                               -- 预算所属自然月，格式YYYY-MM
    amount_limit    NUMERIC(18, 2) NOT NULL CHECK (amount_limit > 0), -- 月度预算上限金额NUMERIC(18,2)，恒大于0
    currency        VARCHAR(10) NOT NULL DEFAULT 'CNY',             -- 预算币种代码，默认CNY
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()              -- 创建时间（UTC TIMESTAMPTZ）
);
CREATE UNIQUE INDEX uq_budgets_user_cat_month
    ON budgets(user_id, COALESCE(category_id, '00000000-0000-0000-0000-000000000000'::uuid), year_month);

-- 周期性自动记账规则表：按Cron计划定时自动生成固定收支或转账流水
CREATE TABLE recurring_rules (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),     -- 周期规则主键UUID
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    name            VARCHAR(100) NOT NULL,                          -- 周期规则名称（如房租、工资）
    tx_type         VARCHAR(16) NOT NULL CHECK (tx_type IN ('expense', 'income', 'transfer')), -- 生成流水类型：expense支出/income收入/transfer转账
    account_id      UUID NOT NULL REFERENCES accounts(id),          -- 源资金账户ID，外键关联accounts.id
    to_account_id   UUID REFERENCES accounts(id),                   -- 转入目标账户ID，外键关联accounts.id，仅transfer非空
    category_id     UUID REFERENCES categories(id),                 -- 关联收支分类ID，外键关联categories.id
    amount          NUMERIC(18, 2) NOT NULL CHECK (amount > 0),     -- 单期生成金额NUMERIC(18,2)，恒大于0
    currency        VARCHAR(10) NOT NULL,                           -- 规则金额币种代码
    cron_expr       VARCHAR(64) NOT NULL,                           -- 标准5段Cron调度表达式
    next_run_at     TIMESTAMPTZ NOT NULL,                           -- 下次计划执行时间（UTC TIMESTAMPTZ）
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,                  -- 规则是否启用
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()              -- 创建时间（UTC TIMESTAMPTZ）
);

-- 账户余额校准审计记录表：持久化每次手动余额校准与自动对账修正前后的余额、差额、来源与备注
CREATE TABLE account_calibrations (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),    -- 校准记录主键UUID
    user_id          UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    account_id       UUID NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, -- 关联资金账户ID，外键关联accounts.id（级联删除）
    previous_balance NUMERIC(18, 2) NOT NULL,                       -- 校准前账户余额NUMERIC(18,2)
    new_balance      NUMERIC(18, 2) NOT NULL,                       -- 校准后目标余额NUMERIC(18,2)
    delta            NUMERIC(18, 2) NOT NULL,                       -- 本次校准差额NUMERIC(18,2)，等于new_balance减previous_balance
    currency         VARCHAR(10) NOT NULL,                          -- 账户币种代码（如CNY/USD/HKD/USDT）
    source           VARCHAR(24) NOT NULL DEFAULT 'manual',         -- 校准来源：manual手动校准/reconcile_fix自动对账修正
    note             TEXT,                                          -- 校准原因或说明备注
    calibrated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()             -- 校准发生时间（UTC TIMESTAMPTZ）
);
CREATE INDEX idx_account_calibrations_acc_time ON account_calibrations(account_id, calibrated_at DESC);
CREATE INDEX idx_account_calibrations_user ON account_calibrations(user_id, calibrated_at DESC);
```

---

## 3. 投资标的、QDII 估值配置与持仓域

```sql
-- 投资标的主数据表：维护A股、港股、美股、公募基金、QDII及加密货币标准化代码与元数据
CREATE TABLE assets (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),     -- 标的主键UUID
    asset_class     VARCHAR(24) NOT NULL,                           -- 资产类别：CN_STOCK/HK_STOCK/US_STOCK/CN_FUND/CN_QDII/CRYPTO
    symbol          VARCHAR(64) NOT NULL,                           -- 标准化标的代码（如600519.SH/00700.HK/AAPL/270042/BTCUSDT）
    name            VARCHAR(128) NOT NULL,                          -- 标的中文或通用简称
    currency        VARCHAR(10) NOT NULL,                           -- 标的基础报价币种：CNY/HKD/USD/USDT
    exchange        VARCHAR(32),                                    -- 所属交易所或市场标识（可为空）
    metadata        JSONB NOT NULL DEFAULT '{}',                    -- 标的扩展元数据JSON（如板块、来源标记或同步属性）
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),             -- 创建时间（UTC TIMESTAMPTZ）
    UNIQUE (asset_class, symbol)
);

-- QDII基金实时估值配置表：配置代理指数/ETF、仓位系数、汇率对与季报前十大重仓股
CREATE TABLE qdii_valuation_config (
    asset_id        UUID PRIMARY KEY REFERENCES assets(id) ON DELETE CASCADE, -- QDII标的ID（主键兼外键，关联assets.id并级联删除）
    mode            VARCHAR(24) NOT NULL DEFAULT 'auto' CHECK (mode IN ('auto', 'proxy_index', 'top10_holdings')), -- 估值模式：auto自动分级/proxy_index代理指数/top10_holdings前十大重仓穿透
    proxy_symbol    VARCHAR(64),                                    -- 代理跟踪指数或ETF代码（如QQQ/^NDX/SPY/HSTECH）
    proxy_market    VARCHAR(24),                                    -- 代理标的市场：US_STOCK/HK_STOCK/INDEX/CN_STOCK
    equity_ratio    NUMERIC(6, 4) NOT NULL DEFAULT 0.9000,          -- 股票仓位系数NUMERIC(6,4)，默认0.9000用于折算仓位敞口
    fx_pair         VARCHAR(16) NOT NULL DEFAULT 'USDCNY',          -- 汇率折算货币对标识，默认USDCNY
    top10_holdings  JSONB,                                          -- 季报前十大重仓股权重JSON数组（含symbol/market/weight/name）
    report_quarter  VARCHAR(16),                                    -- 重仓股披露报告期（如2026Q3）
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()              -- 最后更新时间（UTC TIMESTAMPTZ）
);

-- 用户投资持仓汇总表：按用户、资金账户与标的聚合当前份额、加权成本与累计盈亏
CREATE TABLE positions (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),     -- 持仓记录主键UUID
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    account_id      UUID NOT NULL REFERENCES accounts(id),          -- 托管资金账户ID，外键关联accounts.id
    asset_id        UUID NOT NULL REFERENCES assets(id),            -- 持仓标的ID，外键关联assets.id
    quantity        NUMERIC(24, 10) NOT NULL DEFAULT 0,             -- 当前持仓份额或数量NUMERIC(24,10)
    avg_cost        NUMERIC(24, 10) NOT NULL DEFAULT 0,             -- 标的币种加权持仓均价NUMERIC(24,10)，含手续费
    avg_cost_fx     NUMERIC(18, 8) NOT NULL DEFAULT 1,              -- 建仓加权汇率NUMERIC(18,8)，用于拆算汇率损益
    realized_pnl    NUMERIC(18, 2) NOT NULL DEFAULT 0,              -- 累计已实现盈亏NUMERIC(18,2)，标的币种计价
    dividend_total  NUMERIC(18, 2) NOT NULL DEFAULT 0,              -- 累计现金分红NUMERIC(18,2)，标的币种计价
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),             -- 最后重放或同步更新时间（UTC TIMESTAMPTZ）
    UNIQUE (user_id, account_id, asset_id)
);
CREATE INDEX idx_positions_user_active ON positions(user_id) WHERE quantity > 0;

-- 投资交易事件流水表：记录建档、买卖、分红、红利再投、拆合股、空投与校准等事件
CREATE TABLE investment_transactions (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),     -- 投资事件主键UUID
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    account_id      UUID NOT NULL REFERENCES accounts(id),          -- 资金账户ID，外键关联accounts.id
    asset_id        UUID NOT NULL REFERENCES assets(id),            -- 关联投资标的ID，外键关联assets.id
    event_type      VARCHAR(24) NOT NULL,                           -- 事件类型：INITIAL/BUY/SELL/DIVIDEND_CASH/DIVIDEND_REINVEST/SPLIT/AIRDROP/ADJUST
    quantity_delta  NUMERIC(24, 10) NOT NULL DEFAULT 0,             -- 份额变动量NUMERIC(24,10)，买入为正、卖出为负
    unit_price      NUMERIC(24, 10) NOT NULL DEFAULT 0,             -- 成交单价或净值NUMERIC(24,10)，标的币种计价
    fee             NUMERIC(18, 4) NOT NULL DEFAULT 0,              -- 交易手续费或税费NUMERIC(18,4)，标的币种计价
    currency        VARCHAR(10) NOT NULL,                           -- 事件成交计价币种代码
    fx_rate_used    NUMERIC(18, 8) NOT NULL DEFAULT 1,              -- 交易当日对主币种汇率NUMERIC(18,8)
    linked_tx_id    UUID REFERENCES transactions(id) ON DELETE SET NULL, -- 关联日常资金流水ID，外键关联transactions.id（删流水置空）
    occurred_at     TIMESTAMPTZ NOT NULL,                           -- 事件发生时间（UTC TIMESTAMPTZ），持仓按此字段升序重放
    note            TEXT,                                           -- 交易备注或校准说明
    idempotency_key VARCHAR(128),                                   -- 客户端幂等写入键，同用户下唯一
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),             -- 创建时间（UTC TIMESTAMPTZ）
    UNIQUE (user_id, idempotency_key)
);
CREATE INDEX idx_inv_tx_user_asset_time ON investment_transactions(user_id, asset_id, occurred_at DESC);
```

---

## 4. 行情、汇率与时序快照域

```sql
-- 跨市场实时行情持久化缓存表：缓存最新行情与QDII估值供离线秒开与弱网兜底
CREATE TABLE market_quote_cache (
    asset_class      VARCHAR(24) NOT NULL,                          -- 资产类别（联合主键）：CN_STOCK/HK_STOCK/US_STOCK/CN_FUND/CN_QDII/CRYPTO
    symbol           VARCHAR(64) NOT NULL,                          -- 标准化标的代码（联合主键，含活跃持仓与QDII成分股）
    name             VARCHAR(128) NOT NULL DEFAULT '',              -- 标的简称缓存
    currency         VARCHAR(10) NOT NULL DEFAULT 'CNY',            -- 行情报价币种代码，默认CNY
    price            NUMERIC(24, 10) NOT NULL,                      -- 最新价或估算净值NUMERIC(24,10)
    prev_close       NUMERIC(24, 10),                               -- 昨收价或前一日单位净值NUMERIC(24,10)
    change_amount    NUMERIC(24, 10),                               -- 较昨收涨跌额NUMERIC(24,10)
    change_pct       NUMERIC(10, 4),                                -- 较昨收涨跌幅百分比NUMERIC(10,4)
    is_estimated     BOOLEAN NOT NULL DEFAULT FALSE,                -- 是否为盘中估算值（基金或QDII估值标TRUE）
    source           VARCHAR(64) NOT NULL DEFAULT '',               -- 行情数据源标识（如eastmoney/yahoo/binance等）
    market_status    VARCHAR(16) NOT NULL DEFAULT 'unknown',        -- 市场状态标识（如open/closed/pre_market/unknown）
    valuation_tier   VARCHAR(32),                                   -- QDII估值分级标识（如tier1代理/tier2重仓/tier3官方净值）
    valuation_detail VARCHAR(255),                                  -- 估值来源或口径补充说明文案
    nav_date         DATE,                                          -- 基金官方净值对应日期
    trade_date       DATE,                                          -- 行情报价所属实际交易日
    as_of            TIMESTAMPTZ NOT NULL DEFAULT NOW(),            -- 行情源原始报价时间戳（UTC TIMESTAMPTZ）
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),            -- 缓存记录最后写入时间（UTC TIMESTAMPTZ）
    PRIMARY KEY (asset_class, symbol)
);
CREATE INDEX idx_quote_cache_updated_at ON market_quote_cache(updated_at DESC);

-- 标的每日收盘价与净值历史表：按实际交易日存储官方收盘价、基金净值或盘中估算价
CREATE TABLE asset_prices_daily (
    asset_id        UUID NOT NULL REFERENCES assets(id) ON DELETE CASCADE, -- 投资标的ID（联合主键兼外键，关联assets.id并级联删除）
    trade_date      DATE NOT NULL,                                  -- 价格所属实际交易日（联合主键）
    close_price     NUMERIC(24, 10) NOT NULL,                       -- 当日收盘价或单位净值NUMERIC(24,10)
    prev_close      NUMERIC(24, 10),                                -- 前一交易日收盘价或净值NUMERIC(24,10)
    is_estimated    BOOLEAN NOT NULL DEFAULT FALSE,                 -- 是否为估算值（QDII盘中估值TRUE，官方净值回补后改FALSE）
    source          VARCHAR(32) NOT NULL,                           -- 收盘价或净值数据来源标识
    fetched_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),             -- 抓取入库时间（UTC TIMESTAMPTZ）
    PRIMARY KEY (asset_id, trade_date)
);
CREATE INDEX idx_prices_estimated ON asset_prices_daily(trade_date) WHERE is_estimated = TRUE;

-- 每日外汇汇率历史表：按日冻结货币对汇率用于实时估值与历史快照折算
CREATE TABLE fx_rates_daily (
    base_currency   VARCHAR(10) NOT NULL,                           -- 基准币种代码（联合主键，如USD）
    quote_currency  VARCHAR(10) NOT NULL,                           -- 目标计价币种代码（联合主键，如CNY）
    rate_date       DATE NOT NULL,                                  -- 汇率所属日期（联合主键）
    rate            NUMERIC(18, 8) NOT NULL,                        -- 当日折算汇率NUMERIC(18,8)
    source          VARCHAR(32) NOT NULL,                           -- 汇率数据源标识
    fetched_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),             -- 抓取入库时间（UTC TIMESTAMPTZ）
    PRIMARY KEY (base_currency, quote_currency, rate_date)
);

-- 资产净值时序快照表：按小时与用户主时区日切记录总资产、负债、盈亏及资产拆分明细
CREATE TABLE net_worth_snapshots (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),     -- 快照记录主键UUID
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    granularity     VARCHAR(12) NOT NULL CHECK (granularity IN ('hourly', 'daily')), -- 快照粒度：hourly小时/daily日级
    snapshot_at     TIMESTAMPTZ NOT NULL,                           -- 快照UTC时间戳（daily对应用户主时区当日00:00）
    snapshot_date   DATE NOT NULL,                                  -- 快照所属用户主时区本地日期
    base_currency   VARCHAR(10) NOT NULL,                           -- 快照折算主币种代码
    cash_total      NUMERIC(18, 2) NOT NULL,                        -- 现金与储蓄资产总额NUMERIC(18,2)
    liability_total NUMERIC(18, 2) NOT NULL,                        -- 信用卡等负债总额NUMERIC(18,2)，按正数存储
    invest_total    NUMERIC(18, 2) NOT NULL,                        -- 投资资产总额NUMERIC(18,2)
    net_worth       NUMERIC(18, 2) NOT NULL,                        -- 净资产NUMERIC(18,2)，等于cash_total+invest_total-liability_total
    daily_pnl       NUMERIC(18, 2) NOT NULL DEFAULT 0,              -- 剔除净入金出金后的当日投资盈亏NUMERIC(18,2)
    daily_expense   NUMERIC(18, 2) NOT NULL DEFAULT 0,              -- 当日日常消费支出合计NUMERIC(18,2)
    has_estimated   BOOLEAN NOT NULL DEFAULT FALSE,                 -- 是否包含未落定基金或QDII盘中估算价
    breakdown       JSONB NOT NULL,                                 -- 按资产大类与市场拆分的快照明细JSON（冻结当日汇率）
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),             -- 创建时间（UTC TIMESTAMPTZ）
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),             -- 最后重算更新时间（UTC TIMESTAMPTZ）
    UNIQUE (user_id, granularity, snapshot_at)
);
CREATE INDEX idx_nw_user_daily ON net_worth_snapshots(user_id, snapshot_date DESC) WHERE granularity = 'daily';
```

---

## 5. 交易所只读同步与合约域

```sql
-- 交易所只读API连接与账户快照表：存储加密API凭证、同步配置与最新权益保证金概览
CREATE TABLE exchange_connections (
    id                           UUID PRIMARY KEY DEFAULT gen_random_uuid(), -- 交易所连接主键UUID
    user_id                      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    exchange                     VARCHAR(32) NOT NULL DEFAULT 'binance',     -- 交易所标识，当前默认binance
    label                        VARCHAR(100) NOT NULL DEFAULT '币安主账户',  -- 连接自定义备注名称，同用户同交易所下唯一
    account_mode                 VARCHAR(24) NOT NULL DEFAULT 'portfolio_margin'
                                     CHECK (account_mode IN ('portfolio_margin', 'classic')), -- 账户模式：portfolio_margin统一保证金/classic经典模式
    api_key_enc                  TEXT NOT NULL,                              -- 只读API Key密文（AES-GCM加密）
    api_secret_enc               TEXT NOT NULL,                              -- 只读API Secret密文（AES-GCM加密）
    spot_account_id              UUID NOT NULL REFERENCES accounts(id),      -- 绑定的交易所资金账户ID，外键关联accounts.id
    proxy_url                    VARCHAR(512),                               -- 可选HTTP/SOCKS代理地址
    sync_spot                    BOOLEAN NOT NULL DEFAULT TRUE,              -- 是否同步现货钱包余额
    sync_earn                    BOOLEAN NOT NULL DEFAULT TRUE,              -- 是否同步理财赚币资产（去重LD*凭证）
    sync_funding                 BOOLEAN NOT NULL DEFAULT TRUE,              -- 是否同步资金账户余额
    sync_futures_um              BOOLEAN NOT NULL DEFAULT TRUE,              -- 是否同步U本位合约（UM）仓位与流水
    sync_futures_cm              BOOLEAN NOT NULL DEFAULT TRUE,              -- 是否同步币本位合约（CM）仓位与流水
    auto_sync_enabled            BOOLEAN NOT NULL DEFAULT TRUE,              -- 是否允许后台调度自动同步
    dust_threshold_usd           NUMERIC(18, 2) NOT NULL DEFAULT 1.00,       -- 小额碎币过滤阈值NUMERIC(18,2)，单位USD
    actual_equity_usd            NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 统一账户实际权益NUMERIC(18,2)，单位USD
    account_equity_usd           NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 账户调整后权益NUMERIC(18,2)，单位USD
    uni_mmr                      NUMERIC(18, 6),                             -- 统一账户维持保证金率uniMMR，NUMERIC(18,6)
    account_status               VARCHAR(32),                                -- 交易所返回的账户风险状态标识
    account_initial_margin_usd   NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 账户总初始保证金占用NUMERIC(18,2)，单位USD
    account_maint_margin_usd     NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 账户总维持保证金占用NUMERIC(18,2)，单位USD
    futures_unrealized_usd       NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 合约未实现盈亏汇总NUMERIC(18,2)，单位USD
    futures_realized_24h_usd     NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 近24小时合约已实现盈亏NUMERIC(18,2)，单位USD
    futures_funding_24h_usd      NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 近24小时合约资金费用NUMERIC(18,2)，单位USD
    futures_commission_24h_usd   NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 近24小时合约手续费NUMERIC(18,2)，单位USD
    collateral_balances          JSONB NOT NULL DEFAULT '[]'::jsonb,         -- 统一账户抵押品及各子钱包余额明细JSON数组
    wallet_summary               JSONB NOT NULL DEFAULT '{}'::jsonb,         -- 现货/理财/资金/合约各钱包汇总金额JSON
    api_permissions              JSONB,                                      -- 交易所API权限与安全检查结果JSON
    last_synced_at               TIMESTAMPTZ,                                -- 最近一次同步完成时间（UTC TIMESTAMPTZ）
    last_sync_status             VARCHAR(16) NOT NULL DEFAULT 'never',       -- 最近同步状态：never未同步/ok成功/partial部分成功/error失败
    last_sync_error              TEXT,                                       -- 最近同步失败或局部告警摘要
    created_at                   TIMESTAMPTZ NOT NULL DEFAULT NOW(),         -- 创建时间（UTC TIMESTAMPTZ）
    updated_at                   TIMESTAMPTZ NOT NULL DEFAULT NOW(),         -- 最后更新时间（UTC TIMESTAMPTZ）
    UNIQUE (user_id, exchange, label)
);
CREATE INDEX idx_exchange_conn_user ON exchange_connections(user_id);

-- 交易所合约当前持仓表：记录UM/CM合约多空仓位、杠杆、强平价与保证金占用明细
CREATE TABLE exchange_futures_positions (
    id                            UUID PRIMARY KEY DEFAULT gen_random_uuid(), -- 合约持仓主键UUID
    connection_id                 UUID NOT NULL REFERENCES exchange_connections(id) ON DELETE CASCADE, -- 所属交易所连接ID，外键关联exchange_connections.id（级联删除）
    user_id                       UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    market_type                   VARCHAR(16) NOT NULL,                       -- 合约市场类型：UM为U本位/CM为币本位
    symbol                        VARCHAR(64) NOT NULL,                       -- 合约交易对代码（如BTCUSDT/BTCUSD_PERP）
    position_side                 VARCHAR(16) NOT NULL,                       -- 持仓方向：LONG多/SHORT空/BOTH单向净仓
    position_amt                  NUMERIC(24, 10) NOT NULL,                   -- 持仓数量NUMERIC(24,10)，空头可为负
    entry_price                   NUMERIC(24, 10) NOT NULL,                   -- 开仓均价NUMERIC(24,10)
    mark_price                    NUMERIC(24, 10) NOT NULL,                   -- 最新标记价格NUMERIC(24,10)
    liquidation_price             NUMERIC(24, 10),                            -- 预估强平价格NUMERIC(24,10)
    leverage                      INT NOT NULL DEFAULT 1,                     -- 当前杠杆倍数
    margin_type                   VARCHAR(16) NOT NULL DEFAULT 'cross',       -- 保证金模式：cross全仓/isolated逐仓
    notional_usd                  NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 仓位名义价值NUMERIC(18,2)，单位USD
    unrealized_pnl_usd            NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 仓位未实现盈亏NUMERIC(18,2)，单位USD
    initial_margin_usd            NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 仓位初始保证金占用NUMERIC(18,2)，单位USD
    maint_margin_usd              NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 仓位维持保证金占用NUMERIC(18,2)，单位USD
    break_even_price              NUMERIC(24, 10),                            -- 盈亏平衡价格NUMERIC(24,10)
    open_order_initial_margin_usd NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 当前挂单占用的初始保证金NUMERIC(18,2)，单位USD
    bid_notional_usd              NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 未成交委买挂单名义价值NUMERIC(18,2)，单位USD
    ask_notional_usd              NUMERIC(18, 2) NOT NULL DEFAULT 0,          -- 未成交委卖挂单名义价值NUMERIC(18,2)，单位USD
    position_updated_at           TIMESTAMPTZ,                                -- 交易所侧仓位最后变更时间（UTC TIMESTAMPTZ）
    margin_asset                  VARCHAR(16) NOT NULL DEFAULT 'USDT',        -- 保证金计价币种代码，默认USDT
    updated_at                    TIMESTAMPTZ NOT NULL DEFAULT NOW(),         -- 本地记录最后同步时间（UTC TIMESTAMPTZ）
    UNIQUE (connection_id, market_type, symbol, position_side)
);
CREATE INDEX idx_ex_fut_pos_user ON exchange_futures_positions(user_id);

-- 交易所合约历史成交明细表：持久化逐笔开平仓成交价、数量、已实现盈亏与手续费
CREATE TABLE exchange_futures_trades (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),             -- 成交记录主键UUID
    connection_id     UUID NOT NULL REFERENCES exchange_connections(id) ON DELETE CASCADE, -- 所属交易所连接ID，外键关联exchange_connections.id（级联删除）
    user_id           UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,   -- 所属用户ID，外键关联users.id（级联删除）
    market_type       VARCHAR(16) NOT NULL,                                   -- 合约市场类型：UM为U本位/CM为币本位
    symbol            VARCHAR(64) NOT NULL,                                   -- 合约交易对代码
    trade_id          BIGINT NOT NULL,                                        -- 交易所逐笔成交ID，用于去重唯一键
    order_id          BIGINT,                                                 -- 交易所关联委托订单ID
    side              VARCHAR(16) NOT NULL,                                   -- 成交买卖方向：BUY买入/SELL卖出
    position_side     VARCHAR(16) NOT NULL,                                   -- 持仓方向：LONG多/SHORT空/BOTH单向净仓
    price             NUMERIC(24, 10) NOT NULL,                               -- 成交价格NUMERIC(24,10)
    qty               NUMERIC(24, 10) NOT NULL,                               -- 成交数量NUMERIC(24,10)
    quote_qty_usd     NUMERIC(18, 2) NOT NULL DEFAULT 0,                      -- 成交金额折算USD，NUMERIC(18,2)
    realized_pnl_usd  NUMERIC(18, 2) NOT NULL DEFAULT 0,                      -- 该笔平仓已实现盈亏NUMERIC(18,2)，单位USD
    commission        NUMERIC(24, 10) NOT NULL DEFAULT 0,                     -- 手续费原始币种数量NUMERIC(24,10)
    commission_asset  VARCHAR(16) NOT NULL DEFAULT 'USDT',                    -- 手续费扣除币种代码，默认USDT
    commission_usd    NUMERIC(18, 2) NOT NULL DEFAULT 0,                      -- 手续费折算USD，NUMERIC(18,2)
    is_maker          BOOLEAN NOT NULL DEFAULT FALSE,                         -- 是否为挂单成交（TRUE为Maker，FALSE为Taker）
    traded_at         TIMESTAMPTZ NOT NULL,                                   -- 成交发生时间（UTC TIMESTAMPTZ）
    UNIQUE (connection_id, market_type, symbol, trade_id)
);
CREATE INDEX idx_ex_fut_trade_user_time ON exchange_futures_trades(user_id, traded_at DESC);
CREATE INDEX idx_ex_fut_trade_conn_sym ON exchange_futures_trades(connection_id, symbol, traded_at DESC);

-- 交易所合约资金流水与费用明细表：持久化已实现盈亏、资金费率、手续费及划转等损益流水
CREATE TABLE exchange_futures_incomes (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),               -- 资金流水主键UUID
    connection_id   UUID NOT NULL REFERENCES exchange_connections(id) ON DELETE CASCADE, -- 所属交易所连接ID，外键关联exchange_connections.id（级联删除）
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,     -- 所属用户ID，外键关联users.id（级联删除）
    market_type     VARCHAR(16) NOT NULL,                                     -- 合约市场类型：UM为U本位/CM为币本位
    symbol          VARCHAR(64) NOT NULL DEFAULT '',                          -- 关联合约交易对代码，账户级流水可为空串
    income_type     VARCHAR(32) NOT NULL,                                     -- 流水类型：REALIZED_PNL/FUNDING_FEE/COMMISSION/TRANSFER等
    income          NUMERIC(24, 10) NOT NULL,                                 -- 原始币种收支变动金额NUMERIC(24,10)
    asset           VARCHAR(16) NOT NULL DEFAULT 'USDT',                      -- 流水结算币种代码，默认USDT
    income_usd      NUMERIC(18, 2) NOT NULL DEFAULT 0,                        -- 折算USD金额NUMERIC(18,2)
    tran_id         VARCHAR(64) NOT NULL,                                     -- 交易所资金流水ID，参与联合唯一去重
    trade_id        VARCHAR(64),                                              -- 关联成交ID（如有）
    info            VARCHAR(128),                                             -- 交易所附加说明字段
    occurred_at     TIMESTAMPTZ NOT NULL,                                     -- 流水入账发生时间（UTC TIMESTAMPTZ）
    UNIQUE (connection_id, market_type, tran_id, income_type, asset)
);
CREATE INDEX idx_ex_fut_inc_user_time ON exchange_futures_incomes(user_id, occurred_at DESC);

-- 交易所每日权益与合约盈亏快照表：按日汇总实际权益、已实现/未实现盈亏、资金费与手续费
CREATE TABLE exchange_daily_pnl (
    connection_id       UUID NOT NULL REFERENCES exchange_connections(id) ON DELETE CASCADE, -- 所属交易所连接ID（联合主键兼外键，级联删除）
    trade_date          DATE NOT NULL,                                        -- 统计交易日期（联合主键）
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE, -- 所属用户ID，外键关联users.id（级联删除）
    actual_equity_usd   NUMERIC(18, 2) NOT NULL DEFAULT 0,                    -- 当日账户实际权益NUMERIC(18,2)，单位USD
    unrealized_pnl_usd  NUMERIC(18, 2) NOT NULL DEFAULT 0,                    -- 当日合约未实现盈亏NUMERIC(18,2)，单位USD
    realized_pnl_usd    NUMERIC(18, 2) NOT NULL DEFAULT 0,                    -- 当日合约已实现盈亏NUMERIC(18,2)，单位USD
    funding_fee_usd     NUMERIC(18, 2) NOT NULL DEFAULT 0,                    -- 当日资金费用净额NUMERIC(18,2)，单位USD
    commission_usd      NUMERIC(18, 2) NOT NULL DEFAULT 0,                    -- 当日合约手续费NUMERIC(18,2)，单位USD
    daily_pnl_usd       NUMERIC(18, 2) NOT NULL DEFAULT 0,                    -- 当日综合净盈亏NUMERIC(18,2)，已剔除划转影响，单位USD
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),                   -- 最后更新时间（UTC TIMESTAMPTZ）
    PRIMARY KEY (connection_id, trade_date)
);
CREATE INDEX idx_ex_daily_pnl_user_date ON exchange_daily_pnl(user_id, trade_date DESC);
```

---

## 6. 系统日志与诊断域

```sql
-- 系统日志与诊断事件表：持久化服务端异常堆栈、定时任务台账、安全运维审计、外部依赖降级与客户端上报诊断事件
CREATE TABLE system_logs (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),         -- 系统日志主键UUID
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),                 -- 日志产生时间（UTC TIMESTAMPTZ）
    level       VARCHAR(16) NOT NULL,                               -- 日志级别：DEBUG/INFO/WARNING/ERROR/CRITICAL
    source      VARCHAR(16) NOT NULL,                               -- 日志来源端：backend后端/scheduler定时任务/web网页端/mobile移动端
    category    VARCHAR(32) NOT NULL,                               -- 日志业务分类：http/exception/job/security/market/exchange/ai/backup/client
    logger_name VARCHAR(128) NOT NULL DEFAULT '',                   -- 产生日志的模块或记录器名称
    request_id  VARCHAR(64),                                        -- 关联HTTP全链路追踪ID，用于串联前后端现场
    user_id     UUID REFERENCES users(id) ON DELETE SET NULL,       -- 关联触发用户ID，外键关联users.id（删除时置空）
    message     TEXT NOT NULL,                                      -- 脱敏后的日志摘要正文
    context     JSONB NOT NULL DEFAULT '{}'::jsonb,                 -- 脱敏后的结构化上下文JSON（路径、状态码、耗时毫秒、任务条数、客户端版本等）
    traceback   TEXT                                                -- 脱敏后的异常堆栈或错误详情，仅异常时写入
);
CREATE INDEX idx_system_logs_created_at ON system_logs(created_at DESC);
CREATE INDEX idx_system_logs_level_created ON system_logs(level, created_at DESC);
CREATE INDEX idx_system_logs_source_cat_created ON system_logs(source, category, created_at DESC);
CREATE INDEX idx_system_logs_request_id ON system_logs(request_id);
```

---

## 7. 数据一致性约束

1. **余额原子维护**：每次新增、编辑或删除 `transactions` 记录，必须在同一个数据库事务内同步增减 `accounts.current_balance`（并加 `SELECT ... FOR UPDATE` 行锁）。
2. **持仓重放可校验**：`positions` 表为当前持仓加速视图；任意修改历史 `investment_transactions` 时，后端按 `occurred_at ASC` 顺序重放该 `(user_id, account_id, asset_id)` 的全部事件，重新计算精确的 `quantity`、`avg_cost`、`avg_cost_fx`、`realized_pnl` 与 `dividend_total`，杜绝账实不符。
3. **跨币种历史冻结**：`net_worth_snapshots.breakdown` 必须记录当日使用的汇率快照，后续用户切换汇率或新日期产生汇率波动时，绝不回溯改写已有历史快照的汇率。
