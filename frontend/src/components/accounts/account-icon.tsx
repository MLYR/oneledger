"use client";
// 账户渠道图标徽标：按 account_type 映射 Lucide 图标与语义徽标样式。

import {
  Banknote,
  Coins,
  CreditCard,
  Landmark,
  MessageCircle,
  Smartphone,
  TrendingUp,
  Wallet,
} from "lucide-react";

interface AccountChannelBadgeProps {
  accountType: string;
  size?: "sm" | "md";
}

const CHANNEL_MAP: Record<
  string,
  { Icon: typeof Wallet; badgeClass: string; label: string }
> = {
  alipay: { Icon: Smartphone, badgeClass: "ol-icon-badge-teal", label: "支付宝" },
  wechat: { Icon: MessageCircle, badgeClass: "ol-icon-badge-ok", label: "微信零钱" },
  bank: { Icon: Landmark, badgeClass: "", label: "银行卡" },
  cash: { Icon: Banknote, badgeClass: "ol-icon-badge-warn", label: "现金" },
  brokerage_cash: { Icon: TrendingUp, badgeClass: "ol-icon-badge-teal", label: "证券账户" },
  exchange_cash: { Icon: Coins, badgeClass: "", label: "交易所资金户" },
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
