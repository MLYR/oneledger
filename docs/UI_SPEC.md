# OneLedger UI 与视觉设计规范 (UI Spec)

> 基于 `ui-foundry`、`brand`、`banner-design`、`design` 与 `design-system` 规范协同定稿（2026-12-21 `UI-5` 升级至 **Happy Hues #1 × Liquid Glass** 统一液态玻璃主题）  
> 品牌规范主文档参见 [`docs/brand-guidelines.md`](./brand-guidelines.md)  
> 适用范围：Next.js 15 (App Router, TypeScript) + Tailwind CSS v4（桌面端 Web，保留 `1040px` 分屏窄窗适配）；二期 Android 原生端基于 Jetpack Compose + Material 3 底座 + `OneLedgerTheme` + `Haze` 液态玻璃承袭同一套语义 Token

---

## 1. 设计架构：统一液态玻璃主题 + 亮暗双模式

为保证全站视觉一致性、高对比度可读性与轻盈流畅的微交互，前端采用 **“统一组件骨架 + 唯一主 JS 动效引擎 + Happy Hues #1 × Liquid Glass 语义 Token（亮/暗双模式）”** 架构：

- **切换机制**：在根节点通过 `<html data-theme="linear" class="light | dark">` 控制（保留规范值 `data-theme="linear"` 以与后端 `UiPreferences.theme` 保持 100% 兼容），支持亮色（浅暖瓷白液态玻璃）与暗色（深黑曜石通透玻璃）一键切换，零刷新生效。
- **偏好持久化**：前端写入 `localStorage`（配合 `layout.tsx` 首屏内联脚本防闪烁），同时同步至服务端用户设置（`theme`、`color_mode`、`pnl_color_scheme`）。

### 统一资产选型清单（全部免费可用）

| 层级 | 选定来源 | 具体资产 | 适配与继承原则 |
| :--- | :--- | :--- | :--- |
| **基础控件骨架** | `shadcn/ui` | `button`, `card`, `table`, `dialog`, `sheet`, `drawer`, `tabs`, `command`, `badge`, `select`, `input`, `popover`, `calendar`, `tooltip`；自研复用 `CategoryCascader`（左右两栏级联分类下拉）、`SegmentedControl`（支持 `fullWidth` 等宽滑块）、`DateTimePicker`（支持 `compact` 胶囊模式与 `w-[88px]` 时/分下拉） | 所有颜色、圆角、阴影严格绑定语义 CSS 变量，不写死 Hex；弹窗与命令面板采用亮透结晶玻璃材质 |
| **数据与看板区块** | `PaceUI` (Free) | `dashboard-stat-1`（KPI 卡片）、`dashboard-table-1`（持仓/流水表） | 纯 CSS 区块，改写对齐 OneLedger 语义变量与 `tabular-nums` |
| **唯一主 JS 动效引擎** | `PaceUI` (GSAP) | `gsap-rolling-number`（净资产与分钟级刷新滚动数字）、`gsap-ai-suggestions`（AI 一句话记账提示词）、顶栏弹性镜头指示器（`back.out(1.25)`） | 全项目仅保留 **GSAP** 为唯一 JS 动效引擎，尊重 `prefers-reduced-motion` |
| **光学玻璃微交互** | `Liquid Glass UI` + `AppShell` | 全站卡片悬停玻璃折射光斑（`.ol-surface-card` / `.ol-hero-banner` 统一由 `AppShell` 委托监听 `pointermove` 驱动 `--spot-x`/`--spot-y`） | 亮/暗双模式下所有卡片均具备柔和折射追光与凸面高光边缘，尊重 `prefers-reduced-motion` |
| **纯 CSS 加载器** | `CSS Loaders` | `pulse-beacon`（盘中实时行情脉冲点）、`shimmer-line`（骨架屏）、`ring-arc`（表单提交态） | 单元素纯 CSS，零 JS，全部绑定 `currentColor` 与减弱动效媒体查询 |
| **图标体系** | `Yesicon` + `IconPark` | 导航与金融操作用 `lucide`；消费账本生活分类（餐饮/出行/医疗/宠物等）按需用 `icon-park-outline` 落地独立轻量 SVG | 统一 `1.75px` 视觉线宽与 `16px/20px` 尺寸阶梯 |
| **数据可视化图表** | `Recharts` / `ECharts` | 净资产历史折线/面积图、每日盈亏红绿日历热力图、资产大类环形图、分类支出柱状图 | 图表调色板全部从 `--chart-1` ~ `--chart-5` 及涨跌语义变量动态读取 |

