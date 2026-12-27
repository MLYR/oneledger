"""收支分类接口：支持两级分类树查询、默认分类补种、增改及置空关联后删除。"""

import uuid

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import delete, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.ledger import Category, RecurringRule, Transaction
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.ledger import CategoryCreate, CategoryOut, CategoryTreeOut, CategoryUpdate
from app.services.ledger import seed_default_categories, seed_missing_default_categories

router = APIRouter(prefix="/categories", tags=["categories"])


# 查询两级分类树并附带各分类交易计数；新用户首次查询时自动补种默认分类。
@router.get("", response_model=list[CategoryTreeOut], operation_id="listCategories")
async def list_categories(
    flow_type: str | None = Query(default=None),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> list[CategoryTreeOut]:
    has_any = await db.scalar(
        select(Category.id).where(Category.user_id == current_user.id).limit(1)
    )
    if has_any is None:
        await seed_default_categories(db, current_user.id)
        await db.commit()

    stmt = select(Category).where(Category.user_id == current_user.id)
    if flow_type:
        stmt = stmt.where(Category.flow_type == flow_type)
    stmt = stmt.order_by(Category.sort_order.asc(), Category.created_at.asc())
    rows = (await db.execute(stmt)).scalars().all()

    count_rows = (
        await db.execute(
            select(Transaction.category_id, func.count(Transaction.id))
            .where(Transaction.user_id == current_user.id, Transaction.category_id.is_not(None))
            .group_by(Transaction.category_id)
        )
    ).all()
    counts_by_id: dict[uuid.UUID, int] = {
        cat_id: int(cnt) for cat_id, cnt in count_rows if cat_id is not None
    }

    # 若筛选后出现父节点不在结果集中的孤儿二级分类，单独平铺保留以防丢失展示。
    children_by_parent: dict[uuid.UUID, list[CategoryOut]] = {}
    root_rows: list[Category] = []
    orphan_rows: list[Category] = []
    row_ids = {r.id for r in rows}

    for r in rows:
        if r.parent_id is None:
            root_rows.append(r)
        elif r.parent_id in row_ids:
            children_by_parent.setdefault(r.parent_id, []).append(
                CategoryOut(
                    id=r.id,
                    parent_id=r.parent_id,
                    name=r.name,
                    flow_type=r.flow_type,
                    icon=r.icon,
                    sort_order=r.sort_order,
                    tx_count=counts_by_id.get(r.id, 0),
                )
            )
        else:
            orphan_rows.append(r)

    result: list[CategoryTreeOut] = []
    for r in root_rows:
        children = children_by_parent.get(r.id, [])
        total_tx = counts_by_id.get(r.id, 0) + sum(c.tx_count for c in children)
        result.append(
            CategoryTreeOut(
                id=r.id,
                parent_id=None,
                name=r.name,
                flow_type=r.flow_type,
                icon=r.icon,
                sort_order=r.sort_order,
                tx_count=total_tx,
                children=children,
            )
        )
    for r in orphan_rows:
        result.append(
            CategoryTreeOut(
                id=r.id,
                parent_id=r.parent_id,
                name=r.name,
                flow_type=r.flow_type,
                icon=r.icon,
                sort_order=r.sort_order,
                tx_count=counts_by_id.get(r.id, 0),
                children=[],
            )
        )
    return result


@router.post(
    "/seed-defaults",
    response_model=list[CategoryTreeOut],
    operation_id="seedDefaultCategories",
)
async def seed_default_categories_endpoint(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> list[CategoryTreeOut]:
    await seed_missing_default_categories(db, current_user.id)
    await db.commit()
    return await list_categories(flow_type=None, current_user=current_user, db=db)


# 仅允许两级结构：创建子分类时校验父分类存在且自身必须是顶级分类。
@router.post(
    "",
    response_model=CategoryOut,
    status_code=status.HTTP_201_CREATED,
    operation_id="createCategory",
)
async def create_category(
    payload: CategoryCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> CategoryOut:
    if payload.parent_id is not None:
        parent = await db.scalar(
            select(Category).where(
                Category.id == payload.parent_id, Category.user_id == current_user.id
            )
        )
        if not parent or parent.parent_id is not None:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail={
                    "code": "INVALID_PARENT_CATEGORY",
                    "message": "仅支持两级分类，父分类必须为一级分类",
                    "details": {},
                },
            )
    cat = Category(
        user_id=current_user.id,
        parent_id=payload.parent_id,
        name=payload.name.strip(),
        flow_type=payload.flow_type,
        icon=payload.icon,
        sort_order=payload.sort_order,
    )
    db.add(cat)
    await db.commit()
    await db.refresh(cat)
    return CategoryOut.model_validate(cat)


@router.patch("/{category_id}", response_model=CategoryOut, operation_id="updateCategory")
async def update_category(
    category_id: uuid.UUID,
    payload: CategoryUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> CategoryOut:
    cat = await db.scalar(
        select(Category).where(Category.id == category_id, Category.user_id == current_user.id)
    )
    if not cat:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "CATEGORY_NOT_FOUND", "message": "分类不存在", "details": {}},
        )
    if payload.name is not None:
        cat.name = payload.name.strip()
    if payload.icon is not None:
        cat.icon = payload.icon
    if payload.sort_order is not None:
        cat.sort_order = payload.sort_order
    if payload.parent_id is not None:
        cat.parent_id = payload.parent_id
    await db.commit()
    await db.refresh(cat)
    return CategoryOut.model_validate(cat)


# 删除分类时会级联删除其子分类，并先将关联流水与周期规则的 category_id 置空。
@router.delete(
    "/{category_id}", status_code=status.HTTP_204_NO_CONTENT, operation_id="deleteCategory"
)
async def delete_category(
    category_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> None:
    cat = await db.scalar(
        select(Category).where(Category.id == category_id, Category.user_id == current_user.id)
    )
    if not cat:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "CATEGORY_NOT_FOUND", "message": "分类不存在", "details": {}},
        )
    child_ids = (
        await db.execute(
            select(Category.id).where(
                Category.user_id == current_user.id, Category.parent_id == category_id
            )
        )
    ).scalars().all()
    target_ids = [category_id, *child_ids]

    await db.execute(
        update(Transaction)
        .where(Transaction.user_id == current_user.id, Transaction.category_id.in_(target_ids))
        .values(category_id=None)
    )
    await db.execute(
        update(RecurringRule)
        .where(RecurringRule.user_id == current_user.id, RecurringRule.category_id.in_(target_ids))
        .values(category_id=None)
    )
    await db.execute(
        delete(Category).where(Category.user_id == current_user.id, Category.id.in_(target_ids))
    )
    await db.commit()
