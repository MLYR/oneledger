# OneLedger 品牌与视觉识别规范 (Brand Guidelines)

> 本文档依据 `/brand`、`/banner-design`、`/design` 与 `/design-system` 规范建立，作为 OneLedger 前端视觉、文案语气与设计 Token 的统一标准（与 `docs/UI_SPEC.md` 及 `frontend/src/app/globals.css` 保持 100% 同步）。

---

## 1. 品牌定位与核心价值

- **品牌名称**：`OneLedger`
- **中文定位**：个人全资产记账与跨市场投资工作台
- **核心价值主张**：将日常多账户现金流记账、跨市场证券/基金/QDII 实时估值与每日净资产快照收敛在同一工作台中，零浮躁装饰、零估算黑盒、全精度十进制透明。

---

## 2. 品牌声音与金融文案规范 (Brand Voice)

- **基调**：克制、精准、透明、工具优先（Calm Financial Instrument）。
- **表达原则**：
  1. **结论先行**：核心数字（总净资产、当日盈亏、可用资金）优先于辅助说明展示。
  2. **估值透明**：凡依赖指数映射或重仓股穿透的 QDII 盘中估值，必须显式标注 **`估`** 徽标并附带层级、基准官方净值日期与更新时间；缓存降级时明确标记状态。
  3. **风险与状态解耦**：系统警告/负债/删除危险操作统一使用系统语义色 `--danger` / `--danger-solid`，严禁与投资行情涨跌色（`--pnl-up` / `--pnl-down`）混用。
  4. **零精度歧义**：所有金额、涨跌幅、份额、净值与汇率强制使用等宽数字（`tabular-nums`）及纯字符串千分位分组格式化（如 `81,624.58`），严禁经由浮点运算截断或产生漂移。
  5. **空状态引导**：空列表或无数据视图必须给出清晰现状说明与单一步骤跳转（如前往录入持仓、记一笔或新建账户），不出现孤立无上下文的纯文本句。

---

## 3. 品牌标识系统 (BrandMark & Wordmark)

- **专属几何标识 (`BrandMark`)**：
  - 组件位置：`frontend/src/components/brand/brand-mark.tsx`（浏览器图标同步至 `frontend/src/app/icon.svg`）。
  - 造型语义：外框代表统一账本边界，内部左侧双账本脊线与右侧阶梯净值柱及顶部焦点圆点（Keystone Dot）象征「消费账本 + 投资增长」合一，区别于通用 `LayoutDashboard` 四方格图标。
- **尺寸阶梯**：
  - `sm`（`30×30px` 容器 / `16×16px` 图标）：用于顶栏 `.ol-hub-bar` 品牌位。
  - `md`（`38×38px` 容器 / `20×20px` 图标）：用于面板与抽屉头部标识。
  - `lg`（`44×44px` 容器 / `22×22px` 图标）：用于 `/login` 与 `/setup` 品牌门户首卡。
- **使用红线**：
  - 必须保留外框与安全留白，不得拉伸变形或替换为外部图片 Logo。
  - 始终继承当前主题 `--accent-soft`、`--accent-border` 与 `--accent-ink`（或反白对比色），随三套主题与亮暗双模式自适应。

---

## 4. 三主题色彩规范与 WCAG AA 对比度门禁

所有文本与交互按钮对比度均按 WCAG 2.1 AA（正文 `>= 4.5:1`，大字号/图形 `>= 3:1`）校验：

| 主题 | 模式 | `--background` | `--surface` | `--primary` | `--primary-foreground` | `--muted-foreground` | 圆角特征 (`--radius`) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Stripe（默认）** | Light | `#f4f6f9` | `#ffffff` | `#2563eb` | `#ffffff` (`5.17:1`) | `#526075` (`5.68:1`) | `0.75rem` / 柔和投影 |
| **Stripe（默认）** | Dark | `#0b0f17` | `#121824` | `#60a5fa` | `#0b0f17` (`7.54:1`) | `#94a3b8` (`6.21:1`) | `0.75rem` / 深邃投影 |
| **Linear** | Light | `#fafafa` | `#ffffff` | `#4f5bd5` | `#ffffff` (`5.54:1`) | `#525866` (`6.48:1`) | `0.375rem` / 纯平细框 |
| **Linear** | Dark | `#0b0c0f` | `#12141a` | `#7c86ff` | `#0b0c0f` (`6.25:1`) | `#9ca3af` (`6.63:1`) | `0.375rem` / 纯平细框 |
| **Warm** | Light | `#f6f1ea` | `#fffdf9` | `#c25128` | `#ffffff` (`4.67:1`) | `#635a52` (`5.54:1`) | `0.875rem` / 温润纸感 |
| **Warm** | Dark | `#171412` | `#221e1b` | `#e8825c` | `#171412` (`6.79:1`) | `#a89d92` (`5.54:1`) | `0.875rem` / 暖炭投影 |

- **危险操作实底按钮**：统一采用 `--danger-solid: #dc2626` + `--danger-foreground: #ffffff`（`4.83:1`），确保暗色模式下依然具备高可读性。
- **遮罩层语义变量**：亮暗模式分别映射 `--overlay-scrim` 与 `--overlay-scrim-strong`，禁止在 `.tsx` 中写死 `bg-black/*`。

---

## 5. 三层 Design Token 架构

`frontend/src/app/globals.css` 严格按三层结构组织：

1. **Primitive Layer（原始层）**：定义间距标尺（`--space-1` ~ `--space-12`）、字号标尺（`--text-xs` ~ `--text-display`）、动效时长（`--duration-fast/normal/slow`）、层级（`--z-sticky/drawer/modal/submodal/confirm`）与基础原色。
2. **Semantic Layer（语义层）**：依据 `data-theme`（`stripe | linear | warm`）、`.dark` 与 `data-pnl-scheme`（`cn | global`）映射页面表面、文字、边框、主色、状态色、图表色 `--chart-1..5` 与 Hero Banner 氛围变量 `--banner-*`。
3. **Component Layer（组件层）**：定义组件专用 Token（`--btn-height-sm/md`、`--btn-radius`、`--nav-indicator-shadow`、`--input-focus-ring`），并将所有 `.ol-*` 类置于 `@layer components` 内，确保 Tailwind 工具类（如响应式显隐、尺寸覆盖）正常生效。
