"""为全部 20 张核心表与字段写入 PostgreSQL 中文 COMMENT 备注。

Revision ID: 0005_chinese_comments
Revises: 0004_exchange_futures_history
Create Date: 2026-12-27
"""

from collections.abc import Sequence

from alembic import op

revision: str = "0005_chinese_comments"
down_revision: str | None = "0004_exchange_futures_history"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

# 20 张核心表中文表级备注（与 SQLAlchemy ORM __table_args__ 完全一致）。
TABLE_COMMENTS: dict[str, str] = {
    "users": "用户表：存储管理员账号、认证密钥、主币种、主时区及界面与AI配置偏好",
    "refresh_tokens": "刷新令牌表：存储Web与移动端长效登录会话令牌哈希、过期与吊销时间",
    "accounts": (
        "资金账户表：统一管理现金、银行卡、支付宝、微信、信用卡、券商及交易所资金账户"
    ),
    "categories": "收支分类表：维护支持两级父子层级的日常支出与收入分类树",
    "transactions": "日常收支与转账流水表：记录消费、收入、跨币种转账及导入去重与幂等凭据",
    "budgets": "月度预算表：按自然月配置全局总预算或指定分类预算上限",
    "recurring_rules": "周期性自动记账规则表：按Cron计划定时自动生成固定收支或转账流水",
    "assets": (
        "投资标的主数据表：维护A股、港股、美股、公募基金、QDII及加密货币标准化代码与"
        "元数据"
    ),
    "qdii_valuation_config": (
        "QDII基金实时估值配置表：配置代理指数/ETF、仓位系数、汇率对与季报前十大重仓股"
    ),
    "positions": "用户投资持仓汇总表：按用户、资金账户与标的聚合当前份额、加权成本与累计盈亏",
    "investment_transactions": (
        "投资交易事件流水表：记录建档、买卖、分红、红利再投、拆合股、空投与校准等事件"
    ),
    "market_quote_cache": (
        "跨市场实时行情持久化缓存表：缓存最新行情与QDII估值供离线秒开与弱网兜底"
    ),
    "asset_prices_daily": (
        "标的每日收盘价与净值历史表：按实际交易日存储官方收盘价、基金净值或盘中估算价"
    ),
    "fx_rates_daily": "每日外汇汇率历史表：按日冻结货币对汇率用于实时估值与历史快照折算",
    "net_worth_snapshots": (
        "资产净值时序快照表：按小时与用户主时区日切记录总资产、负债、盈亏及资产拆分明"
        "细"
    ),
    "exchange_connections": (
        "交易所只读API连接与账户快照表：存储加密API凭证、同步配置与最新权益保证金概览"
    ),
    "exchange_futures_positions": (
        "交易所合约当前持仓表：记录UM/CM合约多空仓位、杠杆、强平价与保证金占用明细"
    ),
    "exchange_daily_pnl": (
        "交易所每日权益与合约盈亏快照表：按日汇总实际权益、已实现/未实现盈亏、资金费"
        "与手续费"
    ),
    "exchange_futures_trades": (
        "交易所合约历史成交明细表：持久化逐笔开平仓成交价、数量、已实现盈亏与手续费"
    ),
    "exchange_futures_incomes": (
        "交易所合约资金流水与费用明细表：持久化已实现盈亏、资金费率、手续费及划转等损"
        "益流水"
    ),
}

