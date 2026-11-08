from __future__ import annotations

from datetime import datetime
from typing import TYPE_CHECKING
from uuid import UUID, uuid4

from sqlalchemy import DateTime, ForeignKey, Index, String
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.models.enums import MealType, pg_enum
from app.models.mixins import TimestampMixin

if TYPE_CHECKING:
    from app.models.meal_item import MealItem
    from app.models.user import User


class Meal(TimestampMixin, Base):
    __tablename__ = "meals"
    __table_args__ = (Index("ix_meals_user_id_consumed_at", "user_id", "consumed_at"),)

    id: Mapped[UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid4)
    user_id: Mapped[UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    meal_type: Mapped[MealType] = mapped_column(pg_enum(MealType, "meal_type_enum"), nullable=False)
    consumed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    notes: Mapped[str | None] = mapped_column(String(500), nullable=True)

    user: Mapped[User] = relationship(back_populates="meals", lazy="raise")
    items: Mapped[list[MealItem]] = relationship(back_populates="meal", cascade="all, delete-orphan", lazy="raise")
