"""AI 智能记账解析服务：调用 OpenAI 兼容接口返回预填草稿（严格只读，绝不直接写库）。"""

import base64
import json
import re
import uuid
from datetime import UTC, datetime
from decimal import Decimal, InvalidOperation
from typing import Any
from zoneinfo import ZoneInfo

import httpx
from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import decrypt_secret
from app.db.models.ledger import Account, Category
from app.db.models.user import User
from app.schemas.ingestion import AiParseResponse, AiTransactionDraft

ALLOWED_IMAGE_MIME_TYPES = {"image/png", "image/jpeg", "image/jpg", "image/webp"}
MAX_IMAGE_BYTES = 10 * 1024 * 1024  # 单张截图上限 10 MiB


def _resolve_ai_credentials(user: User, *, require_vision: bool = False) -> tuple[str, str, str]:
    """从用户配置读取并经服务端 AES-GCM 解密 API Key；仅在内存使用，严禁打印或落日志。"""
    raw_ai = user.ai_config_enc or {}
    base_url = str(raw_ai.get("base_url") or "").strip().rstrip("/")
    enc_key = raw_ai.get("api_key_enc")
    text_model = str(raw_ai.get("text_model") or "").strip()
    vision_model = str(raw_ai.get("vision_model") or "").strip()
    model = (vision_model or text_model) if require_vision else text_model

    if not base_url or not isinstance(enc_key, str) or not enc_key or not model:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "AI_CONFIG_INCOMPLETE",
                "message": "请先在「系统设置 → AI 接口配置」中填写 Base URL、API Key 与模型名称。",
                "details": {},
            },
        )
    try:
        api_key = decrypt_secret(enc_key)
    except Exception as err:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail={
                "code": "AI_KEY_DECRYPT_FAILED",
                "message": "AI API Key 解密失败，请在系统设置中重新保存。",
                "details": {},
            },
        ) from err
    return base_url, api_key, model


async def _load_user_ledger_context(
    db: AsyncSession, user_id: uuid.UUID
) -> tuple[list[Account], list[Category]]:
    acc_res = await db.execute(
        select(Account)
        .where(Account.user_id == user_id, Account.is_archived.is_(False))
        .order_by(Account.sort_order.asc(), Account.created_at.asc())
    )
    cat_res = await db.execute(
        select(Category)
        .where(Category.user_id == user_id)
        .order_by(Category.sort_order.asc(), Category.created_at.asc())
    )
    return list(acc_res.scalars().all()), list(cat_res.scalars().all())


def build_system_prompt(
    accounts: list[Account],
    categories: list[Category],
    *,
    base_currency: str,
    timezone_name: str,
    reference_time: datetime,
) -> str:
    """注入用户活跃账户与分类名称生成系统提示词，约束模型仅输出结构化 JSON 草稿。"""
    local_now = reference_time.astimezone(ZoneInfo(timezone_name)).isoformat()
    acc_lines = [
        f"- {a.name} (type={a.account_type}, currency={a.currency})" for a in accounts
    ] or ["- (暂无账户)"]
    expense_cats = [c.name for c in categories if c.flow_type == "expense"]
    income_cats = [c.name for c in categories if c.flow_type == "income"]

    return (
        "你是 OneLedger 个人财务记账解析助手。"
        "你的任务是从用户的自然语言描述或账单截图中提取结构化交易草稿。\n"
        f"当前用户时区: {timezone_name}，参考当前时间: {local_now}，默认主币种: {base_currency}。\n"
        "用户当前活跃账户列表:\n"
        + "\n".join(acc_lines)
        + "\n"
        f"用户支出分类: {', '.join(expense_cats) or '无'}\n"
        f"用户收入分类: {', '.join(income_cats) or '无'}\n\n"
        "请严格仅输出一个合法的 JSON 对象"
        "（不要输出任何 Markdown 代码块以外的解释文本），格式如下:\n"
        "{\n"
        '  "raw_summary": "一句话总结识别内容",\n'
        '  "drafts": [\n'
        "    {\n"
        '      "tx_type": "expense | income | transfer",\n'
        '      "amount": "38.50",\n'
        '      "currency": "CNY",\n'
        '      "account_name": "从活跃账户列表精确匹配的名称，无法确定则为 null",\n'
        '      "to_account_name": "仅 transfer 时填写，否则为 null",\n'
        '      "category_name": "从分类列表精确匹配的名称，transfer 时为 null",\n'
        '      "occurred_at": "ISO-8601 带时区时间，未提及则使用参考当前时间",\n'
        '      "note": "简洁清晰的消费或收入备注",\n'
        '      "tags": ["可选标签"],\n'
        '      "confidence": "0.92",\n'
        '      "reasoning": "简短识别依据"\n'
        "    }\n"
        "  ]\n"
        "}\n"
        "规则：金额必须是正数字符串；禁止编造不存在的交易；"
        "如果截图包含多笔交易可在 drafts 中返回多项。"
    )


