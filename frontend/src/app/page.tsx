import Link from "next/link";

export default function HomePage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-4xl flex-col justify-center gap-6 px-4 py-12 sm:px-6">
      <div
        className="border border-border bg-surface p-6 sm:p-8"
        style={{
          borderRadius: "var(--radius)",
          boxShadow: "var(--card-shadow)",
        }}
      >
        <p className="text-xs font-medium tracking-wider text-muted-foreground uppercase">
          OneLedger · Personal Wealth &amp; Ledger
        </p>
        <h1 className="mt-2 text-2xl font-semibold tracking-tight text-foreground">
          个人全资产记账与投资追踪
        </h1>
        <p className="mt-3 text-sm leading-relaxed text-muted-foreground">
          鉴权、安全加密配置与三主题引擎已就绪。首次使用请先初始化管理员账号，或直接登录进入系统设置。
        </p>
        <div className="mt-6 flex flex-wrap gap-3">
          <Link
            href="/setup"
            className="bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90"
            style={{ borderRadius: "var(--radius)" }}
          >
            首次初始化
          </Link>
          <Link
            href="/login"
            className="border border-border bg-background px-4 py-2 text-sm text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            登录账本
          </Link>
          <Link
            href="/ledger"
            className="border border-border bg-background px-4 py-2 text-sm text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            消费账本与极速记账
          </Link>
          <Link
            href="/investments"
            className="border border-border bg-background px-4 py-2 text-sm text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            多市场投资持仓
          </Link>
          <Link
            href="/settings"
            className="border border-border bg-background px-4 py-2 text-sm text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            系统设置
          </Link>
        </div>
      </div>
    </main>
  );
}
