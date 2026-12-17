"use client";

interface MiniSparklineProps {
  values: string[];
  className?: string;
  label?: string;
}

export function MiniSparkline({ values, className = "", label = "近14日走势" }: MiniSparklineProps) {
  const nums = values.map((v) => Number(v)).filter((n) => Number.isFinite(n));
  if (nums.length < 2) {
    return <span className="text-[11px] text-muted-foreground">--</span>;
  }

  const width = 76;
  const height = 24;
  const padY = 3;
  const minVal = Math.min(...nums);
  const maxVal = Math.max(...nums);
  const span = maxVal - minVal || 1;

  const coords = nums.map((val, idx) => {
    const x = (idx / (nums.length - 1)) * (width - 4) + 2;
    const y = height - padY - ((val - minVal) / span) * (height - padY * 2);
    return { x, y };
  });

  const path = coords
    .map((c, idx) => `${idx === 0 ? "M" : "L"} ${c.x.toFixed(1)} ${c.y.toFixed(1)}`)
    .join(" ");

  const first = nums[0];
  const last = nums[nums.length - 1];
  const strokeColor =
    last > first
      ? "var(--pnl-up)"
      : last < first
        ? "var(--pnl-down)"
        : "var(--muted-foreground)";

  const lastCoord = coords[coords.length - 1];

  return (
    <svg
      viewBox={`0 0 ${width} ${height}`}
      className={`h-6 w-[76px] shrink-0 overflow-visible ${className}`}
      role="img"
      aria-label={label}
    >
      <path
        d={path}
        fill="none"
        stroke={strokeColor}
        strokeWidth="1.7"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
      <circle cx={lastCoord.x} cy={lastCoord.y} r="2.2" fill={strokeColor} />
    </svg>
  );
}
