# OneLedger UI 与多主题设计规范 (UI Spec)

> 基于 `ui-foundry`、`brand`、`banner-design`、`design` 与 `design-system` 规范协同定稿  
> 品牌规范主文档参见 [`docs/brand-guidelines.md`](./brand-guidelines.md)  
> 适用范围：一期 Next.js (App Router, TypeScript) + Tailwind CSS（桌面端 + 手机浏览器响应式）

---

## 1. 设计架构：单一组件底座 + 三套可切换主题

为兼顾三种风格且不引入多套冲突的样式或动效引擎，一期采用 **“统一组件骨架 + 唯一主 JS 动效引擎 + CSS 变量三主题切换”** 架构：

- **切换机制**：在根节点通过 `<html data-theme="linear | stripe | warm" class="light | dark">` 控制，**3 套主题 × 亮/暗双模式 = 6 种组合**，设置页与顶栏支持一键实时切换，零刷新生效。
- **偏好持久化**：前端写入 `localStorage`（配合首屏内联脚本防闪烁），同时同步至服务端用户设置（`theme`、`color_mode`、`pnl_color_scheme`）。

### 统一资产选型清单（全部免费可用）

| 层级 | 选定来源 | 具体资产 | 适配与继承原则 |
| :--- | :--- | :--- | :--- |
| **基础控件骨架** | `shadcn/ui` | `button`, `card`, `table`, `dialog`, `sheet`, `drawer`, `tabs`, `command`, `badge`, `select`, `input`, `popover`, `calendar`, `tooltip` | 所有颜色、圆角、阴影严格绑定语义 CSS 变量，不写死 Hex |
| **数据与看板区块** | `PaceUI` (Free) | `dashboard-stat-1`（KPI 卡片）、`dashboard-table-1`（持仓/流水表） | 纯 CSS 区块，改写对齐 OneLedger 语义变量与 `tabular-nums` |
| **唯一主 JS 动效引擎** | `PaceUI` (GSAP) | `gsap-rolling-number`（净资产与分钟级刷新滚动数字）、`gsap-ai-suggestions`（AI 一句话记账提示词） | 全项目仅保留 **GSAP** 为唯一 JS 动效引擎，尊重 `prefers-reduced-motion` |
| **纯 CSS 微交互** | `React Bits` | `SpotlightCard-TS-TW`（零 JS 依赖，仅用于总资产主卡） | 聚光灯透明度由 `--spotlight-opacity` 变量控制：Stripe 明显、Warm 柔和、Linear 极克制 |
| **纯 CSS 加载器** | `CSS Loaders` | `pulse-beacon`（盘中实时行情脉冲点）、`shimmer-line`（骨架屏）、`ring-arc`（表单提交态） | 单元素纯 CSS，零 JS，全部绑定 `currentColor` 与减弱动效媒体查询 |
| **图标体系** | `Yesicon` + `IconPark` | 导航与金融操作用 `lucide`；消费账本生活分类（餐饮/出行/医疗/宠物等）按需用 `icon-park-outline` 落地独立轻量 SVG | 统一 `1.75px` 视觉线宽与 `16px/20px` 尺寸阶梯 |
| **数据可视化图表** | `Recharts` / `ECharts` | 净资产历史折线/面积图、每日盈亏红绿日历热力图、资产大类环形图、分类支出柱状图 | 图表调色板全部从 `--chart-1` ~ `--chart-5` 及涨跌语义变量动态读取 |

---

## 2. 三套主题设计 Token 定义（三层架构 + WCAG AA 校验）

> `frontend/src/app/globals.css` 按 **Primitive → Semantic → Component** 三层结构组织，并将 `.ol-*` 组件类收敛于 `@layer components`，确保 Tailwind 工具类与响应式样式优先级正确生效。

### 主题 A：`stripe` — 精致金融科技风（默认）
- **气质**：专业金融产品质感，默认亮色清爽高级，兼顾资产报表专业度与日常阅读舒适度。
- **视觉特征**：清透蓝灰底色、金融蓝主色（`#2563eb` / 暗色 `#60a5fa`）、中等圆角（`--radius: 0.75rem` / `--radius-lg: 1rem`）、细腻多层悬浮阴影、卡片悬停微聚光灯。

### 主题 B：`linear` — 精密金融控制台风（参考 `getdesign.md` `linear.app`）
- **气质**：冷静、克制、高信噪比，适合高频盯盘与看全资产明细。
- **视觉特征**：极简中性灰/深石墨底色、极细 `1px` 低对比边框、紧凑锐利圆角（`--radius: 0.375rem`）、零卡片阴影、靛紫主色（`#4f5bd5` / 暗色 `#7c86ff` 配 `#0b0c0f` 前景色）。

### 主题 C：`warm` — 温润生活账本风（参考 `StyleKit` `warm-dashboard` / `claude`）
- **气质**：高级个人财富手账感，弱化冷冰冰交易软件气息，日常记录消费与预算更亲切。
- **视觉特征**：奶油米白底色（暗色为暖炭褐）、高对比陶土赤橙主色（`#c25128` / 暗色 `#e8825c`）、圆润边角（`--radius: 0.875rem` / `--radius-lg: 1.125rem`）、柔和暖灰边框与轻投影。

