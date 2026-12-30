// 洞见账（OneLedger）品牌标识「双轨日冕 Corona Gaze」与字标组件：全端 100% 同源几何。
import type { CSSProperties } from "react";

type BrandSize = "sm" | "md" | "lg";

const SIZE_MAP: Record<BrandSize, { box: string; icon: number; title: string }> = {
  sm: { box: "h-[30px] w-[30px]", icon: 20, title: "text-[15px]" },
  md: { box: "h-[38px] w-[38px]", icon: 25, title: "text-[17px]" },
  lg: { box: "h-[44px] w-[44px]", icon: 29, title: "text-xl" },
};

interface BrandMarkProps {
  size?: BrandSize;
  variant?: "accent" | "solid";
  className?: string;
}

/**
 * 洞见账专属几何品牌标识「双轨日冕 Corona Gaze」：
 * 反向开口双轨圆弧象征日常账本与投资市场双轨交融，偏上悬浮瞳核代表全资产洞穿一切的清晰视野。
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
      <svg width={cfg.icon} height={cfg.icon} viewBox="0 0 256 256" fill="none">
        <path
          d="M80 211.14 A96 96 0 1 1 224 128"
          stroke="currentColor"
          strokeWidth="22"
          strokeLinecap="round"
        />
        <path
          d="M159 74.31 A62 62 0 1 1 66 128"
          stroke="currentColor"
          strokeOpacity="0.62"
          strokeWidth="15"
          strokeLinecap="round"
        />
        <circle cx="128" cy="112" r="26" fill="currentColor" />
        <circle cx="204" cy="186" r="11" fill="currentColor" fillOpacity="0.88" />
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
          className={`flex items-baseline gap-1.5 truncate font-bold tracking-[-0.02em] text-foreground ${cfg.title}`}
        >
          <span>洞见账</span>
          <span className="text-[0.72em] font-semibold text-muted-foreground">
            OneLedger
          </span>
        </div>
        {subtitle ? (
          <p className="mt-0.5 truncate text-xs text-muted-foreground">{subtitle}</p>
        ) : null}
      </div>
    </div>
  );
}
