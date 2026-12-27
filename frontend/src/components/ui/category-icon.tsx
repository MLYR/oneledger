"use client";
// 记账分类线性图标映射组件：基于 currentColor 与统一 1.75px 描边风格。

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
];

interface CategoryIconProps {
  icon?: string | null;
  className?: string;
}

/**
 * 轻量级 IconPark-outline 风格 SVG 图标，用于日常生活记账分类。
 * 统一采用 1.75px 描边宽度并绑定 currentColor，自动适配亮暗双主题。
 */
export function CategoryIcon({ icon, className = "h-4 w-4" }: CategoryIconProps) {
  const key = (icon ?? "").toLowerCase();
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
          <path d="M7 3v7a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V3m2.5 0v18" />
          <path d="M17 3c-2 0-3 2-3 4.5S15 12 17 12s3-2 3-4.5S19 3 17 3Zm0 9v9" />
        </svg>
      );
    case "subway":
      return (
        <svg {...common}>
          <rect x="5" y="3" width="14" height="14" rx="3" />
          <path d="M5 11h14M9 14h.01M15 14h.01M8 17l-2 4m10-4 2 4" />
        </svg>
      );
    case "shopping":
      return (
        <svg {...common}>
          <path d="M6 8h12l-1 12H7L6 8Z" />
          <path d="M9 8V6a3 3 0 0 1 6 0v2" />
        </svg>
      );
    case "home":
      return (
        <svg {...common}>
          <path d="M3 10.5 12 3l9 7.5" />
          <path d="M5.5 9.5V20h13V9.5M10 20v-5h4v5" />
        </svg>
      );
    case "game-ps":
      return (
        <svg {...common}>
          <rect x="3" y="7" width="18" height="10" rx="4" />
          <path d="M8 10v4m-2-2h4m5-1h.01M17 13h.01" />
        </svg>
      );
    case "hospital":
      return (
        <svg {...common}>
          <rect x="4" y="4" width="16" height="16" rx="2" />
          <path d="M12 8v8m-4-4h8" />
        </svg>
      );
    case "book-open":
      return (
        <svg {...common}>
          <path d="M3 6.5C5.5 5.5 9 5.5 12 7c3-1.5 6.5-1.5 9-.5V19c-2.5-1-6-1-9 .5-3-1.5-6.5-1.5-9-.5V6.5Z" />
          <path d="M12 7v12.5" />
        </svg>
      );
    case "gift":
      return (
        <svg {...common}>
          <rect x="3" y="8" width="18" height="4" rx="1" />
          <path d="M5 12v8h14v-8M12 8v12M12 8c-1.5-3-5-3-5-1s2.5 1 5 1Zm0 0c1.5-3 5-3 5-1s-2.5 1-5 1Z" />
        </svg>
      );
    case "wallet":
      return (
        <svg {...common}>
          <rect x="3" y="6" width="18" height="13" rx="2" />
          <path d="M15 12h6v3h-6a1.5 1.5 0 0 1 0-3Z" />
        </svg>
      );
    case "briefcase":
      return (
        <svg {...common}>
          <rect x="3" y="7" width="18" height="13" rx="2" />
          <path d="M9 7V5a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2M3 12h18" />
        </svg>
      );
    case "chart-line":
      return (
        <svg {...common}>
          <path d="M4 19h16M5 15l4-4 4 2.5L19 7" />
        </svg>
      );
    default:
      return (
        <svg {...common}>
          <circle cx="12" cy="12" r="8" />
          <path d="M12 8v8m-2.5-5.5c0-1 1-1.5 2.5-1.5s2.5.6 2.5 1.5-1 1.3-2.5 1.5-2.5.6-2.5 1.5 1 1.5 2.5 1.5 2.5-.6 2.5-1.5" />
        </svg>
      );
  }
}
