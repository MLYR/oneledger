// Next.js 根布局：挂载防闪烁主题脚本、全局 Provider、导航壳层与 2FA 闲置锁守卫。
import type { Metadata, Viewport } from "next";
import { TotpIdleLockGuard } from "@/components/auth/totp-idle-lock-guard";
import { AppShell } from "@/components/layout/app-shell";
import { ChartTooltipProvider } from "@/components/ui/chart-tooltip";
import { Toaster } from "@/components/ui/sonner";
import { TooltipProvider } from "@/components/ui/tooltip";
import { ThemeProvider } from "@/lib/theme";
import "./globals.css";

export const metadata: Metadata = {
  title: "OneLedger — 个人全资产记账与投资追踪",
  description: "统一消费记账、跨市场股票/基金/QDII/加密货币实时估值与每日净资产统计",
  applicationName: "OneLedger",
  appleWebApp: {
    capable: true,
    title: "OneLedger",
    statusBarStyle: "black-translucent",
  },
};

export const viewport: Viewport = {
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#f6efef" },
    { media: "(prefers-color-scheme: dark)", color: "#090a0d" },
  ],
};

// 在 React 水合前同步写入主题、深浅色与涨跌色属性，避免首屏闪烁
const THEME_INIT_SCRIPT = `
(function() {
  try {
    var raw = localStorage.getItem('oneledger_ui_prefs');
    var p = raw ? JSON.parse(raw) : { theme: 'linear', color_mode: 'light', pnl_color_scheme: 'cn' };
    var root = document.documentElement;
    root.setAttribute('data-theme', 'linear');
    root.setAttribute('data-pnl-scheme', p.pnl_color_scheme || 'cn');
    var mode = p.color_mode || 'light';
    var isDark = mode === 'dark' || (mode === 'system' && window.matchMedia('(prefers-color-scheme: dark)').matches);
    root.classList.toggle('dark', isDark);
  } catch (e) {}
})();
`;

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html
      lang="zh-CN"
      data-theme="linear"
      data-pnl-scheme="cn"
      suppressHydrationWarning
    >
      <head>
        <script dangerouslySetInnerHTML={{ __html: THEME_INIT_SCRIPT }} />
      </head>
      <body className="min-h-screen antialiased">
        <ThemeProvider>
          <TooltipProvider delayDuration={180}>
            <ChartTooltipProvider>
              <AppShell>{children}</AppShell>
              <TotpIdleLockGuard />
              <Toaster position="bottom-right" />
            </ChartTooltipProvider>
          </TooltipProvider>
        </ThemeProvider>
      </body>
    </html>
  );
}
