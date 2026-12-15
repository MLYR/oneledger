# OneLedger

个人全资产记账与投资追踪系统（自托管）。将日常消费记账与股票、公募基金（含 QDII）、加密货币持仓统一在同一套“个人总净资产”账本下，提供盘中分钟级实时估值、小时/日切历史快照与每日收益统计。

## 核心特性

- **统一资产视角**：日常消费（现金、银行卡、支付宝/微信、信用卡负债）与证券/交易所资金户、投资持仓联动，实时计算每日总净资产。
- **跨市场实时行情与多币种**：覆盖 A 股、港股、美股、中国公募基金 / ETF / QDII、主流加密货币现货；默认主币种 CNY（可配置），每日快照冻结当日汇率，拆解标的涨跌与汇率损益。
- **QDII 三级实时估值与自动回补**：优先按跟踪指数 / 海外 ETF 映射估算，自动降级至季报前十大重仓股穿透 + 汇率叠加（UI 标注“估”）；官方 T+1 / T+2 净值发布后按实际交易日自动回补覆盖历史快照。
- **高效记账体验**：3 秒极速手动记账、快捷记账 Webhook（适配安卓 HTTP Shortcuts / Tasker / MacroDroid 等）、Web 端支付宝 / 微信 CSV 账单导入与指纹去重、自配 OpenAI 兼容接口的 AI 一句话 / 截图识别记账（先预览确认再入账）。
- **个人自托管与安全备份**：Docker Compose 一键部署，支持 JWT + 可选 TOTP 二次验证、敏感配置加密存储、每日自动加密备份（本地留存 / S3 / R2 / WebDAV）。

## 分期规划

- **一期（当前）**：完整交付 **Web 端（含手机浏览器响应式布局）+ 后端 API + 数据库与定时调度**。
- **二期（待定）**：独立手机 App（技术栈待二期选型确认）；后端一期即通过标准 OpenAPI 3.1 与 `Idempotency-Key` 幂等写入接口保持解耦，预留移动端离线记账队列同步能力。

## 技术栈（一期）

- **前端**：Next.js (App Router, TypeScript) + Tailwind CSS + OpenAPI 自动生成 TS 客户端
- **后端**：Python 3.12 + FastAPI + SQLAlchemy (Async) + Alembic + APScheduler
- **数据库**：PostgreSQL 16
- **部署**：Docker Compose（适配 Caddy / Nginx HTTPS 反代或 Tailscale / Cloudflare Tunnel）

## 文档索引

- [AI 开发总宪章 (AGENTS.md)](./AGENTS.md) — 全程 AI 开发的硬性约束、防漂移协议、金融/UI 红线与验收门禁
- [产品需求文档 (PRD)](./docs/PRD.md) — 核心目标、账本规则、收益与 QDII 估值口径、四大核心视图与分期边界
- [系统架构与技术设计](./docs/ARCHITECTURE.md) — 总体架构、多源行情适配层、QDII 估值与回补引擎、AI 记账流程、安全与备份
- [数据库设计 (PostgreSQL)](./docs/DATABASE.md) — 完整表结构 DDL、索引策略、精度规范与账本一致性约束
- [OpenAPI 接口规范](./docs/API_SPEC.md) — `/api/v1` 接口清单、幂等规范、快捷指令协议与错误码约定
- [UI 与多主题设计规范](./docs/UI_SPEC.md) — 单一组件底座 + 3 套可切换主题（Linear / Stripe / Warm × 亮暗双模式）与四大视图规范
- [模块化任务拆解与进度追踪](./docs/TASKS.md) — M0–M9 共 61 项可执行子任务、模块进度看板与变更日志