### CSS 语义变量矩阵（`globals.css` 核心摘要）

```css
/* 系统状态色（独立于涨跌色，不受 pnl_color_scheme 影响） */
:root {
  --danger: #dc2626;
  --danger-solid: #dc2626;
  --danger-foreground: #ffffff;
  --success: #15803d;
  --warning: #a16207;
  --overlay-scrim: rgba(15, 23, 42, 0.36);
  --overlay-scrim-strong: rgba(15, 23, 42, 0.62);
}
.dark {
  --danger: #f87171;
  --danger-solid: #dc2626;
  --danger-foreground: #ffffff;
  --success: #4ade80;
  --warning: #fbbf24;
  --overlay-scrim: rgba(2, 6, 17, 0.68);
  --overlay-scrim-strong: rgba(2, 6, 17, 0.82);
}

/* 涨跌语义色（支持设置页一键切换 CN 红涨绿跌 / Global 绿涨红跌） */
:root,
[data-pnl-scheme="cn"] {
  --pnl-up: #dc2626;
  --pnl-down: #15803d;
}
[data-pnl-scheme="global"] {
  --pnl-up: #15803d;
  --pnl-down: #dc2626;
}

/* ================= 主题 A（默认）：Stripe 现代浮起 ================= */
:root,
[data-theme="stripe"] {
  --radius: 0.75rem;
  --background: #f4f6f9;
  --surface: #ffffff;
  --foreground: #0f172a;
  --muted-foreground: #526075;
  --border: #e2e8f0;
  --primary: #2563eb;
  --primary-foreground: #ffffff;
  --spotlight-opacity: 0.06;
}
[data-theme="stripe"].dark {
  --background: #0b0f17;
  --surface: #121824;
  --foreground: #f1f5f9;
  --muted-foreground: #94a3b8;
  --border: #1f2a3d;
  --primary: #60a5fa;
  --primary-foreground: #0b0f17;
  --spotlight-opacity: 0.09;
}

/* ================= 主题 B：Linear 精密控制台 ================= */
[data-theme="linear"] {
  --radius: 0.375rem;
  --background: #fafafa;
  --surface: #ffffff;
  --foreground: #111318;
  --muted-foreground: #525866;
  --border: #e5e7eb;
  --primary: #4f5bd5;
  --primary-foreground: #ffffff;
  --card-shadow: none;
  --spotlight-opacity: 0.05;
}
[data-theme="linear"].dark {
  --background: #0b0c0f;
  --surface: #12141a;
  --foreground: #f3f4f6;
  --muted-foreground: #9ca3af;
  --border: rgba(255, 255, 255, 0.09);
  --primary: #7c86ff;
  --primary-foreground: #0b0c0f;
  --card-shadow: none;
  --spotlight-opacity: 0.08;
}

/* ================= 主题 C：Warm 温润账本 ================= */
[data-theme="warm"] {
  --radius: 0.875rem;
  --background: #f6f1ea;
  --surface: #fffdf9;
  --foreground: #2b2623;
  --muted-foreground: #635a52;
  --border: #e6dccf;
  --primary: #c25128;
  --primary-foreground: #ffffff;
  --spotlight-opacity: 0.08;
}
[data-theme="warm"].dark {
  --background: #171412;
  --surface: #221e1b;
  --foreground: #f5efe6;
  --muted-foreground: #a89d92;
  --border: rgba(245, 239, 230, 0.11);
  --primary: #e8825c;
  --primary-foreground: #171412;
  --spotlight-opacity: 0.08;
}
```

---

## 3. 金融与跨端响应式布局规范

### 3.1 排版与数据展示红线
- **等宽与分组数字**：所有金额、股价、净值、涨跌幅、数量必须启用 `font-variant-numeric: tabular-nums`，并通过纯字符串工具 `formatGroupedDecimal` / `formatMaskedMoney` 输出千分位逗号分组（如 `81,624.58`），确保表格列与滚动数字对齐且无 `float` 误差。
- **QDII 估算标识**：所有 `is_estimated = true` 的估值均在价格旁展示紧凑徽标 `估`（带 Tooltip 悬停说明估值来源：`指数映射 QQQ` 或 `季报前十大重仓穿透`，以及基准官方净值日期）。
- **过期/休市提示**：若行情源降级命中旧缓存（`stale: true`），右上角脉冲点由绿色/主题色转为琥珀色并显示上次更新时间。
- **隐私隐藏模式**：顶栏提供一键“眼睛”开关，将所有真实金额（含今日总览、持仓明细、账户、每日统计、最近流水与月度预算）替换为 `****`（保留涨跌幅百分比），方便在公共场合或截屏时保护隐私。

