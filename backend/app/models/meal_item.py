from __future__ import annotations

from decimal import Decimal
from typing import TYPE_CHECKING
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, ForeignKey, Numeric, String
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base

if TYPE_CHECKING:
    from app.models.meal import Meal


class MealItem(Base):
    # Portion rule (slice 3): nutrition = food value * quantity / food.serving_size;
    # "unit" is copied from food.serving_unit by the server.
    __tablename__ = "meal_items"
    __table_args__ = (
        CheckConstraint("quantity > 0", name="quantity_positive"),
        CheckConstraint("calories >= 0", name="calories_non_negative"),
        CheckConstraint("protein >= 0", name="protein_non_negative"),
        CheckConstraint("carbs >= 0", name="carbs_non_negative"),
        CheckConstraint("fat >= 0", name="fat_non_negative"),
    )

    id: Mapped[UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid4)
    meal_id: Mapped[UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("meals.id", ondelete="CASCADE"), nullable=False, index=True)
    food_id: Mapped[UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("foods.id", ondelete="SET NULL"), nullable=True)
    food_name: Mapped[str] = mapped_column(String(160), nullable=False)
    quantity: Mapped[Decimal] = mapped_column(Numeric(7, 2), nullable=False)
    unit: Mapped[str] = mapped_column(String(32), nullable=False)
    calories: Mapped[Decimal] = mapped_column(Numeric(7, 2), nullable=False)
    protein: Mapped[Decimal] = mapped_column(Numeric(7, 2), nullable=False)
    carbs: Mapped[Decimal] = mapped_column(Numeric(7, 2), nullable=False)
    fat: Mapped[Decimal] = mapped_column(Numeric(7, 2), nullable=False)

    meal: Mapped[Meal] = relationship(back_populates="items", lazy="raise")
