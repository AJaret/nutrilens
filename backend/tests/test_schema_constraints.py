from datetime import UTC, date, datetime
from decimal import Decimal

import pytest
from alembic.autogenerate import compare_metadata
from alembic.migration import MigrationContext
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.db.base import Base
from app.models import Food, Meal, MealItem, User, UserGoal, UserProfile, WeightLog
from app.models.enums import ActivityLevel, DeficitLevel, GoalType, MealType, Sex


@pytest.fixture
def session(sync_engine):
    with Session(sync_engine) as s:
        yield s


@pytest.fixture
def user(session):
    u = User(name="Ana", email="ana@example.com", password_hash="x")
    session.add(u)
    session.commit()
    return u


@pytest.fixture
def meal(session, user):
    m = Meal(user_id=user.id, meal_type=MealType.LUNCH, consumed_at=datetime.now(UTC))
    session.add(m)
    session.commit()
    return m


def _profile(user, **over):
    values = dict(
        user_id=user.id,
        birth_date=date(1990, 1, 1),
        sex=Sex.FEMALE,
        height_cm=Decimal("170"),
        activity_level=ActivityLevel.LIGHT,
        goal_type=GoalType.MAINTAIN,
        deficit_level=None,
    )
    values.update(over)
    return UserProfile(**values)


def _food(**over):
    values = dict(
        name="Rice",
        serving_size=Decimal("100"),
        serving_unit="g",
        calories=Decimal("130"),
        protein=Decimal("2.7"),
        carbs=Decimal("28"),
        fat=Decimal("0.3"),
    )
    values.update(over)
    return Food(**values)


def _item(meal, **over):
    values = dict(
        meal_id=meal.id,
        food_id=None,
        food_name="Homemade stew",
        quantity=Decimal("1"),
        unit="bowl",
        calories=Decimal("300"),
        protein=Decimal("20"),
        carbs=Decimal("30"),
        fat=Decimal("10"),
    )
    values.update(over)
    return MealItem(**values)


def _goal(user, **over):
    values = dict(
        user_id=user.id,
        maintenance_calories=Decimal("2000"),
        target_calories=Decimal("1800"),
        target_protein=Decimal("120"),
        target_carbs=Decimal("200"),
        target_fat=Decimal("60"),
    )
    values.update(over)
    return UserGoal(**values)


def _weight(user, **over):
    values = dict(user_id=user.id, weight_kg=Decimal("70"), logged_at=datetime.now(UTC))
    values.update(over)
    return WeightLog(**values)


def _rejected_by(session, obj, constraint):
    session.add(obj)
    with pytest.raises(IntegrityError) as exc:
        session.commit()
    session.rollback()
    assert exc.value.orig.diag.constraint_name == constraint


def _accepted(session, obj):
    session.add(obj)
    session.commit()


def test_profile_deficit_level_rule_both_directions(session, user):
    rule = "ck_user_profiles_deficit_level_matches_goal"
    _rejected_by(session, _profile(user, goal_type=GoalType.LOSE_FAT, deficit_level=None), rule)
    _rejected_by(session, _profile(user, goal_type=GoalType.MAINTAIN, deficit_level=DeficitLevel.LIGHT), rule)
    _rejected_by(session, _profile(user, goal_type=GoalType.GAIN_MASS, deficit_level=DeficitLevel.LIGHT), rule)
    _accepted(session, _profile(user, goal_type=GoalType.LOSE_FAT, deficit_level=DeficitLevel.MEDIUM))


def test_profile_maintain_without_deficit_accepted(session, user):
    _accepted(session, _profile(user))


def test_profile_height_must_be_positive(session, user):
    _rejected_by(session, _profile(user, height_cm=Decimal("0")), "ck_user_profiles_height_cm_positive")
    _accepted(session, _profile(user, height_cm=Decimal("0.01")))


def test_profile_has_birth_date_and_no_age_or_weight(sync_engine):
    with sync_engine.connect() as conn:
        cols = dict(
            conn.execute(
                text(
                    "SELECT column_name, is_nullable FROM information_schema.columns "
                    "WHERE table_name = 'user_profiles'"
                )
            ).all()
        )
    assert cols["birth_date"] == "NO"
    assert cols["deficit_level"] == "YES"
    assert "age" not in cols and "weight_kg" not in cols


def test_meals_have_no_stored_totals(sync_engine):
    with sync_engine.connect() as conn:
        cols = conn.execute(
            text("SELECT column_name FROM information_schema.columns WHERE table_name = 'meals'")
        ).scalars().all()
    assert not [c for c in cols if c.startswith("total_")]


