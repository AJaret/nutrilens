from __future__ import annotations

from datetime import date
from decimal import Decimal
from typing import TYPE_CHECKING
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, Date, ForeignKey, Numeric, String, UniqueConstraint
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.models.enums import ActivityLevel, DeficitLevel, GoalType, Sex, pg_enum
from app.models.mixins import TimestampMixin

if TYPE_CHECKING:
    from app.models.user import User


class UserProfile(TimestampMixin, Base):
    __tablename__ = "user_profiles"
    __table_args__ = (
        UniqueConstraint("user_id"),
        CheckConstraint("height_cm > 0", name="height_cm_positive"),
        CheckConstraint(
            "(goal_type = 'lose_fat') = (deficit_level IS NOT NULL)",
            name="deficit_level_matches_goal",
        ),
    )

    id: Mapped[UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid4)
    user_id: Mapped[UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    birth_date: Mapped[date] = mapped_column(Date, nullable=False)
    sex: Mapped[Sex] = mapped_column(pg_enum(Sex, "sex_enum"), nullable=False)
    height_cm: Mapped[Decimal] = mapped_column(Numeric(5, 2), nullable=False)
    activity_level: Mapped[ActivityLevel] = mapped_column(pg_enum(ActivityLevel, "activity_level_enum"), nullable=False)
    goal_type: Mapped[GoalType] = mapped_column(pg_enum(GoalType, "goal_type_enum"), nullable=False)
    deficit_level: Mapped[DeficitLevel | None] = mapped_column(pg_enum(DeficitLevel, "deficit_level_enum"), nullable=True)
    timezone: Mapped[str] = mapped_column(String(64), server_default="UTC", nullable=False)

    user: Mapped[User] = relationship(back_populates="profile", lazy="raise")
