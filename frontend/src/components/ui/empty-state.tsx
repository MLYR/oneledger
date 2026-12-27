// 通用空状态占位组件：支持常规与紧凑两种尺寸，统一图标徽章与操作区排版。
import type { ReactNode } from "react";
import type { LucideIcon } from "lucide-react";

interface EmptyStateProps {
  icon: LucideIcon;
  title: string;
  description?: string;
  action?: ReactNode;
  compact?: boolean;
  className?: string;
}

export function EmptyState({
  icon: Icon,
  title,
  description,
  action,
  compact = false,
  className = "",
}: EmptyStateProps) {
  return (
    <div
      className={`ol-empty-state ${compact ? "px-4 py-5" : "px-5 py-8"} ${className}`}
    >
      <div
        className={`ol-icon-badge ${compact ? "h-8 w-8" : ""}`}
        aria-hidden="true"
      >
        <Icon className={compact ? "h-4 w-4" : "h-[18px] w-[18px]"} />
      </div>
      <p className="mt-2.5 text-xs font-semibold text-foreground">{title}</p>
      {description ? (
        <p className="mt-1 max-w-md text-xs leading-relaxed text-muted-foreground">
          {description}
        </p>
      ) : null}
      {action ? <div className="mt-3">{action}</div> : null}
    </div>
  );
}