def _extract_json_object(raw_content: str) -> dict[str, Any]:
    text = raw_content.strip()
    fenced = re.search(r"```(?:json)?\s*(\{.*\})\s*```", text, flags=re.DOTALL)
    if fenced:
        text = fenced.group(1).strip()
    else:
        first_brace = text.find("{")
        last_brace = text.rfind("}")
        if first_brace != -1 and last_brace > first_brace:
            text = text[first_brace : last_brace + 1]
    try:
        parsed = json.loads(text)
    except json.JSONDecodeError as err:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail={
                "code": "AI_INVALID_JSON",
                "message": "AI 返回结果不是合法 JSON，请重试或更换模型。",
                "details": {},
            },
        ) from err
    if not isinstance(parsed, dict):
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail={
                "code": "AI_INVALID_JSON",
                "message": "AI 返回结构异常，缺少 JSON 对象。",
                "details": {},
            },
        )
    return parsed


def _match_account_by_name(name: str | None, accounts: list[Account]) -> Account | None:
    if not name:
        return None
    target = name.strip().lower()
    if not target:
        return None
    for acc in accounts:
        if acc.name.strip().lower() == target:
            return acc
    for acc in accounts:
        if target in acc.name.strip().lower() or acc.name.strip().lower() in target:
            return acc
    return None


def _match_category_by_name(
    name: str | None, tx_type: str, categories: list[Category]
) -> Category | None:
    if not name or tx_type not in ("expense", "income"):
        return None
    target = name.strip().lower()
    if not target:
        return None
    scoped = [c for c in categories if c.flow_type == tx_type]
    for cat in scoped:
        if cat.name.strip().lower() == target:
            return cat
    for cat in scoped:
        if target in cat.name.strip().lower() or cat.name.strip().lower() in target:
            return cat
    return None