### 3.2 桌面端与手机浏览器响应式框架（顶部三段式胶囊导航）
- **顶部紧凑三段式导航栏（`.ol-hub-bar`，全端统一）**：
  - 半透明磨砂顶栏（`--header-bg` + `backdrop-filter: blur(12px) saturate(1.25)` + 底部细边框），取消左侧固定侧边栏，主内容区采用全宽居中画布（`max-w-[1220px]`）。
  - **左侧**：专属矢量徽标 `BrandMark`（`--accent-soft` + `--accent-border`）+ `OneLedger` 名称 + 实时行情在线状态胶囊（`ol-pulse-beacon`）。
  - **居中**：分段式圆角胶囊导航（`.ol-pill-nav`，含「今日总览 / 每日统计 / 投资持仓 / 账户资产 / 消费账本」5 大主视图），由唯一 JS 动效引擎 **GSAP** 驱动滑动高亮指示器（`.ol-nav-indicator`），支持 `Alt+1~5` 快捷键切页。
  - **右侧**：`34px` 统一高度紧凑工具按钮组：`⌘K` 全局命令搜索、隐私隐藏开关、亮暗模式切换、系统设置入口与「+ 记一笔」主按钮（`< 640px` 移动端自动收敛为右下角拇指区悬浮 `+` 按钮）。
- **统一页面视觉模块**：
  - **首页 Hero 财富横幅 (`.ol-hero-banner` + `SpotlightCard`)**：采用主次分区的 Banner 架构（左侧 `lg:col-span-7` 净资产主读数 + 当日盈亏条 + 资产/负债摘要；右侧 `lg:col-span-5` 刷新操作与投资/现金/今日收支副指标卡），严格对齐三套主题纹理（Stripe 柔光 / Linear 精密网格 / Warm 暖纸柔光）。
  - **子页面统一横幅 (`PageBanner`) + 分段控制器 (`SegmentedControl`) + 空状态 (`EmptyState`) + 语义遮罩 (`.ol-overlay-backdrop`)**。
- **手机浏览器（`< 1024px` / `< 640px`）**：
  - 顶栏自动折行为两行：上行保留品牌与核心工具按钮，下行自动铺满横向可滚动的居中胶囊导航，不占底部视口，确保 `375px` 竖屏零横向溢出。
  - 卡片内采用 `--surface-subtle` 指标槽位与多层投影强化层级对比。

---

## 4. 四大核心视图与关键弹窗布局

1. **今日总览 (`/`)**
   - 顶部财富 Hero 横幅（`.ol-hero-banner` + `SpotlightCard` + `gsap-rolling-number`）：总净资产（主币种千分位滚动数字）、今日总盈亏与收益率、总资产 / 总负债拆解；右侧联动展示投资持仓市值、现金与活期、今日支出与今日收入。
   - 中部双栏：左为资产大类占比环形图（现金 / A股 / 港美股 / 基金 / 虚拟货币 / 负债）；右为近期 7 天净资产微趋势 + 账户余额速览。
   - 底部：今日异动持仓 Top 5 与今日消费流水。
2. **每日统计与趋势 (`/trends`)**
   - 顶部时间范围切换（`7D` / `30D` / `YTD` / `ALL`）与主币种显示。
   - 净资产历史面积曲线（标注含估算净值的日期）。
   - 每日收益红绿日历热力图 + 每日盈亏柱状图（点击任意日期下钻查看当日资产快照明细与消费流水）。
   - 月度投资收益 vs 消费支出双柱对比图。
3. **投资持仓 (`/investments`)**
   - 顶部汇总条：总市值、当日盈亏、总浮动盈亏（可一键展开拆看**标的涨跌 vs 汇率损益**）、累计已实现盈亏与分红。
   - 分组切换（按市场 / 按账户）+ 持仓数据表（名称代码、最新价/估徽标、当日涨跌、持仓均价、市值、浮动盈亏）。
   - 交互抽屉（`Sheet`）：录入持仓（初始化快照 / 买 / 卖 / 分红 / 拆股 / 空投）与 QDII 估值映射配置弹窗。
4. **消费账本 (`/ledger`)**
   - 顶部月度汇总 + 月度总预算与分类预算进度条。
   - 左侧/上方：按日分组收支流水列表（支持账户、分类、标签、关键词筛选）。
   - 右侧/下方：分类支出占比图、各账户与信用卡欠款卡片。
   - 快捷入口：**3 秒记账弹窗**、**AI 一句话/截图解析确认卡片**、**支付宝/微信 CSV 导入向导（预览 → 去重确认 → 入库）**。

---

## 5. 前端初始化命令清单（下一阶段执行）

```bash
# 1. 初始化 shadcn/ui（Tailwind v4 / CSS Variables）
npx shadcn@latest init

# 2. 安装基础控件
npx shadcn@latest add button card table dialog sheet tabs command badge select input popover calendar tooltip

# 3. 安装 PaceUI 免费数据区块与 GSAP 动效组件（唯一 JS 动效引擎）
npx shadcn@latest add https://paceui.com/r/dashboard-stat-1.json
npx shadcn@latest add https://paceui.com/r/dashboard-table-1.json
npx shadcn@latest add https://paceui.com/r/gsap-rolling-number.json
npx shadcn@latest add https://paceui.com/r/gsap-ai-suggestions.json

# 4. 安装 React Bits 纯 CSS 微交互主卡
npx shadcn@latest add https://reactbits.dev/r/SpotlightCard-TS-TW.json
```
