"""数据摄入 Schema：覆盖 AI 解析草稿、快捷记账 Webhook 以及微信/支付宝 CSV 导入模型。"""

import uuid
from datetime import datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, Field

from app.schemas.ledger import DecimalStr, TransactionOut, TxType


class AiParseTextRequest(BaseModel):
    text: str = Field(min_length=1, max_length=2000)
    reference_time: datetime | None = None


# AI 解析草稿仅用于前端预填与确认，不直接落库。
class AiTransactionDraft(BaseModel):
    tx_type: TxType = "expense"
    amount: DecimalStr | None = None
    currency: str = "CNY"
    account_id: uuid.UUID | None = None
    account_name: str | None = None
    to_account_id: uuid.UUID | None = None
    to_account_name: str | None = None
    category_id: uuid.UUID | None = None
    category_name: str | None = None
    occurred_at: datetime
    note: str = ""
    tags: list[str] = Field(default_factory=list)
    confidence: DecimalStr = Decimal("0.80")
    reasoning: str | None = None


class AiParseResponse(BaseModel):
    drafts: list[AiTransactionDraft]
    model_used: str
    raw_summary: str | None = None


class ShortcutTransactionRequest(BaseModel):
    # 模式 1：结构化字段直传，直接按标准记账校验入账。
    tx_type: TxType | None = None
    amount: Decimal | None = Field(default=None, gt=Decimal("0"))
    currency: str | None = Field(default=None, min_length=3, max_length=10)
    account_id: uuid.UUID | None = None
    account_name: str | None = Field(default=None, max_length=100)
    to_account_id: uuid.UUID | None = None
    to_account_name: str | None = Field(default=None, max_length=100)
    category_id: uuid.UUID | None = None
    category_name: str | None = Field(default=None, max_length=64)
    note: str | None = Field(default=None, max_length=2000)
    tags: list[str] = Field(default_factory=list)
    occurred_at: datetime | None = None
    # 模式 2：传入 raw_text 交由 AI 解析；auto_commit=False 时仅返回预览草稿。
    raw_text: str | None = Field(default=None, max_length=2000)
    auto_commit: bool = False


class ShortcutTransactionResponse(BaseModel):
    mode: Literal["committed", "preview"]
    transaction: TransactionOut | None = None
    draft: AiTransactionDraft | None = None
    message: str


# CSV 导入预览行：dedup_hash 用于库内去重及同文件内防重检测。
class CsvImportPreviewItem(BaseModel):
    row_index: int
    provider: Literal["alipay", "wechat"]
    tx_type: TxType
    amount: DecimalStr
    currency: str = "CNY"
    occurred_at: datetime
    counterparty: str
    item_desc: str
    payment_method: str
    suggested_account_id: uuid.UUID | None = None
    suggested_category_id: uuid.UUID | None = None
    note: str
    tags: list[str] = Field(default_factory=list)
    dedup_hash: str
    is_duplicate: bool = False
    is_refund: bool = False
    external_order_id: str | None = None


class CsvImportPreviewResponse(BaseModel):
    provider: Literal["alipay", "wechat"]
    encoding: str
    total_rows: int
    parsed_count: int
    skipped_count: int
    duplicate_count: int
    skipped_reasons: list[str] = Field(default_factory=list)
    items: list[CsvImportPreviewItem]


class CsvImportConfirmItem(BaseModel):
    tx_type: TxType
    account_id: uuid.UUID
    to_account_id: uuid.UUID | None = None
    category_id: uuid.UUID | None = None
    amount: Decimal = Field(gt=Decimal("0"))
    currency: str = Field(default="CNY", min_length=3, max_length=10)
    occurred_at: datetime
    note: str | None = Field(default=None, max_length=2000)
    tags: list[str] = Field(default_factory=list)
    dedup_hash: str = Field(min_length=16, max_length=64)
    source: Literal["csv_alipay", "csv_wechat"] = "csv_alipay"


class CsvImportConfirmRequest(BaseModel):
    items: list[CsvImportConfirmItem] = Field(min_length=1, max_length=2000)


class CsvImportConfirmResponse(BaseModel):
    imported_count: int
    skipped_duplicate_count: int
    transaction_ids: list[uuid.UUID]
