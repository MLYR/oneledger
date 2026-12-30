"use client";
// 洞见账方向 C 账户渠道图标徽标：7 类账户 + 兜底钱包（与移动端 / 原生浮卡 100% 同源）。

interface AccountChannelBadgeProps {
  accountType: string;
  size?: "sm" | "md";
}

interface GlyphDef {
  strokes: readonly string[];
  dots: readonly (readonly [number, number, number])[];
  badgeClass: string;
  label: string;
}

const CHANNEL_MAP: Record<string, GlyphDef> = {
  alipay: {
    strokes: [
      "M7.6 3.4 H16.4 A4.2 4.2 0 0 1 20.6 7.6 V16.4 A4.2 4.2 0 0 1 16.4 20.6 H7.6 A4.2 4.2 0 0 1 3.4 16.4 V7.6 A4.2 4.2 0 0 1 7.6 3.4 Z",
      "M12 6.8V9.8",
      "M7.6 9.8H16.4",
      "M14.8 9.8C14 13.8 11.8 16.2 7.6 17.2",
      "M9 12.8C10.8 14.6 13.4 16.2 16.8 17.2",
    ],
    dots: [[17.2, 6.8, 1.1]],
    badgeClass: "ol-icon-badge-teal",
    label: "支付宝",
  },
  wechat: {
    strokes: [
      "M5.46 13.07 A5.4 5.4 0 1 1 14.67 11.45",
      "M5.4 13.2L4.2 16.6L7.6 14.8",
      "M15.4 10C18.2 10 20.4 11.9 20.4 14.2C20.4 15.6 19.6 16.8 18.4 17.5L19.2 19.8L16.6 18.4C13.8 18.9 10.6 17.1 10.6 14.2C10.6 11.9 12.6 10 15.4 10Z",
    ],
    dots: [[13.8, 14, 1.15]],
    badgeClass: "ol-icon-badge-ok",
    label: "微信零钱",
  },
  bank: {
    strokes: [
      "M3.4 9.6L12 4L20.6 9.6Z",
      "M6.4 9.6V17.4",
      "M12 9.6V17.4",
      "M17.6 9.6V17.4",
      "M3.8 20H20.2",
    ],
    dots: [[12, 7.3, 1.05]],
    badgeClass: "",
    label: "银行卡",
  },
  cash: {
    strokes: [
      "M5.4 6.4 H18.6 A2.2 2.2 0 0 1 20.8 8.6 V15.4 A2.2 2.2 0 0 1 18.6 17.6 H5.4 A2.2 2.2 0 0 1 3.2 15.4 V8.6 A2.2 2.2 0 0 1 5.4 6.4 Z",
      "M9.4 12 A2.6 2.6 0 1 0 14.6 12 A2.6 2.6 0 1 0 9.4 12 Z",
    ],
    dots: [[12, 12, 1.15]],
    badgeClass: "ol-icon-badge-warn",
    label: "现金",
  },
  brokerage_cash: {
    strokes: [
      "M6.4 3.8 H17.6 A3.2 3.2 0 0 1 20.8 7 V17 A3.2 3.2 0 0 1 17.6 20.2 H6.4 A3.2 3.2 0 0 1 3.2 17 V7 A3.2 3.2 0 0 1 6.4 3.8 Z",
      "M8.6 6.8V17.2",
      "M15.4 6.8V17.2",
      "M7 9.8H10.2V13.8H7Z",
      "M13.8 8.4H17V12.8H13.8Z",
    ],
    dots: [[15.4, 16.8, 1.15]],
    badgeClass: "ol-icon-badge-teal",
    label: "证券账户",
  },
  exchange_cash: {
    strokes: [
      "M12 3.2L20.6 12L12 20.8L3.4 12Z",
      "M12 8.2L15.8 12L12 15.8L8.2 12Z",
    ],
    dots: [[12, 12, 1.45]],
    badgeClass: "ol-icon-badge-purple",
    label: "交易所资金户",
  },
  credit_card: {
    strokes: [
      "M5.6 5.8 H18.4 A2.6 2.6 0 0 1 21 8.4 V15.6 A2.6 2.6 0 0 1 18.4 18.2 H5.6 A2.6 2.6 0 0 1 3 15.6 V8.4 A2.6 2.6 0 0 1 5.6 5.8 Z",
      "M3.2 10.2H20.8",
      "M6.6 14.4H10.8",
    ],
    dots: [[16.6, 14.4, 1.35]],
    badgeClass: "ol-icon-badge-warn",
    label: "信用卡",
  },
};

const FALLBACK_CHANNEL: GlyphDef = {
  strokes: [
    "M4.6 7.2V5.6A1.6 1.6 0 0 1 6.2 4H17A1.6 1.6 0 0 1 18.6 5.6V7.2",
    "M6.2 7.2 H17.8 A2.8 2.8 0 0 1 20.6 10 V17 A2.8 2.8 0 0 1 17.8 19.8 H6.2 A2.8 2.8 0 0 1 3.4 17 V10 A2.8 2.8 0 0 1 6.2 7.2 Z",
    "M15 11.8H20.6V15.2H15A1.7 1.7 0 0 1 15 11.8Z",
  ],
  dots: [[16.2, 13.5, 1.05]],
  badgeClass: "",
  label: "账户",
};

export function AccountChannelBadge({
  accountType,
  size = "md",
}: AccountChannelBadgeProps) {
  const meta = CHANNEL_MAP[accountType] ?? FALLBACK_CHANNEL;
  const sizeClass = size === "sm" ? "h-8 w-8" : "h-9 w-9";
  const iconClass = size === "sm" ? "h-4 w-4" : "h-[18px] w-[18px]";

  return (
    <div
      className={`ol-icon-badge shrink-0 ${meta.badgeClass} ${sizeClass}`}
      aria-hidden="true"
      title={meta.label}
    >
      <svg
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth={1.75}
        strokeLinecap="round"
        strokeLinejoin="round"
        className={iconClass}
      >
        {meta.strokes.map((d, i) => (
          <path key={i} d={d} />
        ))}
        {meta.dots.map(([cx, cy, r], i) => (
          <circle key={`d-${i}`} cx={cx} cy={cy} r={r} fill="currentColor" stroke="none" />
        ))}
      </svg>
    </div>
  );
}
