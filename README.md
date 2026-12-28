# OneLedger

个人全资产记账与投资追踪系统（自托管）。将日常消费记账与股票、公募基金（含 QDII）、加密货币持仓统一在同一套“个人总净资产”账本下，提供盘中分钟级实时估值、小时/日切历史快照与每日收益统计。

## 核心特性

- **统一资产视角**：日常消费（现金、银行卡、支付宝/微信、信用卡负债）与证券/交易所资金户、投资持仓联动，实时计算每日总净资产。
- **总资产全景日历与三维度走势**：统计页提供总资产日历与满宽自适应曲线，支持「全部对比 / 总资产 / 投资总资产 / 资金账户总资产」切换、点击日期下钻全资产明细及单日收支/持仓归因。
- **离线可用与弱网免阻塞缓存**：内置 PostgreSQL `market_quote_cache` 持久化与前端双层只读 SWR 缓存，支持并发分片批量拉取、外网断连熔断保护及一键「仅手动刷新（离线模式）」。
- **跨市场实时行情与多币种**：覆盖 A 股、港股、美股、中国公募基金 / ETF / QDII、主流加密货币现货；默认主币种 CNY（可配置），每日快照冻结当日汇率，拆解标的涨跌与汇率损益。
- **QDII 三级实时估值与自动回补**：优先按跟踪指数 / 海外 ETF 映射估算，自动降级至季报前十大重仓股穿透 + 汇率叠加（UI 标注“估”）；官方 T+1 / T+2 净值发布后按实际交易日自动回补覆盖历史快照。
- **高效记账体验**：重构后的 `⌘J` 3 秒极速记账弹窗与全站统一两级分类联动下拉（`CategoryCascader`）、快捷记账 Webhook（适配安卓 HTTP Shortcuts / Tasker / MacroDroid 等）、Web 端支付宝 / 微信 CSV 账单导入与指纹去重、自配 OpenAI 兼容接口的 AI 一句话 / 截图识别记账（先预览确认再入账）。
- **个人自托管与安全备份**：Docker Compose 一键部署，支持 JWT + 可选 TOTP 二次验证、敏感配置 AES-GCM 加密存储、每日 `03:30` 自动加密备份（本地 30 天滚动留存 + 可选 S3 / Cloudflare R2 / WebDAV 同步）。
- **全栈系统日志与诊断闭环**：Docker 三容器 `json-file` 轮转（单容器 `≤30MB`）+ 宿主机 `./logs/` 四应用物理分仓（`api`/`web`/`mobile`/`scheduler.jsonl`，单文件 `10MB` / 保留 `14` 天）+ PostgreSQL `system_logs` 关键日志与定时任务台账（保留 `30` 天，每日 `03:45` 自动清理）；支持全链路 `X-Request-Id`、SQL 与请求/响应体脱敏追踪、免重启 30 分钟临时 `DEBUG` 模式；服务端日志严格限定仅 Web 端独立控制台 `/logs` 查看与管理，手机端聚焦本机双文件轮转日志（`≤2MB`）与后台轻量静默上报。

## 技术栈（一期）

- **前端**：Next.js 15 (App Router, TypeScript) + Tailwind CSS v4 + GSAP + OpenAPI 自动生成 TS 客户端
- **后端**：Python 3.12 + FastAPI + SQLAlchemy (Async) + Alembic + APScheduler
- **数据库**：PostgreSQL 16
- **部署**：Docker Compose（`postgres` + `api` + `web` 三容器，默认仅监听本机回环地址）

---

## 快速自托管部署 (Docker Compose)

### 1. 准备环境变量

```bash
cp .env.example .env
```

生成强随机密钥并填入 `.env` 的 `POSTGRES_PASSWORD`、`JWT_SECRET_KEY`、`APP_ENCRYPTION_KEY`、`BACKUP_ENCRYPTION_PASSPHRASE`：

```bash
python3 -c "import secrets; print(secrets.token_urlsafe(32))"
```

关键配置说明：

| 变量 | 说明 |
| :--- | :--- |
| `POSTGRES_PASSWORD` | PostgreSQL 强密码（同时更新 `DATABASE_URL`） |
| `JWT_SECRET_KEY` | JWT 签名密钥（至少 32 字节） |
| `APP_ENCRYPTION_KEY` | 用于 AES-GCM 加密用户 AI API Key 与 TOTP 密钥 |
| `NEXT_PUBLIC_API_BASE_URL` | 前端浏览器访问后端的公开地址（如 `https://ledger.example.com/api/v1`） |
| `CORS_ORIGINS` | 允许访问的前端域名（逗号分隔，如 `https://ledger.example.com`） |
| `MARKET_PROXY_URL` | 可选，海外行情源（Yahoo / Binance / CoinGecko）HTTP/SOCKS 代理 |
| `BACKUP_ENCRYPTION_PASSPHRASE` | 可选，填写后每日备份启用 PBKDF2 + AES-256-GCM 加密（`.dump.gz.enc`） |
| `MOBILE_RELEASES_DIR` | 可选，移动端自托管 APK 更新包目录（默认 `/releases`，由 `./releases:/releases` 挂载） |
| `LOG_DIR` / `LOG_LEVEL` | 可选，后端脱敏 JSONL 轮转日志目录（默认 `/logs`，挂载 `./logs:/logs`）与基础日志级别（默认 `INFO`） |
| `LOG_FILE_MAX_BYTES` / `LOG_FILE_RETENTION_DAYS` | 可选，单个 JSONL 日志文件轮转上限字节数（默认 `10485760` 即 `10MB`）与轮转旧档保留天数/最大份数（默认 `14`） |
| `LOG_DB_RETENTION_DAYS` / `LOG_SLOW_REQUEST_MS` | 可选，PostgreSQL `system_logs` 保留天数（默认 `30`，每日 `03:45` 自动清理）与慢请求入库阈值毫秒数（默认 `1500`） |

