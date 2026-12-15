import asyncio
from datetime import UTC, date, datetime, timedelta

import pytest
from sqlalchemy import func, select

from app.models import UserGoal, UserProfile, WeightLog
from app.services import profile_service
from tests.test_auth import code_of, gql, register

PROFILE = """{ profile { birthDate sex heightCm activityLevel goalType deficitLevel timezone weightKg
  goal { maintenanceCalories targetCalories targetProtein targetCarbs targetFat calculatedAt } } }"""
SAVE = """mutation($input: SaveProfileInput!) { saveProfile(input: $input) {
  birthDate sex heightCm activityLevel goalType deficitLevel timezone weightKg
  goal { maintenanceCalories targetCalories targetProtein targetCarbs targetFat calculatedAt } } }"""

TODAY = datetime.now(UTC).date()


def years_ago(years: int) -> date:
    # Feb 29 has no counterpart in earlier non-leap years; Feb 28 keeps the age exact.
    return date(TODAY.year - years, TODAY.month, 28 if (TODAY.month, TODAY.day) == (2, 29) else TODAY.day)


# 30 years and about three weeks old, whatever day the suite runs: age is always 30.
INPUT = {
    "birthDate": (TODAY - timedelta(days=10980)).isoformat(),
    "sex": "MALE",
    "heightCm": 180,
    "activityLevel": "MODERATE",
    "goalType": "MAINTAIN",
    "timezone": "UTC",
    "weightKg": 80,
}


async def save(client, token, **overrides):
    return await gql(client, SAVE, {"input": {**INPUT, **overrides}}, token=token)


async def token_for(client, email="ana@example.com"):
    result = await register(client, email=email)
    return result["data"]["register"]["tokens"]["accessToken"]


@pytest.fixture
async def token(client):
    return await token_for(client)


async def count(session_factory, model):
    async with session_factory() as session:
        return (await session.execute(select(func.count()).select_from(model))).scalar_one()


async def test_profile_is_null_before_the_first_save(client, token):
    assert (await gql(client, PROFILE, token=token))["data"] == {"profile": None}


@pytest.mark.parametrize("query", [PROFILE, SAVE])
async def test_both_operations_require_authentication(client, query):
    variables = {"input": INPUT} if query is SAVE else None
    assert code_of(await gql(client, query, variables)) == "UNAUTHENTICATED"


async def test_first_save_returns_exact_targets(client, token):
    # Mifflin-St Jeor, male, 30 y, 180 cm, 80 kg: 10*80 + 6.25*180 - 5*30 + 5 = 1780; * 1.55 = 2759.
    # Protein 80*1.8 = 144 g, fat 80*0.8 = 64 g, carbs (2759 - 144*4 - 64*9) / 4 = 401.75 g.
    profile = (await save(client, token))["data"]["saveProfile"]
    goal = profile.pop("goal")
    assert profile == {**INPUT, "deficitLevel": None, "weightKg": 80.0, "heightCm": 180.0}
    assert {k: v for k, v in goal.items() if k != "calculatedAt"} == {
        "maintenanceCalories": 2759.0,
        "targetCalories": 2759.0,
        "targetProtein": 144.0,
        "targetCarbs": 401.75,
        "targetFat": 64.0,
    }
    stored = (await gql(client, PROFILE, token=token))["data"]["profile"]
    assert stored["goal"]["targetCarbs"] == 401.75 and stored["weightKg"] == 80.0


async def test_update_keeps_one_profile_and_adds_a_goal(client, token, session_factory):
    await save(client, token)
    # 1780 * 1.2 = 2136; carbs (2136 - 576 - 576) / 4 = 246.
    updated = (await save(client, token, activityLevel="SEDENTARY"))["data"]["saveProfile"]
    assert updated["goal"]["targetCalories"] == 2136.0 and updated["goal"]["targetCarbs"] == 246.0
    assert (await gql(client, PROFILE, token=token))["data"]["profile"]["goal"]["targetCalories"] == 2136.0
    assert await count(session_factory, UserProfile) == 1
    assert await count(session_factory, UserGoal) == 2


@pytest.mark.parametrize(("weight", "logs"), [(80, 1), (81, 2)])
async def test_a_log_is_added_only_when_the_weight_changes(client, token, session_factory, weight, logs):
    await save(client, token)
    await save(client, token, weightKg=weight)
    assert await count(session_factory, WeightLog) == logs


async def test_omitted_weight_uses_the_latest_log(client, token, session_factory):
    await save(client, token)
    updated = (await save(client, token, weightKg=None, activityLevel="SEDENTARY"))["data"]["saveProfile"]
    assert updated["weightKg"] == 80.0 and updated["goal"]["targetCalories"] == 2136.0
    assert await count(session_factory, WeightLog) == 1


