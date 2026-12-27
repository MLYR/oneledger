"""FastAPI 应用入口：装配生命周期调度、CORS 中间件、统一异常处理与 /api/v1 路由。"""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.api.v1.router import api_router
from app.core.config import get_settings
from app.jobs.scheduler import start_scheduler, stop_scheduler
from app.services.market.quote_scheduler import (
    cancel_background_tasks,
    schedule_background_sync,
)

settings = get_settings()


# 启动时拉起定时调度器并触发一次非阻塞行情同步；退出时先取消后台任务再停调度器。
@asynccontextmanager
async def lifespan(_app: FastAPI) -> AsyncIterator[None]:
    start_scheduler()
    schedule_background_sync(startup=True)
    try:
        yield
    finally:
        cancel_background_tasks()
        stop_scheduler()


app = FastAPI(
    title=settings.app_name,
    version=settings.app_version,
    openapi_url="/api/v1/openapi.json",
    docs_url="/api/v1/docs",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


# 统一将 HTTPException 包装为 {"error": {code, message, details}} 结构；
# 若业务层已传入含 code 的字典则直接透传，避免重复嵌套。
@app.exception_handler(HTTPException)
async def http_exception_handler(_request: Request, exc: HTTPException) -> JSONResponse:
    if isinstance(exc.detail, dict) and "code" in exc.detail:
        payload = {"error": exc.detail}
    else:
        payload = {
            "error": {
                "code": f"HTTP_{exc.status_code}",
                "message": str(exc.detail),
                "details": {},
            }
        }
    return JSONResponse(status_code=exc.status_code, content=payload)


app.include_router(api_router, prefix="/api/v1")
