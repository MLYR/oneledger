"""将默认及常见二级分类图标升级为专属方向 C 键位（仅改动仍沿用父级图标的记录，可安全回滚）。

Revision ID: 0008_category_sub_icons
Revises: 0007_account_calibrations
Create Date: 2026-12-30
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0008_category_sub_icons"
down_revision: str | None = "0007_account_calibrations"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

# 二级分类名称 → 专属方向 C 图标键（与 backend/app/services/ledger.py 保持一致）
CHILD_ICON_MAP: dict[str, str] = {
    "早餐": "breakfast",
    "正餐": "dining",
    "吃饭": "dining",
    "咖啡饮品": "coffee",
    "饮品": "coffee",
    "买菜生鲜": "groceries",
    "水果": "fruit",
    "聚餐": "feast",
    "公交地铁": "bus",
    "打车": "car",
    "加油停车": "fuel",
    "机票火车": "plane",
    "日用百货": "daily",
    "服饰鞋包": "shirt",
    "数码家电": "smartphone",
    "烟": "smoke",
    "零食": "snack",
    "房租房贷": "rent",
    "水电燃气": "utilities",
    "宽带话费": "telecom",
    "理发": "haircut",
    "影音会员": "media",
    "旅游度假": "travel",
    "聚会运动": "sport",
    "游戏": "esports",
    "门诊药品": "medicine",
    "体检保险": "insurance",
    "书籍课程": "course",
    "软件订阅": "software",
    "红包礼金": "red-packet",
    "请客送礼": "treat",
    "基本工资": "salary",
    "绩效奖金": "bonus",
    "外包咨询": "freelance",
    "内容创作": "creator",
    "股票分红": "dividend",
    "基金派息": "fund-yield",
    "利息收入": "interest",
    "报销退款": "refund",
    "礼金红包": "red-packet",
}


def upgrade() -> None:
    """仅更新仍沿用父级默认图标的二级分类，绝不覆盖用户手动设置过的自定义图标。"""
    bind = op.get_bind()
    categories = sa.table(
        "categories",
        sa.column("id"),
        sa.column("parent_id"),
        sa.column("name"),
        sa.column("icon"),
    )
    rows = bind.execute(
        sa.select(categories.c.id, categories.c.parent_id, categories.c.name, categories.c.icon)
    ).all()
    parent_icons = {row.id: row.icon for row in rows if row.parent_id is None}
    for row in rows:
        if row.parent_id is None:
            continue
        target_icon = CHILD_ICON_MAP.get(row.name)
        parent_icon = parent_icons.get(row.parent_id)
        if target_icon and row.icon == parent_icon and row.icon != target_icon:
            bind.execute(
                sa.update(categories)
                .where(categories.c.id == row.id)
                .values(icon=target_icon)
            )


def downgrade() -> None:
    """将已升级为专属键位的二级分类图标还原为其父级分类图标。"""
    bind = op.get_bind()
    categories = sa.table(
        "categories",
        sa.column("id"),
        sa.column("parent_id"),
        sa.column("name"),
        sa.column("icon"),
    )
    rows = bind.execute(
        sa.select(categories.c.id, categories.c.parent_id, categories.c.name, categories.c.icon)
    ).all()
    parent_icons = {row.id: row.icon for row in rows if row.parent_id is None}
    for row in rows:
        if row.parent_id is None:
            continue
        target_icon = CHILD_ICON_MAP.get(row.name)
        parent_icon = parent_icons.get(row.parent_id)
        if target_icon and parent_icon and row.icon == target_icon:
            bind.execute(
                sa.update(categories)
                .where(categories.c.id == row.id)
                .values(icon=parent_icon)
            )
