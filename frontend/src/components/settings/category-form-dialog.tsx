"use client";
// 收支分类新增/编辑弹窗：支持绑定图标及调整一级大类归属。

import { useState } from "react";
import { toast } from "sonner";
import { CATEGORY_ICON_OPTIONS, CategoryIcon } from "@/components/ui/category-icon";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { UiSelect, type UiSelectOption } from "@/components/ui/ui-select";
import { ApiError } from "@/lib/api/client";
import { createCategory, updateCategory } from "@/lib/api/ledger";

export interface CategoryDraftState {
  editingId: string | null;
  parentId: string;
  name: string;
  icon: string;
}

interface CategoryFormDialogProps {
  open: boolean;
  flow: "expense" | "income";
  draft: CategoryDraftState;
  setDraft: React.Dispatch<React.SetStateAction<CategoryDraftState>>;
  parentOptions: UiSelectOption[];
  onClose: () => void;
  onSaved: () => void;
}

export function CategoryFormDialog({
  open,
  flow,
  draft,
  setDraft,
  parentOptions,
  onClose,
  onSaved,
}: CategoryFormDialogProps) {
  const [saving, setSaving] = useState(false);

  async function handleSave(e: React.FormEvent) {
    e.preventDefault();
    const trimmed = draft.name.trim();
    if (!trimmed) {
      toast.error("请输入分类名称");
      return;
    }
    setSaving(true);
    try {
      if (draft.editingId) {
        await updateCategory(draft.editingId, {
          name: trimmed,
          parent_id: draft.parentId || null,
          icon: draft.icon,
        });
        toast.success(`已更新分类「${trimmed}」`);
      } else {
        await createCategory({
          name: trimmed,
          flow_type: flow,
          parent_id: draft.parentId || null,
          icon: draft.icon,
          sort_order: 0,
        });
        toast.success(`已新增分类「${trimmed}」`);
      }
      onClose();
      onSaved();
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "保存分类失败");
    } finally {
      setSaving(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={(next) => !next && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle>{draft.editingId ? "编辑分类" : "新增分类"}</DialogTitle>
          <DialogDescription>
            {flow === "expense" ? "支出分类" : "收入分类"} · 支持绑定图标与归属一级大类
          </DialogDescription>
        </DialogHeader>

        <form onSubmit={handleSave} className="space-y-3.5">
          <div>
            <label className="mb-1 block text-xs font-medium text-muted-foreground">分类名称</label>
            <input
              type="text"
              required
              value={draft.name}
              onChange={(e) => setDraft((d) => ({ ...d, name: e.target.value }))}
              placeholder="如：咖啡茶饮 / 宠物医疗"
              className="ol-input h-9 w-full px-3 text-sm"
            />
          </div>

          <div>
            <label className="mb-1 block text-xs font-medium text-muted-foreground">上级大类</label>
            <UiSelect
              ariaLabel="选择上级分类"
              value={draft.parentId}
              onValueChange={(v) => setDraft((d) => ({ ...d, parentId: v }))}
              options={parentOptions}
            />
          </div>

          <div>
            <span className="mb-1.5 block text-xs font-medium text-muted-foreground">选择图标</span>
            <div className="grid grid-cols-6 gap-1.5">
              {CATEGORY_ICON_OPTIONS.map((opt) => {
                const active = draft.icon === opt.key;
                return (
                  <button
                    key={opt.key}
                    type="button"
                    onClick={() => setDraft((d) => ({ ...d, icon: opt.key }))}
                    className={`flex flex-col items-center gap-1 rounded-[var(--radius-sm)] border py-2 text-[10.5px] transition-colors ${
                      active
                        ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                        : "border-border bg-surface-subtle text-muted-foreground hover:text-foreground"
                    }`}
                  >
                    <CategoryIcon icon={opt.key} className="h-4 w-4" />
                    <span>{opt.label}</span>
                  </button>
                );
              })}
            </div>
          </div>

          <DialogFooter>
            <button type="button" onClick={onClose} className="ol-tool-btn">
              取消
            </button>
            <button type="submit" disabled={saving} className="ol-tool-btn-primary">
              {saving ? "保存中..." : "保存分类"}
            </button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
