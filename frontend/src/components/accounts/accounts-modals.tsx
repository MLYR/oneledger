"use client";
// 账户页弹窗与抽屉聚合容器：协调 z-40 详情抽屉与上层编辑/划转/投资弹窗的 Esc 挂起状态。

import { AccountDetailDrawer } from "@/components/accounts/account-detail-drawer";
import { AccountFormDialog } from "@/components/accounts/account-form-dialog";
import { AccountTransferDialog } from "@/components/accounts/account-transfer-dialog";
import {
  InvestmentTxDrawer,
  type InvestmentDrawerPrefill,
} from "@/components/investments/investment-tx-drawer";
import { LedgerTxEditDialog } from "@/components/ledger/ledger-tx-edit-dialog";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import type {
  AccountOut,
  AccountSummaryItem,
  CategoryTreeOut,
  TransactionOut,
} from "@/lib/api/ledger";
import { formatMaskedMoney } from "@/lib/format";

export interface TransferModalState {
  open: boolean;
  fromId: string | null;
  toId: string | null;
  amount: string | null;
  note: string | null;
}

interface AccountsModalsProps {
  items: AccountSummaryItem[];
  rawAccounts: AccountOut[];
  categories: CategoryTreeOut[];
  baseCcy: string;
  privacyHidden: boolean;
  selectedAccount: AccountSummaryItem | null;
  onCloseDetail: () => void;
  formOpen: boolean;
  editingAccount: AccountSummaryItem | null;
  onCloseForm: () => void;
  transferState: TransferModalState;
  onCloseTransfer: () => void;
  invDrawerOpen: boolean;
  invPrefill: InvestmentDrawerPrefill | null;
  onCloseInvDrawer: () => void;
  editingTx: TransactionOut | null;
  onCloseEditTx: () => void;
  archivingAccount: AccountSummaryItem | null;
  archiveBusy: boolean;
  onConfirmArchive: () => void;
  onCancelArchive: () => void;
  onEditAccount: (acc: AccountSummaryItem) => void;
  onTransfer: (acc: AccountSummaryItem) => void;
  onRepay: (acc: AccountSummaryItem) => void;
  onQuickEntry: (acc: AccountSummaryItem) => void;
  onAddInvestment: (acc: AccountSummaryItem) => void;
  onRestore: (acc: AccountSummaryItem) => void;
  onEditTx: (tx: TransactionOut) => void;
  onReload: (forceRefresh: boolean) => void;
}

export function AccountsModals({
  items,
  rawAccounts,
  categories,
  baseCcy,
  privacyHidden,
  selectedAccount,
  onCloseDetail,
  formOpen,
  editingAccount,
  onCloseForm,
  transferState,
  onCloseTransfer,
  invDrawerOpen,
  invPrefill,
  onCloseInvDrawer,
  editingTx,
  onCloseEditTx,
  archivingAccount,
  archiveBusy,
  onConfirmArchive,
  onCancelArchive,
  onEditAccount,
  onTransfer,
  onRepay,
  onQuickEntry,
  onAddInvestment,
  onRestore,
  onEditTx,
  onReload,
}: AccountsModalsProps) {
  return (
    <>
      <AccountDetailDrawer
        account={selectedAccount}
        baseCurrency={baseCcy}
        // 子弹窗打开时挂起详情抽屉键盘关闭，保持与弹窗层级（z-40 vs z-50/z-[60]）一致
        suspended={formOpen || transferState.open || invDrawerOpen || Boolean(editingTx)}
        onClose={onCloseDetail}
        onEdit={onEditAccount}
        onTransfer={onTransfer}
        onRepay={onRepay}
        onQuickEntry={onQuickEntry}
        onAddInvestment={onAddInvestment}
        onRestore={onRestore}
        onEditTx={onEditTx}
        onDataChanged={() => onReload(false)}
      />

      <AccountFormDialog
        open={formOpen}
        editingAccount={editingAccount}
        onClose={onCloseForm}
        onSaved={() => onReload(false)}
      />

      <AccountTransferDialog
        open={transferState.open}
        accounts={items}
        defaultFromId={transferState.fromId}
        defaultToId={transferState.toId}
        defaultAmount={transferState.amount}
        defaultNote={transferState.note}
        onClose={onCloseTransfer}
        onTransferred={() => onReload(false)}
      />

      <InvestmentTxDrawer
        open={invDrawerOpen}
        accounts={rawAccounts}
        prefill={invPrefill}
        onClose={onCloseInvDrawer}
        onCreated={() => onReload(true)}
      />

      <LedgerTxEditDialog
        transaction={editingTx}
        accounts={rawAccounts}
        categories={categories}
        onClose={onCloseEditTx}
        onUpdated={() => onReload(false)}
      />

      <ConfirmDialog
        open={Boolean(archivingAccount)}
        title={archivingAccount ? `归档账户「${archivingAccount.name}」` : "归档账户"}
        description="归档后历史收支与投资流水仍完整保留，可随时点击「显示已归档」一键恢复启用。"
        details={
          archivingAccount
            ? [
                `当前余额：${formatMaskedMoney(archivingAccount.current_balance, privacyHidden)} ${archivingAccount.currency}`,
                "恢复后可重新出现在日常记账与活跃账户列表中",
              ]
            : undefined
        }
        confirmLabel="确认归档"
        variant="danger"
        busy={archiveBusy}
        onConfirm={onConfirmArchive}
        onCancel={onCancelArchive}
      />
    </>
  );
}
