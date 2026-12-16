import asyncio
import uuid
from datetime import UTC, datetime, timedelta

import pytest
from graphql import GraphQLError
from sqlalchemy import func, select

from app import seed
from app.models import MealItem
from app.services import meal_service
from tests.test_auth import code_of, gql
from tests.test_profile import save, token_for

FIELDS = """id mealType consumedAt notes calories protein carbs fat
  items { id foodId foodName quantity unit calories protein carbs fat }"""
CREATE = "mutation($input: MealInput!) { createMeal(input: $input) { %s } }" % FIELDS
UPDATE = "mutation($id: ID!, $input: MealInput!) { updateMeal(id: $id, input: $input) { %s } }" % FIELDS
DELETE = "mutation($id: ID!) { deleteMeal(id: $id) }"
MEALS = "query($date: Date!) { meals(date: $date) { %s } }" % FIELDS

NOON = "2026-03-10T12:00:00+00:00"
ROWS = [
    {"fdc_id": "1", "name": "Egg", "calories": "155", "protein": "12.6", "carbs": "1.1", "fat": "10.6"},
    {"fdc_id": "2", "name": "Rice", "calories": "130", "protein": "2.7", "carbs": "28", "fat": "0.3"},
]
EGG, RICE = str(seed.food_id("1")), str(seed.food_id("2"))


def meal_input(*items, **overrides):
    items = items if items or "empty" in overrides else ((EGG, 100),)
    overrides.pop("empty", None)
    return {
        "mealType": "LUNCH",
        "consumedAt": NOON,
        "items": [{"foodId": food, "quantity": quantity} for food, quantity in items],
        **overrides,
    }


@pytest.fixture(autouse=True)
async def foods(session_factory):
    await seed.seed(session_factory, ROWS)


@pytest.fixture
async def token(client):
    token = await token_for(client)
    assert "errors" not in await save(client, token)
    return token


async def create(client, token, *items, **overrides):
    result = await gql(client, CREATE, {"input": meal_input(*items, **overrides)}, token=token)
    assert "errors" not in result, result
    return result["data"]["createMeal"]


async def meals(client, token, date="2026-03-10"):
    result = await gql(client, MEALS, {"date": date}, token=token)
    assert "errors" not in result, result
    return result["data"]["meals"]


async def update(client, token, meal_id, *items, **overrides):
    return await gql(client, UPDATE, {"id": meal_id, "input": meal_input(*items, **overrides)}, token=token)


def at(text):
    return datetime.fromisoformat(text)


async def test_nutrition_is_computed_from_the_catalog_and_rounded_once_per_value(client, token):
    meal = await create(client, token, (EGG, 150), (RICE, 33), notes="  brunch  ")
    assert meal["notes"] == "brunch"
    assert meal["mealType"] == "LUNCH"
    assert at(meal["consumedAt"]) == at(NOON)
    assert [(i["foodName"], i["foodId"], i["quantity"], i["unit"]) for i in meal["items"]] == [
        ("Egg", EGG, 150.0, "g"),
        ("Rice", RICE, 33.0, "g"),
    ]
    egg, rice = meal["items"]
    assert (egg["calories"], egg["protein"], egg["carbs"], egg["fat"]) == (232.5, 18.9, 1.65, 15.9)
    assert (rice["calories"], rice["protein"], rice["carbs"], rice["fat"]) == (42.9, 0.89, 9.24, 0.1)
    assert (meal["calories"], meal["protein"], meal["carbs"], meal["fat"]) == (275.4, 19.79, 10.89, 16.0)


async def test_rounding_is_half_up_and_totals_sum_the_stored_values(client, session_factory, token):
    await seed.seed(session_factory, [{"fdc_id": "3", "name": "Pea", "calories": "10", "protein": "0.1", "carbs": "0", "fat": "0"}])
    pea = str(seed.food_id("3"))
    meal = await create(client, token, (pea, 0.25), (pea, 0.25), (pea, 0.25))
    assert [i["calories"] for i in meal["items"]] == [0.03, 0.03, 0.03]
    assert meal["calories"] == 0.09


async def test_items_are_sorted_by_name_and_meals_by_time(client, token):
    await create(client, token, (RICE, 10), (EGG, 10), consumedAt="2026-03-10T18:00:00+00:00")
    await create(client, token, (EGG, 10), consumedAt="2026-03-10T08:00:00+00:00")
    listed = await meals(client, token)
    assert [at(m["consumedAt"]).hour for m in listed] == [8, 18]
    assert [i["foodName"] for i in listed[1]["items"]] == ["Egg", "Rice"]


