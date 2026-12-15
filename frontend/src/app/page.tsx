export default function HomePage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-4xl flex-col justify-center gap-6 px-6 py-12">
      <div
        className="border border-border bg-surface p-8"
        style={{
          borderRadius: "var(--radius)",
          boxShadow: "var(--card-shadow)",
        }}
      >
        <p className="text-xs font-medium tracking-wider text-muted-foreground uppercase">
          OneLedger · M0 Foundation
        </p>
        <h1 className="mt-2 text-2xl font-semibold tracking-tight text-foreground">
          个人全资产记账与投资追踪
        </h1>
        <p className="mt-3 text-sm leading-relaxed text-muted-foreground">
          工程底座与三主题语义变量已就绪。接下来将按任务表依次接入鉴权、统一账本、多源行情、QDII
          估值引擎与四大核心看板。
        </p>
      </div>
    </main>
  );
}
