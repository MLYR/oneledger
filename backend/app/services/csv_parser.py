"""支付宝与微信官方 CSV 账单解析服务：编码探测、非现金流过滤、去重指纹与自动分类匹配。"""

import csv
import hashlib
import io
import re
import uuid
from dataclasses import dataclass
from datetime import UTC, datetime
from decimal import Decimal, InvalidOperation
from typing import Literal
from zoneinfo import ZoneInfo

from fastapi import HTTPException, status

from app.db.models.ledger import Account, Category
from app.schemas.ingestion import CsvImportPreviewItem

ProviderType = Literal["alipay", "wechat"]

ENCODINGS_TO_TRY = ("utf-8-sig", "utf-8", "gb18030", "gbk")
SKIP_STATUS_KEYWORDS = ("交易关闭", "等待付款", "交易失败", "已关闭", "未支付")
REFUND_KEYWORDS = ("退款", "已全额退款", "部分退款")
NON_CASHFLOW_MARKERS = ("不计收支", "中性交易", "/")


@dataclass(slots=True)
class CsvParseResult:
    provider: ProviderType
    encoding: str
    total_rows: int
    skipped_count: int
    skipped_reasons: list[str]
    items: list[CsvImportPreviewItem]


def decode_csv_bytes(raw: bytes) -> tuple[str, str]:
    """按 UTF-8 BOM/UTF-8 → GB18030/GBK 顺序探测解码上传的 CSV 账单字节流。"""
    for enc in ENCODINGS_TO_TRY:
        try:
            return raw.decode(enc), enc
        except UnicodeDecodeError:
            continue
    raise HTTPException(
        status_code=status.HTTP_400_BAD_REQUEST,
        detail={
            "code": "CSV_ENCODING_UNSUPPORTED",
            "message": "无法识别 CSV 文件编码，请使用支付宝或微信官方导出的 UTF-8/GBK 账单。",
            "details": {},
        },
    )


def _clean_cell(value: str | None) -> str:
    if value is None:
        return ""
    return value.strip().lstrip("\t").strip()


def _parse_decimal_amount(raw_amount: str) -> Decimal | None:
    cleaned = re.sub(r"[¥￥,\s元]", "", _clean_cell(raw_amount))
    if not cleaned:
        return None
    try:
        val = abs(Decimal(cleaned))
    except InvalidOperation:
        return None
    if val <= Decimal("0"):
        return None
    return val.quantize(Decimal("0.01"))


def _parse_datetime(raw_dt: str, tz_name: str) -> datetime | None:
    cleaned = _clean_cell(raw_dt)
    if not cleaned:
        return None
    tz = ZoneInfo(tz_name)
    for fmt in ("%Y-%m-%d %H:%M:%S", "%Y/%m/%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y/%m/%d %H:%M"):
        try:
            dt = datetime.strptime(cleaned, fmt)
            return dt.replace(tzinfo=tz).astimezone(UTC)
        except ValueError:
            continue
    return None


def compute_dedup_hash(
    provider: ProviderType,
    external_order_id: str | None,
    occurred_at: datetime,
    tx_type: str,
    amount: Decimal,
    counterparty: str,
    item_desc: str,
) -> str:
    """生成 SHA-256 去重指纹：拼接渠道、外部单号、UTC 时间、类型、金额、交易对方与商品。"""
    normalized_time = occurred_at.astimezone(UTC).isoformat()
    payload = "|".join(
        [
            provider,
            (external_order_id or "").strip(),
            normalized_time,
            tx_type,
            format(amount.quantize(Decimal("0.01")), "f"),
            counterparty.strip(),
            item_desc.strip(),
        ]
    )
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def _detect_header_and_provider(
    rows: list[list[str]],
) -> tuple[int, ProviderType, dict[str, int]]:
    # 支付宝与微信官方 CSV 前几十行常含统计摘要，前 60 行内扫描同时含时间与金额的表头行。
    for idx, row in enumerate(rows[:60]):
        normalized = [_clean_cell(c) for c in row]
        col_map = {name: i for i, name in enumerate(normalized) if name}
        has_time = "交易时间" in col_map or "交易创建时间" in col_map
        has_amount = any(k in col_map for k in ("金额", "金额(元)", "金额（元）"))
        if not (has_time and has_amount):
            continue
        if "微信" in "".join(normalized) or "交易单号" in col_map or "当前状态" in col_map:
            return idx, "wechat", col_map
        return idx, "alipay", col_map
    raise HTTPException(
        status_code=status.HTTP_400_BAD_REQUEST,
        detail={
            "code": "CSV_HEADER_NOT_FOUND",
            "message": "未找到支付宝或微信账单表头，请确认上传的是官方原始 CSV 账单。",
            "details": {},
        },
    )