@pytest.mark.parametrize(
    ("field", "value", "constraint"),
    [
        ("serving_size", Decimal("0"), "ck_foods_serving_size_positive"),
        ("calories", Decimal("-1"), "ck_foods_calories_non_negative"),
        ("protein", Decimal("-1"), "ck_foods_protein_non_negative"),
        ("carbs", Decimal("-1"), "ck_foods_carbs_non_negative"),
        ("fat", Decimal("-1"), "ck_foods_fat_non_negative"),
    ],
)
def test_food_checks(session, field, value, constraint):
    _rejected_by(session, _food(**{field: value}), constraint)
    _accepted(session, _food())
    _accepted(session, _food(**{field: Decimal("0") if field != "serving_size" else Decimal("0.01")}))


@pytest.mark.parametrize(
    ("field", "value", "constraint"),
    [
        ("quantity", Decimal("0"), "ck_meal_items_quantity_positive"),
        ("calories", Decimal("-1"), "ck_meal_items_calories_non_negative"),
        ("protein", Decimal("-1"), "ck_meal_items_protein_non_negative"),
        ("carbs", Decimal("-1"), "ck_meal_items_carbs_non_negative"),
        ("fat", Decimal("-1"), "ck_meal_items_fat_non_negative"),
    ],
)
def test_meal_item_checks(session, meal, field, value, constraint):
    _rejected_by(session, _item(meal, **{field: value}), constraint)
    _accepted(session, _item(meal))


def test_meal_item_requires_food_name_and_allows_null_food_id(session, meal):
    session.add(_item(meal, food_name=None))
    with pytest.raises(IntegrityError):
        session.commit()
    session.rollback()
    _accepted(session, _item(meal, food_id=None, food_name="Custom"))


@pytest.mark.parametrize(
    ("field", "value", "constraint"),
    [
        ("maintenance_calories", Decimal("0"), "ck_user_goals_maintenance_calories_positive"),
        ("target_calories", Decimal("0"), "ck_user_goals_target_calories_positive"),
        ("target_protein", Decimal("-1"), "ck_user_goals_target_protein_non_negative"),
        ("target_carbs", Decimal("-1"), "ck_user_goals_target_carbs_non_negative"),
        ("target_fat", Decimal("-1"), "ck_user_goals_target_fat_non_negative"),
    ],
)
def test_goal_checks(session, user, field, value, constraint):
    _rejected_by(session, _goal(user, **{field: value}), constraint)
    _accepted(session, _goal(user))


def test_weight_must_be_positive(session, user):
    _rejected_by(session, _weight(user, weight_kg=Decimal("0")), "ck_weight_logs_weight_kg_positive")
    _accepted(session, _weight(user))


def test_composite_indexes_replace_single_column_ones(sync_engine):
    with sync_engine.connect() as conn:
        names = set(conn.execute(text("SELECT indexname FROM pg_indexes WHERE schemaname = 'public'")).scalars())
    assert {
        "ix_meals_user_id_consumed_at",
        "ix_user_goals_user_id_calculated_at",
        "ix_weight_logs_user_id_logged_at",
    } <= names
    assert not names & {
        "ix_meals_user_id",
        "ix_meals_consumed_at",
        "ix_user_goals_user_id",
        "ix_weight_logs_user_id",
        "ix_weight_logs_logged_at",
    }


def test_models_match_migrated_schema(sync_engine):
    # Covers tables, columns, and indexes; Alembic does not compare CHECK constraints.
    with sync_engine.connect() as conn:
        assert compare_metadata(MigrationContext.configure(conn), Base.metadata) == []


def test_deleting_a_user_through_the_orm_cascades(sync_engine, session, user, meal):
    session.add_all([_profile(user), _goal(user), _weight(user), _item(meal)])
    session.commit()
    with Session(sync_engine) as fresh:
        fresh.delete(fresh.get(User, user.id))
        fresh.commit()
        for model in (UserProfile, UserGoal, WeightLog, Meal, MealItem):
            assert fresh.query(model).count() == 0


def test_deleting_a_meal_through_the_orm_cascades(sync_engine, session, meal):
    session.add(_item(meal))
    session.commit()
    with Session(sync_engine) as fresh:
        fresh.delete(fresh.get(Meal, meal.id))
        fresh.commit()
        assert fresh.query(MealItem).count() == 0
