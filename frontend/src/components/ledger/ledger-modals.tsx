"use client";
// 记账页弹窗与抽屉统一容器：承载 AI 识账、CSV 导入、交易详情抽屉、编辑弹窗及删除确认。

import { CsvImportWizard } from "@/components/import/csv-import-wizard";
import { LedgerTxDetailDrawer } from "@/components/ledger/ledger-tx-detail-drawer";
import { LedgerTxEditDialog } from "@/components/ledger/ledger-tx-edit-dialog";
import { AiEntryPanel } from "@/components/quick-entry/ai-entry-panel";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle,
} from "@/components/ui/sheet";
import type { AccountOut, CategoryTreeOut, TransactionOut } from "@/lib/api/ledger";

interface LedgerModalsProps {
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  privacyHidden: boolean;
  aiDialogOpen: boolean;
  onAiOpenChange: (open: boolean) => void;
  csvSheetOpen: boolean;
  onCsvOpenChange: (open: boolean) => void;
  viewingTx: TransactionOut | null;
  onCloseView: () => void;
  onEditFromDetail: (tx: TransactionOut) => void;
  onDeleteFromDetail: (tx: TransactionOut) => void;
  onSelectTagFromDetail: (tag: string) => void;
  editingTx: TransactionOut | null;
  onCloseEdit: () => void;
  deletingTx: TransactionOut | null;
  deleteBusy: boolean;
  onCancelDelete: () => void;
  onConfirmDelete: () => void;
  onReload: () => void;
}

export function LedgerModals({
  accounts,
  categories,
  privacyHidden,
  aiDialogOpen,
  onAiOpenChange,
  csvSheetOpen,
  onCsvOpenChange,
  viewingTx,
  onCloseView,
  onEditFromDetail,
  onDeleteFromDetail,
  onSelectTagFromDetail,
  editingTx,
  onCloseEdit,
  deletingTx,
  deleteBusy,
  onCancelDelete,
  onConfirmDelete,
  onReload,
}: LedgerModalsProps) {
  return (
    <>
      {/* AI 识账仅返回草稿预填，严禁直接写库，必须人工核对后提交 */}
      <Dialog open={aiDialogOpen} onOpenChange={onAiOpenChange}>
        <DialogContent className="max-w-2xl">
          <DialogHeader>
            <DialogTitle>AI 自然语言与截图识账</DialogTitle>
            <DialogDescription>
              解析生成结构化草稿，人工核对金额、账户与分类后再确认入库
            </DialogDescription>
          </DialogHeader>
          <AiEntryPanel accounts={accounts} categories={categories} onCommitted={onReload} />
        </DialogContent>
      </Dialog>

      <Sheet open={csvSheetOpen} onOpenChange={onCsvOpenChange}>
        <SheetContent side="right" className="max-w-3xl overflow-y-auto">
          <SheetHeader>
            <SheetTitle>支付宝 / 微信 CSV 账单导入</SheetTitle>
            <SheetDescription>自动去重识别并映射账户与两级分类后批量入库</SheetDescription>
          </SheetHeader>
          <div className="mt-4">
            <CsvImportWizard
              accounts={accounts}
              categories={categories}
              onImported={() => {
                onCsvOpenChange(false);
                onReload();
              }}
            />
          </div>
        </SheetContent>
      </Sheet>

      <LedgerTxDetailDrawer
        transaction={viewingTx}
        accounts={accounts}
        categories={categories}
        privacyHidden={privacyHidden}
        onClose={onCloseView}
        onEdit={onEditFromDetail}
        onDelete={onDeleteFromDetail}
        onSelectTag={onSelectTagFromDetail}
      />

      <LedgerTxEditDialog
        transaction={editingTx}
        accounts={accounts}
        categories={categories}
        onClose={onCloseEdit}
        onUpdated={onReload}
      />

      <ConfirmDialog
        open={Boolean(deletingTx)}
        title="确认删除该笔流水？"
        description={
          deletingTx
            ? `删除 ${deletingTx.amount} ${deletingTx.currency}（${deletingTx.note || "无备注"}）后，将原子撤销对账户余额的影响。`
            : ""
        }
        confirmLabel="确认删除"
        variant="danger"
        busy={deleteBusy}
        onCancel={onCancelDelete}
        onConfirm={onConfirmDelete}
      />
    </>
  );
}