def normalize_ai_response(
    raw_content: str,
    *,
    model_used: str,
    accounts: list[Account],
    categories: list[Category],
    default_currency: str,
    timezone_name: str,
    reference_time: datetime,
) -> AiParseResponse:
    """清洗并校验 AI 返回的 JSON 草稿，模糊匹配账户与分类，供前端确认后再调用入账接口。"""
    data = _extract_json_object(raw_content)
    raw_drafts = data.get("drafts")
    if isinstance(raw_drafts, dict):
        raw_drafts = [raw_drafts]
    if not isinstance(raw_drafts, list) or not raw_drafts:
        if "tx_type" in data or "amount" in data:
            raw_drafts = [data]
        else:
            raw_drafts = []

    tz = ZoneInfo(timezone_name)
    drafts: list[AiTransactionDraft] = []
    for item in raw_drafts:
        if not isinstance(item, dict):
            continue
        tx_type_raw = str(item.get("tx_type") or "expense").lower()
        tx_type = tx_type_raw if tx_type_raw in ("expense", "income", "transfer") else "expense"

        amount: Decimal | None = None
        if item.get("amount") is not None and str(item.get("amount")).strip():
            cleaned = re.sub(r"[¥￥$,\s]", "", str(item.get("amount")))
            try:
                val = abs(Decimal(cleaned))
                if val > Decimal("0"):
                    amount = val.quantize(Decimal("0.01"))
            except InvalidOperation:
                amount = None

        occurred_at = reference_time
        raw_dt = item.get("occurred_at")
        if isinstance(raw_dt, str) and raw_dt.strip():
            try:
                parsed_dt = datetime.fromisoformat(raw_dt.strip().replace("Z", "+00:00"))
                if parsed_dt.tzinfo is None:
                    parsed_dt = parsed_dt.replace(tzinfo=tz)
                occurred_at = parsed_dt.astimezone(UTC)
            except ValueError:
                occurred_at = reference_time

        acc = _match_account_by_name(
            str(item.get("account_name")) if item.get("account_name") else None, accounts
        )
        to_acc = (
            _match_account_by_name(
                str(item.get("to_account_name")) if item.get("to_account_name") else None, accounts
            )
            if tx_type == "transfer"
            else None
        )
        cat = _match_category_by_name(
            str(item.get("category_name")) if item.get("category_name") else None,
            tx_type,
            categories,
        )

        confidence = Decimal("0.80")
        if item.get("confidence") is not None:
            try:
                c_val = Decimal(str(item.get("confidence")))
                confidence = max(Decimal("0.00"), min(Decimal("1.00"), c_val)).quantize(
                    Decimal("0.01")
                )
            except InvalidOperation:
                confidence = Decimal("0.80")

        raw_tags = item.get("tags")
        tags = (
            [str(t).strip() for t in raw_tags if str(t).strip()][:10]
            if isinstance(raw_tags, list)
            else []
        )

        drafts.append(
            AiTransactionDraft(
                tx_type=tx_type,  # type: ignore[arg-type]
                amount=amount,
                currency=str(item.get("currency") or default_currency).upper()[:10],
                account_id=acc.id if acc else None,
                account_name=acc.name if acc else (item.get("account_name") or None),
                to_account_id=to_acc.id if to_acc else None,
                to_account_name=to_acc.name if to_acc else (item.get("to_account_name") or None),
                category_id=cat.id if cat else None,
                category_name=cat.name if cat else (item.get("category_name") or None),
                occurred_at=occurred_at,
                note=str(item.get("note") or "")[:500],
                tags=tags,
                confidence=confidence,
                reasoning=str(item.get("reasoning"))[:300] if item.get("reasoning") else None,
            )
        )

    return AiParseResponse(
        drafts=drafts,
        model_used=model_used,
        raw_summary=str(data.get("raw_summary"))[:300] if data.get("raw_summary") else None,
    )


async def _call_openai_compatible(
    *,
    base_url: str,
    api_key: str,
    model: str,
    messages: list[dict[str, Any]],
) -> str:
    endpoint = f"{base_url}/chat/completions"
    payload: dict[str, Any] = {
        "model": model,
        "messages": messages,
        "temperature": 0.1,
        "response_format": {"type": "json_object"},
    }
    headers = {
        "Authorization": f"Bearer {api_key}",
        "Content-Type": "application/json",
    }
    try:
        async with httpx.AsyncClient(timeout=45.0) as client:
            resp = await client.post(endpoint, headers=headers, json=payload)
    except httpx.TimeoutException as err:
        raise HTTPException(
            status_code=status.HTTP_504_GATEWAY_TIMEOUT,
            detail={
                "code": "AI_PROVIDER_TIMEOUT",
                "message": "AI 接口请求超时，请稍后重试。",
                "details": {},
            },
        ) from err
    except httpx.HTTPError as err:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail={
                "code": "AI_PROVIDER_UNREACHABLE",
                "message": "无法连接到已配置的 AI 接口地址，请检查 Base URL 或网络状态。",
                "details": {},
            },
        ) from err

    if resp.status_code >= 400:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail={
                "code": "AI_PROVIDER_ERROR",
                "message": f"AI 接口返回错误状态码 {resp.status_code}，请检查模型名称与配额。",
                "details": {"upstream_status": resp.status_code},
            },
        )

    try:
        body = resp.json()
        content = body["choices"][0]["message"]["content"]
    except (ValueError, KeyError, IndexError, TypeError) as err:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail={
                "code": "AI_EMPTY_RESPONSE",
                "message": "AI 接口未返回有效内容。",
                "details": {},
            },
        ) from err

    if isinstance(content, list):
        text_parts = [
            str(part.get("text", ""))
            for part in content
            if isinstance(part, dict) and part.get("type") == "text"
        ]
        return "\n".join(text_parts)
    return str(content)


