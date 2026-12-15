import uuid
from datetime import UTC, datetime
from decimal import Decimal

import pytest
from fastapi import HTTPException

from app.db.models.ledger import Account, Category
from app.db.models.user import User
from app.main import app
from app.services.ai_parser import (
    _resolve_ai_credentials,
    build_system_prompt,
    normalize_ai_response,
)
from app.services.csv_parser import compute_dedup_hash, parse_bill_csv


def _mock_accounts() -> list[Account]:
    uid = uuid.uuid4()
    return [
        Account(
            id=uuid.uuid4(),
            user_id=uid,
            name="支付宝",
            account_type="alipay",
            currency="CNY",
            initial_balance=Decimal("0.00"),
            current_balance=Decimal("0.00"),
            is_archived=False,
        ),
        Account(
            id=uuid.uuid4(),
            user_id=uid,
            name="微信零钱",
            account_type="wechat",
            currency="CNY",
            initial_balance=Decimal("0.00"),
            current_balance=Decimal("0.00"),
            is_archived=False,
        ),
    ]


def _mock_categories() -> list[Category]:
    uid = uuid.uuid4()
    return [
        Category(id=uuid.uuid4(), user_id=uid, name="餐饮美食", flow_type="expense"),
        Category(id=uuid.uuid4(), user_id=uid, name="交通出行", flow_type="expense"),
        Category(id=uuid.uuid4(), user_id=uid, name="报销退款", flow_type="income"),
    ]


def test_parse_alipay_gbk_csv_with_header_skip_filter_and_refund() -> None:
    lines = [
        "------------------------------------------------------------------------------------",
        "支付宝交易记录明细查询",
        "账号:[user@example.com]",
        "起始日期:[2026-12-01 00:00:00] 终止日期:[2026-12-15 23:59:59]",
        "---------------------------------交易记录明细列表------------------------------------",
        "交易时间,交易分类,交易对方,对方账号,商品说明,收/支,金额,收/付款方式,交易状态,交易订单号,商家订单号,备注",
        (
            "2026-12-15 12:15:00,餐饮美食,瑞幸咖啡,luckin@alipay,"
            "生椰拿铁,支出,19.90,余额宝,交易成功,202612150001,M001,"
        ),
        (
            "2026-12-15 13:00:00,投资理财,余额宝,yeb@alipay,"
            "余额宝-自动转入,不计收支,500.00,招商银行,交易成功,202612150002,M002,"
        ),
        (
            "2026-12-15 14:20:00,购物消费,淘宝商家,tb@alipay,"
            "取消订单,支出,99.00,支付宝,交易关闭,202612150003,M003,"
        ),
        (
            "2026-12-15 15:10:00,退款,瑞幸咖啡,luckin@alipay,"
            "生椰拿铁退款,不计收支,19.90,原路退回,退款成功,202612150004,M004,"
        ),
    ]
    raw_gbk = "\n".join(lines).encode("gbk")
    accounts = _mock_accounts()
    categories = _mock_categories()

    res = parse_bill_csv(raw_gbk, tz_name="Asia/Shanghai", accounts=accounts, categories=categories)
    assert res.provider == "alipay"
    assert res.encoding == "gb18030"
    assert res.total_rows == 4
    assert res.skipped_count == 2
    assert len(res.items) == 2

    coffee = res.items[0]
    assert coffee.tx_type == "expense"
    assert coffee.amount == Decimal("19.90")
    assert coffee.is_refund is False
    assert coffee.suggested_account_id == accounts[0].id
    assert coffee.suggested_category_id == categories[0].id
    assert coffee.external_order_id == "202612150001"

    refund = res.items[1]
    assert refund.tx_type == "income"
    assert refund.amount == Decimal("19.90")
    assert refund.is_refund is True
    assert "refund" in refund.tags
    assert refund.dedup_hash != coffee.dedup_hash

    # Same input produces deterministic dedup_hash
    res2 = parse_bill_csv(
        raw_gbk, tz_name="Asia/Shanghai", accounts=accounts, categories=categories
    )
    assert res2.items[0].dedup_hash == coffee.dedup_hash


