# OneLedger UI 与多主题设计规范 (UI Spec)

> 基于 `ui-foundry` 12 站收藏库选型与源码继承规范定稿  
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

## 2. 三套主题设计 Token 定义

### 主题 A：`linear` — 精密金融控制台风（参考 `getdesign.md` `linear.app`）
- **气质**：冷静、克制、高信噪比，默认推荐暗色模式，适合高频盯盘与看全资产明细。
- **视觉特征**：深石墨底色、极细 `1px` 低对比边框、紧凑圆角（`--radius: 0.375rem`）、无大面积投影、靛紫主色。

### 主题 B：`stripe` — 精致金融科技风（参考 `StyleKit` `stripe-style`）
- **气质**：专业金融产品质感，默认亮色清爽高级，兼顾资产报表专业度与日常阅读舒适度。
- **视觉特征**：清透冷白/微灰底色、标志性 Stripe 紫（`#635BFF`）主色、中等圆角（`--radius: 0.625rem`）、细腻多层悬浮阴影、卡片悬停微聚光灯。

### 主题 C：`warm` — 温润生活账本风（参考 `StyleKit` `warm-dashboard` / `claude`）
- **气质**：高级个人财富手账感，弱化冷冰冰交易软件气息，日常记录消费与预算更亲切。
- **视觉特征**：奶油米白底色（暗色为暖炭褐）、暖陶土/珊瑚橙主色、圆润边角（`--radius: 0.875rem`）、柔和暖灰边框与轻投影。

### CSS 语义变量矩阵（`globals.css` 核心骨架）

```css
/* 涨跌语义色（支持设置页一键切换 CN 红涨绿跌 / Global 绿涨红跌） */
:root,
[data-pnl-scheme="cn"] {
  --pnl-up: #e11d48;       /* 涨 / 盈利：玫红 */
  --pnl-up-soft: rgba(225, 29, 72, 0.12);
  --pnl-down: #059669;     /* 跌 / 亏损：翡翠绿 */
  --pnl-down-soft: rgba(5, 150, 105, 0.12);
}
[data-pnl-scheme="global"] {
  --pnl-up: #059669;
  --pnl-up-soft: rgba(5, 150, 105, 0.12);
  --pnl-down: #e11d48;
  --pnl-down-soft: rgba(225, 29, 72, 0.12);
}

/* ================= 主题 A：Linear 精密控制台 ================= */
[data-theme="linear"] {
  --radius: 0.375rem;
  --background: #fafafa;
  --surface: #ffffff;
  --foreground: #111318;
  --muted-foreground: #6b7280;
  --border: #e5e7eb;
  --primary: #5e6ad2;
  --primary-foreground: #ffffff;
  --card-shadow: none;
  --spotlight-opacity: 0.04;
}
[data-theme="linear"].dark {
  --background: #0b0c0f;
  --surface: #12141a;
  --foreground: #f3f4f6;
  --muted-foreground: #8a8f98;
  --border: rgba(255, 255, 255, 0.08);
  --primary: #7c86ff;
  --primary-foreground: #ffffff;
  --card-shadow: none;
  --spotlight-opacity: 0.07;
}

/* ================= 主题 B：Stripe 金融科技 ================= */
[data-theme="stripe"] {
  --radius: 0.625rem;
  --background: #f6f9fc;
  --surface: #ffffff;
  --foreground: #0a2540;
  --muted-foreground: #425466;
  --border: #e3e8ee;
  --primary: #635bff;
  --primary-foreground: #ffffff;
  --card-shadow: 0 2px 6px rgba(10, 37, 64, 0.04), 0 12px 24px -8px rgba(10, 37, 64, 0.06);
  --spotlight-opacity: 0.10;
}
[data-theme="stripe"].dark {
  --background: #0a101f;
  --surface: #11192e;
  --foreground: #f0f4f8;
  --muted-foreground: #8f9bb3;
  --border: rgba(148, 163, 184, 0.14);
  --primary: #7a73ff;
  --primary-foreground: #ffffff;
  --card-shadow: 0 4px 16px rgba(0, 0, 0, 0.35);
  --spotlight-opacity: 0.12;
}

/* ================= 主题 C：Warm 温润账本 ================= */
[data-theme="warm"] {
  --radius: 0.875rem;
  --background: #faf6f0;
  --surface: #fffdf9;
  --foreground: #2b2623;
  --muted-foreground: #786e65;
  --border: #ebe3d7;
  --primary: #d96b43;
  --primary-foreground: #ffffff;
  --card-shadow: 0 2px 10px rgba(43, 38, 35, 0.04);
  --spotlight-opacity: 0.08;
}
[data-theme="warm"].dark {
  --background: #191614;
  --surface: #231f1c;
  --foreground: #f5efe6;
  --muted-foreground: #a89d92;
  --border: rgba(245, 239, 230, 0.10);
  --primary: #e8825c;
  --primary-foreground: #191614;
  --card-shadow: 0 4px 14px rgba(0, 0, 0, 0.30);
  --spotlight-opacity: 0.08;
}
```

