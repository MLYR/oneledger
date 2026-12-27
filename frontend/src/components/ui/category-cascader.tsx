"use client";
// 两级收支分类级联选择器：全站统一复用，支持按收支方向分组与弹窗内防滚轮锁死。

import { useMemo, useState } from "react";
import { Check, ChevronDown, ChevronRight } from "lucide-react";
import { CategoryIcon } from "@/components/ui/category-icon";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import type { CategoryTreeOut } from "@/lib/api/ledger";
import { cn } from "@/lib/utils";

export interface CategoryCascaderProps {
  value: string;
  onValueChange: (value: string) => void;
  categories: CategoryTreeOut[];
  flowType?: "expense" | "income" | "all";
  emptyLabel?: string;
  ariaLabel?: string;
  disabled?: boolean;
  size?: "sm" | "md";
  align?: "start" | "center" | "end";
  className?: string;
  triggerClassName?: string;
}

interface CategoryMeta {
  id: string;
  name: string;
  icon: string | null;
  parentId: string | null;
  parentName: string | null;
  flowType: string;
}

export function CategoryCascader({
  value,
  onValueChange,
  categories,
  flowType = "all",
  emptyLabel = "未分类",
  ariaLabel = "选择分类",
  disabled = false,
  size = "md",
  align = "start",
  className,
  triggerClassName,
}: CategoryCascaderProps) {
  const [open, setOpen] = useState(false);
  const [activeParentId, setActiveParentId] = useState<string | null>(null);

  const filteredParents = useMemo(() => {
    if (flowType === "all") return categories;
    return categories.filter((c) => c.flow_type === flowType);
  }, [categories, flowType]);

  const expenseParents = useMemo(
    () => filteredParents.filter((c) => c.flow_type === "expense"),
    [filteredParents],
  );
  const incomeParents = useMemo(
    () => filteredParents.filter((c) => c.flow_type === "income"),
    [filteredParents],
  );
  const showFlowSections =
    flowType === "all" && expenseParents.length > 0 && incomeParents.length > 0;

  const metaById = useMemo(() => {
    const map = new Map<string, CategoryMeta>();
    for (const parent of filteredParents) {
      map.set(parent.id, {
        id: parent.id,
        name: parent.name,
        icon: parent.icon,
        parentId: null,
        parentName: null,
        flowType: parent.flow_type,
      });
      for (const child of parent.children ?? []) {
        map.set(child.id, {
          id: child.id,
          name: child.name,
          icon: child.icon || parent.icon,
          parentId: parent.id,
          parentName: parent.name,
          flowType: child.flow_type,
        });
      }
    }
    return map;
  }, [filteredParents]);

  const selectedMeta = value ? metaById.get(value) : undefined;
  const selectedParentId = selectedMeta
    ? (selectedMeta.parentId ?? selectedMeta.id)
    : null;

  const activeParent = useMemo(() => {
    if (activeParentId) {
      const found = filteredParents.find((p) => p.id === activeParentId);
      if (found) return found;
    }
    if (selectedParentId) {
      const found = filteredParents.find((p) => p.id === selectedParentId);
      if (found) return found;
    }
    return filteredParents[0] ?? null;
  }, [activeParentId, filteredParents, selectedParentId]);

  const triggerText = selectedMeta
    ? selectedMeta.parentName
      ? `${selectedMeta.parentName} / ${selectedMeta.name}`
      : selectedMeta.name
    : emptyLabel;

  function handleOpenChange(next: boolean) {
    if (next) {
      setActiveParentId(selectedParentId ?? filteredParents[0]?.id ?? null);
    }
    setOpen(next);
  }

  function handleSelect(nextId: string) {
    onValueChange(nextId);
    setOpen(false);
  }

  function renderParentButton(parent: CategoryTreeOut) {
    const children = parent.children ?? [];
    const hasChildren = children.length > 0;
    const isActive = activeParent?.id === parent.id;
    const isLeafSelected = !hasChildren && value === parent.id;
    const containsSelection = selectedParentId === parent.id;

    return (
      <button
        key={parent.id}
        type="button"
        onMouseEnter={() => setActiveParentId(parent.id)}
        onFocus={() => setActiveParentId(parent.id)}
        onClick={() => {
          if (!hasChildren) {
            handleSelect(parent.id);
          } else {
            setActiveParentId(parent.id);
          }
        }}
        className={cn(
          "flex w-full cursor-pointer items-center justify-between gap-1.5 rounded-[var(--radius-sm)] px-2 py-1.5 text-left text-xs transition-colors outline-none",
          isActive
            ? "bg-accent-soft font-medium text-accent-ink"
            : "text-foreground hover:bg-surface-hover",
        )}
      >
        <span className="flex min-w-0 flex-1 items-center gap-1.5">
          <CategoryIcon icon={parent.icon} className="h-3.5 w-3.5 shrink-0" />
          <span className="truncate">{parent.name}</span>
          {containsSelection && !isLeafSelected ? (
            <span
              className="h-1.5 w-1.5 shrink-0 rounded-full bg-primary"
              aria-hidden="true"
            />
          ) : null}
        </span>
        {isLeafSelected ? (
          <Check className="h-3.5 w-3.5 shrink-0 text-primary" aria-hidden="true" />
        ) : hasChildren ? (
          <ChevronRight
            className="h-3.5 w-3.5 shrink-0 text-muted-foreground"
            aria-hidden="true"
          />
        ) : null}
      </button>
    );
  }

  return (
    <div className={cn("min-w-0", className)}>
      <Popover open={open} onOpenChange={handleOpenChange}>
        <PopoverTrigger asChild>
          <button
            type="button"
            disabled={disabled}
            aria-label={ariaLabel}
            aria-expanded={open}
            title={selectedMeta ? triggerText : undefined}
            className={cn(
              "ol-input flex w-full items-center justify-between gap-2 px-3 py-1.5 text-left text-xs text-foreground disabled:cursor-not-allowed disabled:opacity-50",
              size === "sm" ? "h-8" : "h-9",
              triggerClassName,
            )}
          >
            <span className="flex min-w-0 flex-1 items-center gap-1.5">
              {selectedMeta ? (
                <>
                  <CategoryIcon
                    icon={selectedMeta.icon}
                    className="h-3.5 w-3.5 shrink-0 text-accent-ink"
                  />
                  <span className="truncate">{triggerText}</span>
                </>
              ) : (
                <span className="truncate text-muted-foreground">{emptyLabel}</span>
              )}
            </span>
            <ChevronDown
              className={cn(
                "h-3.5 w-3.5 shrink-0 text-muted-foreground transition-transform",
                open && "rotate-180",
              )}
              aria-hidden="true"
            />
          </button>
        </PopoverTrigger>
        <PopoverContent
          align={align}
          collisionPadding={12}
          className="w-[344px] max-w-[calc(100vw-2rem)] overflow-hidden p-0"
        >
          <div className="grid grid-cols-[148px_1fr]">
            {/* 第一级：父分类列表（阻止滚轮冒泡，避免 Dialog 内滚动被外层锁死） */}
            <div
              onWheel={(e) => e.stopPropagation()}
              className="max-h-[288px] overflow-y-auto border-r border-border bg-surface-subtle/40 p-1.5"
            >
              <button
                type="button"
                onClick={() => handleSelect("")}
                className={cn(
                  "flex w-full cursor-pointer items-center justify-between gap-1.5 rounded-[var(--radius-sm)] px-2 py-1.5 text-left text-xs transition-colors outline-none hover:bg-surface-hover",
                  !selectedMeta ? "font-semibold text-accent-ink" : "text-muted-foreground",
                )}
              >
                <span className="truncate">{emptyLabel}</span>
                {!selectedMeta ? (
                  <Check className="h-3.5 w-3.5 shrink-0 text-primary" aria-hidden="true" />
                ) : null}
              </button>

              {filteredParents.length > 0 ? (
                <div className="my-1 h-px bg-border" role="separator" />
              ) : null}

              {showFlowSections ? (
                <div className="space-y-0.5">
                  <div className="px-2 py-1 text-[11px] font-semibold text-muted-foreground">
                    支出分类
                  </div>
                  {expenseParents.map(renderParentButton)}
                  <div className="my-1 h-px bg-border" role="separator" />
                  <div className="px-2 py-1 text-[11px] font-semibold text-muted-foreground">
                    收入分类
                  </div>
                  {incomeParents.map(renderParentButton)}
                </div>
              ) : (
                <div className="space-y-0.5">{filteredParents.map(renderParentButton)}</div>
              )}
            </div>

            {/* 第二级：子分类列表（支持直接选中父分类“不细分”） */}
            <div
              onWheel={(e) => e.stopPropagation()}
              className="max-h-[288px] overflow-y-auto p-1.5"
            >
              {activeParent ? (
                <div className="space-y-0.5">
                  <div className="flex items-center gap-1.5 px-2 py-1 text-[11px] font-semibold text-muted-foreground">
                    <CategoryIcon icon={activeParent.icon} className="h-3 w-3 shrink-0" />
                    <span className="truncate">{activeParent.name}</span>
                  </div>
                  <button
                    type="button"
                    onClick={() => handleSelect(activeParent.id)}
                    className={cn(
                      "flex w-full cursor-pointer items-center justify-between gap-1.5 rounded-[var(--radius-sm)] px-2 py-1.5 text-left text-xs transition-colors outline-none hover:bg-accent-soft hover:text-accent-ink",
                      value === activeParent.id
                        ? "bg-accent-soft font-semibold text-accent-ink"
                        : "text-muted-foreground",
                    )}
                  >
                    <span className="truncate">{activeParent.name}（不细分）</span>
                    {value === activeParent.id ? (
                      <Check className="h-3.5 w-3.5 shrink-0 text-primary" aria-hidden="true" />
                    ) : null}
                  </button>
                  {(activeParent.children ?? []).map((child) => {
                    const isSelected = value === child.id;
                    return (
                      <button
                        key={child.id}
                        type="button"
                        onClick={() => handleSelect(child.id)}
                        className={cn(
                          "flex w-full cursor-pointer items-center justify-between gap-1.5 rounded-[var(--radius-sm)] px-2 py-1.5 text-left text-xs transition-colors outline-none hover:bg-accent-soft hover:text-accent-ink",
                          isSelected
                            ? "bg-accent-soft font-semibold text-accent-ink"
                            : "text-foreground",
                        )}
                      >
                        <span className="flex min-w-0 flex-1 items-center gap-1.5">
                          <CategoryIcon
                            icon={child.icon || activeParent.icon}
                            className="h-3.5 w-3.5 shrink-0"
                          />
                          <span className="truncate">{child.name}</span>
                        </span>
                        {isSelected ? (
                          <Check
                            className="h-3.5 w-3.5 shrink-0 text-primary"
                            aria-hidden="true"
                          />
                        ) : null}
                      </button>
                    );
                  })}
                </div>
              ) : (
                <div className="flex h-full min-h-[120px] items-center justify-center px-3 text-xs text-muted-foreground">
                  暂无可选分类
                </div>
              )}
            </div>
          </div>
        </PopoverContent>
      </Popover>
    </div>
  );
}
