"use client";

import { ArrowRightLeft, MoreHorizontal, Plus, SlidersHorizontal, Trash2, History } from "lucide-react";
import type { PositionItemOut } from "@/lib/api/investments";

interface PositionRowActionsProps {
  row: PositionItemOut;
  isOpen: boolean;
  openUpwards: boolean;
  menuContainerRef: React.RefObject<HTMLDivElement | null>;
  onToggleMenu: () => void;
  onCloseMenu: () => void;
  onQuickTrade: (item: PositionItemOut) => void;
  onConfigureQdii: (item: PositionItemOut) => void;
  onMoveAccount: (item: PositionItemOut) => void;
  onInspectHistory: (item: PositionItemOut) => void;
  onDeletePosition: (item: PositionItemOut) => void;
}

export function PositionRowActions({
  row,
  isOpen,
  openUpwards,
  menuContainerRef,
  onToggleMenu,
  onCloseMenu,
  onQuickTrade,
  onConfigureQdii,
  onMoveAccount,
  onInspectHistory,
  onDeletePosition,
}: PositionRowActionsProps) {
  return (
    <div
      ref={isOpen ? menuContainerRef : null}
      className="relative inline-flex items-center justify-end gap-1"
    >
      <button
        type="button"
        onClick={() => onQuickTrade(row)}
        aria-label={`为 ${row.name} 录入交易`}
        title="加仓 / 卖出 / 分红"
        className="inline-flex h-8 w-8 items-center justify-center rounded-[var(--radius-sm)] border border-border-strong bg-surface text-secondary-foreground hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink sm:h-7 sm:w-7"
      >
        <Plus className="h-3.5 w-3.5" aria-hidden="true" />
      </button>
      {row.asset_class === "CN_QDII" ? (
        <button
          type="button"
          onClick={() => onConfigureQdii(row)}
          aria-label={`配置 ${row.name} QDII 估值映射`}
          title="QDII 估值映射配置"
          className="inline-flex h-8 w-8 items-center justify-center rounded-[var(--radius-sm)] border border-border-strong bg-surface text-secondary-foreground hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink sm:h-7 sm:w-7"
        >
          <SlidersHorizontal className="h-3.5 w-3.5" aria-hidden="true" />
        </button>
      ) : null}
      <button
        type="button"
        onClick={(e) => {
          e.stopPropagation();
          onToggleMenu();
        }}
        aria-label={`${row.name} 更多操作`}
        aria-expanded={isOpen}
        className="inline-flex h-8 w-8 items-center justify-center rounded-[var(--radius-sm)] border border-border-strong bg-surface text-secondary-foreground hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink sm:h-7 sm:w-7"
      >
        <MoreHorizontal className="h-3.5 w-3.5" aria-hidden="true" />
      </button>

      {isOpen ? (
        <div
          role="menu"
          className={`ol-dialog-panel absolute right-0 z-30 w-44 p-1.5 text-left text-xs ${
            openUpwards ? "bottom-full mb-1.5" : "top-full mt-1.5"
          }`}
        >
          <button
            type="button"
            role="menuitem"
            onClick={() => {
              onCloseMenu();
              onMoveAccount(row);
            }}
            className="flex w-full items-center gap-2 rounded-[var(--radius-sm)] px-2.5 py-2 text-foreground hover:bg-accent-soft hover:text-accent-ink"
          >
            <ArrowRightLeft className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            <span>迁移到其他账户</span>
          </button>
          <button
            type="button"
            role="menuitem"
            onClick={() => {
              onCloseMenu();
              onInspectHistory(row);
            }}
            className="flex w-full items-center gap-2 rounded-[var(--radius-sm)] px-2.5 py-2 text-foreground hover:bg-accent-soft hover:text-accent-ink"
          >
            <History className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            <span>编辑 / 查看流水</span>
          </button>
          <div className="my-1 border-t border-border" />
          <button
            type="button"
            role="menuitem"
            onClick={() => {
              onCloseMenu();
              onDeletePosition(row);
            }}
            className="flex w-full items-center gap-2 rounded-[var(--radius-sm)] px-2.5 py-2 text-danger hover:bg-danger-soft"
          >
            <Trash2 className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            <span>删除该持仓</span>
          </button>
        </div>
      ) : null}
    </div>
  );
}
