"use client";
// 账户渠道图标徽标：为 7 类账户提供高辨识度专属渠道图标与语义底托（与移动端 100% 对齐）。

import type { ComponentType } from "react";
import {
  Banknote,
  CandlestickChart,
  CreditCard,
  Landmark,
  Wallet,
} from "lucide-react";

interface AccountChannelBadgeProps {
  accountType: string;
  size?: "sm" | "md";
}

interface GlyphProps {
  className?: string;
}

/** 支付宝极简几何「支」字微标（1.75px 统一描边）。 */
function AlipayGlyph({ className }: GlyphProps) {
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      <rect x="3.5" y="3.5" width="17" height="17" rx="4.2" />
      <path d="M12 7v3.2M7.8 10.2h8.4" />
      <path d="M15.2 10.2c-.8 3.6-3.1 6-7.2 6.8" />
      <path d="M9.2 13c1.6 1.6 4.2 3.1 7.3 3.7" />
    </svg>
  );
}

/** 微信支付极简双气泡微标（1.75px 统一描边）。 */
function WechatGlyph({ className }: GlyphProps) {
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      <path d="M14.8 9.2c0-2.8-2.6-5-5.8-5S3.2 6.4 3.2 9.2c0 1.6.9 3 2.2 3.9l-.6 2 2.1-1c.7.2 1.4.3 2.1.3" />
      <path d="M15.4 10.2c2.9 0 5.4 1.9 5.4 4.3 0 1.4-.8 2.6-2 3.4l.5 1.8-1.9-.9c-.6.2-1.3.3-2 .3-2.9 0-5.4-1.9-5.4-4.4 0-2.4 2.5-4.5 5.4-4.5Z" />
      <circle cx="7.4" cy="8.4" r="0.7" fill="currentColor" stroke="none" />
      <circle cx="11.1" cy="8.4" r="0.7" fill="currentColor" stroke="none" />
    </svg>
  );
}

/** 加密货币交易所几何双菱形微标（1.75px 统一描边）。 */
function ExchangeGlyph({ className }: GlyphProps) {
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      <path d="M12 3.5 20.5 12 12 20.5 3.5 12 12 3.5Z" />
      <path d="M12 8.2 15.8 12 12 15.8 8.2 12 12 8.2Z" />
    </svg>
  );
}

const CHANNEL_MAP: Record<
  string,
  { Icon: ComponentType<GlyphProps>; badgeClass: string; label: string }
> = {
  alipay: { Icon: AlipayGlyph, badgeClass: "ol-icon-badge-teal", label: "支付宝" },
  wechat: { Icon: WechatGlyph, badgeClass: "ol-icon-badge-ok", label: "微信零钱" },
  bank: { Icon: Landmark, badgeClass: "", label: "银行卡" },
  cash: { Icon: Banknote, badgeClass: "ol-icon-badge-warn", label: "现金" },
  brokerage_cash: {
    Icon: CandlestickChart,
    badgeClass: "ol-icon-badge-teal",
    label: "证券账户",
  },
  exchange_cash: {
    Icon: ExchangeGlyph,
    badgeClass: "ol-icon-badge-purple",
    label: "交易所资金户",
  },
  credit_card: { Icon: CreditCard, badgeClass: "ol-icon-badge-warn", label: "信用卡" },
};

export function AccountChannelBadge({
  accountType,
  size = "md",
}: AccountChannelBadgeProps) {
  const meta = CHANNEL_MAP[accountType] ?? {
    Icon: Wallet,
    badgeClass: "",
    label: "账户",
  };
  const Icon = meta.Icon;
  const sizeClass = size === "sm" ? "h-8 w-8" : "h-9 w-9";
  const iconClass = size === "sm" ? "h-4 w-4" : "h-[18px] w-[18px]";

  return (
    <div
      className={`ol-icon-badge shrink-0 ${meta.badgeClass} ${sizeClass}`}
      aria-hidden="true"
      title={meta.label}
    >
      <Icon className={iconClass} />
    </div>
  );
}
