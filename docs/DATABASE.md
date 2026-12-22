# OneLedger 数据库设计 (PostgreSQL 16)

> 精度约定：
> - 法币金额统一使用 `NUMERIC(18, 2)`
> - 持仓份额、单价、加密货币价格统一使用 `NUMERIC(24, 10)`
> - 外汇汇率统一使用 `NUMERIC(18, 8)`
> - 所有时间戳统一使用 `TIMESTAMPTZ`（UTC 存储，按用户 `timezone` 展示与日切）

---

## 1. 用户与安全配置

```sql
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE users (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email           VARCHAR(255) UNIQUE NOT NULL,
    password_hash   TEXT NOT NULL,                      -- Argon2id
    totp_secret_enc TEXT,                               -- AES-GCM 加密
    totp_enabled    BOOLEAN NOT NULL DEFAULT FALSE,
    base_currency   VARCHAR(10) NOT NULL DEFAULT 'CNY', -- 默认主币种
    timezone        VARCHAR(64) NOT NULL DEFAULT 'Asia/Shanghai',
    ai_config_enc   JSONB,                              -- {base_url, api_key_enc, text_model, vision_model}
    ui_preferences  JSONB NOT NULL DEFAULT '{"theme":"linear","color_mode":"dark","pnl_color_scheme":"cn","market_refresh_mode":"auto"}'::jsonb, -- 主题/明暗/涨跌色/行情刷新模式偏好
    shortcut_token_hash TEXT,                           -- 快捷记账 Webhook 专用 Token SHA-256
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE refresh_tokens (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash      VARCHAR(64) UNIQUE NOT NULL,
    expires_at      TIMESTAMPTZ NOT NULL,
    revoked_at      TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

---

## 2. 统一账户与消费记账域

```sql
CREATE TABLE accounts (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name            VARCHAR(100) NOT NULL,
    -- cash | bank | alipay | wechat | credit_card | brokerage_cash | exchange_cash
    account_type    VARCHAR(32) NOT NULL,
    currency        VARCHAR(10) NOT NULL DEFAULT 'CNY',
    initial_balance NUMERIC(18, 2) NOT NULL DEFAULT 0,  -- 信用卡欠款记负数
    current_balance NUMERIC(18, 2) NOT NULL DEFAULT 0,  -- 事务原子维护
    credit_limit    NUMERIC(18, 2),                     -- 仅 credit_card 使用
    is_archived     BOOLEAN NOT NULL DEFAULT FALSE,
    sort_order      INT NOT NULL DEFAULT 0,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_accounts_user ON accounts(user_id) WHERE NOT is_archived;

CREATE TABLE categories (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    parent_id       UUID REFERENCES categories(id) ON DELETE SET NULL,
    name            VARCHAR(64) NOT NULL,
    flow_type       VARCHAR(16) NOT NULL CHECK (flow_type IN ('expense', 'income')),
    icon            VARCHAR(64),
    sort_order      INT NOT NULL DEFAULT 0,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_categories_user_flow ON categories(user_id, flow_type, parent_id);

CREATE TABLE transactions (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    tx_type         VARCHAR(16) NOT NULL CHECK (tx_type IN ('expense', 'income', 'transfer')),
    account_id      UUID NOT NULL REFERENCES accounts(id),
    to_account_id   UUID REFERENCES accounts(id),       -- 仅 transfer 非空
    category_id     UUID REFERENCES categories(id),
    amount          NUMERIC(18, 2) NOT NULL CHECK (amount > 0),
    currency        VARCHAR(10) NOT NULL,
    to_amount       NUMERIC(18, 2),                     -- 跨币种转账目标入账金额
    fx_rate_used    NUMERIC(18, 8),
    occurred_at     TIMESTAMPTZ NOT NULL,
    note            TEXT,
    tags            TEXT[] NOT NULL DEFAULT '{}',
    -- manual | shortcut | csv_alipay | csv_wechat | ai_text | ai_image | recurring | investment_link
    source          VARCHAR(32) NOT NULL DEFAULT 'manual',
    dedup_hash      VARCHAR(64),                        -- CSV 导入去重指纹
    idempotency_key VARCHAR(128),                       -- 幂等写入键（含二期离线同步）
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, dedup_hash),
    UNIQUE (user_id, idempotency_key)
);
CREATE INDEX idx_tx_user_time ON transactions(user_id, occurred_at DESC);
CREATE INDEX idx_tx_user_account ON transactions(user_id, account_id, occurred_at DESC);
CREATE INDEX idx_tx_user_category ON transactions(user_id, category_id, occurred_at DESC);

CREATE TABLE budgets (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    category_id     UUID REFERENCES categories(id) ON DELETE CASCADE, -- NULL 代表月度总预算
    year_month      CHAR(7) NOT NULL,                                 -- YYYY-MM
    amount_limit    NUMERIC(18, 2) NOT NULL CHECK (amount_limit > 0),
    currency        VARCHAR(10) NOT NULL DEFAULT 'CNY',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE UNIQUE INDEX uq_budgets_user_cat_month
    ON budgets(user_id, COALESCE(category_id, '00000000-0000-0000-0000-000000000000'::uuid), year_month);

CREATE TABLE recurring_rules (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name            VARCHAR(100) NOT NULL,
    tx_type         VARCHAR(16) NOT NULL CHECK (tx_type IN ('expense', 'income', 'transfer')),
    account_id      UUID NOT NULL REFERENCES accounts(id),
    to_account_id   UUID REFERENCES accounts(id),
    category_id     UUID REFERENCES categories(id),
    amount          NUMERIC(18, 2) NOT NULL CHECK (amount > 0),
    currency        VARCHAR(10) NOT NULL,
    cron_expr       VARCHAR(64) NOT NULL,               -- 标准 Cron 表达式
    next_run_at     TIMESTAMPTZ NOT NULL,
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

---

## 3. 投资标的、QDII 估值配置与持仓域

```sql
CREATE TABLE assets (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    -- CN_STOCK | HK_STOCK | US_STOCK | CN_FUND | CN_QDII | CRYPTO
    asset_class     VARCHAR(24) NOT NULL,
    symbol          VARCHAR(64) NOT NULL,               -- 标准化代码，如 600519.SH / AAPL / 00700.HK / 270042 / BTCUSDT
    name            VARCHAR(128) NOT NULL,
    currency        VARCHAR(10) NOT NULL,               -- CNY | HKD | USD | USDT
    exchange        VARCHAR(32),
    metadata        JSONB NOT NULL DEFAULT '{}',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (asset_class, symbol)
);

CREATE TABLE qdii_valuation_config (
    asset_id        UUID PRIMARY KEY REFERENCES assets(id) ON DELETE CASCADE,
    mode            VARCHAR(24) NOT NULL DEFAULT 'auto' CHECK (mode IN ('auto', 'proxy_index', 'top10_holdings')),
    proxy_symbol    VARCHAR(64),                        -- 如 QQQ / ^NDX / NQ=F / SPY / HSTECH
    proxy_market    VARCHAR(24),                        -- US_STOCK | HK_STOCK | INDEX
    equity_ratio    NUMERIC(6, 4) NOT NULL DEFAULT 0.9000,
    fx_pair         VARCHAR(16) NOT NULL DEFAULT 'USDCNY',
    top10_holdings  JSONB,                              -- [{"symbol":"NVDA","market":"US_STOCK","weight":0.095}]
    report_quarter  VARCHAR(16),                        -- 如 2026Q3
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE positions (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    account_id      UUID NOT NULL REFERENCES accounts(id),
    asset_id        UUID NOT NULL REFERENCES assets(id),
    quantity        NUMERIC(24, 10) NOT NULL DEFAULT 0,
    avg_cost        NUMERIC(24, 10) NOT NULL DEFAULT 0, -- 标的币种下的加权均价（含手续费）
    avg_cost_fx     NUMERIC(18, 8) NOT NULL DEFAULT 1,  -- 建仓加权汇率（拆算汇率损益）
    realized_pnl    NUMERIC(18, 2) NOT NULL DEFAULT 0,  -- 累计已实现盈亏（标的币种）
    dividend_total  NUMERIC(18, 2) NOT NULL DEFAULT 0,  -- 累计现金分红（标的币种）
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, account_id, asset_id)
);
CREATE INDEX idx_positions_user_active ON positions(user_id) WHERE quantity > 0;

CREATE TABLE investment_transactions (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    account_id      UUID NOT NULL REFERENCES accounts(id),
    asset_id        UUID NOT NULL REFERENCES assets(id),
    -- INITIAL | BUY | SELL | DIVIDEND_CASH | DIVIDEND_REINVEST | SPLIT | AIRDROP | ADJUST
    event_type      VARCHAR(24) NOT NULL,
    quantity_delta  NUMERIC(24, 10) NOT NULL DEFAULT 0,
    unit_price      NUMERIC(24, 10) NOT NULL DEFAULT 0,
    fee             NUMERIC(18, 4) NOT NULL DEFAULT 0,
    currency        VARCHAR(10) NOT NULL,
    fx_rate_used    NUMERIC(18, 8) NOT NULL DEFAULT 1,
    linked_tx_id    UUID REFERENCES transactions(id) ON DELETE SET NULL,
    occurred_at     TIMESTAMPTZ NOT NULL,
    note            TEXT,
    idempotency_key VARCHAR(128),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, idempotency_key)
);
CREATE INDEX idx_inv_tx_user_asset_time ON investment_transactions(user_id, asset_id, occurred_at DESC);
```

---

## 4. 行情、汇率与时序快照域

```sql
CREATE TABLE market_quote_cache (
    asset_class      VARCHAR(24) NOT NULL,              -- CN_STOCK | HK_STOCK | US_STOCK | CN_FUND | CN_QDII | CRYPTO
    symbol           VARCHAR(64) NOT NULL,              -- 标准化代码（含活跃持仓与 QDII 成分股）
    name             VARCHAR(128) NOT NULL DEFAULT '',
    currency         VARCHAR(10) NOT NULL DEFAULT 'CNY',
    price            NUMERIC(24, 10) NOT NULL,
    prev_close       NUMERIC(24, 10),
    change_amount    NUMERIC(24, 10),
    change_pct       NUMERIC(10, 4),
    is_estimated     BOOLEAN NOT NULL DEFAULT FALSE,
    source           VARCHAR(64) NOT NULL DEFAULT '',
    market_status    VARCHAR(16) NOT NULL DEFAULT 'unknown',
    valuation_tier   VARCHAR(32),
    valuation_detail VARCHAR(255),
    nav_date         DATE,
    trade_date       DATE,
    as_of            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (asset_class, symbol)
);
CREATE INDEX idx_quote_cache_updated_at ON market_quote_cache(updated_at DESC);

CREATE TABLE asset_prices_daily (
    asset_id        UUID NOT NULL REFERENCES assets(id) ON DELETE CASCADE,
    trade_date      DATE NOT NULL,                      -- 价格所属实际交易日
    close_price     NUMERIC(24, 10) NOT NULL,
    prev_close      NUMERIC(24, 10),
    is_estimated    BOOLEAN NOT NULL DEFAULT FALSE,     -- QDII 盘中估值标 TRUE，官方净值回补后改 FALSE
    source          VARCHAR(32) NOT NULL,
    fetched_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (asset_id, trade_date)
);
CREATE INDEX idx_prices_estimated ON asset_prices_daily(trade_date) WHERE is_estimated = TRUE;

CREATE TABLE fx_rates_daily (
    base_currency   VARCHAR(10) NOT NULL,
    quote_currency  VARCHAR(10) NOT NULL,
    rate_date       DATE NOT NULL,
    rate            NUMERIC(18, 8) NOT NULL,
    source          VARCHAR(32) NOT NULL,
    fetched_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (base_currency, quote_currency, rate_date)
);

CREATE TABLE net_worth_snapshots (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    granularity     VARCHAR(12) NOT NULL CHECK (granularity IN ('hourly', 'daily')),
    snapshot_at     TIMESTAMPTZ NOT NULL,               -- daily 为用户主时区当日 00:00 对应的 UTC 时间
    snapshot_date   DATE NOT NULL,
    base_currency   VARCHAR(10) NOT NULL,
    cash_total      NUMERIC(18, 2) NOT NULL,
    liability_total NUMERIC(18, 2) NOT NULL,            -- 信用卡等负债总额（正数存储）
    invest_total    NUMERIC(18, 2) NOT NULL,
    net_worth       NUMERIC(18, 2) NOT NULL,            -- cash_total + invest_total - liability_total
    daily_pnl       NUMERIC(18, 2) NOT NULL DEFAULT 0,  -- 剔除净入金/出金后的当日投资盈亏
    daily_expense   NUMERIC(18, 2) NOT NULL DEFAULT 0,
    has_estimated   BOOLEAN NOT NULL DEFAULT FALSE,     -- 含未落定基金/QDII 估值时为 TRUE
    breakdown       JSONB NOT NULL,                     -- 按资产大类/市场拆分的快照明细（冻结当日汇率）
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, granularity, snapshot_at)
);
CREATE INDEX idx_nw_user_daily ON net_worth_snapshots(user_id, snapshot_date DESC) WHERE granularity = 'daily';
```

---

## 5. 交易所只读同步与合约域

```sql
CREATE TABLE exchange_connections (
    id                           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id                      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    exchange                     VARCHAR(32) NOT NULL DEFAULT 'binance',
    label                        VARCHAR(100) NOT NULL DEFAULT '币安主账户',
    account_mode                 VARCHAR(24) NOT NULL DEFAULT 'portfolio_margin'
                                     CHECK (account_mode IN ('portfolio_margin', 'classic')),
    api_key_enc                  TEXT NOT NULL,          -- AES-GCM 加密
    api_secret_enc               TEXT NOT NULL,          -- AES-GCM 加密
    spot_account_id              UUID NOT NULL REFERENCES accounts(id),
    proxy_url                    VARCHAR(512),
    sync_spot                    BOOLEAN NOT NULL DEFAULT TRUE,
    sync_earn                    BOOLEAN NOT NULL DEFAULT TRUE,
    sync_funding                 BOOLEAN NOT NULL DEFAULT TRUE,
    sync_futures_um              BOOLEAN NOT NULL DEFAULT TRUE,
    sync_futures_cm              BOOLEAN NOT NULL DEFAULT TRUE,
    auto_sync_enabled            BOOLEAN NOT NULL DEFAULT TRUE,
    dust_threshold_usd           NUMERIC(18, 2) NOT NULL DEFAULT 1.00,
    actual_equity_usd            NUMERIC(18, 2) NOT NULL DEFAULT 0,
    account_equity_usd           NUMERIC(18, 2) NOT NULL DEFAULT 0,
    uni_mmr                      NUMERIC(18, 6),
    account_status               VARCHAR(32),
    account_initial_margin_usd   NUMERIC(18, 2) NOT NULL DEFAULT 0,
    account_maint_margin_usd     NUMERIC(18, 2) NOT NULL DEFAULT 0,
    futures_unrealized_usd       NUMERIC(18, 2) NOT NULL DEFAULT 0,
    futures_realized_24h_usd     NUMERIC(18, 2) NOT NULL DEFAULT 0,
    futures_funding_24h_usd      NUMERIC(18, 2) NOT NULL DEFAULT 0,
    futures_commission_24h_usd   NUMERIC(18, 2) NOT NULL DEFAULT 0,
    collateral_balances          JSONB NOT NULL DEFAULT '[]'::jsonb,
    wallet_summary               JSONB NOT NULL DEFAULT '{}'::jsonb,
    api_permissions              JSONB,
    last_synced_at               TIMESTAMPTZ,
    last_sync_status             VARCHAR(16) NOT NULL DEFAULT 'never', -- never | ok | partial | error
    last_sync_error              TEXT,
    created_at                   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at                   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, exchange, label)
);
CREATE INDEX idx_exchange_conn_user ON exchange_connections(user_id);

CREATE TABLE exchange_futures_positions (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    connection_id       UUID NOT NULL REFERENCES exchange_connections(id) ON DELETE CASCADE,
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    market_type         VARCHAR(16) NOT NULL,            -- UM | CM
    symbol              VARCHAR(64) NOT NULL,
    position_side       VARCHAR(16) NOT NULL,            -- LONG | SHORT | BOTH
    position_amt        NUMERIC(24, 10) NOT NULL,
    entry_price         NUMERIC(24, 10) NOT NULL,
    mark_price          NUMERIC(24, 10) NOT NULL,
    liquidation_price   NUMERIC(24, 10),
    leverage            INT NOT NULL DEFAULT 1,
    margin_type         VARCHAR(16) NOT NULL DEFAULT 'cross',
    notional_usd                  NUMERIC(18, 2) NOT NULL DEFAULT 0,
    unrealized_pnl_usd            NUMERIC(18, 2) NOT NULL DEFAULT 0,
    initial_margin_usd            NUMERIC(18, 2) NOT NULL DEFAULT 0,
    maint_margin_usd              NUMERIC(18, 2) NOT NULL DEFAULT 0,
    break_even_price              NUMERIC(24, 10),
    open_order_initial_margin_usd NUMERIC(18, 2) NOT NULL DEFAULT 0,
    bid_notional_usd              NUMERIC(18, 2) NOT NULL DEFAULT 0,
    ask_notional_usd              NUMERIC(18, 2) NOT NULL DEFAULT 0,
    position_updated_at           TIMESTAMPTZ,
    margin_asset                  VARCHAR(16) NOT NULL DEFAULT 'USDT',
    updated_at                    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (connection_id, market_type, symbol, position_side)
);
CREATE INDEX idx_ex_fut_pos_user ON exchange_futures_positions(user_id);

CREATE TABLE exchange_futures_trades (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    connection_id     UUID NOT NULL REFERENCES exchange_connections(id) ON DELETE CASCADE,
    user_id           UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    market_type       VARCHAR(16) NOT NULL,            -- UM | CM
    symbol            VARCHAR(64) NOT NULL,
    trade_id          BIGINT NOT NULL,
    order_id          BIGINT,
    side              VARCHAR(16) NOT NULL,            -- BUY | SELL
    position_side     VARCHAR(16) NOT NULL,            -- LONG | SHORT | BOTH
    price             NUMERIC(24, 10) NOT NULL,
    qty               NUMERIC(24, 10) NOT NULL,
    quote_qty_usd     NUMERIC(18, 2) NOT NULL DEFAULT 0,
    realized_pnl_usd  NUMERIC(18, 2) NOT NULL DEFAULT 0,
    commission        NUMERIC(24, 10) NOT NULL DEFAULT 0,
    commission_asset  VARCHAR(16) NOT NULL DEFAULT 'USDT',
    commission_usd    NUMERIC(18, 2) NOT NULL DEFAULT 0,
    is_maker          BOOLEAN NOT NULL DEFAULT FALSE,
    traded_at         TIMESTAMPTZ NOT NULL,
    UNIQUE (connection_id, market_type, symbol, trade_id)
);
CREATE INDEX idx_ex_fut_trade_user_time ON exchange_futures_trades(user_id, traded_at DESC);
CREATE INDEX idx_ex_fut_trade_conn_sym ON exchange_futures_trades(connection_id, symbol, traded_at DESC);

CREATE TABLE exchange_futures_incomes (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    connection_id   UUID NOT NULL REFERENCES exchange_connections(id) ON DELETE CASCADE,
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    market_type     VARCHAR(16) NOT NULL,              -- UM | CM
    symbol          VARCHAR(64) NOT NULL DEFAULT '',
    income_type     VARCHAR(32) NOT NULL,              -- REALIZED_PNL | FUNDING_FEE | COMMISSION | TRANSFER ...
    income          NUMERIC(24, 10) NOT NULL,
    asset           VARCHAR(16) NOT NULL DEFAULT 'USDT',
    income_usd      NUMERIC(18, 2) NOT NULL DEFAULT 0,
    tran_id         VARCHAR(64) NOT NULL,
    trade_id        VARCHAR(64),
    info            VARCHAR(128),
    occurred_at     TIMESTAMPTZ NOT NULL,
    UNIQUE (connection_id, market_type, tran_id, income_type, asset)
);
CREATE INDEX idx_ex_fut_inc_user_time ON exchange_futures_incomes(user_id, occurred_at DESC);

CREATE TABLE exchange_daily_pnl (
    connection_id       UUID NOT NULL REFERENCES exchange_connections(id) ON DELETE CASCADE,
    trade_date          DATE NOT NULL,
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    actual_equity_usd   NUMERIC(18, 2) NOT NULL DEFAULT 0,
    unrealized_pnl_usd  NUMERIC(18, 2) NOT NULL DEFAULT 0,
    realized_pnl_usd    NUMERIC(18, 2) NOT NULL DEFAULT 0,
    funding_fee_usd     NUMERIC(18, 2) NOT NULL DEFAULT 0,
    commission_usd      NUMERIC(18, 2) NOT NULL DEFAULT 0,
    daily_pnl_usd       NUMERIC(18, 2) NOT NULL DEFAULT 0,
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (connection_id, trade_date)
);
CREATE INDEX idx_ex_daily_pnl_user_date ON exchange_daily_pnl(user_id, trade_date DESC);
```

---

## 6. 数据一致性约束

1. **余额原子维护**：每次新增、编辑或删除 `transactions` 记录，必须在同一个数据库事务内同步增减 `accounts.current_balance`（并加 `SELECT ... FOR UPDATE` 行锁）。
2. **持仓重放可校验**：`positions` 表为当前持仓加速视图；任意修改历史 `investment_transactions` 时，后端按 `occurred_at ASC` 顺序重放该 `(user_id, account_id, asset_id)` 的全部事件，重新计算精确的 `quantity`、`avg_cost`、`avg_cost_fx`、`realized_pnl` 与 `dividend_total`，杜绝账实不符。
3. **跨币种历史冻结**：`net_worth_snapshots.breakdown` 必须记录当日使用的汇率快照，后续用户切换汇率或新日期产生汇率波动时，绝不回溯改写已有历史快照的汇率。
