# AGENTS.md — OneLedger AI 开发总宪章

> 本项目全程由 AI 协作开发。**任何 AI 会话在修改代码或执行命令前，必须先完整阅读本文件**，并严格遵守以下硬性约束。

---

## 1. 会话启动与任务推进协议

1. **先读后做**：每次新会话启动，先阅读 `AGENTS.md` 与 `docs/TASKS.md` 确认当前进度与依赖关系，禁止凭记忆编造表结构、接口路径或目录结构。
2. **认领单个子任务**：严格按 `docs/TASKS.md` 中的子任务编号（如 `M0-1`、`M2-3`）小步推进；开工前将该项标为 `[/]`，禁止一次横跨多个模块大范围改写。
3. **文档先行（SSOT）**：
   - `docs/PRD.md` — 产品边界与业务口径
   - `docs/ARCHITECTURE.md` — 系统架构、行情与 QDII 算法
   - `docs/DATABASE.md` — PostgreSQL 16 表结构与约束
   - `docs/API_SPEC.md` — `/api/v1` OpenAPI 契约
   - `docs/UI_SPEC.md` — 三主题变量、组件选型与四大视图规范
   - 若实现中确需调整表字段、接口或架构，**必须先更新对应文档，再改代码**，保持文档与代码 100% 一致。
4. **完成后必记进度**：只有在通过第 6 节的验收门禁后，才允许将 `docs/TASKS.md` 中对应子任务改为 `[x]`，并同步更新顶部**模块进度总览表**与底部**进度变更日志**。

---

## 2. 技术栈锁定与依赖红线

- **一期锁定栈**：
  - 后端：Python 3.12 + FastAPI + SQLAlchemy (Async) + Alembic + APScheduler + PostgreSQL 16
  - 前端：Next.js (App Router, TypeScript) + Tailwind CSS + `shadcn/ui` + `PaceUI` (Free) + `React Bits` (纯 CSS)
  - 部署：Docker Compose（`postgres` + `api` + `web` 三容器）
- **禁止擅自加栈**：
  - 严禁未经用户明确批准引入 Redis、Celery、Kafka 等重型中间件。
  - 严禁引入第二套主 JS 动效引擎（本项目唯一主 JS 动效引擎为 **GSAP**，禁止再装 `framer-motion` / `motion` / `three` / `ogl`）。
  - 严禁引入第二套 UI 组件库（如 `antd`、`mui`、`chakra-ui`）或过时工具库（如 `moment.js`）。
- **前后端契约零漂移**：后端修改任何 Pydantic Request/Response Schema 后，必须重新导出 `openapi.json` 并运行前端 `openapi-typescript` 生成脚本；**严禁前端手动编写平行的业务 interface**。

---

## 3. 金融计算、事务与零假数据红线

1. **零 `float` 红线**：
   - 后端凡涉及金额、份额、价格、手续费、汇率、盈亏的计算，一律强制使用 Python `Decimal` 与 PostgreSQL `NUMERIC`（法币 `NUMERIC(18, 2)`、份额/价格 `NUMERIC(24, 10)`、汇率 `NUMERIC(18, 8)`）。
   - API 层所有高精度数值以**十进制字符串**序列化；前端严禁用 JS `Number` 做财务累加、成本计算或精度敏感运算。
2. **账本原子性与重放校验**：
   - 消费流水的增删改必须在同一数据库事务内加行锁（`SELECT ... FOR UPDATE`）原子维护 `accounts.current_balance`。
   - 修改或删除历史投资流水时，必须按 `occurred_at ASC` 重放该持仓全部事件，重算 `positions` 的 `quantity`、`avg_cost`、`avg_cost_fx`、`realized_pnl` 与 `dividend_total`。
   - 所有写入接口必须支持 `Idempotency-Key` 幂等控制（兼顾防重与二期移动端离线同步）。
