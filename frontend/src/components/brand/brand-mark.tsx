// OneLedger 品牌标识与字标组件：与移动端及应用图标 100% 同源的 24×24 账本双脊线 + 阶梯净值柱几何。
import type { CSSProperties } from "react";

type BrandSize = "sm" | "md" | "lg";

const SIZE_MAP: Record<BrandSize, { box: string; icon: number; title: string }> = {
  sm: { box: "h-[30px] w-[30px]", icon: 17, title: "text-[15px]" },
  md: { box: "h-[38px] w-[38px]", icon: 21, title: "text-[17px]" },
  lg: { box: "h-[44px] w-[44px]", icon: 24, title: "text-xl" },
};

interface BrandMarkProps {
  size?: BrandSize;
  variant?: "accent" | "solid";
  className?: string;
}

/**
 * OneLedger 专属几何品牌标识（对齐 `docs/brand-guidelines.md` 第 3 节）：
 * 外框象征统一账本边界，左侧双账本脊线与右侧实心阶梯净值柱及顶部焦点圆点（Keystone Dot）
 * 代表「日常记账本 + 跨市场资产增长」合一。
 */
export function BrandMark({
  size = "sm",
  variant = "accent",
  className = "",
}: BrandMarkProps) {
  const cfg = SIZE_MAP[size];
  const colorCls =
    variant === "solid"
      ? "border-transparent bg-primary text-primary-foreground"
      : "border-accent-border bg-accent-soft text-accent-ink";
  const boxStyle: CSSProperties = {
    borderRadius: size === "lg" ? "var(--radius)" : "var(--radius-sm)",
  };

  return (
    <span
      className={`grid shrink-0 place-items-center border ${cfg.box} ${colorCls} ${className}`}
      style={boxStyle}
      aria-hidden="true"
    >
      <svg width={cfg.icon} height={cfg.icon} viewBox="0 0 24 24" fill="none">
        <rect
          x="3"
          y="3"
          width="18"
          height="18"
          rx="4.6"
          stroke="currentColor"
          strokeWidth="1.9"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
        <path
          d="M7.2 7V16.6"
          stroke="currentColor"
          strokeWidth="1.85"
          strokeLinecap="round"
        />
        <path
          d="M10 7V16.6"
          stroke="currentColor"
          strokeOpacity="0.62"
          strokeWidth="1.45"
          strokeLinecap="round"
        />
        <rect x="12.35" y="13.5" width="2.35" height="4" rx="0.85" fill="currentColor" />
        <rect x="15.65" y="10.1" width="2.35" height="7.4" rx="0.85" fill="currentColor" />
        <circle cx="16.825" cy="7.15" r="1.42" fill="currentColor" />
      </svg>
    </span>
  );
}

interface BrandWordmarkProps {
  size?: BrandSize;
  subtitle?: string;
  className?: string;
}

export function BrandWordmark({
  size = "md",
  subtitle,
  className = "",
}: BrandWordmarkProps) {
  const cfg = SIZE_MAP[size];
  return (
    <div className={`inline-flex items-center gap-3 ${className}`}>
      <BrandMark size={size} />
      <div className="min-w-0">
        <div
          className={`truncate font-bold tracking-[-0.02em] text-foreground ${cfg.title}`}
        >
          OneLedger
        </div>
        {subtitle ? (
          <p className="mt-0.5 truncate text-xs text-muted-foreground">{subtitle}</p>
        ) : null}
      </div>
    </div>
  );
}
