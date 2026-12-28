"use client";
// 记账分类线性图标映射组件：18 项光学精修 24×24 SVG，统一 1.75px 描边与 currentColor 亮暗自适应。

export const CATEGORY_ICON_OPTIONS: Array<{ key: string; label: string }> = [
  { key: "fork-spoon", label: "餐饮" },
  { key: "subway", label: "出行" },
  { key: "shopping", label: "购物" },
  { key: "home", label: "居住" },
  { key: "game-ps", label: "娱乐" },
  { key: "hospital", label: "医疗" },
  { key: "book-open", label: "教育" },
  { key: "gift", label: "人情" },
  { key: "wallet", label: "钱包" },
  { key: "briefcase", label: "薪酬" },
  { key: "chart-line", label: "理财" },
  { key: "coins", label: "其他" },
  { key: "coffee", label: "饮品" },
  { key: "car", label: "驾车" },
  { key: "shirt", label: "服饰" },
  { key: "smartphone", label: "数码" },
  { key: "paw", label: "宠物" },
  { key: "plane", label: "差旅" },
];

interface CategoryIconProps {
  icon?: string | null;
  className?: string;
}

/**
 * OneLedger 统一线性分类图标（与移动端 `oneledger_category_icon.dart` 键位 100% 对齐）。
 * 统一采用 24×24 光学栅格、1.75px 描边宽度并绑定 currentColor，自动适配亮暗双主题。
 */
