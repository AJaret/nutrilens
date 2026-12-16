import asyncio
import csv
import subprocess
import sys
from decimal import Decimal
from pathlib import Path
from uuid import NAMESPACE_DNS, uuid4

from sqlalchemy import func, select, update

from app import seed
from app.models import Food

CATALOG = Path(__file__).resolve().parents[1] / "app" / "data" / "foods.csv"
ROWS = list(csv.DictReader(CATALOG.open(encoding="utf-8", newline="")))

# Atwater factors (4/4/9) are a rough check on every row, since SR Legacy energy is computed with
# food-specific factors and carbohydrate "by difference" includes fibre (about 2 kcal/g, not 4).
# Allowed gap: 8 kcal plus 10% of the Atwater estimate. Only these rows legitimately exceed it.
CALORIE_EXCEPTIONS = {
    "Beer, regular": "alcohol gives 7 kcal/g and is not in protein, carbs or fat",
    "Lime, raw": "fibre and citric acid add carbs by difference but few calories",
}


def test_catalog_has_the_expected_columns_and_size():
    assert list(ROWS[0]) == ["fdc_id", "name", "calories", "protein", "carbs", "fat"]
    assert 140 <= len(ROWS) <= 160


def test_catalog_ids_and_names_are_unique_and_names_are_clean():
    assert len({r["fdc_id"] for r in ROWS}) == len(ROWS)
    assert all(r["fdc_id"].isdigit() for r in ROWS)
    names = [r["name"] for r in ROWS]
    assert len(set(names)) == len(names)
    assert names == sorted(names)
    for name in names:
        assert name == name.strip() and 1 <= len(name) <= 160
        assert name.isascii() and name.isprintable()


def test_catalog_values_are_plausible_per_100_g():
    for row in ROWS:
        calories, protein, carbs, fat = (Decimal(row[k]) for k in ("calories", "protein", "carbs", "fat"))
        assert min(calories, protein, carbs, fat) >= 0, row["name"]
        assert protein + carbs + fat <= 101, row["name"]
        assert calories <= 900, row["name"]


def test_catalog_calories_match_the_macros_except_named_rows():
    outliers = set()
    for row in ROWS:
        calories, protein, carbs, fat = (Decimal(row[k]) for k in ("calories", "protein", "carbs", "fat"))
        estimate = 4 * protein + 4 * carbs + 9 * fat
        if abs(calories - estimate) > 8 + Decimal("0.10") * estimate:
            outliers.add(row["name"])
    assert outliers == set(CALORIE_EXCEPTIONS)


def test_food_ids_are_stable_uuid5_values():
    assert seed.food_id("167512") == seed.food_id("167512") != seed.food_id("167513")
    assert seed.food_id("167512").version == 5
    assert seed.NAMESPACE != NAMESPACE_DNS


def test_read_catalog_returns_the_csv_rows():
    assert seed.read_catalog() == ROWS


async def stored(session_factory):
    async with session_factory() as session:
        return {f.id: f for f in (await session.execute(select(Food))).scalars()}


async def test_seed_inserts_the_whole_catalog_with_standard_servings(session_factory):
    await seed.seed(session_factory)
    foods = await stored(session_factory)
    assert len(foods) == len(ROWS)
    row = ROWS[0]
    food = foods[seed.food_id(row["fdc_id"])]
    assert (food.name, food.brand, food.serving_size, food.serving_unit) == (row["name"], None, Decimal(100), "g")
    assert (food.calories, food.protein, food.carbs, food.fat) == tuple(
        Decimal(row[k]) for k in ("calories", "protein", "carbs", "fat")
    )


async def test_seeding_twice_gives_identical_rows_and_keeps_timestamps(session_factory):
    await seed.seed(session_factory)
    first = await stored(session_factory)
    await seed.seed(session_factory)
    second = await stored(session_factory)
    assert second.keys() == first.keys()
    for key, food in first.items():
        other = second[key]
        assert (other.name, other.calories, other.protein, other.carbs, other.fat) == (
            food.name, food.calories, food.protein, food.carbs, food.fat,
        )
        assert other.updated_at == food.updated_at and other.created_at == food.created_at


async def test_a_changed_value_is_corrected_and_only_that_row_is_touched(session_factory):
    await seed.seed(session_factory)
    before = await stored(session_factory)
    target = seed.food_id(ROWS[0]["fdc_id"])
    async with session_factory() as session, session.begin():
        await session.execute(update(Food).where(Food.id == target).values(calories=1, name="Edited"))
    await seed.seed(session_factory)
    after = await stored(session_factory)
    assert after[target].name == ROWS[0]["name"] and after[target].calories == Decimal(ROWS[0]["calories"])
    assert after[target].updated_at > before[target].updated_at
    assert all(after[k].updated_at == before[k].updated_at for k in before if k != target)


async def test_rows_missing_from_the_input_are_left_alone(session_factory):
    await seed.seed(session_factory)
    await seed.seed(session_factory, ROWS[1:])
    assert len(await stored(session_factory)) == len(ROWS)
    extra = Food(id=uuid4(), name="Custom food", serving_size=1, serving_unit="piece", calories=1, protein=0, carbs=0, fat=0)
    async with session_factory() as session, session.begin():
        session.add(extra)
    await seed.seed(session_factory)
    assert extra.id in await stored(session_factory)


async def test_two_seeds_at_once_leave_one_row_per_food(session_factory):
    await asyncio.gather(seed.seed(session_factory), seed.seed(session_factory), seed.seed(session_factory))
    async with session_factory() as session:
        assert (await session.execute(select(func.count()).select_from(Food))).scalar_one() == len(ROWS)


def test_module_entry_point_seeds_the_configured_database(sync_engine):
    # The tests run with the test database configured in the environment, so this seeds that one.
    backend = Path(__file__).resolve().parents[1]
    for _ in range(2):
        subprocess.run([sys.executable, "-m", "app.seed"], cwd=backend, check=True, capture_output=True)
    with sync_engine.connect() as conn:
        assert conn.exec_driver_sql("SELECT count(*) FROM foods").scalar_one() == len(ROWS)
        assert conn.exec_driver_sql("SELECT count(DISTINCT id) FROM foods").scalar_one() == len(ROWS)
