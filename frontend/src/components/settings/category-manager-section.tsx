"use client";
// 系统设置中的两级收支分类管理区：支持补全默认分类、增删改父子分类，删除时关联流水回退「未分类」。

import { useCallback, useEffect, useMemo, useState } from "react";
import { Pencil, Plus, Sparkles, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import {
  type CategoryDraftState,
  CategoryFormDialog,
} from "@/components/settings/category-form-dialog";
import { CategoryIcon } from "@/components/ui/category-icon";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { ApiError } from "@/lib/api/client";
import {
  type CategoryTreeOut,
  deleteCategory,
  listCategories,
  seedDefaultCategories,
} from "@/lib/api/ledger";

export function CategoryManagerSection() {
  const [flow, setFlow] = useState<"expense" | "income">("expense");
  const [tree, setTree] = useState<CategoryTreeOut[]>([]);
  const [loading, setLoading] = useState(true);
  const [seeding, setSeeding] = useState(false);

  const [modalOpen, setModalOpen] = useState(false);
  const [draft, setDraft] = useState<CategoryDraftState>({
    editingId: null,
    parentId: "",
    name: "",
    icon: "coins",
  });

  const [deletingTarget, setDeletingTarget] = useState<{
    id: string;
    name: string;
    txCount: number;
    childCount: number;
  } | null>(null);
  const [deleteBusy, setDeleteBusy] = useState(false);

  const loadCategories = useCallback(async () => {
    setLoading(true);
    try {
      const res = await listCategories();
      setTree(res);
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "加载收支分类失败");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadCategories();
  }, [loadCategories]);

  const scopedRoots = useMemo(
    () => tree.filter((c) => c.flow_type === flow),
    [tree, flow],
  );

  const parentSelectOptions = useMemo(
    () => [
      { value: "", label: "无（作为一级大类）" },
      ...scopedRoots
        .filter((r) => r.id !== draft.editingId)
        .map((r) => ({ value: r.id, label: r.name })),
    ],
    [scopedRoots, draft.editingId],
  );

  async function handleSeedDefaults() {
    setSeeding(true);
    try {
      const updated = await seedDefaultCategories();
      setTree(updated);
      toast.success("已补全系统默认收支分类");
      window.dispatchEvent(new CustomEvent(DATA_CHANGED_EVENT));
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "补全默认分类失败");
    } finally {
      setSeeding(false);
    }
  }

  async function confirmDelete() {
    if (!deletingTarget) return;
    setDeleteBusy(true);
    try {
      await deleteCategory(deletingTarget.id);
      toast.success(`已删除分类「${deletingTarget.name}」`);
      setDeletingTarget(null);
      await loadCategories();
      window.dispatchEvent(new CustomEvent(DATA_CHANGED_EVENT));
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "删除分类失败");
      setDeletingTarget(null);
    } finally {
      setDeleteBusy(false);
    }
  }

  return (
    <section className="ol-surface-card space-y-4 p-5 sm:p-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-[15.5px] font-bold text-foreground">记账分类管理（两级分类）</h2>
          <p className="mt-0.5 text-xs text-muted-foreground">
            管理支出与收入的一级大类、二级子类；删除时已关联流水会自动转为「未分类」
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <SegmentedControl
            ariaLabel="切换分类收支方向"
            value={flow}
            onChange={setFlow}
            options={[
              { value: "expense", label: "支出分类" },
              { value: "income", label: "收入分类" },
            ]}
          />
          <button
            type="button"
            disabled={seeding}
            onClick={() => void handleSeedDefaults()}
            className="ol-tool-btn"
          >
            <Sparkles className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
            <span>{seeding ? "补全中..." : "补全默认分类"}</span>
          </button>
          <button
            type="button"
            onClick={() => {
              setDraft({
                editingId: null,
                parentId: "",
                name: "",
                icon: flow === "income" ? "wallet" : "fork-spoon",
              });
              setModalOpen(true);
            }}
            className="ol-tool-btn-primary"
          >
            <Plus className="h-3.5 w-3.5" aria-hidden="true" />
            <span>新增一级分类</span>
          </button>
        </div>
      </div>

      {loading ? (
        <div className="py-6 text-center text-xs text-muted-foreground">正在加载分类树...</div>
      ) : scopedRoots.length === 0 ? (
        <EmptyState
          icon={Sparkles}
          title="当前暂无分类"
          description="点击「补全默认分类」一键生成餐饮、出行、购物等全部内置两级分类。"
          compact
        />
      ) : (
        <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
          {scopedRoots.map((root) => {
            const children = root.children ?? [];
            return (
              <div key={root.id} className="ol-metric-well space-y-2.5 p-3.5">
                <div className="flex items-center justify-between gap-2">
                  <div className="flex min-w-0 items-center gap-2">
                    <span className="grid h-8 w-8 shrink-0 place-items-center rounded-[var(--radius-sm)] border border-accent-border bg-accent-soft text-accent-ink">
                      <CategoryIcon icon={root.icon} className="h-4 w-4" />
                    </span>
                    <div className="flex min-w-0 items-center gap-1.5">
                      <span className="truncate text-sm font-bold text-foreground">{root.name}</span>
                      <span className="ol-badge tabular-nums">{root.tx_count ?? 0} 笔</span>
                    </div>
                  </div>
                  <div className="flex shrink-0 items-center gap-1">
                    <button
                      type="button"
                      onClick={() => {
                        setDraft({
                          editingId: null,
                          parentId: root.id,
                          name: "",
                          icon: root.icon ?? "coins",
                        });
                        setModalOpen(true);
                      }}
                      className="ol-tool-btn h-7 px-2 text-[11px]"
                    >
                      <Plus className="h-3 w-3" aria-hidden="true" />
                      <span>子分类</span>
                    </button>
                    <button
                      type="button"
                      aria-label={`编辑分类 ${root.name}`}
                      onClick={() => {
                        setDraft({
                          editingId: root.id,
                          parentId: root.parent_id ?? "",
                          name: root.name,
                          icon: root.icon ?? "coins",
                        });
                        setModalOpen(true);
                      }}
                      className="rounded-[var(--radius-sm)] p-1.5 text-muted-foreground hover:bg-surface hover:text-foreground"
                    >
                      <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                    <button
                      type="button"
                      aria-label={`删除分类 ${root.name}`}
                      onClick={() =>
                        setDeletingTarget({
                          id: root.id,
                          name: root.name,
                          txCount: root.tx_count ?? 0,
                          childCount: children.length,
                        })
                      }
                      className="rounded-[var(--radius-sm)] p-1.5 text-muted-foreground hover:bg-danger-soft hover:text-danger"
                    >
                      <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                  </div>
                </div>

                {children.length > 0 ? (
                  <div className="flex flex-wrap gap-1.5 border-t border-border pt-2">
                    {children.map((ch) => (
                      <div
                        key={ch.id}
                        className="group inline-flex items-center gap-1 rounded-full border border-border bg-surface px-2.5 py-1 text-xs transition-colors hover:border-accent-border"
                      >
                        <span className="font-medium text-foreground">{ch.name}</span>
                        <span className="font-mono text-[11px] text-muted-foreground tabular-nums">
                          {ch.tx_count ?? 0}
                        </span>
                        <span className="inline-flex items-center gap-0.5 opacity-0 transition-opacity group-hover:opacity-100 group-focus-within:opacity-100">
                          <button
                            type="button"
                            aria-label={`编辑子分类 ${ch.name}`}
                            title="编辑"
                            onClick={() => {
                              setDraft({
                                editingId: ch.id,
                                parentId: ch.parent_id ?? "",
                                name: ch.name,
                                icon: ch.icon ?? "coins",
                              });
                              setModalOpen(true);
                            }}
                            className="rounded-full p-1 text-muted-foreground hover:bg-surface-subtle hover:text-foreground"
                          >
                            <Pencil className="h-3 w-3" aria-hidden="true" />
                          </button>
                          <button
                            type="button"
                            aria-label={`删除子分类 ${ch.name}`}
                            title="删除"
                            onClick={() =>
                              setDeletingTarget({
                                id: ch.id,
                                name: ch.name,
                                txCount: ch.tx_count ?? 0,
                                childCount: 0,
                              })
                            }
                            className="rounded-full p-1 text-muted-foreground hover:bg-danger-soft hover:text-danger"
                          >
                            <Trash2 className="h-3 w-3" aria-hidden="true" />
                          </button>
                        </span>
                      </div>
                    ))}
                  </div>
                ) : (
                  <div className="text-[11px] text-muted-foreground">暂无二级子类，可点击右上角添加</div>
                )}
              </div>
            );
          })}
        </div>
      )}

      <CategoryFormDialog
        open={modalOpen}
        flow={flow}
        draft={draft}
        setDraft={setDraft}
        parentOptions={parentSelectOptions}
        onClose={() => setModalOpen(false)}
        onSaved={() => {
          void loadCategories();
          window.dispatchEvent(new CustomEvent(DATA_CHANGED_EVENT));
        }}
      />

      <ConfirmDialog
        open={Boolean(deletingTarget)}
        title="确认删除该分类？"
        description={
          deletingTarget
            ? `即将删除「${deletingTarget.name}」${
                deletingTarget.childCount > 0 ? `及其下 ${deletingTarget.childCount} 个子分类` : ""
              }。`
            : ""
        }
        details={
          deletingTarget && deletingTarget.txCount > 0
            ? [
                `当前已有 ${deletingTarget.txCount} 笔账单流水引用该分类，删除后这些流水不会丢失，会自动归入「未分类」。`,
              ]
            : undefined
        }
        confirmLabel="确认删除"
        variant="danger"
        busy={deleteBusy}
        onCancel={() => !deleteBusy && setDeletingTarget(null)}
        onConfirm={() => void confirmDelete()}
      />
    </section>
  );
}