async def test_most_calorie_dense_catalog_food_at_the_maximum_quantity_fits(client, session_factory, token):
    rows = seed.read_catalog()
    await seed.seed(session_factory)
    densest = max(rows, key=lambda row: float(row["calories"]))
    meal = await create(client, token, (str(seed.food_id(densest["fdc_id"])), 5000))
    assert meal["items"][0]["calories"] == float(densest["calories"]) * 50
    assert meal["calories"] == float(densest["calories"]) * 50


async def test_a_stored_item_keeps_its_snapshot_unless_its_quantity_changes(client, session_factory, token):
    meal = await create(client, token, (EGG, 100), (RICE, 100))
    egg, rice = meal["items"]
    await seed.seed(session_factory, [{**ROWS[0], "calories": "200"}])

    edited = (await update(client, token, meal["id"], (EGG, 100), (RICE, 100), notes="late"))["data"]["updateMeal"]
    assert edited["items"] == meal["items"]
    assert edited["notes"] == "late"

    changed = (await update(client, token, meal["id"], (EGG, 200), (RICE, 100)))["data"]["updateMeal"]
    new_egg, same_rice = changed["items"]
    assert new_egg["id"] != egg["id"] and new_egg["calories"] == 400.0
    assert same_rice == rice
    assert changed["calories"] == 400.0 + rice["calories"]
    assert await meals(client, token) == [changed]


async def test_update_replaces_time_type_and_removes_dropped_items(client, token):
    meal = await create(client, token, (EGG, 100), (RICE, 100))
    later = "2026-03-10T20:00:00+00:00"
    edited = (await update(client, token, meal["id"], (RICE, 100), mealType="DINNER", consumedAt=later))["data"]["updateMeal"]
    assert edited["id"] == meal["id"] and edited["mealType"] == "DINNER"
    assert at(edited["consumedAt"]) == at(later)
    assert [i["foodName"] for i in edited["items"]] == ["Rice"]
    assert edited["notes"] is None


async def test_the_same_food_may_appear_twice_and_matches_rows_once(client, session_factory, token):
    meal = await create(client, token, (EGG, 100), (EGG, 100))
    first, second = meal["items"]
    assert first["id"] != second["id"] and meal["calories"] == 310.0

    one = (await update(client, token, meal["id"], (EGG, 100)))["data"]["updateMeal"]
    assert one["items"][0]["id"] in (first["id"], second["id"]) and len(one["items"]) == 1

    three = (await update(client, token, meal["id"], (EGG, 100), (EGG, 100), (EGG, 100)))["data"]["updateMeal"]
    assert one["items"][0]["id"] in {i["id"] for i in three["items"]} and len(three["items"]) == 3
    async with session_factory() as session:
        assert (await session.execute(select(func.count()).select_from(MealItem))).scalar_one() == 3


async def test_a_failed_update_changes_nothing(client, token):
    meal = await create(client, token, (EGG, 100), notes="keep")
    unknown = str(uuid.uuid4())
    assert code_of(await update(client, token, meal["id"], (EGG, 50), (unknown, 10))) == "BAD_USER_INPUT"
    assert code_of(await update(client, token, meal["id"], (EGG, 50), notes="x" * 501)) == "BAD_USER_INPUT"
    assert await meals(client, token) == [meal]


async def test_delete_removes_the_meal_and_its_items(client, session_factory, token):
    meal = await create(client, token, (EGG, 100), (RICE, 100))
    assert (await gql(client, DELETE, {"id": meal["id"]}, token=token))["data"] == {"deleteMeal": True}
    assert await meals(client, token) == []
    async with session_factory() as session:
        assert (await session.execute(select(func.count()).select_from(MealItem))).scalar_one() == 0
    assert code_of(await gql(client, DELETE, {"id": meal["id"]}, token=token)) == "NOT_FOUND"


@pytest.mark.parametrize(
    ("query", "variables"),
    [
        (MEALS, {"date": "2026-03-10"}),
        (CREATE, {"input": meal_input()}),
        (UPDATE, {"id": str(uuid.uuid4()), "input": meal_input()}),
        (DELETE, {"id": str(uuid.uuid4())}),
    ],
)
async def test_every_operation_requires_authentication(client, query, variables):
    assert code_of(await gql(client, query, variables)) == "UNAUTHENTICATED"
    assert code_of(await gql(client, query, variables, token="nope")) == "UNAUTHENTICATED"


async def test_another_users_meal_is_not_found_and_stays_intact(client, token):
    meal = await create(client, token, (EGG, 100))
    other = await token_for(client, "bob@example.com")
    assert "errors" not in await save(client, other)

    missing = await gql(client, DELETE, {"id": str(uuid.uuid4())}, token=other)
    foreign_update = await update(client, other, meal["id"], (RICE, 5))
    foreign_delete = await gql(client, DELETE, {"id": meal["id"]}, token=other)
    for result in (foreign_update, foreign_delete):
        assert result["errors"][0]["extensions"] == missing["errors"][0]["extensions"] == {"code": "NOT_FOUND"}
        assert result["errors"][0]["message"] == missing["errors"][0]["message"] == "Meal not found"
    assert await meals(client, other) == []
    assert await meals(client, token) == [meal]


