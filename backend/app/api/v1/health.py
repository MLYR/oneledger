from typing import Literal

from fastapi import APIRouter
from pydantic import BaseModel

from app.core.config import get_settings
from app.db.session import check_db_connection
from app.jobs.scheduler import is_scheduler_running

router = APIRouter(tags=["health"])


class HealthResponse(BaseModel):
    status: Literal["ok", "degraded"]
    database: Literal["up", "down"]
    scheduler: Literal["running", "stopped"]
    version: str


@router.get("/health", response_model=HealthResponse, operation_id="getHealth")
async def get_health() -> HealthResponse:
    settings = get_settings()
    db_ok = await check_db_connection()
    sched_ok = is_scheduler_running()
    overall: Literal["ok", "degraded"] = "ok" if db_ok and sched_ok else "degraded"
    return HealthResponse(
        status=overall,
        database="up" if db_ok else "down",
        scheduler="running" if sched_ok else "stopped",
        version=settings.app_version,
    )