---

## 3. 金融与跨端响应式布局规范

### 3.1 排版与数据展示红线
- **等宽数字**：所有金额、股价、净值、涨跌幅、数量必须启用 `font-variant-numeric: tabular-nums`，确保表格列与滚动数字对齐不抖动。
- **QDII 估算标识**：所有 `is_estimated = true` 的估值均在价格旁展示紧凑徽标 `估`（带 Tooltip 悬停说明估值来源：`指数映射 QQQ` 或 `季报前十大重仓穿透`，以及基准官方净值日期）。
- **过期/休市提示**：若行情源降级命中旧缓存（`stale: true`），右上角脉冲点由绿色/主题色转为琥珀色并显示上次更新时间。
- **隐私隐藏模式**：顶栏提供一键“眼睛”开关，将所有真实金额替换为 `****`（保留涨跌幅百分比），方便在公共场合或截屏时保护隐私。

### 3.2 桌面端与手机浏览器响应式框架（顶部三段式胶囊导航）
- **顶部紧凑三段式导航栏（`.ol-hub-bar`，全端统一）**：
  - 半透明磨砂顶栏（`--header-bg` + `backdrop-filter: blur(12px) saturate(1.25)` + 底部细边框），取消左侧固定侧边栏，主内容区采用全宽居中画布（`max-w-[1220px]`）。
  - **左侧**：品牌圆角徽标（`--accent-soft` + `--accent-border`）+ `OneLedger` 名称 + 实时行情在线状态胶囊（`ol-pulse-beacon`）。
  - **居中**：分段式圆角胶囊导航（`.ol-pill-nav`，含「今日总览 / 每日统计 / 投资持仓 / 账户资产 / 消费账本」5 大主视图），由唯一 JS 动效引擎 **GSAP** 驱动滑动高亮指示器（`.ol-nav-indicator`），支持 `Alt+1~5` 快捷键切页。
  - **右侧**：`34px` 统一高度紧凑工具按钮组：`⌘K` 全局命令搜索、主题切换（`linear / stripe / warm`）、涨跌色切换（红涨/绿涨）、隐私隐藏开关、亮暗模式切换、系统设置入口与「+ 记一笔」主按钮。
- **手机浏览器（`< 1024px` / `< 640px`）**：
  - 顶栏自动折行为两行：上行保留品牌与核心工具按钮，下行自动铺满横向可滚动的居中胶囊导航，不占底部视口，确保 `375px` 竖屏零横向溢出。
  - 卡片内采用 `--surface-subtle` 指标槽位与多层投影强化层级对比。

---

## 4. 四大核心视图与关键弹窗布局

1. **今日总览 (`/`)**
   - 顶部主卡（`SpotlightCard` + `gsap-rolling-number`）：总净资产（主币种）、总资产 / 总负债拆解、今日总盈亏（金额 + 百分比）、今日消费。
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