# 全部物理列中文备注字典（与 SQLAlchemy ORM mapped_column comment 完全一致）。
COLUMN_COMMENTS: dict[str, dict[str, str]] = {
    "users": {
        "id": "用户主键UUID",
        "email": "登录邮箱，全局唯一",
        "password_hash": "Argon2id密码哈希",
        "totp_secret_enc": "TOTP双因素密钥密文（AES-GCM加密）",
        "totp_enabled": "是否启用TOTP双因素认证",
        "base_currency": "默认汇总主币种代码，默认CNY",
        "timezone": "主时区IANA标识，用于本地展示与日切",
        "ai_config_enc": (
            "AI记账配置JSON（含base_url、AES-GCM加密api_key_enc与文本/视觉模型名）"
        ),
        "ui_preferences": (
            "界面偏好JSON（theme、color_mode、pnl_color_scheme及market_refresh_mode）"
        ),
        "shortcut_token_hash": "快捷记账Webhook专用令牌SHA-256哈希",
        "created_at": "创建时间（UTC TIMESTAMPTZ）",
        "updated_at": "最后更新时间（UTC TIMESTAMPTZ）",
    },
    "refresh_tokens": {
        "id": "刷新令牌主键UUID",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "token_hash": "刷新令牌SHA-256十六进制哈希，全局唯一",
        "expires_at": "令牌过期时间（UTC TIMESTAMPTZ）",
        "revoked_at": "令牌吊销时间（UTC TIMESTAMPTZ），为空表示有效",
        "created_at": "创建时间（UTC TIMESTAMPTZ）",
    },
    "accounts": {
        "id": "资金账户主键UUID",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "name": "账户显示名称",
        "account_type": (
            "账户类型：cash/bank/alipay/wechat/credit_card/brokerage_cash/exchange_ca"
            "sh"
        ),
        "currency": "账户记账币种代码，默认CNY",
        "initial_balance": "期初余额NUMERIC(18,2)，信用卡欠款记负数",
        "current_balance": "当前余额NUMERIC(18,2)，随流水事务加行锁原子维护",
        "credit_limit": "信用额度NUMERIC(18,2)，仅credit_card账户使用",
        "is_archived": "是否已归档，归档后保留历史快照但不计入活跃列表",
        "sort_order": "界面展示排序权重，数值越小越靠前",
        "created_at": "创建时间（UTC TIMESTAMPTZ）",
        "updated_at": "最后更新时间（UTC TIMESTAMPTZ）",
    },
    "categories": {
        "id": "收支分类主键UUID",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "parent_id": "父级分类ID，外键关联categories.id，为空表示一级分类",
        "name": "分类名称",
        "flow_type": "收支方向：expense支出/income收入",
        "icon": "分类图标标识名（如Lucide图标键）",
        "sort_order": "同级分类展示排序权重，数值越小越靠前",
        "created_at": "创建时间（UTC TIMESTAMPTZ）",
    },
    "transactions": {
        "id": "流水主键UUID",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "tx_type": "流水类型：expense支出/income收入/transfer转账",
        "account_id": "源资金账户ID，外键关联accounts.id",
        "to_account_id": "转入目标账户ID，外键关联accounts.id，仅transfer非空",
        "category_id": "收支分类ID，外键关联categories.id，转账可为空",
        "amount": "源账户流水金额NUMERIC(18,2)，恒大于0",
        "currency": "源账户流水币种代码",
        "to_amount": "跨币种转账目标入账金额NUMERIC(18,2)",
        "fx_rate_used": "跨币种转账实际折算汇率NUMERIC(18,8)",
        "occurred_at": "交易实际发生时间（UTC TIMESTAMPTZ）",
        "note": "备注或商户摘要说明",
        "tags": "自定义标签字符串数组",
        "source": (
            "记录来源：manual/shortcut/csv_alipay/csv_wechat/ai_text/ai_image/recurri"
            "ng/investment_link"
        ),
        "dedup_hash": "CSV账单导入去重指纹哈希，同用户下唯一",
        "idempotency_key": "客户端幂等写入键（含移动端离线同步防重），同用户下唯一",
        "created_at": "创建时间（UTC TIMESTAMPTZ）",
        "updated_at": "最后更新时间（UTC TIMESTAMPTZ）",
    },
    "budgets": {
        "id": "预算主键UUID",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "category_id": "绑定分类ID，外键关联categories.id（级联删除），为空表示月度总预算",
        "year_month": "预算所属自然月，格式YYYY-MM",
        "amount_limit": "月度预算上限金额NUMERIC(18,2)，恒大于0",
        "currency": "预算币种代码，默认CNY",
        "created_at": "创建时间（UTC TIMESTAMPTZ）",
    },
    "recurring_rules": {
        "id": "周期规则主键UUID",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "name": "周期规则名称（如房租、工资）",
        "tx_type": "生成流水类型：expense支出/income收入/transfer转账",
        "account_id": "源资金账户ID，外键关联accounts.id",
        "to_account_id": "转入目标账户ID，外键关联accounts.id，仅transfer非空",
        "category_id": "关联收支分类ID，外键关联categories.id",
        "amount": "单期生成金额NUMERIC(18,2)，恒大于0",
        "currency": "规则金额币种代码",
        "cron_expr": "标准5段Cron调度表达式",
        "next_run_at": "下次计划执行时间（UTC TIMESTAMPTZ）",
        "is_active": "规则是否启用",
        "created_at": "创建时间（UTC TIMESTAMPTZ）",
    },
    "assets": {
        "id": "标的主键UUID",
        "asset_class": "资产类别：CN_STOCK/HK_STOCK/US_STOCK/CN_FUND/CN_QDII/CRYPTO",
        "symbol": "标准化标的代码（如600519.SH/00700.HK/AAPL/270042/BTCUSDT）",
        "name": "标的中文或通用简称",
        "currency": "标的基础报价币种：CNY/HKD/USD/USDT",
        "exchange": "所属交易所或市场标识（可为空）",
        "metadata": "标的扩展元数据JSON（如板块、来源标记或同步属性）",
        "created_at": "创建时间（UTC TIMESTAMPTZ）",
    },
    "qdii_valuation_config": {
        "asset_id": "QDII标的ID（主键兼外键，关联assets.id并级联删除）",
        "mode": "估值模式：auto自动分级/proxy_index代理指数/top10_holdings前十大重仓穿透",
        "proxy_symbol": "代理跟踪指数或ETF代码（如QQQ/^NDX/SPY/HSTECH）",
        "proxy_market": "代理标的市场：US_STOCK/HK_STOCK/INDEX/CN_STOCK",
        "equity_ratio": "股票仓位系数NUMERIC(6,4)，默认0.9000用于折算仓位敞口",
        "fx_pair": "汇率折算货币对标识，默认USDCNY",
        "top10_holdings": "季报前十大重仓股权重JSON数组（含symbol/market/weight/name）",
        "report_quarter": "重仓股披露报告期（如2026Q3）",
        "updated_at": "最后更新时间（UTC TIMESTAMPTZ）",
    },
    "positions": {
        "id": "持仓记录主键UUID",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "account_id": "托管资金账户ID，外键关联accounts.id",
        "asset_id": "持仓标的ID，外键关联assets.id",
        "quantity": "当前持仓份额或数量NUMERIC(24,10)",
        "avg_cost": "标的币种加权持仓均价NUMERIC(24,10)，含手续费",
        "avg_cost_fx": "建仓加权汇率NUMERIC(18,8)，用于拆算汇率损益",
        "realized_pnl": "累计已实现盈亏NUMERIC(18,2)，标的币种计价",
        "dividend_total": "累计现金分红NUMERIC(18,2)，标的币种计价",
        "updated_at": "最后重放或同步更新时间（UTC TIMESTAMPTZ）",
    },
    "investment_transactions": {
        "id": "投资事件主键UUID",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "account_id": "资金账户ID，外键关联accounts.id",
        "asset_id": "关联投资标的ID，外键关联assets.id",
        "event_type": (
            "事件类型：INITIAL/BUY/SELL/DIVIDEND_CASH/DIVIDEND_REINVEST/SPLIT/AIRDROP"
            "/ADJUST"
        ),
        "quantity_delta": "份额变动量NUMERIC(24,10)，买入为正、卖出为负",
        "unit_price": "成交单价或净值NUMERIC(24,10)，标的币种计价",
        "fee": "交易手续费或税费NUMERIC(18,4)，标的币种计价",
        "currency": "事件成交计价币种代码",
        "fx_rate_used": "交易当日对主币种汇率NUMERIC(18,8)",
        "linked_tx_id": "关联日常资金流水ID，外键关联transactions.id（删流水置空）",
        "occurred_at": "事件发生时间（UTC TIMESTAMPTZ），持仓按此字段升序重放",
        "note": "交易备注或校准说明",
        "idempotency_key": "客户端幂等写入键，同用户下唯一",
        "created_at": "创建时间（UTC TIMESTAMPTZ）",
    },
    "market_quote_cache": {
        "asset_class": (
            "资产类别（联合主键）：CN_STOCK/HK_STOCK/US_STOCK/CN_FUND/CN_QDII/CRYPTO"
        ),
        "symbol": "标准化标的代码（联合主键，含活跃持仓与QDII成分股）",
        "name": "标的简称缓存",
        "currency": "行情报价币种代码，默认CNY",
        "price": "最新价或估算净值NUMERIC(24,10)",
        "prev_close": "昨收价或前一日单位净值NUMERIC(24,10)",
        "change_amount": "较昨收涨跌额NUMERIC(24,10)",
        "change_pct": "较昨收涨跌幅百分比NUMERIC(10,4)",
        "is_estimated": "是否为盘中估算值（基金或QDII估值标TRUE）",
        "source": "行情数据源标识（如eastmoney/yahoo/binance等）",
        "market_status": "市场状态标识（如open/closed/pre_market/unknown）",
        "valuation_tier": "QDII估值分级标识（如tier1代理/tier2重仓/tier3官方净值）",
        "valuation_detail": "估值来源或口径补充说明文案",
        "nav_date": "基金官方净值对应日期",
        "trade_date": "行情报价所属实际交易日",
        "as_of": "行情源原始报价时间戳（UTC TIMESTAMPTZ）",
        "updated_at": "缓存记录最后写入时间（UTC TIMESTAMPTZ）",
    },
    "asset_prices_daily": {
        "asset_id": "投资标的ID（联合主键兼外键，关联assets.id并级联删除）",
        "trade_date": "价格所属实际交易日（联合主键）",
        "close_price": "当日收盘价或单位净值NUMERIC(24,10)",
        "prev_close": "前一交易日收盘价或净值NUMERIC(24,10)",
        "is_estimated": "是否为估算值（QDII盘中估值TRUE，官方净值回补后改FALSE）",
        "source": "收盘价或净值数据来源标识",
        "fetched_at": "抓取入库时间（UTC TIMESTAMPTZ）",
    },
    "fx_rates_daily": {
        "base_currency": "基准币种代码（联合主键，如USD）",
        "quote_currency": "目标计价币种代码（联合主键，如CNY）",
        "rate_date": "汇率所属日期（联合主键）",
        "rate": "当日折算汇率NUMERIC(18,8)",
        "source": "汇率数据源标识",
        "fetched_at": "抓取入库时间（UTC TIMESTAMPTZ）",
    },
    "net_worth_snapshots": {
        "id": "快照记录主键UUID",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "granularity": "快照粒度：hourly小时/daily日级",
        "snapshot_at": "快照UTC时间戳（daily对应用户主时区当日00:00）",
        "snapshot_date": "快照所属用户主时区本地日期",
        "base_currency": "快照折算主币种代码",
        "cash_total": "现金与储蓄资产总额NUMERIC(18,2)",
        "liability_total": "信用卡等负债总额NUMERIC(18,2)，按正数存储",
        "invest_total": "投资资产总额NUMERIC(18,2)",
        "net_worth": "净资产NUMERIC(18,2)，等于cash_total+invest_total-liability_total",
        "daily_pnl": "剔除净入金出金后的当日投资盈亏NUMERIC(18,2)",
        "daily_expense": "当日日常消费支出合计NUMERIC(18,2)",
        "has_estimated": "是否包含未落定基金或QDII盘中估算价",
        "breakdown": "按资产大类与市场拆分的快照明细JSON（冻结当日汇率）",
        "created_at": "创建时间（UTC TIMESTAMPTZ）",
        "updated_at": "最后重算更新时间（UTC TIMESTAMPTZ）",
    },
    "exchange_connections": {
        "id": "交易所连接主键UUID",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "exchange": "交易所标识，当前默认binance",
        "label": "连接自定义备注名称，同用户同交易所下唯一",
        "account_mode": "账户模式：portfolio_margin统一保证金/classic经典模式",
        "api_key_enc": "只读API Key密文（AES-GCM加密）",
        "api_secret_enc": "只读API Secret密文（AES-GCM加密）",
        "spot_account_id": "绑定的交易所资金账户ID，外键关联accounts.id",
        "proxy_url": "可选HTTP/SOCKS代理地址",
        "sync_spot": "是否同步现货钱包余额",
        "sync_earn": "是否同步理财赚币资产（去重LD*凭证）",
        "sync_funding": "是否同步资金账户余额",
        "sync_futures_um": "是否同步U本位合约（UM）仓位与流水",
        "sync_futures_cm": "是否同步币本位合约（CM）仓位与流水",
        "auto_sync_enabled": "是否允许后台调度自动同步",
        "dust_threshold_usd": "小额碎币过滤阈值NUMERIC(18,2)，单位USD",
        "actual_equity_usd": "统一账户实际权益NUMERIC(18,2)，单位USD",
        "account_equity_usd": "账户调整后权益NUMERIC(18,2)，单位USD",
        "uni_mmr": "统一账户维持保证金率uniMMR，NUMERIC(18,6)",
        "account_status": "交易所返回的账户风险状态标识",
        "account_initial_margin_usd": "账户总初始保证金占用NUMERIC(18,2)，单位USD",
        "account_maint_margin_usd": "账户总维持保证金占用NUMERIC(18,2)，单位USD",
        "futures_unrealized_usd": "合约未实现盈亏汇总NUMERIC(18,2)，单位USD",
        "futures_realized_24h_usd": "近24小时合约已实现盈亏NUMERIC(18,2)，单位USD",
        "futures_funding_24h_usd": "近24小时合约资金费用NUMERIC(18,2)，单位USD",
        "futures_commission_24h_usd": "近24小时合约手续费NUMERIC(18,2)，单位USD",
        "collateral_balances": "统一账户抵押品及各子钱包余额明细JSON数组",
        "wallet_summary": "现货/理财/资金/合约各钱包汇总金额JSON",
        "api_permissions": "交易所API权限与安全检查结果JSON",
        "last_synced_at": "最近一次同步完成时间（UTC TIMESTAMPTZ）",
        "last_sync_status": "最近同步状态：never未同步/ok成功/partial部分成功/error失败",
        "last_sync_error": "最近同步失败或局部告警摘要",
        "created_at": "创建时间（UTC TIMESTAMPTZ）",
        "updated_at": "最后更新时间（UTC TIMESTAMPTZ）",
    },
    "exchange_futures_positions": {
        "id": "合约持仓主键UUID",
        "connection_id": "所属交易所连接ID，外键关联exchange_connections.id（级联删除）",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "market_type": "合约市场类型：UM为U本位/CM为币本位",
        "symbol": "合约交易对代码（如BTCUSDT/BTCUSD_PERP）",
        "position_side": "持仓方向：LONG多/SHORT空/BOTH单向净仓",
        "position_amt": "持仓数量NUMERIC(24,10)，空头可为负",
        "entry_price": "开仓均价NUMERIC(24,10)",
        "mark_price": "最新标记价格NUMERIC(24,10)",
        "liquidation_price": "预估强平价格NUMERIC(24,10)",
        "leverage": "当前杠杆倍数",
        "margin_type": "保证金模式：cross全仓/isolated逐仓",
        "notional_usd": "仓位名义价值NUMERIC(18,2)，单位USD",
        "unrealized_pnl_usd": "仓位未实现盈亏NUMERIC(18,2)，单位USD",
        "initial_margin_usd": "仓位初始保证金占用NUMERIC(18,2)，单位USD",
        "maint_margin_usd": "仓位维持保证金占用NUMERIC(18,2)，单位USD",
        "break_even_price": "盈亏平衡价格NUMERIC(24,10)",
        "open_order_initial_margin_usd": "当前挂单占用的初始保证金NUMERIC(18,2)，单位USD",
        "bid_notional_usd": "未成交委买挂单名义价值NUMERIC(18,2)，单位USD",
        "ask_notional_usd": "未成交委卖挂单名义价值NUMERIC(18,2)，单位USD",
        "position_updated_at": "交易所侧仓位最后变更时间（UTC TIMESTAMPTZ）",
        "margin_asset": "保证金计价币种代码，默认USDT",
        "updated_at": "本地记录最后同步时间（UTC TIMESTAMPTZ）",
    },
    "exchange_daily_pnl": {
        "connection_id": "所属交易所连接ID（联合主键兼外键，级联删除）",
        "trade_date": "统计交易日期（联合主键）",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "actual_equity_usd": "当日账户实际权益NUMERIC(18,2)，单位USD",
        "unrealized_pnl_usd": "当日合约未实现盈亏NUMERIC(18,2)，单位USD",
        "realized_pnl_usd": "当日合约已实现盈亏NUMERIC(18,2)，单位USD",
        "funding_fee_usd": "当日资金费用净额NUMERIC(18,2)，单位USD",
        "commission_usd": "当日合约手续费NUMERIC(18,2)，单位USD",
        "daily_pnl_usd": "当日综合净盈亏NUMERIC(18,2)，已剔除划转影响，单位USD",
        "updated_at": "最后更新时间（UTC TIMESTAMPTZ）",
    },
    "exchange_futures_trades": {
        "id": "成交记录主键UUID",
        "connection_id": "所属交易所连接ID，外键关联exchange_connections.id（级联删除）",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "market_type": "合约市场类型：UM为U本位/CM为币本位",
        "symbol": "合约交易对代码",
        "trade_id": "交易所逐笔成交ID，用于去重唯一键",
        "order_id": "交易所关联委托订单ID",
        "side": "成交买卖方向：BUY买入/SELL卖出",
        "position_side": "持仓方向：LONG多/SHORT空/BOTH单向净仓",
        "price": "成交价格NUMERIC(24,10)",
        "qty": "成交数量NUMERIC(24,10)",
        "quote_qty_usd": "成交金额折算USD，NUMERIC(18,2)",
        "realized_pnl_usd": "该笔平仓已实现盈亏NUMERIC(18,2)，单位USD",
        "commission": "手续费原始币种数量NUMERIC(24,10)",
        "commission_asset": "手续费扣除币种代码，默认USDT",
        "commission_usd": "手续费折算USD，NUMERIC(18,2)",
        "is_maker": "是否为挂单成交（TRUE为Maker，FALSE为Taker）",
        "traded_at": "成交发生时间（UTC TIMESTAMPTZ）",
    },
    "exchange_futures_incomes": {
        "id": "资金流水主键UUID",
        "connection_id": "所属交易所连接ID，外键关联exchange_connections.id（级联删除）",
        "user_id": "所属用户ID，外键关联users.id（级联删除）",
        "market_type": "合约市场类型：UM为U本位/CM为币本位",
        "symbol": "关联合约交易对代码，账户级流水可为空串",
        "income_type": "流水类型：REALIZED_PNL/FUNDING_FEE/COMMISSION/TRANSFER等",
        "income": "原始币种收支变动金额NUMERIC(24,10)",
        "asset": "流水结算币种代码，默认USDT",
        "income_usd": "折算USD金额NUMERIC(18,2)",
        "tran_id": "交易所资金流水ID，参与联合唯一去重",
        "trade_id": "关联成交ID（如有）",
        "info": "交易所附加说明字段",
        "occurred_at": "流水入账发生时间（UTC TIMESTAMPTZ）",
    },
}


def _quote_sql_literal(value: str) -> str:
    """转义 SQL 字符串字面量中的单引号，避免 COMMENT 语句语法错误。"""
    return value.replace("'", "''")


def upgrade() -> None:
    """通过 PostgreSQL COMMENT ON 写入表与字段中文备注，不改动列类型或约束。"""
    for table_name, comment in TABLE_COMMENTS.items():
        escaped = _quote_sql_literal(comment)
        op.execute(f'COMMENT ON TABLE "{table_name}" IS \'{escaped}\'')
    for table_name, columns in COLUMN_COMMENTS.items():
        for column_name, comment in columns.items():
            escaped = _quote_sql_literal(comment)
            op.execute(
                f'COMMENT ON COLUMN "{table_name}"."{column_name}" IS \'{escaped}\''
            )


def downgrade() -> None:
    """将全部表与字段备注置为 NULL，做到 100% 无损可逆回滚。"""
    for table_name, columns in COLUMN_COMMENTS.items():
        for column_name in columns:
            op.execute(
                f'COMMENT ON COLUMN "{table_name}"."{column_name}" IS NULL'
            )
    for table_name in TABLE_COMMENTS:
        op.execute(f'COMMENT ON TABLE "{table_name}" IS NULL')
