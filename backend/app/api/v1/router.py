"""v1 API 根路由：汇总挂载鉴权、设置、账本、导入、投资、交易所、看板及运维子路由。"""

from fastapi import APIRouter

from app.api.v1 import (
    accounts,
    admin,
    ai,
    app_releases,
    auth,
    budgets,
    categories,
    dashboard,
    exchanges,
    health,
    imports,
    investments,
    logs,
    market,
    qdii,
    settings,
    transactions,
)

api_router = APIRouter()
api_router.include_router(health.router)
api_router.include_router(auth.router)
api_router.include_router(settings.router)
api_router.include_router(accounts.router)
api_router.include_router(categories.router)
api_router.include_router(transactions.router)
api_router.include_router(imports.router)
api_router.include_router(budgets.router)
api_router.include_router(ai.router)
api_router.include_router(market.router)
api_router.include_router(qdii.router)
api_router.include_router(investments.router)
api_router.include_router(exchanges.router)
api_router.include_router(dashboard.router)
api_router.include_router(app_releases.router)
api_router.include_router(admin.router)
api_router.include_router(logs.router)