### 2. 一键拉起服务

```bash
docker compose up -d --build
```

容器启动后，`api` 会自动执行 `alembic upgrade head` 完成 21 张核心表建表与迁移（含 `market_quote_cache`、`exchange_*` 与 `system_logs`）。访问 `/setup` 页面完成首次管理员初始化即可使用。

### 3. HTTPS 反向代理与零端口暴露方案

`docker-compose.yml` 默认仅绑定本机回环地址的 `3000`（前端）与 `8000`（后端）端口，生产环境推荐以下任一方式接入 HTTPS：

#### 方式 A：Caddy（自动申请 Let's Encrypt 证书）

```caddyfile
ledger.example.com {
    handle /api/* {
        reverse_proxy localhost:8000
    }
    handle {
        reverse_proxy localhost:3000
    }
}
```

#### 方式 B：Nginx

```nginx
server {
    listen 443 ssl http2;
    server_name ledger.example.com;

    location /api/ {
        proxy_pass http://localhost:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }

    location / {
        proxy_pass http://localhost:3000;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

#### 方式 C：Tailscale / Cloudflare Tunnel（免公网端口）

- **Tailscale Serve**：在宿主机分别映射前端 `3000` 端口与后端 `/api` 路径至 `8000` 端口，仅在私人 Tailnet 内安全访问。
- **Cloudflare Tunnel**：在 Zero Trust 控制台为同一域名配置两条 Public Hostname 规则，将 `/api/*` 路由至后端 `8000` 端口，其余路径路由至前端 `3000` 端口。

---

## 自动加密备份与恢复

- **自动调度**：后端内置 APScheduler 每日 `03:30`（`Asia/Shanghai`）自动执行 `pg_dump --format=custom | gzip`，配置 `BACKUP_ENCRYPTION_PASSPHRASE` 后自动加密为 `.dump.gz.enc`，本地 `./backups/` 默认保留最近 `30` 天滚动备份。
- **手动触发**：登录后调用 `POST /api/v1/admin/backup/now` 立即生成备份，或 `GET /api/v1/admin/backups` 查看本地备份清单。
- **远程同步**：在 `.env` 设置 `BACKUP_REMOTE_ENABLED=true`：
  - S3 / Cloudflare R2：`BACKUP_REMOTE_PROVIDER=s3`，填写 `BACKUP_S3_BUCKET`、`BACKUP_S3_ENDPOINT_URL`、`BACKUP_S3_ACCESS_KEY_ID`、`BACKUP_S3_SECRET_ACCESS_KEY`；
  - WebDAV：`BACKUP_REMOTE_PROVIDER=webdav`，填写 `BACKUP_WEBDAV_URL`、`BACKUP_WEBDAV_USERNAME`、`BACKUP_WEBDAV_PASSWORD`。
- **备份校验与恢复**：

```bash
# 仅解密解压校验完整性（不写入数据库）
cd backend && PYTHONPATH=. uv run python scripts/restore_backup.py --file ../backups/oneledger_YYYYMMDD_033000.dump.gz.enc --dry-run

# 恢复至目标数据库（注意会覆盖当前表数据）
cd backend && PYTHONPATH=. uv run python scripts/restore_backup.py --file ../backups/oneledger_YYYYMMDD_033000.dump.gz.enc
```

---

## 安卓快捷记账 Webhook

在设置页（`/settings`）生成独立的 `Shortcut Token`（仅存 SHA-256 哈希，限定记账写入权限），配合安卓 `HTTP Shortcuts` / `Tasker` / `MacroDroid` 调用 `POST /api/v1/transactions/shortcut`。详细配置模板见 [安卓快捷记账配置指南](./docs/ANDROID_SHORTCUTS.md)。

## 移动端应用内更新发版

`docker-compose.yml` 已挂载 `./releases:/releases` 供 `/api/v1/app/releases/*` 分发自托管 Android APK（目录与签名密钥均已加入 `.gitignore`）：

```bash
./scripts/publish_mobile_release.sh \
  --api-url https://你的域名/api/v1 \
  --changelog "更新说明" \
  --ssh user@server:/opt/OneLedger/releases   # 可选：同步到云服务器
```

---

## 本地开发与验证命令

```bash
# 后端代码检查与单元测试
cd backend && uv run ruff check . && uv run pytest -q

# 导出 OpenAPI 契约并同步前端 TS 类型
cd backend && PYTHONPATH=. uv run python scripts/export_openapi.py
cd ../frontend && npm run api:gen

# 前端类型检查、Lint 与生产构建
cd frontend && npm run typecheck && npm run lint && npm run build
```

## 文档索引

- [AI 开发总宪章 (AGENTS.md)](./AGENTS.md)
- [产品需求文档 (PRD)](./docs/PRD.md)
- [系统架构与技术设计](./docs/ARCHITECTURE.md)
- [数据库设计 (PostgreSQL)](./docs/DATABASE.md)
- [OpenAPI 接口规范](./docs/API_SPEC.md)
- [UI 与视觉设计规范](./docs/UI_SPEC.md)
- [安卓快捷记账配置指南](./docs/ANDROID_SHORTCUTS.md)
- [移动端（Flutter）开发与调试指南](./mobile/README.md)
- [模块化任务拆解与进度追踪](./docs/TASKS.md)