@pytest.mark.parametrize("bad_id", ["not-a-uuid", "", "123", "0" * 40])
async def test_a_malformed_meal_id_is_not_found(client, token, bad_id):
    assert code_of(await update(client, token, bad_id)) == "NOT_FOUND"
    assert code_of(await gql(client, DELETE, {"id": bad_id}, token=token)) == "NOT_FOUND"


@pytest.mark.parametrize("food", [str(uuid.uuid4()), "not-a-uuid", ""])
async def test_an_unknown_or_malformed_food_is_bad_input(client, token, food):
    result = await gql(client, CREATE, {"input": meal_input((food, 10))}, token=token)
    assert code_of(result) == "BAD_USER_INPUT"
    assert await meals(client, token) == []


@pytest.mark.parametrize(("count", "ok"), [(0, False), (1, True), (30, True), (31, False)])
async def test_the_item_count_is_one_to_thirty(client, token, count, ok):
    result = await gql(client, CREATE, {"input": meal_input(*[(EGG, 10)] * count, empty=True)}, token=token)
    assert ("errors" not in result) is ok
    if not ok:
        assert code_of(result) == "BAD_USER_INPUT"


@pytest.mark.parametrize(
    ("quantity", "ok"),
    [(0.1, True), (0.104, True), (0.09, False), (0, False), (-5, False), (5000, True), (5000.01, False), (1e300, False), (1e-300, False)],
)
async def test_the_quantity_is_between_a_tenth_and_five_thousand(client, token, quantity, ok):
    result = await gql(client, CREATE, {"input": meal_input((EGG, quantity))}, token=token)
    assert ("errors" not in result) is ok, result
    if not ok:
        assert code_of(result) == "BAD_USER_INPUT"


async def test_a_lone_surrogate_in_notes_is_bad_input(session_factory):
    with pytest.raises(GraphQLError) as error:
        await meal_service.create_meal(
            session_factory, uuid.uuid4(), meal_type=None, consumed_at=at(NOON), items=[(EGG, 1)], notes="lone\ud800"
        )
    assert error.value.extensions == {"code": "BAD_USER_INPUT"}


@pytest.mark.parametrize("quantity", [float("nan"), float("inf"), float("-inf")])
async def test_a_non_finite_quantity_is_bad_input(session_factory, quantity):
    with pytest.raises(GraphQLError) as error:
        await meal_service.create_meal(
            session_factory, uuid.uuid4(), meal_type=None, consumed_at=at(NOON), items=[(EGG, quantity)], notes=None
        )
    assert error.value.extensions == {"code": "BAD_USER_INPUT"}


@pytest.mark.parametrize(
    ("notes", "stored"),
    [(None, None), ("", None), ("   \n\t ", None), ("  hi  ", "hi"), ("a" * 500, "a" * 500), (" " + "a" * 500 + " ", "a" * 500)],
)
async def test_notes_are_trimmed_and_blank_becomes_null(client, token, notes, stored):
    assert (await create(client, token, notes=notes))["notes"] == stored


@pytest.mark.parametrize("notes", ["a" * 501, " " + "a" * 501 + " ", "bad\x00note"])
async def test_unsafe_or_long_notes_are_bad_input(client, token, notes):
    result = await gql(client, CREATE, {"input": meal_input(notes=notes)}, token=token)
    assert code_of(result) == "BAD_USER_INPUT"


@pytest.mark.parametrize(
    "consumed_at",
    [
        "2026-03-10T12:00:00",
        "1999-12-31T23:59:59+00:00",
        "2000-01-01T00:00:00+01:00",
        "0001-01-01T00:00:00+05:00",
        "0001-01-01T00:00:00-05:00",
        "9999-12-31T23:59:59+05:00",
        "9999-12-31T23:59:59-05:00",
    ],
)
async def test_consumed_at_must_have_an_offset_and_be_in_range(client, token, consumed_at):
    result = await gql(client, CREATE, {"input": meal_input(consumedAt=consumed_at)}, token=token)
    assert code_of(result) == "BAD_USER_INPUT"


async def test_consumed_at_may_be_the_start_of_2000_and_a_day_ahead_at_most(client, token):
    await create(client, token, consumedAt="2000-01-01T00:00:00+00:00")
    now = datetime.now(UTC)
    await create(client, token, consumedAt=(now + timedelta(hours=23)).isoformat())
    result = await gql(client, CREATE, {"input": meal_input(consumedAt=(now + timedelta(hours=25)).isoformat())}, token=token)
    assert code_of(result) == "BAD_USER_INPUT"


