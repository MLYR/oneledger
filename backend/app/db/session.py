"""PostgreSQL 异步引擎、会话工厂与连通性检测模块。"""

from collections.abc import AsyncGenerator

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

from app.core.config import get_settings
from app.core.sql_trace import install_sql_trace_listeners

settings = get_settings()

# 启用 pool_pre_ping 在借出连接前探活，避免数据库重启或空闲断开后抛出陈旧连接错误。
engine = create_async_engine(
    settings.database_url,
    echo=False,
    pool_pre_ping=True,
)
install_sql_trace_listeners(engine.sync_engine)

# 关闭 expire_on_commit，防止事务提交后读取 ORM 主键或时间戳字段时触发隐式异步 IO。
AsyncSessionLocal = async_sessionmaker(
    bind=engine,
    class_=AsyncSession,
    expire_on_commit=False,
)


async def get_db() -> AsyncGenerator[AsyncSession, None]:
    """FastAPI 依赖注入入口：按请求创建并在结束时自动关闭异步数据库会话。"""
    async with AsyncSessionLocal() as session:
        yield session


async def check_db_connection() -> bool:
    """执行轻量 SELECT 1 探针，供健康检查接口判定数据库可用状态。"""
    try:
        async with engine.connect() as conn:
            await conn.execute(text("SELECT 1"))
        return True
    except Exception:
        return False
