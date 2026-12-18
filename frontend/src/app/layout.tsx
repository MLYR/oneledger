import type { Metadata } from "next";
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
};

const THEME_INIT_SCRIPT = `
(function() {
  try {
    var raw = localStorage.getItem('oneledger_ui_prefs');
    var p = raw ? JSON.parse(raw) : { theme: 'stripe', color_mode: 'light', pnl_color_scheme: 'cn' };
    var root = document.documentElement;
    root.setAttribute('data-theme', p.theme || 'stripe');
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
      data-theme="stripe"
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