def _match_account(
    payment_method: str,
    provider: ProviderType,
    accounts: list[Account],
) -> uuid.UUID | None:
    active = [a for a in accounts if not a.is_archived]
    if not active:
        return None
    pm = payment_method.lower()
    for acc in active:
        if acc.name.lower() in pm or (pm and pm in acc.name.lower()):
            return acc.id
    preferred_type = "alipay" if provider == "alipay" else "wechat"
    if "信用卡" in payment_method or "花呗" in payment_method or "白条" in payment_method:
        for acc in active:
            if acc.account_type == "credit_card":
                return acc.id
    for acc in active:
        if acc.account_type == preferred_type:
            return acc.id
    return active[0].id


def _match_category(
    tx_type: str,
    raw_category: str,
    item_desc: str,
    counterparty: str,
    categories: list[Category],
) -> uuid.UUID | None:
    if tx_type not in ("expense", "income"):
        return None
    candidates = [c for c in categories if c.flow_type == tx_type]
    if not candidates:
        return None
    haystack = f"{raw_category} {item_desc} {counterparty}".lower()
    for cat in candidates:
        if cat.name.lower() in haystack:
            return cat.id
    keyword_map: dict[str, tuple[str, ...]] = {
        "餐饮": (
            "餐饮",
            "美食",
            "咖啡",
            "奶茶",
            "外卖",
            "美团",
            "饿了么",
            "瑞幸",
            "星巴克",
            "餐厅",
        ),
        "交通": ("交通", "地铁", "公交", "打车", "滴滴", "高德", "出行", "高铁", "12306", "加油"),
        "购物": ("购物", "日用", "百货", "淘宝", "京东", "拼多多", "超市", "便利店", "服饰"),
        "居住": ("房租", "物业", "水电", "燃气", "话费", "宽带", "通讯"),
        "医疗": ("医疗", "医院", "药房", "药店", "诊所", "体检"),
        "娱乐": ("娱乐", "电影", "游戏", "会员", "影音", "旅游"),
        "工资": ("工资", "薪资", "发薪", "奖金"),
        "报销": ("退款", "报销", "退货"),
    }
    for prefix, kws in keyword_map.items():
        if any(kw in haystack for kw in kws):
            for cat in candidates:
                if prefix in cat.name:
                    return cat.id
    return None


