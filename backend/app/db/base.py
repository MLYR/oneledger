"""SQLAlchemy 声明式 ORM 基类定义模块。"""

from sqlalchemy.orm import DeclarativeBase


class Base(DeclarativeBase):
    """全部业务 ORM 模型共享的元数据基类。"""

    pass