async def test_omitted_weight_on_the_first_save_is_rejected(client, token, session_factory):
    result = await save(client, token, weightKg=None)
    assert code_of(result) == "BAD_USER_INPUT"
    assert await count(session_factory, UserProfile) == 0


REJECTED = [
    ("heightCm", 99.99),
    ("heightCm", 250.01),
    ("heightCm", 1e300),
    ("weightKg", 29.99),
    ("weightKg", 300.01),
    ("weightKg", 1e300),
    ("timezone", "Mars/Olympus"),
    ("timezone", "utc"),
    ("timezone", ""),
    ("birthDate", (TODAY + timedelta(days=1)).isoformat()),
    ("birthDate", (years_ago(18) + timedelta(days=1)).isoformat()),
    ("birthDate", years_ago(121).isoformat()),
    ("goalType", "LOSE_FAT"),  # no deficit level
    ("deficitLevel", "LIGHT"),  # deficit level on MAINTAIN
]


@pytest.mark.parametrize(("field", "value"), REJECTED)
async def test_invalid_input_is_rejected_and_nothing_is_written(client, token, session_factory, field, value):
    result = await save(client, token, **{field: value})
    assert code_of(result) == "BAD_USER_INPUT" and result["errors"][0]["message"] != "Internal server error"
    for model in (UserProfile, UserGoal, WeightLog):
        assert await count(session_factory, model) == 0


async def test_fat_loss_below_the_bmi_floor_is_rejected(client, token, session_factory):
    result = await save(client, token, goalType="LOSE_FAT", deficitLevel="LIGHT", weightKg=30)
    assert code_of(result) == "BAD_USER_INPUT" and "BMI" in result["errors"][0]["message"]
    assert await count(session_factory, UserProfile) == 0


ACCEPTED = [
    {"heightCm": 100},
    {"heightCm": 250},
    {"weightKg": 30},
    {"weightKg": 300},
    {"birthDate": years_ago(18).isoformat()},
    {"birthDate": years_ago(120).isoformat()},
    {"goalType": "LOSE_FAT", "deficitLevel": "LIGHT"},
]


@pytest.mark.parametrize("overrides", ACCEPTED)
async def test_boundary_values_are_accepted(client, token, overrides):
    assert "errors" not in await save(client, token, **overrides)


@pytest.mark.parametrize(
    ("born", "today", "age"),
    [
        (date(1990, 6, 15), date(2020, 6, 15), 30),
        (date(1990, 6, 15), date(2020, 6, 14), 29),
        (date(2000, 2, 29), date(2021, 2, 28), 20),
        (date(2000, 2, 29), date(2021, 3, 1), 21),
        (date(2000, 2, 29), date(2024, 2, 29), 24),
    ],
)
def test_age_counts_whole_years(born, today, age):
    assert profile_service.age_on(born, today) == age


@pytest.mark.parametrize(("timezone", "rejected"), [("UTC", False), ("America/Los_Angeles", True)])
async def test_today_is_taken_in_the_profile_timezone(client, token, monkeypatch, timezone, rejected):
    # 2024-03-01 00:30 UTC is still 2024-02-29 in Los Angeles, a day before this person turns 18.
    monkeypatch.setattr(profile_service, "_now", lambda: datetime(2024, 3, 1, 0, 30, tzinfo=UTC))
    result = await save(client, token, birthDate="2006-03-01", timezone=timezone)
    assert ("errors" in result) is rejected


async def test_goal_and_log_use_the_clock_taken_after_the_lock(client, token, session_factory, monkeypatch):
    now = datetime(2025, 1, 2, 3, 4, 5, tzinfo=UTC)
    monkeypatch.setattr(profile_service, "_now", lambda: now)
    await save(client, token)
    async with session_factory() as session:
        assert (await session.execute(select(UserGoal.calculated_at))).scalar_one() == now
        assert (await session.execute(select(WeightLog.logged_at))).scalar_one() == now


async def test_concurrent_first_saves_both_succeed(client, token, session_factory):
    results = await asyncio.gather(save(client, token), save(client, token, activityLevel="LIGHT"))
    assert all("errors" not in result for result in results)
    assert await count(session_factory, UserProfile) == 1
    assert await count(session_factory, UserGoal) == 2


async def test_a_user_never_sees_another_users_profile(client, token):
    await save(client, token)
    other = await token_for(client, "bea@example.com")
    assert (await gql(client, PROFILE, token=other))["data"] == {"profile": None}