3. **AI 记账安全确认红线**：`/api/v1/ai/parse-text` 与 `/api/v1/ai/parse-image` **严禁直接写库**，只能返回结构化预填草稿，必须经用户前端确认后再调用标准 `/api/v1/transactions` 入账。
4. **严禁假数据冒充完成**：
   - 业务代码中**严禁硬编码 Mock 行情价格、假持仓、假账本或 `TODO: 后续接入` 后汇报已完成**。
   - 若外部免费行情接口受网络/限流/结构变更阻塞，必须如实报告阻塞原因并保持任务为 `[/]`；测试夹具与 Mock 仅允许存在于 `tests/` 目录。

---

## 4. UI 三主题与响应式硬约束

1. **严禁硬编码色值与圆角**：组件与页面代码中禁止写死 `bg-white`、`bg-black`、`text-gray-900`、`#635BFF`、`rounded-lg` 等样式，必须 100% 使用 `docs/UI_SPEC.md` 定义的语义 CSS 变量（`bg-background`、`bg-surface`、`text-foreground`、`border-border`、`--primary`、`--radius`、`--card-shadow`、`--pnl-up/down`）。
2. **全组合兼容**：所有页面与图表必须在 **3 套主题（`linear` / `stripe` / `warm`）× 亮/暗双模式 = 6 种组合** 下均具备清晰对比度，并支持红涨绿跌 / 绿涨红跌一键切换。
3. **金融排版红线**：所有数字金额、股价、涨跌幅必须加 `tabular-nums`；QDII 盘中估值必须清晰标注“**估**”徽标并附来源说明；支持顶栏一键隐私隐藏模式（金额替换为 `****`）。
4. **移动端浏览器响应式与无障碍**：所有页面必须在 `375px` 手机竖屏宽度下无横向溢出；所有动画必须尊重 `prefers-reduced-motion: reduce`；纯图标按钮必须补齐 `aria-label`。

---

## 5. 代码卫生与结构规范

- **单文件体积上限**：单个业务模块或前端页面文件原则上不超过 **400 行**；超过时必须按组件/领域服务拆分为清晰子模块，禁止堆砌巨型 `page.tsx` 或 `services.py`。
- **零垃圾残留**：严禁在仓库中遗留未使用的导入/组件、大段注释死代码、临时调试脚本、`.bak` 文件或测试产物。
- **配置外置**：所有端口、数据库连接串、加密主密钥、备份目标均通过环境变量注入，并提供同步更新的 `.env.example`。

---

## 6. 分级验收门禁 (Definition of Done)

每个子任务在标记 `[x]` 前，必须全部满足对应门禁：

- **后端子任务**：
  1. `ruff check` 与格式化检查 0 报错；
  2. 对应 `pytest` 单元测试全部通过（核心金融计算、QDII 三级估值与回补、CSV 去重、幂等写入必须包含真实边界用例）；
  3. 数据库变更必须附带可正向/回滚执行的 Alembic 迁移脚本。
- **前端子任务**：
  1. `tsc --noEmit`（零类型错误）、`eslint`、`next build` 全部通过；
  2. 涉及 UI 改动时，核对 `linear` / `stripe` / `warm` 亮暗双模式及 `375px` 手机竖屏排版。
- **Git 提交规范**：
  - 每个子任务验收通过后执行一次小步提交，遵循 **Conventional Commits**（如 `feat(ledger): implement M2-3 atomic transactions with idempotency`、`fix(qdii): backfill T+2 official NAV by trade_date`）。
  - 未经用户明确指令，禁止执行 `git push --force`、`git reset --hard` 或删除未备份数据。

---

## 7. 安全与隐私红线

- `.gitignore` 必须永久排除 `.env`、`.env.local`、私钥、数据库备份文件（`*.dump` / `*.sql.gz` / `*.age`）及个人真实支付宝/微信账单 CSV。
- 日志、异常堆栈与接口错误详情中**严禁打印** `password`、`api_key`、`totp_secret`、`shortcut_token`、`APP_ENCRYPTION_KEY` 等任何敏感字段明文。
- 用户自配的 AI API Key 与 TOTP Secret 落库前必须经服务端 `APP_ENCRYPTION_KEY` 进行 AES-GCM 加密，接口读取时仅返回脱敏状态。
