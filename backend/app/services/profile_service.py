import zoneinfo
from dataclasses import dataclass
from datetime import UTC, date, datetime
from decimal import Decimal
from uuid import UUID
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.gql.errors import app_error
from app.models import User, UserGoal, UserProfile, WeightLog
from app.models.enums import ActivityLevel, DeficitLevel, GoalType, Sex
from app.services import goal_service
from app.services.auth_service import SessionFactory

TIMEZONES = frozenset(zoneinfo.available_timezones())
HEIGHT_RANGE = (Decimal(100), Decimal(250))
WEIGHT_RANGE = (Decimal(30), Decimal(300))
MAX_AGE = 120


@dataclass
class ProfileView:
    profile: UserProfile
    weight_kg: Decimal | None
    goal: UserGoal


def _bad_input(message: str):
    return app_error(message, "BAD_USER_INPUT")


def _now() -> datetime:
    return datetime.now(UTC)


def age_on(birth_date: date, today: date) -> int:
    return today.year - birth_date.year - ((today.month, today.day) < (birth_date.month, birth_date.day))


def _measure(value: float, label: str, bounds: tuple[Decimal, Decimal]) -> Decimal:
    # Range-check before quantizing: quantize raises on values too large for the context precision.
    number = Decimal(str(value))
    low, high = bounds
    if not low <= number <= high:
        raise _bad_input(f"{label} must be between {low} and {high}")
    return goal_service.quantize(number)


async def _latest_weight(session: AsyncSession, user_id: UUID) -> Decimal | None:
    query = select(WeightLog.weight_kg).where(WeightLog.user_id == user_id).order_by(WeightLog.logged_at.desc()).limit(1)
    return (await session.execute(query)).scalar_one_or_none()


async def _latest_goal(session: AsyncSession, user_id: UUID) -> UserGoal | None:
    query = select(UserGoal).where(UserGoal.user_id == user_id).order_by(UserGoal.calculated_at.desc()).limit(1)
    return (await session.execute(query)).scalar_one_or_none()


async def get_profile(session_factory: SessionFactory, user_id: UUID) -> ProfileView | None:
    async with session_factory() as session:
        profile = (await session.execute(select(UserProfile).where(UserProfile.user_id == user_id))).scalar_one_or_none()
        goal = await _latest_goal(session, user_id)
        if profile is None or goal is None:
            return None
        return ProfileView(profile, await _latest_weight(session, user_id), goal)


async def save_profile(
    session_factory: SessionFactory,
    user_id: UUID,
    *,
    birth_date: date,
    sex: Sex,
    height_cm: float,
    activity_level: ActivityLevel,
    goal_type: GoalType,
    deficit_level: DeficitLevel | None,
    timezone: str,
    weight_kg: float | None,
) -> ProfileView:
    if timezone not in TIMEZONES:
        raise _bad_input("Timezone is not a known IANA timezone")
    height = _measure(height_cm, "Height", HEIGHT_RANGE)
    weight = None if weight_kg is None else _measure(weight_kg, "Weight", WEIGHT_RANGE)
    today = _now().astimezone(ZoneInfo(timezone)).date()
    if birth_date > today:
        raise _bad_input("Birth date cannot be in the future")
    age = age_on(birth_date, today)
    if age > MAX_AGE:
        raise _bad_input(f"Age must be at most {MAX_AGE} years")
    if (goal_type == GoalType.LOSE_FAT) != (deficit_level is not None):
        raise _bad_input("A deficit level is required for fat loss and not allowed for other goals")

    async with session_factory() as session, session.begin():
        # Locking the user row serializes saves by one user, including two first saves that race to insert a profile.
        locked = (await session.execute(select(User.id).where(User.id == user_id).with_for_update())).scalar_one_or_none()
        if locked is None:
            raise app_error("Authentication required", "UNAUTHENTICATED")
        # Taken after the lock: the column default is the transaction start, so a save that waited could look older.
        now = _now()
        latest = await _latest_weight(session, user_id)
        if weight is None:
            if latest is None:
                raise _bad_input("Weight is required the first time you save a profile")
            weight = latest
        try:
            targets = goal_service.calculate_targets(
                sex=sex,
                age=age,
                height_cm=height,
                weight_kg=weight,
                activity_level=activity_level,
                goal_type=goal_type,
                deficit_level=deficit_level,
            )
        except ValueError as error:
            raise _bad_input(str(error)) from None

        if weight != latest:
            session.add(WeightLog(user_id=user_id, weight_kg=weight, logged_at=now))
        profile = (await session.execute(select(UserProfile).where(UserProfile.user_id == user_id))).scalar_one_or_none()
        if profile is None:
            profile = UserProfile(user_id=user_id)
            session.add(profile)
        profile.birth_date, profile.sex, profile.height_cm = birth_date, sex, height
        profile.activity_level, profile.goal_type = activity_level, goal_type
        profile.deficit_level, profile.timezone = deficit_level, timezone
        goal = UserGoal(user_id=user_id, calculated_at=now, **targets)
        session.add(goal)
    return ProfileView(profile, weight, goal)
