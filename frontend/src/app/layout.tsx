import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "OneLedger — 个人全资产记账与投资追踪",
  description: "统一消费记账、跨市场股票/基金/QDII/加密货币实时估值与每日净资产统计",
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="zh-CN" data-theme="linear" data-pnl-scheme="cn" className="dark">
      <body className="min-h-screen antialiased">{children}</body>
    </html>
  );
}