def parse_bill_csv(
    raw_bytes: bytes,
    *,
    tz_name: str = "Asia/Shanghai",
    accounts: list[Account] | None = None,
    categories: list[Category] | None = None,
) -> CsvParseResult:
    text, encoding = decode_csv_bytes(raw_bytes)
    rows = list(csv.reader(io.StringIO(text)))
    header_idx, provider, col = _detect_header_and_provider(rows)

    def get_col(row: list[str], *names: str) -> str:
        for name in names:
            pos = col.get(name)
            if pos is not None and pos < len(row):
                return _clean_cell(row[pos])
        return ""

    data_rows = rows[header_idx + 1 :]
    items: list[CsvImportPreviewItem] = []
    skipped_count = 0
    skipped_reason_counts: dict[str, int] = {}

    def record_skip(reason: str) -> None:
        nonlocal skipped_count
        skipped_count += 1
        skipped_reason_counts[reason] = skipped_reason_counts.get(reason, 0) + 1

    acc_list = accounts or []
    cat_list = categories or []
    total_non_empty = 0

    for offset, row in enumerate(data_rows, start=header_idx + 2):
        if not any(_clean_cell(c) for c in row):
            continue
        total_non_empty += 1

        raw_time = get_col(row, "交易时间", "交易创建时间")
        occurred_at = _parse_datetime(raw_time, tz_name)
        if occurred_at is None:
            record_skip("非有效交易行或时间格式无法解析")
            continue

        raw_status = get_col(row, "交易状态", "当前状态")
        if any(kw in raw_status for kw in SKIP_STATUS_KEYWORDS):
            record_skip(f"忽略状态：{raw_status}")
            continue

        raw_flow = get_col(row, "收/支", "资金状态")
        raw_type = get_col(row, "交易类型", "交易分类")
        counterparty = get_col(row, "交易对方")
        item_desc = get_col(row, "商品说明", "商品", "商品名称")
        payment_method = get_col(row, "收/付款方式", "支付方式")
        order_id = get_col(row, "交易订单号", "交易单号", "交易号") or None
        raw_note = get_col(row, "备注")
        raw_amount = get_col(row, "金额", "金额(元)", "金额（元）")

        amount = _parse_decimal_amount(raw_amount)
        if amount is None:
            record_skip("金额为零或无法解析")
            continue

        is_refund = any(
            kw in text_part
            for kw in REFUND_KEYWORDS
            for text_part in (raw_status, raw_type, item_desc)
        )

        if raw_flow in ("支出", "已支出"):
            tx_type: Literal["expense", "income", "transfer"] = "expense"
        elif raw_flow in ("收入", "已收入"):
            tx_type = "income"
        # 不计收支/中性交易仅在命中退款关键词时转记为收入，其余直接过滤防虚增收支。
        elif raw_flow in NON_CASHFLOW_MARKERS or not raw_flow:
            if is_refund:
                tx_type = "income"
            else:
                record_skip("过滤不计收支/中性交易")
                continue
        else:
            record_skip(f"未识别收支方向：{raw_flow}")
            continue

        note_parts = [p for p in (counterparty, item_desc) if p and p != "/"]
        if raw_note and raw_note != "/":
            note_parts.append(raw_note)
        note = " · ".join(note_parts)[:500] or f"{provider} 账单导入"

        tags = [f"csv:{provider}"]
        if is_refund:
            tags.append("refund")

        dedup_hash = compute_dedup_hash(
            provider=provider,
            external_order_id=order_id,
            occurred_at=occurred_at,
            tx_type=tx_type,
            amount=amount,
            counterparty=counterparty,
            item_desc=item_desc,
        )

        items.append(
            CsvImportPreviewItem(
                row_index=offset,
                provider=provider,
                tx_type=tx_type,
                amount=amount,
                currency="CNY",
                occurred_at=occurred_at,
                counterparty=counterparty,
                item_desc=item_desc,
                payment_method=payment_method,
                suggested_account_id=_match_account(payment_method, provider, acc_list),
                suggested_category_id=_match_category(
                    tx_type, raw_type, item_desc, counterparty, cat_list
                ),
                note=note,
                tags=tags,
                dedup_hash=dedup_hash,
                is_duplicate=False,
                is_refund=is_refund,
                external_order_id=order_id,
            )
        )

    reasons = [f"{reason} ({cnt} 条)" for reason, cnt in skipped_reason_counts.items()]
    return CsvParseResult(
        provider=provider,
        encoding=encoding,
        total_rows=total_non_empty,
        skipped_count=skipped_count,
        skipped_reasons=reasons,
        items=items,
    )