async def parse_text_with_ai(
    db: AsyncSession,
    user: User,
    text: str,
    *,
    reference_time: datetime | None = None,
) -> AiParseResponse:
    """解析自然语言记账文本并返回预览草稿；严格只读，不产生任何数据库写入副作用。"""
    base_url, api_key, model = _resolve_ai_credentials(user, require_vision=False)
    accounts, categories = await _load_user_ledger_context(db, user.id)
    ref_time = reference_time.astimezone(UTC) if reference_time else datetime.now(UTC)

    system_prompt = build_system_prompt(
        accounts,
        categories,
        base_currency=user.base_currency,
        timezone_name=user.timezone,
        reference_time=ref_time,
    )
    raw_content = await _call_openai_compatible(
        base_url=base_url,
        api_key=api_key,
        model=model,
        messages=[
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": text.strip()},
        ],
    )
    return normalize_ai_response(
        raw_content,
        model_used=model,
        accounts=accounts,
        categories=categories,
        default_currency=user.base_currency,
        timezone_name=user.timezone,
        reference_time=ref_time,
    )


async def parse_image_with_ai(
    db: AsyncSession,
    user: User,
    image_bytes: bytes,
    content_type: str,
    *,
    hint: str | None = None,
) -> AiParseResponse:
    """通过视觉模型识别账单截图并返回预览草稿；严格只读，必须由用户确认后手动入账。"""
    mime = content_type.lower().split(";")[0].strip()
    if mime not in ALLOWED_IMAGE_MIME_TYPES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "UNSUPPORTED_IMAGE_TYPE",
                "message": "仅支持 PNG、JPG、WEBP 格式的账单截图。",
                "details": {},
            },
        )
    if not image_bytes or len(image_bytes) > MAX_IMAGE_BYTES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "INVALID_IMAGE_SIZE",
                "message": "截图大小需在 1B 到 10MB 之间。",
                "details": {},
            },
        )

    base_url, api_key, model = _resolve_ai_credentials(user, require_vision=True)
    accounts, categories = await _load_user_ledger_context(db, user.id)
    ref_time = datetime.now(UTC)

    system_prompt = build_system_prompt(
        accounts,
        categories,
        base_currency=user.base_currency,
        timezone_name=user.timezone,
        reference_time=ref_time,
    )
    b64 = base64.b64encode(image_bytes).decode("ascii")
    user_instruction = (
        f"请识别这张账单/支付截图中的交易记录并提取为 JSON。补充说明：{hint.strip()}"
        if hint and hint.strip()
        else "请识别这张账单/支付截图中的交易记录并提取为 JSON。"
    )
    raw_content = await _call_openai_compatible(
        base_url=base_url,
        api_key=api_key,
        model=model,
        messages=[
            {"role": "system", "content": system_prompt},
            {
                "role": "user",
                "content": [
                    {"type": "text", "text": user_instruction},
                    {"type": "image_url", "image_url": {"url": f"data:{mime};base64,{b64}"}},
                ],
            },
        ],
    )
    return normalize_ai_response(
        raw_content,
        model_used=model,
        accounts=accounts,
        categories=categories,
        default_currency=user.base_currency,
        timezone_name=user.timezone,
        reference_time=ref_time,
    )