export function CategoryIcon({ icon, className = "h-4 w-4" }: CategoryIconProps) {
  const key = (icon ?? "").trim().toLowerCase();
  const common = {
    viewBox: "0 0 24 24",
    fill: "none",
    stroke: "currentColor",
    strokeWidth: 1.75,
    strokeLinecap: "round" as const,
    strokeLinejoin: "round" as const,
    className,
    "aria-hidden": true as const,
  };

  switch (key) {
    case "fork-spoon":
      return (
        <svg {...common}>
          <path d="M5 3.5v5.5a2.5 2.5 0 0 0 5 0V3.5" />
          <path d="M7.5 3.5v17" />
          <path d="M16.5 3.5c-1.9 0-3 1.9-3 4.3 0 2.1 1.1 3.7 3 3.7s3-1.6 3-3.7c0-2.4-1.1-4.3-3-4.3Z" />
          <path d="M16.5 11.5v9" />
        </svg>
      );
    case "subway":
      return (
        <svg {...common}>
          <rect x="5" y="3.5" width="14" height="13.5" rx="3" />
          <path d="M5 10.5h14" />
          <path d="M9 13.75h.01M15 13.75h.01" />
          <path d="M8.5 17 6 20.5m9.5-3.5L18 20.5M7 19.5h10" />
        </svg>
      );
    case "shopping":
      return (
        <svg {...common}>
          <path d="M5.5 8h13l-1 11.2a1.8 1.8 0 0 1-1.8 1.6H8.3a1.8 1.8 0 0 1-1.8-1.6L5.5 8Z" />
          <path d="M9 8V6.2a3 3 0 0 1 6 0V8" />
          <path d="M9.5 12h5" />
        </svg>
      );
    case "home":
      return (
        <svg {...common}>
          <path d="M3 10.75 12 3.5l9 7.25" />
          <path d="M5.5 9.5v9.8a1.2 1.2 0 0 0 1.2 1.2h10.6a1.2 1.2 0 0 0 1.2-1.2V9.5" />
          <path d="M9.75 20.5v-5.25a2.25 2.25 0 0 1 4.5 0v5.25" />
        </svg>
      );
    case "game-ps":
      return (
        <svg {...common}>
          <rect x="3" y="6.75" width="18" height="10.5" rx="4.5" />
          <path d="M8 10v4m-2-2h4" />
          <path d="M15.25 10.75h.01M17.5 13h.01" />
        </svg>
      );
    case "hospital":
      return (
        <svg {...common}>
          <rect x="3.5" y="7" width="17" height="13" rx="2.5" />
          <path d="M8.5 7V5.4A1.4 1.4 0 0 1 9.9 4h4.2a1.4 1.4 0 0 1 1.4 1.4V7" />
          <path d="M12 10.5v6m-3-3h6" />
        </svg>
      );
    case "book-open":
      return (
        <svg {...common}>
          <path d="M3 6.2C5.6 5.2 9 5.3 12 7c3-1.7 6.4-1.8 9-.8v12.4c-2.6-1-6-.9-9 .8-3-1.7-6.4-1.8-9-.8V6.2Z" />
          <path d="M12 7v12.4" />
        </svg>
      );
    case "gift":
      return (
        <svg {...common}>
          <rect x="3.5" y="8.5" width="17" height="3.5" rx="1" />
          <path d="M5.5 12v7.2a1.3 1.3 0 0 0 1.3 1.3h10.4a1.3 1.3 0 0 0 1.3-1.3V12" />
          <path d="M12 8.5v12" />
          <path d="M12 8.5c-1.4-2.9-4.6-2.9-4.6-1.1 0 1.3 2.1 1.1 4.6 1.1Zm0 0c1.4-2.9 4.6-2.9 4.6-1.1 0 1.3-2.1 1.1-4.6 1.1Z" />
        </svg>
      );
    case "wallet":
      return (
        <svg {...common}>
          <path d="M4.5 7.5V6a1.5 1.5 0 0 1 1.5-1.5h11a1.5 1.5 0 0 1 1.5 1.5v1.5" />
          <rect x="3.5" y="7.5" width="17" height="12" rx="2.5" />
          <path d="M15.5 12h5v3h-5a1.5 1.5 0 0 1 0-3Z" />
        </svg>
      );
    case "briefcase":
      return (
        <svg {...common}>
          <rect x="3.5" y="7.5" width="17" height="12.5" rx="2.4" />
          <path d="M9 7.5V5.5A1.5 1.5 0 0 1 10.5 4h3A1.5 1.5 0 0 1 15 5.5v2" />
          <path d="M3.5 12.5h17M10.5 12.5v1.5a1.5 1.5 0 0 0 3 0v-1.5" />
        </svg>
      );
    case "chart-line":
      return (
        <svg {...common}>
          <path d="M4 4.5V19a1 1 0 0 0 1 1h15" />
          <path d="M7.5 15.2 11.2 11.4l3 2.4L19 8.2" />
          <path d="M15.8 8.2H19v3.2" />
        </svg>
      );
    case "coffee":
      return (
        <svg {...common}>
          <path d="M4.5 9.5h11.5v6a4.5 4.5 0 0 1-4.5 4.5H9a4.5 4.5 0 0 1-4.5-4.5v-6Z" />
          <path d="M16 10.5h1.8a2.5 2.5 0 0 1 0 5H16" />
          <path d="M8 5.2c0 1.2.8 1.5.8 2.6M12 4.5c0 1.2.8 1.5.8 2.6" />
        </svg>
      );
    case "car":
      return (
        <svg {...common}>
          <path d="M5 11.5 6.8 6.8A2 2 0 0 1 8.7 5.5h6.6a2 2 0 0 1 1.9 1.3l1.8 4.7" />
          <rect x="3.5" y="11.5" width="17" height="5.5" rx="1.8" />
          <path d="M6.5 17v1.8m11-1.8v1.8M7 14.2h.01M17 14.2h.01" />
        </svg>
      );
    case "shirt":
      return (
        <svg {...common}>
          <path d="M9 4.5 5 6.5 3.2 10.2l3 1.4 1.3-1.8V19.5h9V9.8l1.3 1.8 3-1.4L19 6.5l-4-2a3 3 0 0 1-6 0Z" />
        </svg>
      );
    case "smartphone":
      return (
        <svg {...common}>
          <rect x="6.5" y="3" width="11" height="18" rx="2.4" />
          <path d="M10.5 6h3M11.2 17.5h1.6" />
        </svg>
      );
    case "paw":
      return (
        <svg {...common}>
          <circle cx="7" cy="9.5" r="1.4" />
          <circle cx="10.4" cy="6.6" r="1.4" />
          <circle cx="14.2" cy="6.8" r="1.4" />
          <circle cx="17.2" cy="10" r="1.4" />
          <path d="M12 11.5c-2.6 0-4.6 2-4.6 4.1 0 1.5 1.1 2.4 2.5 2.4.9 0 1.4-.4 2.1-.4s1.2.4 2.1.4c1.4 0 2.5-.9 2.5-2.4 0-2.1-2-4.1-4.6-4.1Z" />
        </svg>
      );
    case "plane":
      return (
        <svg {...common}>
          <path d="M19.8 4.2a1.4 1.4 0 0 1 0 2l-3.4 3.4 1.6 8.2-1.9 1.9-3.1-6.5-3.2 3.2.5 2.7-1.5 1.5-1.8-3.3-3.3-1.8 1.5-1.5 2.7.5 3.2-3.2-6.5-3.1 1.9-1.9 8.2 1.6 3.4-3.4a1.4 1.4 0 0 1 1.7 0Z" />
        </svg>
      );
    default:
      // 双层叠放硬币：适用于「其他 / coins」与未匹配图标的温和兜底
      return (
        <svg {...common}>
          <circle cx="9.5" cy="13.5" r="5.5" />
          <path d="M13.2 8.9A5.5 5.5 0 1 1 15 15.8" />
          <path d="M9.5 11.4v4.2" />
        </svg>
      );
  }
}
