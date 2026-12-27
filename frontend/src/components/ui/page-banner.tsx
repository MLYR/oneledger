// 页面顶部标题栏组件：统一展示眉标、标题、副标题与右侧主操作区。
import type { ReactNode } from "react";

interface PageBannerProps {
  eyebrow?: string;
  title: string;
  description: string;
  actions?: ReactNode;
}

export function PageBanner({ eyebrow, title, description, actions }: PageBannerProps) {
  return (
    <header className="flex flex-wrap items-end justify-between gap-4">
      <div className="min-w-0">
        {eyebrow ? (
          <div className="mb-1.5 flex items-center gap-2">
            <span className="ol-badge ol-badge-accent">{eyebrow}</span>
          </div>
        ) : null}
        <h1 className="text-[22px] font-bold tracking-[-0.02em] text-foreground">{title}</h1>
        <p className="mt-1 text-[13px] leading-relaxed text-muted-foreground">{description}</p>
      </div>
      {actions ? <div className="flex flex-wrap items-center gap-2">{actions}</div> : null}
    </header>
  );
}