def test_parse_wechat_utf8_bom_csv_and_dedup_hash() -> None:
    lines = [
        "微信支付账单明细,,,,,,,,,",
        "微信昵称：[Tester],,,,,,,,,",
        "----------------------微信支付账单明细列表--------------------,,,,,,,,,",
        "交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态,交易单号,商户单号,备注",
        (
            "2026-12-14 08:30:00,商户消费,滴滴出行,快车行程,"
            "支出,¥42.50,零钱,支付成功,4200001,D001,上班打车"
        ),
        "2026-12-14 09:00:00,零钱通转入,零钱通,转入,/,¥1000.00,零钱,支付成功,4200002,D002,/",
        "2026-12-14 10:00:00,微信红包,朋友A,红包,收入,￥88.00,/,已存入零钱,4200003,D003,/",
    ]
    raw_utf8_bom = ("\ufeff" + "\n".join(lines)).encode("utf-8")
    accounts = _mock_accounts()
    categories = _mock_categories()

    res = parse_bill_csv(
        raw_utf8_bom, tz_name="Asia/Shanghai", accounts=accounts, categories=categories
    )
    assert res.provider == "wechat"
    assert res.encoding == "utf-8-sig"
    assert res.skipped_count == 1
    assert len(res.items) == 2

    taxi = res.items[0]
    assert taxi.tx_type == "expense"
    assert taxi.amount == Decimal("42.50")
    assert taxi.suggested_account_id == accounts[1].id
    assert taxi.suggested_category_id == categories[1].id
    assert "csv:wechat" in taxi.tags

    red_packet = res.items[1]
    assert red_packet.tx_type == "income"
    assert red_packet.amount == Decimal("88.00")

    manual_hash = compute_dedup_hash(
        provider="wechat",
        external_order_id="4200001",
        occurred_at=taxi.occurred_at,
        tx_type="expense",
        amount=Decimal("42.50"),
        counterparty="滴滴出行",
        item_desc="快车行程",
    )
    assert manual_hash == taxi.dedup_hash


def test_normalize_ai_response_fenced_json_and_decimal_string() -> None:
    accounts = _mock_accounts()
    categories = _mock_categories()
    ref_time = datetime(2026, 12, 15, 4, 0, 0, tzinfo=UTC)
    fenced_content = """```json
    {
      "raw_summary": "支付宝购买咖啡",
      "drafts": [
        {
          "tx_type": "expense",
          "amount": "28.5",
          "currency": "cny",
          "account_name": "支付宝",
          "category_name": "餐饮美食",
          "occurred_at": "2026-12-15T12:10:00+08:00",
          "note": "星巴克美式",
          "tags": ["咖啡"],
          "confidence": "0.95",
          "reasoning": "明确提到支付宝与金额"
        }
      ]
    }
    ```"""
    parsed = normalize_ai_response(
        fenced_content,
        model_used="qwen-vl-plus",
        accounts=accounts,
        categories=categories,
        default_currency="CNY",
        timezone_name="Asia/Shanghai",
        reference_time=ref_time,
    )
    assert parsed.model_used == "qwen-vl-plus"
    assert len(parsed.drafts) == 1
    draft = parsed.drafts[0]
    assert draft.amount == Decimal("28.50")
    assert draft.account_id == accounts[0].id
    assert draft.category_id == categories[0].id
    assert draft.occurred_at == datetime(2026, 12, 15, 4, 10, 0, tzinfo=UTC)

    dumped = parsed.model_dump(mode="json")
    assert dumped["drafts"][0]["amount"] == "28.50"
    assert isinstance(dumped["drafts"][0]["amount"], str)
    assert dumped["drafts"][0]["confidence"] == "0.95"


def test_ai_system_prompt_and_missing_credentials_guard() -> None:
    accounts = _mock_accounts()
    categories = _mock_categories()
    prompt = build_system_prompt(
        accounts,
        categories,
        base_currency="CNY",
        timezone_name="Asia/Shanghai",
        reference_time=datetime(2026, 12, 15, 4, 0, 0, tzinfo=UTC),
    )
    assert "支付宝" in prompt
    assert "微信零钱" in prompt
    assert "餐饮美食" in prompt

    user = User(
        email="u@example.com",
        password_hash="hash",
        ai_config_enc={"base_url": "https://api.example.com/v1"},
    )
    with pytest.raises(HTTPException) as exc_info:
        _resolve_ai_credentials(user)
    assert exc_info.value.status_code == 400
    assert exc_info.value.detail["code"] == "AI_CONFIG_INCOMPLETE"


def test_m3_routes_registered() -> None:
    paths = set(app.openapi()["paths"].keys())
    expected = {
        "/api/v1/transactions/shortcut",
        "/api/v1/transactions/import/preview",
        "/api/v1/transactions/import/confirm",
        "/api/v1/ai/parse-text",
        "/api/v1/ai/parse-image",
    }
    assert expected.issubset(paths)