---

## 2. Happy Hues #1 × Liquid Glass 设计 Token 定义（三层架构 + WCAG AA 校验）

> `frontend/src/app/globals.css` 按 **Primitive → Semantic → Component** 三层结构组织，并将 `.ol-*` 组件类收敛于 `@layer components`，确保 Tailwind 工具类与响应式样式优先级正确生效。

### 核心视觉语言（`UI-5` 定稿）
- **色彩参考**：[Happy Hues Palette #1](https://www.happyhues.co/palettes/1) — 浅暖瓷白底色（`#fffffe` / `#f6efef` / `#f2eef5` / `#f0e2e1`）、高对比炭墨文字（`#181818` / `#2e2e2e`）、薄荷青主色（`#4fc4cf` 配深墨文字 `#181818`）、电光紫辅助色（`#994ff3`）、暖阳黄点缀色（`#fbdd74`）。
- **玻璃质感参考**：[Liquid Glass UI](https://liquidglass.onemorethink.dev/docs) — 低磨砂高通透光学玻璃（`--glass-blur: 5px`、`--header-blur: 8px`、`--dialog-blur: 14px`）、顶缘凸面镜面高光（`--glass-rim`）、胶囊弹性按钮（`--btn-radius: 9999px`、`--ease-spring: cubic-bezier(0.34, 1.56, 0.64, 1)`）。
- **夜间深邃模式**：采用深黑曜石画布（`#090a0d`）与深色通透玻璃表面（`rgba(16, 18, 24, 0.78)`），消除灰蒙感，保留薄荷青/电光紫微弱环境光晕与清晰层次对比。
- **弹窗与抽屉规范**：`dialog.tsx` 与 `command-palette.tsx` 采用亮透结晶玻璃面板（`.ol-dialog-panel`）；全站右滑抽屉（`Sheet`、`AccountDetailDrawer`、`PositionDetailDrawer`、`InvestmentTxDrawer`）统一采用 `.ol-drawer-panel`（`--dialog-glass-bg` + `--dialog-blur` + `ol-drawer-in` 右滑入场）消除低不透明 `bg-surface` 透字问题；背景遮罩（`.ol-overlay-backdrop` / `.ol-drawer-scrim`）使用 `ol-fade-in` 柔和淡入。
- **全局刷新与路由动效规范**：顶栏 `.ol-hub-bar` 底部内嵌 `<RefreshProgressBar />`（`.ol-refresh-bar-runner` 薄荷青→电光紫流光进度带，绑定全局引用计数 `beginGlobalRefreshActivity` / `endGlobalRefreshActivity`）；`AppShell` 首屏载入与路由切换使用 GSAP `animatePageEnter`（`y: 10, opacity: 0 → 1`，`clearProps` 不留 stacking context）；五大主视图（总览/统计/投资/账户/记账）刷新期间柔和降透（`opacity-75/80`）、完成后执行 `animateRefreshSettle` 轻微落位并轻提示，记账页首帧 `useGsapStagger` 与筛选/翻页解耦避免整页硬闪。

### CSS 语义变量矩阵（`globals.css` 核心摘要）

```css
/* 系统状态色（独立于涨跌色，不受 pnl_color_scheme 影响） */
:root {
  --danger: #dc2626;
  --danger-solid: #dc2626;
  --danger-foreground: #ffffff;
  --success: #15803d;
  --income: #0f766e; /* 独立收入语义色，与 CN 绿跌解耦 */
  --warning: #a16207;
  --overlay-scrim: rgba(24, 24, 24, 0.22);
  --overlay-scrim-strong: rgba(24, 24, 24, 0.38);
}
.dark {
  --danger: #f87171;
  --danger-solid: #dc2626;
  --danger-foreground: #ffffff;
  --success: #4ade80;
  --income: #2dd4bf;
  --warning: #fbbf24;
  --overlay-scrim: rgba(10, 10, 12, 0.56);
  --overlay-scrim-strong: rgba(8, 8, 10, 0.74);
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

/* ================= Happy Hues #1 × Liquid Glass（亮色模式） ================= */
:root,
[data-theme="linear"] {
  --radius: 0.875rem;
  --radius-sm: 0.625rem;
  --radius-lg: 1.125rem;
  --btn-radius: 9999px;
  --glass-blur: 5px;
  --header-blur: 8px;
  --dialog-blur: 14px;
  --ease-spring: cubic-bezier(0.34, 1.56, 0.64, 1);

  --background: #f6efef;
  --surface: rgba(255, 255, 254, 0.68);
  --foreground: #181818;
  --muted-foreground: #5c5858;
  --border: rgba(255, 255, 255, 0.88);
  --border-strong: rgba(24, 24, 24, 0.14);
  --primary: #4fc4cf;
  --primary-foreground: #181818;
  --chart-1: #2ba8b5; /* 深薄荷青：总资产 / A股 / 主系列 */
  --chart-2: #7c6ae6; /* 柔和薰衣草紫：投资总资产 / QDII / 辅系列 */
  --chart-3: #d49b35; /* 暖琥珀金：可用资金 / 公募基金 / 均值线 */
  --chart-4: #4f7fd9; /* 静谧钢蓝：美股 / 扩展系列 */
  --chart-5: #8c7a9b; /* 高级雾紫灰：港股 / 扩展系列 */
}

/* ================= Deep Obsidian Liquid Glass（暗色模式） ================= */
:root.dark,
[data-theme="linear"].dark {
  --background: #090a0d;
  --surface: rgba(16, 18, 24, 0.78);
  --foreground: #f8fafc;
  --secondary-foreground: #d1d5df;
  --muted-foreground: #8f96a6;
  --border: rgba(255, 255, 255, 0.11);
  --primary: #4fc4cf;
  --primary-foreground: #090a0d;
  --chart-1: #4fc4cf;
  --chart-2: #a393f5;
  --chart-3: #e8be5a;
  --chart-4: #78a5f0;
  --chart-5: #a89bb8;
}
```

### 日历格子与图表浮窗规范
- **高对比度日历块（全站统一）**：`.ol-nw-cell`（绑定 `--surface-hover` 与 `--border-strong`，解决液态玻璃亮色模式下白色细边与底卡融色）、`.ol-nw-cell-empty`（当月无数据日期灰底，使用 `<div aria-disabled="true" onMouseEnter={hideTooltip}>` 防止禁用按钮吞掉鼠标事件）与 `.ol-nw-cell-blank`（月初/月末占位虚线框），统一复用于「总资产日历」「自然月收益日历」与「消费热力日历」。
- **全局浮窗 `ChartTooltipProvider`**：采用「外层 `posRef` 仅做 GSAP `quickTo(x, y)` 定位 + 内层视觉卡片声明式 CSS `opacity/scale/visibility` 过渡」的双层解耦架构；严禁对 `quickTo` 目标节点混用 `gsap.fromTo` 与属性过滤 `gsap.killTweensOf(el, props)`（会触发 GSAP 3.15.1 永生僵尸 Tween，使浮窗每帧被拍回隐藏）。瞬移校准通过 `quickTo(v, v)` 完成。

---

## 3. 金融与跨端响应式布局规范

### 3.1 排版与数据展示红线
- **等宽与分组数字**：所有金额、股价、净值、涨跌幅、数量必须启用 `font-variant-numeric: tabular-nums`，并通过纯字符串工具 `formatGroupedDecimal` / `formatMaskedMoney` 输出千分位逗号分组（如 `81,624.58`），确保表格列与滚动数字对齐且无 `float` 误差。
- **QDII 估算标识**：所有 `is_estimated = true` 的估值均在价格旁展示紧凑徽标 `估`（带 Tooltip 悬停说明估值来源：`指数映射 QQQ` 或 `季报前十大重仓穿透`，以及基准官方净值日期）。
- **过期/休市提示**：若行情源降级命中旧缓存（`stale: true`），右上角脉冲点由绿色/主题色转为琥珀色并显示上次更新时间。
- **隐私隐藏模式**：顶栏提供一键“眼睛”开关，将所有真实金额（含今日总览、持仓明细、账户、每日统计、最近流水与月度预算）替换为 `****`（保留涨跌幅百分比），方便在公共场合或截屏时保护隐私。

### 3.2 桌面端与手机浏览器响应式框架（顶部三段式胶囊导航）
- **顶部紧凑三段式导航栏（`.ol-hub-bar`，全端统一）**：
  - 透明液态玻璃顶栏（`--header-bg` + `backdrop-filter: blur(var(--header-blur)) saturate(1.25)` + 底部高光细边框），取消左侧固定侧边栏，主内容区采用全宽居中画布（`max-w-[1220px]`）。
  - **左侧**：专属矢量徽标 `BrandMark`（`--accent-soft` + `--accent-border`）+ `OneLedger` 名称 + 可点击刷新的实时行情状态胶囊（`MarketHealthPill`，含 `ol-pulse-beacon` 与在线/延迟/缓存/离线态）。
  - **居中**：分段式圆角胶囊导航（`.ol-pill-nav`，含「总览 / 统计 / 投资 / 账户 / 记账」5 大主视图），由唯一 JS 动效引擎 **GSAP**（`back.out(1.25)`）驱动弹性液态镜头指示器（`.ol-nav-indicator`），支持 `Alt+1~5` 快捷键切页。
  - **右侧**：`34px` 统一高度紧凑工具按钮组：`⌘K` 全局命令搜索、隐私隐藏开关、亮暗模式切换、系统设置入口与「+ 记一笔」主按钮。
- **统一页面视觉模块**：
  - **首页 Hero 财富横幅 (`.ol-hero-banner` + `SpotlightCard`)**：采用主次分区的 Banner 架构（左侧 `lg:col-span-7` 净资产主读数 + 当日盈亏条 + 资产/负债摘要；右侧 `lg:col-span-5` 刷新操作与投资/现金/今日收支副指标卡），配合 Happy Hues #1 柔光氛围与光学镜面高光边。
  - **子页面统一横幅 (`PageBanner`) + 分段控制器 (`SegmentedControl`) + 空状态 (`EmptyState`) + 语义遮罩 (`.ol-overlay-backdrop`)**。
- **桌面分屏窄窗（`< 1040px`）**：
  - 顶栏自动折行为两行：上行保留品牌与核心工具按钮，下行铺满横向可滚动的居中胶囊导航。前端已清理 `<640px` 手机端专用分支（悬浮 `+` FAB 与手机卡片），后续独立手机 App 将采用独立技术栈复用后端 OpenAPI。

---

## 4. 四大核心视图与关键弹窗布局

1. **今日总览 (`/`)**
   - 顶部财富 Hero 横幅（`.ol-hero-banner` + `SpotlightCard` + `gsap-rolling-number`）：总净资产（主币种千分位滚动数字）、今日总盈亏与收益率、总资产 / 总负债拆解；右侧联动展示投资持仓市值、现金与活期、今日支出与今日收入。
   - 中部趋势与结构双栏：左为近 30 日核心走势（支持累计收益 / 每日盈亏 / 总净资产切换）；右为全资产大类占比环形图（优先使用 `ASSET_CLASS_PALETTE` 语义色，含「加密合约 / 统一账户」独立切片 `--chart-6`）。
   - 持仓与账户等高双栏：左为「持仓异动 Top 5」、右为「核心账户与负债快照」，网格采用 `items-stretch` 与 `h-full flex flex-col` 等高对齐（账户列表自动均衡分布间距）；底部衔接近期日常收支流水。
2. **每日统计与趋势 (`/trends`)** — 右上角吸顶切换三大视角：
   - **总资产**：月度 4-KPI 摘要 + 「日历视图 / 走势曲线」切换。日历采用 `.ol-nw-cell` 高对比块展示净资产与当日盈亏/收入/支出，悬浮框以独立 3 行精确两位小数展示现金及账户 / 投资总资产 / 负债合计（无「万」缩写）；走势曲线采用 `ResizeObserver` 满宽自适应 `340px` SVG，支持全部对比 / 总资产 / 投资总资产 / 资金账户切换与点击日期联动底部 `NetWorthDayDetail`。
   - **投资统计**：顶部时间范围工具栏与「收支统计」统一（`全部` + 预设胶囊 + `DateRangePicker` + `MonthPicker`）；当日收益交割卡移除「股票 vs 基金」横向条，改为固定左 Y 轴、支持左右滑动的**多持仓种类分色双向堆叠柱状图 (`DayStackedPnlChart`)** 并与时间范围完全联动（内置上/下交易日与最近结算快捷切换，细粒度区分 `CRYPTO` 现货与 `CRYPTO_FUTURES` 合约）；全站所有柱状图统一配备整列全高透明悬停热区（鼠标落在该列任意高度即触发列底高亮与悬浮框）；其余包含四线累计走势曲线与周期四柱分组统计（统一 `A股 / QDII基金 / 加密资产` 三类分项，色值绑定 `--chart-1 / --chart-2 / --chart-6`，`加密资产` 统一合并现货与合约）、自然月收益日历（统一 `.ol-nw-cell` 样式）、每日台账（含独立 `加密资产` 列，自动过滤 `non_trading` 休市日且 Tab 计数仅统计交易日）、各持仓当日盈亏（支持 `全部/股票/基金/加密` 筛选与 `币` 徽标）与按品种累计。
   - **收支统计**：区间收支趋势、分类支出占比环形图（标题旁单一 `可下钻` 徽标 + 二级下钻）、消费热力日历（与总资产日历样式对齐）与单日消费明细、预算与支付渠道分布、消费习惯与大额 Top 10；全站统计图配色统一收口于 `lib/chart-palette.ts`（剔除撞车涨跌红绿的高饱和色，同概念全站同色）；`Calendar` 与 `DateRangePicker` 采用 `.ol-cal-*` 无缝连续区间胶囊带、2-click 草稿流（首点不重载页面）与悬停实时区间预览，修复左右切月层级并高亮命中预设。
3. **投资持仓 (`/investments`)**
   - 顶部汇总条：总市值（含合约净权益时在副行标注「含合约净权益 xxx」）、最新结算（当 `latest_settled_date` 为今日时显示「今日已结算」，否则「昨日已结算」；首页同步动态显示「今日/昨日已完整结算」）、今日实时/估算（已结算的 Tier 3 QDII 官方净值不再重复计入）、总浮动盈亏（可一键展开拆看**标的涨跌 vs 汇率损益**）、累计已实现盈亏与分红。
   - 三分段视图切换：`当前持仓 / 合约持仓 / 投资流水`。其中「合约持仓」Tab（`FuturesPositionsPanel`）含 4-KPI 总览（净权益 / 未实现盈亏 / 当日合约盈亏与 24h 拆解 / `uniMMR` 风险健康度）及 3 个子视图（`当前持仓 | 买卖成交历史 | 资金费率与盈亏`）：开仓表展示全维度保证金、ROE%、盈亏平衡价、挂单名义与统一保证金强平提示，点击任意仓位行滑出 `.ol-drawer-panel` 合约详情抽屉（`FuturesPositionDrawer`）查看完整指标及该品种近期成交/流水；历史面板支持合约/方向或类型/`7天`/`30天`/`全部`筛选与分页；有连接时顶栏提供「同步币安」快捷按钮。
   - 分组切换（按市场 / 按账户）+ 持仓数据表（名称代码、最新价/估徽标、最新已结算、今日实时、持仓均价、市值、浮动盈亏）；股票收盘后显示 `MM-DD 收盘` 并保留当日收盘盈亏，盘前/周末无当日成交显示 `待开盘`；QDII 官方净值落库后在未达 `50%` 新鲜权重前保持官方净值与 `待开盘`。
   - 交互抽屉（`Sheet`）：持仓全景详情（含成本基准线走势与独立按单标的日线/实时态判定的月度收益日历，不受组合级 `QDII 待公布` 污染）、录入持仓（初始化快照 / 买 / 卖 / 分红 / 拆股 / 空投）与 QDII 估值映射配置弹窗。
4. **多账户资产页 (`/accounts`)**
   - 顶部 4-KPI 摘要（净资产含今日盈亏与活跃账户数、总可用资金含占总资产比、投资持仓市值含累计浮盈与持仓项数、信用卡与负债含额度占用率与 `待还` 徽标）+ 全账户三色资产与负债结构比例条（`ChartTooltip` 浮窗）。
   - 分组筛选 `SegmentedControl`（全部 / 投资账户 / 日常资金 / 信用卡负债）+ 「显示已归档」胶囊开关。
   - 统一 3 段等高账户卡片（`AccountCard` + `AccountChannelBadge` 专属渠道图标）：中段展示总资产权重微条或信用额度占用条，底段 `.ol-metric-well` 统一展示投资盈亏 / 本月流出入 / 信用额度拆解，并附快捷「一键还款 / 录持仓 / 记一笔 / 划转 / 校准」、组内排序与归档一键恢复启用。
   - 新建/编辑与划转弹窗均迁移至统一 Radix `Dialog` 结晶玻璃规范；详情抽屉支持自适应 4 格拆解、「记一笔 / 一键还款」与资金流水点击编辑。
5. **消费账本 (`/ledger`) 与极速记一笔弹窗 (`⌘J`)**
   - 顶部 `PageBanner` 含 `AI 记账` / `导入账单` / `+ 记一笔` 主按钮；控制栏含 3-Tab（`账单流水 / 月度预算 / 周期账单`）+ 自然月快切器 `< YYYY年M月 >` 与「全部历史」切换。
   - **月度脉搏条 (`LedgerPulseStrip`)** + **左 8 : 右 4 像素级等高双栏工作台**（桌面端 `lg:` 左列绝对定位锚定右侧栏高度并保底 `640px`，窄窗自动回退自然流式高度）：左列筛选栏固定、账单时间轴卡片内部独立滚动（`lg:overflow-y-auto`，顶部 `20 / 30 / 50` 切换与底部智能分页栏常驻固定，切页优先滚回内部列表顶部）；点击任意流水行滑出 `.ol-drawer-panel` 详情抽屉 `LedgerTxDetailDrawer`；右列 `LedgerSidebar` 末卡 `flex-1` 齐底伸展。
   - **月度预算**：完整支持总预算与一级分类预算新增 / 编辑 / 删除（含未设预算高消费分类一键设预算）；**周期账单**：顶部固定现金流月度估算摘要 + 倒计时徽标 + 转账 `转出 → 转入` 展示 + 安全预填「立即记一笔」。
   - 统一分类与标签选择器：全站 6 处分类入口统一复用 `CategoryCascader`；极速记一笔与编辑流水弹窗接入统一 `TagInput`。
6. **系统设置 (`/settings`) · 交易所同步（币安）**：吸顶导航新增 `#sec-exchanges`「交易所同步」，位于「账本与 AI 配置」与「安全与快捷指令」之间；支持多连接卡片（模式徽标、脱敏 Key、同步状态、权限高危红条告警、测试/立即同步/编辑/删除）与 Radix `Dialog` 配置弹窗（账户模式、同步范围、粉尘阈值、代理、只读权限指引与保存前测通）。账户页顶栏同步提供「同步币安 / 绑定币安」快捷入口。
   - **极速记一笔弹窗 (`QuickEntryDialog`)**：Operate 模式 4 区紧凑布局——单行顶栏（标题 + `⌘J` + 自适应模式切换 `日常记账 | 投资持仓`）→ 焦点金额舞台（`SegmentedControl fullWidth` 收支/转账滑块 + 方向/货币符号前缀 + 无框大字号输入 + 尾部币种码）→ 2 列 `账户 / CategoryCascader`、全宽备注与 `TagInput` 标签输入 → 底部操作栏（左侧 `DateTimePicker compact` 时间胶囊 + 右侧取消/立即入账主按钮）；「投资持仓」Tab 同步复用 `SegmentedControl fullWidth`。
   - 其他快捷入口：**AI 一句话/截图解析确认卡片**、**支付宝/微信 CSV 导入向导（预览 → 去重确认 → 入库）**。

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

---

## 6. 二期 Android 移动端 UI 规范（Jetpack Compose）

- **导航骨架**：底部悬浮 `Haze` 液态玻璃胶囊栏采用 **4 Tab + 居中「+」记一笔**（`总览 / 投资 / [+] / 账本 / 统计`）；「账户」融入总览首屏与下钻二级页，「设置」置于顶栏；点击「+」唤起 Material 3 `ModalBottomSheet` 极速记账层。
- **组件底座与语义 Token**：使用 `androidx.compose.material3` 承接弹窗、BottomSheet、下拉刷新与无障碍原语；外观由 `CompositionLocal` 驱动的 `OneLedgerTheme` 1:1 映射 `frontend/src/app/globals.css`（Happy Hues #1 × Liquid Glass 亮/暗双模式、CN/Global 涨跌色、`--income` / `--danger` / `--success` 独立解耦、全局隐私 `****` 模式）；所有金额与涨跌幅启用等宽数字（`fontFeatureSettings = "tnum"`）及纯 `BigDecimal` 千分位分组格式化。
- **液态玻璃分级降级**：Android 12+（API 31+）经 `Haze`（`dev.chrisbanes.haze`）调用原生 `RenderEffect` 渲染实时背景模糊与顶缘高光描边；Android 11 及以下自动降级为高通透半透明玻璃表面 + 细描边高光。
- **图表与高频交互控件**：净资产曲线与每日盈亏双向柱图采用 **`Vico`**，收益日历网格、资产大类环形图与 14 日 Sparkline 采用 Compose **`Canvas`** 自绘；图标统一使用 Lucide `VectorDrawable`（`1.75dp` 线宽对齐 Web）；后续迭代补齐自绘底部计算器数字键盘 Sheet、两级级联分类面板与 QDII `估` 徽标。
