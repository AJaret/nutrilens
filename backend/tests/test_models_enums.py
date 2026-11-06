from datetime import UTC, datetime
from decimal import Decimal

from sqlalchemy import text
from sqlalchemy.orm import Session

from app.models import Meal, User, UserProfile
from app.models.enums import ActivityLevel, DeficitLevel, GoalType, MealType, Sex


def test_enum_values_round_trip_through_orm(sync_engine):
    with Session(sync_engine) as session:
        user = User(name="Ana", email="ana@example.com", password_hash="x")
        session.add(user)
        session.flush()
        session.add_all(
            [
                UserProfile(
                    user_id=user.id,
                    age=30,
                    sex=Sex.FEMALE,
                    height_cm=Decimal("170"),
                    weight_kg=Decimal("65"),
                    activity_level=ActivityLevel.VERY_ACTIVE,
                    goal_type=GoalType.LOSE_FAT,
                    deficit_level=DeficitLevel.AGGRESSIVE,
                ),
                Meal(
                    user_id=user.id,
                    meal_type=MealType.BREAKFAST,
                    consumed_at=datetime.now(UTC),
                    total_calories=Decimal("1"),
                    total_protein=Decimal("1"),
                    total_carbs=Decimal("1"),
                    total_fat=Decimal("1"),
                ),
            ]
        )
        session.commit()

    with Session(sync_engine) as session:
        profile = session.query(UserProfile).one()
        assert profile.sex is Sex.FEMALE
        assert profile.activity_level is ActivityLevel.VERY_ACTIVE
        assert profile.goal_type is GoalType.LOSE_FAT
        assert profile.deficit_level is DeficitLevel.AGGRESSIVE
        assert profile.timezone == "UTC"
        assert session.query(Meal).one().meal_type is MealType.BREAKFAST
        raw = session.execute(text("SELECT activity_level::text FROM user_profiles")).scalar()
        assert raw == "very_active"
