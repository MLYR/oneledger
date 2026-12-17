import type { CSSProperties } from "react";

type BrandSize = "sm" | "md" | "lg";

const SIZE_MAP: Record<BrandSize, { box: string; icon: number; title: string }> = {
  sm: { box: "h-[30px] w-[30px]", icon: 16, title: "text-[15px]" },
  md: { box: "h-[38px] w-[38px]", icon: 19, title: "text-[17px]" },
  lg: { box: "h-[44px] w-[44px]", icon: 22, title: "text-xl" },
};

interface BrandMarkProps {
  size?: BrandSize;
  variant?: "accent" | "solid";
  className?: string;
}

/**
 * OneLedger architectural ledger monogram:
 * Left spine represents unified ledger books; ascending right bars + keystone dot represent wealth tracking.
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
          x="3.5"
          y="3.5"
          width="17"
          height="17"
          rx="4"
          stroke="currentColor"
          strokeWidth="1.8"
        />
        <path d="M8.5 4V20" stroke="currentColor" strokeWidth="1.6" />
        <path
          d="M12.25 15.5V12.25"
          stroke="currentColor"
          strokeWidth="1.8"
          strokeLinecap="round"
        />
        <path
          d="M16 15.5V8.5"
          stroke="currentColor"
          strokeWidth="1.8"
          strokeLinecap="round"
        />
        <circle cx="12.25" cy="9" r="1.2" fill="currentColor" />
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
