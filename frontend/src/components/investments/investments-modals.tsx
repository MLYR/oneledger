"use client";
// 投资页弹窗与抽屉聚合容器：集中管理详情抽屉、交易抽屉、账户迁移、QDII 配置及删除确认。

import {
  type InvestmentConfirmState,
  InvestmentDeleteDialog,
} from "@/components/investments/investment-delete-dialog";
import {
  InvestmentTxDrawer,
  type InvestmentDrawerPrefill,
} from "@/components/investments/investment-tx-drawer";
import { PositionDetailDrawer } from "@/components/investments/position-detail-drawer";
import { PositionMoveDialog } from "@/components/investments/position-move-dialog";
import { QdiiConfigDialog } from "@/components/investments/qdii-config-dialog";
import type { InvestmentTxOut, PositionItemOut } from "@/lib/api/investments";
import type { AccountOut } from "@/lib/api/ledger";

interface InvestmentsModalsProps {
  selectedPositionId: string | null;
  onCloseDetail: () => void;
  drawerOpen: boolean;
  accounts: AccountOut[];
  drawerPrefill: InvestmentDrawerPrefill | null;
  editingTx: InvestmentTxOut | null;
  onCloseTxDrawer: () => void;
  movingPosition: PositionItemOut | null;
  existingPositions: PositionItemOut[];
  onCloseMove: () => void;
  qdiiAsset: { id: string; label: string } | null;
  onCloseQdii: () => void;
  confirmState: InvestmentConfirmState;
  confirmBusy: boolean;
  onConfirmAction: () => void;
  onCancelConfirm: () => void;
  onQuickTrade: (item: PositionItemOut) => void;
  onConfigureQdii: (item: PositionItemOut) => void;
  onMoveAccount: (item: PositionItemOut) => void;
  onEditTx: (tx: InvestmentTxOut) => void;
  onDeleteTx: (tx: InvestmentTxOut) => void;
  onReload: (forceRefresh: boolean) => void;
  onNotice: (msg: string) => void;
}

export function InvestmentsModals(props: InvestmentsModalsProps) {
  // 子弹窗打开时挂起持仓详情抽屉的 Esc 监听，避免按键同时关闭两层浮层
  const hasModal =
    props.drawerOpen ||
    Boolean(props.movingPosition) ||
    Boolean(props.qdiiAsset) ||
    Boolean(props.confirmState);

  return (
    <>
      <PositionDetailDrawer
        positionId={props.selectedPositionId}
        suspended={hasModal}
        onClose={props.onCloseDetail}
        onQuickTrade={props.onQuickTrade}
        onConfigureQdii={props.onConfigureQdii}
        onMoveAccount={props.onMoveAccount}
        onEditTx={props.onEditTx}
        onDeleteTx={props.onDeleteTx}
      />

      <InvestmentTxDrawer
        open={props.drawerOpen}
        accounts={props.accounts}
        prefill={props.drawerPrefill}
        editingTx={props.editingTx}
        onClose={props.onCloseTxDrawer}
        onCreated={() => props.onReload(false)}
        onUpdated={() => {
          props.onNotice("投资流水已更新并重新计算持仓。");
          props.onReload(false);
        }}
      />

      <PositionMoveDialog
        position={props.movingPosition}
        accounts={props.accounts}
        existingPositions={props.existingPositions}
        onClose={props.onCloseMove}
        onMoved={(res) => {
          props.onNotice(
            `已迁移 ${res.moved_tx_count} 笔投资流水至目标账户（同步搬迁 ${res.moved_cash_tx_count} 笔资金变动）`,
          );
          props.onReload(false);
        }}
      />

      <QdiiConfigDialog
        open={Boolean(props.qdiiAsset)}
        assetId={props.qdiiAsset?.id ?? null}
        assetLabel={props.qdiiAsset?.label}
        onClose={props.onCloseQdii}
        onSaved={() => props.onReload(true)}
      />

      <InvestmentDeleteDialog
        confirmState={props.confirmState}
        busy={props.confirmBusy}
        onConfirm={props.onConfirmAction}
        onCancel={props.onCancelConfirm}
      />
    </>
  );
}
