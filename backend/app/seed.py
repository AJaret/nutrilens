"""Seed the food catalog: `python -m app.seed`. Safe to run on every start and from two processes at once."""
import asyncio
import csv
from decimal import Decimal
from pathlib import Path
from uuid import UUID, uuid5

from sqlalchemy import func
from sqlalchemy.dialects.postgresql import insert

from app.models import Food
from app.services.auth_service import SessionFactory

# Never change: every environment derives the same food ids from this and the USDA fdc_id.
NAMESPACE = UUID("6f1c2f0e-8b57-4d0a-9a53-3c1d5e7a9b42")
CATALOG = Path(__file__).parent / "data" / "foods.csv"
VALUE_COLUMNS = ("name", "serving_size", "serving_unit", "calories", "protein", "carbs", "fat")


def food_id(fdc_id: str) -> UUID:
    return uuid5(NAMESPACE, fdc_id)


def read_catalog() -> list[dict[str, str]]:
    with CATALOG.open(encoding="utf-8", newline="") as file:
        return list(csv.DictReader(file))


async def seed(session_factory: SessionFactory, rows: list[dict[str, str]] | None = None) -> None:
    values = [
        {
            "id": food_id(row["fdc_id"]),
            "name": row["name"],
            "serving_size": Decimal(100),
            "serving_unit": "g",
            **{key: Decimal(row[key]) for key in ("calories", "protein", "carbs", "fat")},
        }
        for row in (read_catalog() if rows is None else rows)
    ]
    if not values:
        return
    statement = insert(Food).values(values)
    excluded = statement.excluded
    statement = statement.on_conflict_do_update(
        index_elements=[Food.id],
        set_={**{column: excluded[column] for column in VALUE_COLUMNS}, "updated_at": func.now()},
        # Skip identical rows so updated_at only moves when a value really changed.
        where=func.row(*(Food.__table__.c[column] for column in VALUE_COLUMNS)).is_distinct_from(
            func.row(*(excluded[column] for column in VALUE_COLUMNS))
        ),
    )
    async with session_factory() as session, session.begin():
        await session.execute(statement)


async def main() -> None:
    from app.db.session import engine, session_factory

    try:
        await seed(session_factory)
    finally:
        await engine.dispose()


if __name__ == "__main__":
    asyncio.run(main())
