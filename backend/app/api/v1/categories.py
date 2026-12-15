import uuid

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.ledger import Category
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.ledger import CategoryCreate, CategoryOut, CategoryTreeOut, CategoryUpdate

router = APIRouter(prefix="/categories", tags=["categories"])


@router.get("", response_model=list[CategoryTreeOut], operation_id="listCategories")
async def list_categories(
    flow_type: str | None = Query(default=None),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> list[CategoryTreeOut]:
    stmt = select(Category).where(Category.user_id == current_user.id)
    if flow_type:
        stmt = stmt.where(Category.flow_type == flow_type)
    stmt = stmt.order_by(Category.sort_order.asc(), Category.created_at.asc())
    rows = (await db.execute(stmt)).scalars().all()

    roots: dict[uuid.UUID, CategoryTreeOut] = {}
    orphans: list[CategoryTreeOut] = []
    for r in rows:
        if r.parent_id is None:
            roots[r.id] = CategoryTreeOut.model_validate(r)
    for r in rows:
        if r.parent_id is not None:
            if r.parent_id in roots:
                roots[r.parent_id].children.append(CategoryOut.model_validate(r))
            else:
                orphans.append(CategoryTreeOut.model_validate(r))
    return list(roots.values()) + orphans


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
    await db.delete(cat)
    await db.commit()
