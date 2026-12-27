"""FastAPI 认证依赖：解析 Bearer JWT 访问令牌及快捷记账 Webhook Token。"""

import uuid

from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import decode_token, sha256_hex
from app.db.models.user import User
from app.db.session import get_db

bearer_scheme = HTTPBearer(auto_error=False)


def _unauthorized(message: str = "认证无效或已过期") -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail={"code": "UNAUTHORIZED", "message": message, "details": {}},
    )


# 校验 type=access 的 Bearer JWT 并加载当前用户；缺失、过期或用户不存在统一返回 401。
async def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: AsyncSession = Depends(get_db),
) -> User:
    if not credentials or credentials.scheme.lower() != "bearer":
        raise _unauthorized()
    sub = decode_token(credentials.credentials, expected_type="access")
    if not sub:
        raise _unauthorized()
    try:
        user_id = uuid.UUID(sub)
    except ValueError as err:
        raise _unauthorized() from err
    user = await db.get(User, user_id)
    if not user:
        raise _unauthorized()
    return user


# 快捷记账 Token 在库中仅保存 SHA-256 哈希，匹配前先对请求头明文令牌计算摘要。
async def get_shortcut_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: AsyncSession = Depends(get_db),
) -> User:
    if not credentials or credentials.scheme.lower() != "bearer":
        raise _unauthorized("缺少快捷记账 Token")
    token_hash = sha256_hex(credentials.credentials)
    result = await db.execute(select(User).where(User.shortcut_token_hash == token_hash))
    user = result.scalar_one_or_none()
    if not user:
        raise _unauthorized("快捷记账 Token 无效")
    return user
