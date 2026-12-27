"""AI 记账解析接口：将自然语言文本或账单截图转为草稿，严禁直接写库。"""

from fastapi import APIRouter, Depends, File, Form, UploadFile
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.ingestion import AiParseResponse, AiParseTextRequest
from app.services.ai_parser import parse_image_with_ai, parse_text_with_ai

router = APIRouter(prefix="/ai", tags=["ai"])


# 仅返回结构化预填草稿，必须由用户确认后再调用 /transactions 入账。
@router.post("/parse-text", response_model=AiParseResponse, operation_id="aiParseText")
async def ai_parse_text(
    payload: AiParseTextRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AiParseResponse:
    """Parse natural-language bookkeeping text into structured drafts without writing to DB."""
    return await parse_text_with_ai(
        db, current_user, payload.text, reference_time=payload.reference_time
    )


# 解析上传截图中的账单信息；缺失 content_type 时按 image/jpeg 兜底，同样不写库。
@router.post("/parse-image", response_model=AiParseResponse, operation_id="aiParseImage")
async def ai_parse_image(
    file: UploadFile = File(...),
    hint: str | None = Form(default=None),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AiParseResponse:
    """Parse a bill/payment screenshot into structured drafts without writing to DB."""
    raw_bytes = await file.read()
    content_type = file.content_type or "image/jpeg"
    return await parse_image_with_ai(db, current_user, raw_bytes, content_type, hint=hint)
