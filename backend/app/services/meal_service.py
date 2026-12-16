from datetime import UTC, date, datetime, time, timedelta
from decimal import Decimal
from uuid import UUID, uuid4
from zoneinfo import ZoneInfo

from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.gql.errors import app_error
from app.models import Food, Meal, MealItem
from app.models.enums import MealType
from app.services import goal_service, profile_service
from app.services.auth_service import SessionFactory, reject_unsafe_text

ITEM_COUNT = (1, 30)
QUANTITY_RANGE = (Decimal("0.1"), Decimal(5000))
NOTES_MAX = 500
EARLIEST = datetime(2000, 1, 1, tzinfo=UTC)
MAX_AHEAD = timedelta(hours=24)
# Meals cannot exist outside the allowed consumedAt range, and local midnights of dates far outside it can overflow UTC.
DAY_RANGE = (date(1999, 12, 30), date(9000, 1, 1))


def _bad_input(message: str):
    return app_error(message, "BAD_USER_INPUT")


def _not_found():
    return app_error("Meal not found", "NOT_FOUND")


def _now() -> datetime:
    return datetime.now(UTC)


def _quantity(value: float) -> Decimal:
    number = Decimal(str(value))
    # A Decimal NaN raises on comparison, so finiteness comes first.
    if not number.is_finite() or not QUANTITY_RANGE[0] <= number <= QUANTITY_RANGE[1]:
        raise _bad_input(f"Quantity must be between {QUANTITY_RANGE[0]} and {QUANTITY_RANGE[1]}")
    return goal_service.quantize(number)


def _food_id(value: str) -> UUID:
    try:
        return UUID(value)
    except ValueError:
        raise _bad_input("Unknown food") from None


def _validate(consumed_at: datetime, items: list[tuple[str, float]], notes: str | None):
    if not ITEM_COUNT[0] <= len(items) <= ITEM_COUNT[1]:
        raise _bad_input(f"A meal needs between {ITEM_COUNT[0]} and {ITEM_COUNT[1]} items")
    if consumed_at.utcoffset() is None:
        raise _bad_input("consumedAt must include a UTC offset")
    # Compared before any conversion: shifting year 1 or 9999 to UTC would overflow.
    if not EARLIEST <= consumed_at <= _now() + MAX_AHEAD:
        raise _bad_input("consumedAt must be from 2000-01-01 to 24 hours from now")
    if notes is not None:
        reject_unsafe_text(notes)
        notes = notes.strip() or None
        if notes is not None and len(notes) > NOTES_MAX:
            raise _bad_input(f"Notes must be at most {NOTES_MAX} characters")
    return [(_food_id(food), _quantity(quantity)) for food, quantity in items], notes


async def _foods(session: AsyncSession, wanted: list[tuple[UUID, Decimal]]) -> dict[UUID, Food]:
    ids = {food_id for food_id, _ in wanted}
    foods = {f.id: f for f in (await session.execute(select(Food).where(Food.id.in_(ids)))).scalars()}
    if len(foods) != len(ids):
        raise _bad_input("Unknown food")
    return foods


def _item(food: Food, quantity: Decimal) -> MealItem:
    def scaled(value: Decimal) -> Decimal:
        return goal_service.quantize(value * quantity / food.serving_size)

    return MealItem(
        food_id=food.id,
        food_name=food.name,
        quantity=quantity,
        unit=food.serving_unit,
        calories=scaled(food.calories),
        protein=scaled(food.protein),
        carbs=scaled(food.carbs),
        fat=scaled(food.fat),
    )


async def create_meal(
    session_factory: SessionFactory,
    user_id: UUID,
    *,
    meal_type: MealType,
    consumed_at: datetime,
    items: list[tuple[str, float]],
    notes: str | None,
    meal_id: str | None = None,
) -> Meal:
    try:
        new_id = uuid4() if meal_id is None else UUID(meal_id)
    except ValueError:
        raise _bad_input("Meal id must be a UUID") from None
    wanted, clean_notes = _validate(consumed_at, items, notes)
    try:
        async with session_factory() as session, session.begin():
            foods = await _foods(session, wanted)
            meal = Meal(
                id=new_id,
                user_id=user_id,
                meal_type=meal_type,
                consumed_at=consumed_at,
                notes=clean_notes,
                items=[_item(foods[food_id], quantity) for food_id, quantity in wanted],
            )
            session.add(meal)
        return meal
    except IntegrityError:
        if meal_id is None:
            raise
    # The id is taken: a retry whose first response was lost. Updating keeps any change made before the retry.
    return await update_meal(
        session_factory, user_id, meal_id, meal_type=meal_type, consumed_at=consumed_at, items=items, notes=notes
    )


async def update_meal(
    session_factory: SessionFactory,
    user_id: UUID,
    meal_id: str,
    *,
    meal_type: MealType,
    consumed_at: datetime,
    items: list[tuple[str, float]],
    notes: str | None,
) -> Meal:
    try:
        meal_uuid = UUID(meal_id)
    except ValueError:
        raise _not_found() from None
    wanted, notes = _validate(consumed_at, items, notes)
    async with session_factory() as session, session.begin():
        # The lock keeps two updates of one meal from interleaving their row matching.
        query = select(Meal).where(Meal.id == meal_uuid, Meal.user_id == user_id).options(selectinload(Meal.items)).with_for_update()
        meal = (await session.execute(query)).scalar_one_or_none()
        if meal is None:
            raise _not_found()
        foods = await _foods(session, wanted)
        stored: dict[tuple[UUID | None, Decimal], list[MealItem]] = {}
        for row in meal.items:
            stored.setdefault((row.food_id, row.quantity), []).append(row)
        # A stored row with the same food and quantity is kept as is, so its snapshot survives catalog changes.
        meal.items = [
            stored[key].pop() if stored.get(key) else _item(foods[key[0]], key[1]) for key in wanted
        ]
        meal.meal_type, meal.consumed_at, meal.notes = meal_type, consumed_at, notes
    return meal


async def delete_meal(session_factory: SessionFactory, user_id: UUID, meal_id: str) -> None:
    try:
        meal_uuid = UUID(meal_id)
    except ValueError:
        raise _not_found() from None
    async with session_factory() as session, session.begin():
        deleted = await session.execute(delete(Meal).where(Meal.id == meal_uuid, Meal.user_id == user_id).returning(Meal.id))
        if deleted.first() is None:
            raise _not_found()


async def meals_on(session_factory: SessionFactory, user_id: UUID, day: date | None) -> list[Meal]:
    view = await profile_service.get_profile(session_factory, user_id)
    if view is None:
        raise _bad_input("Save your profile first so the day can follow your timezone")
    zone = ZoneInfo(view.profile.timezone)
    if day is None:
        day = _now().astimezone(zone).date()
    if not DAY_RANGE[0] <= day <= DAY_RANGE[1]:
        return []
    # Local midnights, not +24 hours: a day with a clock change is 23 or 25 hours long.
    start = datetime.combine(day, time.min, zone)
    end = datetime.combine(day + timedelta(days=1), time.min, zone)
    query = (
        select(Meal)
        .where(Meal.user_id == user_id, Meal.consumed_at >= start, Meal.consumed_at < end)
        .options(selectinload(Meal.items))
        .order_by(Meal.consumed_at, Meal.id)
    )
    async with session_factory() as session:
        return list((await session.execute(query)).scalars())
