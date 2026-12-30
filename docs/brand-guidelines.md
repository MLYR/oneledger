# OneLedger 品牌与视觉识别规范 (Brand Guidelines)

> 本文档依据 `/brand`、`/banner-design`、`/design` 与 `/design-system` 规范建立，作为 OneLedger 前端视觉、文案语气与设计 Token 的统一标准（与 `docs/UI_SPEC.md` 及 `frontend/src/app/globals.css` 保持 100% 同步）。

---

## 1. 品牌定位与核心价值

- **品牌名称**：**洞见账**（`洞见账 · OneLedger`）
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

- **专属几何标识「双轨日冕 Corona Gaze」 (`BrandMark` / `OneLedgerBrandMark`)**：
  - 组件位置：Web `frontend/src/components/brand/brand-mark.tsx`、移动端 `mobile/lib/ui/brand/oneledger_brand_mark.dart`，全平台应用图标严格采用同一 `256×256` 光学母版（Web `icon.svg` / `favicon.ico` / `apple-icon.png` / PWA `manifest.ts`；Android Adaptive Icon `ic_launcher_background/foreground/monochrome` + 5 档传统/圆形 Mipmap + 亮暗启动页 `ic_splash_logo`；iOS 19 档 `AppIcon` + 3 档 `LaunchImage`）。
  - 造型语义：反向开口的双轨圆弧（外轨 `120°→360°`、内轨 `300°→180°`）象征日常账本与跨市场投资双轨交融，偏上悬浮瞳核代表洞穿全部资产与现金流的清晰视野，外轨右下微点呼应全站方向 C 焦点圆点基因。
  - 全彩应用母版：深黑曜石液态渐变底板（`#1a222e → #090a0d` + 左上薄荷青微光 + 右下电光紫光学深度）+ 薄荷青外轨与微点（`#4fc4cf`）+ 电光紫内轨（`#b784ff`）+ 暖阳黄瞳核（`#fbdd74`）。
- **全站统一图标语法（方向 C：精密圆线 + 单一焦点圆点）**：
  - 统一 `24×24` 光学栅格、`1.75–1.85px` 等宽圆头圆角描边 + 每枚唯一一枚实心 Keystone 焦点圆点，覆盖 **6 枚主导航 + 50 枚分类（12 一级 + 38 二级/扩展）+ 7 类账户渠道与兜底 = 63 枚业务图标**，在 Web SVG、Flutter `OpticalVectorGlyph` 与 Android 原生浮卡 `OverlayIconCanvas` 间保持 100% 像素级同源（彻底告别原生 emoji）。
- **尺寸阶梯**：
  - `sm`（`30×30px` 容器 / `17×17px` 图标）：用于顶栏 `.ol-hub-bar` 品牌位。
  - `md`（`38×38px` 容器 / `21×21px` 图标）：用于面板与抽屉头部标识。
  - `lg`（`44×44px` 容器 / `24×24px` 图标）：用于 `/login` 与 `/setup` 品牌门户首卡。
- **使用红线**：
  - 必须保留外框与安全留白，不得拉伸变形或替换为外部图片 Logo。
  - 页面内 `BrandMark` 始终继承当前主题 `--accent-soft`、`--accent-border` 与 `--accent-ink`（或反白对比色），随亮暗双模式自适应。

---

## 4. Happy Hues #1 × Liquid Glass 色彩规范与 WCAG AA 对比度门禁

> 2026-12-21（`UI-5`）起收敛为统一 **Happy Hues #1 × Liquid Glass** 主题，支持亮/暗双模式（保留 `data-theme="linear"` 规范值以兼容后端偏好接口）。所有文本与交互按钮对比度均按 WCAG 2.1 AA（正文 `>= 4.5:1`，大字号/图形 `>= 3:1`）校验：

| 主题模式 | `--background` | `--surface` | `--primary` | `--primary-foreground` | `--muted-foreground` | 玻璃与圆角特征 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Light（浅暖瓷白液态玻璃）** | `#f6efef` | `rgba(255, 255, 254, 0.68)` | `#4fc4cf` | `#181818`（高对比炭墨） | `#5c5858` | `--radius: 0.875rem` / `--glass-blur: 5px` / 凸面高光边 |
| **Dark（深黑曜石通透玻璃）** | `#090a0d` | `rgba(16, 18, 24, 0.78)` | `#4fc4cf` | `#090a0d`（深黑曜石） | `#8f96a6` | `--radius: 0.875rem` / `--glass-blur: 5px` / 深邃微光边 |

- **辅助与点缀色板**：薄荷青主色（`#4fc4cf` / 图表亮色 `#2ba8b5`）、电光紫辅助色（`#994ff3` / 暗色 `#b784ff`）、暖阳黄点缀色（`#fbdd74` / 图表亮色 `#d9a01c`）。
- **危险操作实底按钮**：统一采用 `--danger-solid: #dc2626` + `--danger-foreground: #ffffff`（`4.83:1`），确保暗色模式下依然具备高可读性。
- **亮透弹窗与遮罩语义变量**：弹窗（`Dialog`）与命令面板（`CommandPalette`）采用结晶通透玻璃与清晰表单控件对比度；亮暗模式分别映射 `--overlay-scrim`（亮 `rgba(24,24,24,0.22)` / 暗 `rgba(10,10,12,0.56)`）与 `--overlay-scrim-strong`，禁止在 `.tsx` 中写死 `bg-black/*`。

---

## 5. 三层 Design Token 架构

`frontend/src/app/globals.css` 严格按三层结构组织：

1. **Primitive Layer（原始层）**：定义间距标尺（`--space-1` ~ `--space-12`）、字号标尺（`--text-xs` ~ `--text-display`）、动效时长与弹性曲线（`--duration-fast/normal/slow`、`--ease-spring`）、层级（`--z-sticky/drawer/modal/submodal/confirm`）与基础原色。
2. **Semantic Layer（语义层）**：依据 `data-theme="linear"`、`.dark` 与 `data-pnl-scheme`（`cn | global`）映射页面表面、光学模糊（`--glass-blur: 5px`、`--header-blur: 8px`、`--dialog-blur: 14px`）、镜面高光边（`--glass-rim`）、文字、边框、主色、状态色、图表色 `--chart-1..5` 与 Hero Banner 氛围变量 `--banner-*`。
3. **Component Layer（组件层）**：定义组件专用 Token（`--btn-height-sm/md`、`--btn-radius: 9999px`、`--nav-indicator-shadow`、`--input-focus-ring`）以及全站卡片悬停光学折射追光（`--spot-x`/`--spot-y`），并将所有 `.ol-*` 类置于 `@layer components` 内，确保 Tailwind 工具类（如响应式显隐、尺寸覆盖）正常生效。