async def test_a_late_meal_lands_on_the_local_day_not_the_utc_day(client):
    token = await token_for(client)
    await save(client, token, timezone="America/Mexico_City")
    await create(client, token, consumedAt="2026-03-11T05:30:00+00:00")
    assert len(await meals(client, token, "2026-03-10")) == 1
    assert await meals(client, token, "2026-03-11") == []


@pytest.mark.parametrize(
    ("date", "inside", "outside"),
    [
        ("2026-03-08", ["2026-03-08T05:00:00+00:00", "2026-03-09T03:59:59+00:00"], ["2026-03-08T04:59:59+00:00", "2026-03-09T04:00:00+00:00"]),
        ("2026-11-01", ["2026-11-01T04:00:00+00:00", "2026-11-02T04:59:59+00:00"], ["2026-11-01T03:59:59+00:00", "2026-11-02T05:00:00+00:00"]),
    ],
)
async def test_a_dst_day_runs_between_local_midnights(client, date, inside, outside):
    token = await token_for(client)
    await save(client, token, timezone="America/New_York")
    for moment in inside + outside:
        await create(client, token, consumedAt=moment)
    assert sorted(at(m["consumedAt"]).isoformat() for m in await meals(client, token, date)) == sorted(inside)


@pytest.mark.parametrize("date", ["9999-12-31", "0001-01-01", "1900-06-01"])
@pytest.mark.parametrize("timezone", ["UTC", "Pacific/Kiritimati", "Pacific/Pago_Pago"])
async def test_extreme_dates_are_empty_not_errors(client, date, timezone):
    token = await token_for(client)
    await save(client, token, timezone=timezone)
    assert await meals(client, token, date) == []


async def test_reading_meals_without_a_profile_asks_for_one(client):
    token = await token_for(client)
    result = await gql(client, MEALS, {"date": "2026-03-10"}, token=token)
    assert code_of(result) == "BAD_USER_INPUT"
    assert "profile" in result["errors"][0]["message"].lower()


CREATE_WITH_ID = "mutation($id: ID, $input: MealInput!) { createMeal(id: $id, input: $input) { %s } }" % FIELDS


async def test_repeating_a_client_id_updates_the_meal_instead_of_adding_one(client, token):
    meal_id = str(uuid.uuid4())
    first = (await gql(client, CREATE_WITH_ID, {"id": meal_id, "input": meal_input((EGG, 100))}, token=token))["data"]["createMeal"]
    assert first["id"] == meal_id
    same = (await gql(client, CREATE_WITH_ID, {"id": meal_id, "input": meal_input((EGG, 100))}, token=token))["data"]["createMeal"]
    assert same == first
    changed = await gql(client, CREATE_WITH_ID, {"id": meal_id, "input": meal_input((EGG, 100), (RICE, 50))}, token=token)
    assert await meals(client, token) == [changed["data"]["createMeal"]]
    assert len(changed["data"]["createMeal"]["items"]) == 2


async def test_simultaneous_creates_with_one_id_leave_one_meal(client, token):
    variables = {"id": str(uuid.uuid4()), "input": meal_input((EGG, 100))}
    results = await asyncio.gather(*(gql(client, CREATE_WITH_ID, variables, token=token) for _ in range(5)))
    assert all("errors" not in result for result in results), results
    assert len(await meals(client, token)) == 1


async def test_another_users_id_cannot_be_reused(client, token):
    meal = await create(client, token, (EGG, 100))
    other = await token_for(client, "bob@example.com")
    await save(client, other)
    result = await gql(client, CREATE_WITH_ID, {"id": meal["id"], "input": meal_input((RICE, 5))}, token=other)
    assert code_of(result) == "NOT_FOUND"
    assert await meals(client, other) == [] and await meals(client, token) == [meal]


async def test_a_malformed_client_id_is_bad_input(client, token):
    result = await gql(client, CREATE_WITH_ID, {"id": "nope", "input": meal_input()}, token=token)
    assert code_of(result) == "BAD_USER_INPUT"


@pytest.mark.parametrize("timezone", ["Pacific/Kiritimati", "Pacific/Pago_Pago"])
async def test_meals_without_a_date_are_todays_in_the_profile_timezone(client, monkeypatch, timezone):
    # At 12:00 UTC it is already the 11th in Kiritimati (+14) and still the 10th in Pago Pago (-11).
    token = await token_for(client)
    await save(client, token, timezone=timezone)
    monkeypatch.setattr(meal_service, "_now", lambda: datetime(2026, 3, 10, 12, tzinfo=UTC))
    now = await create(client, token, consumedAt="2026-03-10T12:00:00+00:00")
    await create(client, token, consumedAt="2026-03-09T09:00:00+00:00")
    result = await gql(client, "{ meals { id } }", token=token)
    assert result["data"]["meals"] == [{"id": now["id"]}]
