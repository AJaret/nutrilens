from decimal import Decimal
from itertools import product

import pytest

from app.models.enums import ActivityLevel, DeficitLevel, GoalType, Sex
from app.services.goal_service import calculate_targets

D = Decimal


def targets(**overrides):
    params = dict(
        sex=Sex.MALE,
        age=30,
        height_cm=D("180"),
        weight_kg=D("80"),
        activity_level=ActivityLevel.SEDENTARY,
        goal_type=GoalType.MAINTAIN,
        deficit_level=None,
    )
    params.update(overrides)
    return calculate_targets(**params)


def test_mifflin_st_jeor_male_known_value():
    # BMR = 10*80 + 6.25*180 - 5*30 + 5 = 800 + 1125 - 150 + 5 = 1780; * 1.20 = 2136.00
    assert targets()["maintenance_calories"] == D("2136.00")


def test_mifflin_st_jeor_female_known_value():
    # BMR = 10*60 + 6.25*165 - 5*25 - 161 = 600 + 1031.25 - 125 - 161 = 1345.25
    # * 1.375 = 1849.71875 -> 1849.72
    result = targets(
        sex=Sex.FEMALE,
        age=25,
        height_cm=D("165"),
        weight_kg=D("60"),
        activity_level=ActivityLevel.LIGHT,
    )
    assert result["maintenance_calories"] == D("1849.72")


def test_heavy_user_on_deficit_macros_fit_in_target():
    # Maintenance = (1000 + 1031.25 - 225 - 161) * 1.2 = 1974.30; target = 1474.30.
    # Uncapped protein (200 g) + fat (80 g) = 800 + 720 = 1520 kcal > 1474.30.
    result = targets(
        sex=Sex.FEMALE,
        age=45,
        height_cm=D("165"),
        weight_kg=D("100"),
        goal_type=GoalType.LOSE_FAT,
        deficit_level=DeficitLevel.MEDIUM,
    )
    assert result["target_calories"] == D("1474.30")
    assert result["target_protein"] <= D("0.35") * result["target_calories"] / 4
    assert result["target_fat"] <= D("0.30") * result["target_calories"] / 9
    kcal = result["target_protein"] * 4 + result["target_fat"] * 9 + result["target_carbs"] * 4
    assert abs(kcal - result["target_calories"]) <= D("0.05")


def bmi(height_cm, weight_kg):
    return weight_kg / (height_cm / 100) ** 2


def test_invariants_over_input_grid():
    cases = product(
        Sex,
        (18, 30, 55, 80),
        (D("150"), D("175"), D("200")),
        (D("50"), D("80"), D("120"), D("180")),
        ActivityLevel,
        GoalType,
        (None, *DeficitLevel),
    )
    checked = 0
    for sex, age, height, weight, activity, goal, deficit in cases:
        if goal == GoalType.LOSE_FAT and (deficit is None or bmi(height, weight) < D("18.5")):
            continue
        r = targets(sex=sex, age=age, height_cm=height, weight_kg=weight, activity_level=activity, goal_type=goal, deficit_level=deficit)
        maintenance, target = r["maintenance_calories"], r["target_calories"]
        if goal == GoalType.LOSE_FAT:
            assert target <= maintenance
            assert target >= D("1200") or target == maintenance
            if maintenance < D("1200"):
                assert target == maintenance
        for key in ("target_protein", "target_carbs", "target_fat"):
            assert r[key] >= 0
        # Half a cent of a gram of slack: the caps are rounded to two decimals.
        assert r["target_protein"] <= D("0.35") * target / 4 + D("0.005")
        assert r["target_fat"] <= D("0.30") * target / 9 + D("0.005")
        kcal = r["target_protein"] * 4 + r["target_fat"] * 9 + r["target_carbs"] * 4
        assert abs(kcal - target) <= D("0.05"), (sex, age, height, weight, activity, goal, deficit)
        checked += 1
    assert checked > 500


def test_age_17_rejected_and_18_accepted():
    with pytest.raises(ValueError, match="18"):
        targets(age=17)
    assert targets(age=18)["target_calories"] > 0


def test_lose_fat_rejected_below_bmi_18_5_but_maintain_accepted():
    # 60 kg at 1.80 m is BMI 18.52; 59.7 kg is 18.43.
    underweight = dict(height_cm=D("180"), weight_kg=D("59.7"))
    with pytest.raises(ValueError, match="BMI"):
        targets(goal_type=GoalType.LOSE_FAT, deficit_level=DeficitLevel.LIGHT, **underweight)
    assert targets(goal_type=GoalType.MAINTAIN, **underweight)["target_calories"] > 0


def test_lose_fat_accepted_at_exactly_bmi_18_5():
    assert bmi(D("180"), D("59.94")) == D("18.5")
    assert targets(goal_type=GoalType.LOSE_FAT, deficit_level=DeficitLevel.LIGHT, weight_kg=D("59.94"))["target_calories"] > 0


@pytest.mark.parametrize(
    "goal, deficit, calories, protein",
    [
        (GoalType.MAINTAIN, None, "2136.00", "144.00"),
        (GoalType.GAIN_MASS, None, "2386.00", "144.00"),
        (GoalType.LOSE_FAT, DeficitLevel.LIGHT, "1836.00", "160.00"),
        (GoalType.LOSE_FAT, DeficitLevel.MEDIUM, "1636.00", "143.15"),
        (GoalType.LOSE_FAT, DeficitLevel.AGGRESSIVE, "1436.00", "125.65"),
    ],
)
def test_goal_adjustments_known_values(goal, deficit, calories, protein):
    result = targets(goal_type=goal, deficit_level=deficit)
    assert (result["target_calories"], result["target_protein"]) == (D(calories), D(protein))


def test_fat_loss_floor_is_1200():
    # Maintenance = (500 + 937.5 - 150 - 161) * 1.2 = 1351.80, so a 700 kcal deficit hits the floor.
    result = targets(
        sex=Sex.FEMALE,
        height_cm=D("150"),
        weight_kg=D("50"),
        goal_type=GoalType.LOSE_FAT,
        deficit_level=DeficitLevel.AGGRESSIVE,
    )
    assert result["target_calories"] == D("1200.00")


@pytest.mark.parametrize("goal, deficit", [(GoalType.MAINTAIN, None), (GoalType.LOSE_FAT, DeficitLevel.LIGHT)])
@pytest.mark.parametrize("field", ["height_cm", "weight_kg"])
@pytest.mark.parametrize("value", ["0", "-5"])
def test_non_positive_measurements_rejected(goal, deficit, field, value):
    with pytest.raises(ValueError, match="positive"):
        targets(goal_type=goal, deficit_level=deficit, **{field: D(value)})


def test_measurements_without_positive_maintenance_rejected():
    with pytest.raises(ValueError, match="maintenance"):
        targets(sex=Sex.FEMALE, age=80, height_cm=D("50"), weight_kg=D("5"))


def test_lose_fat_requires_deficit_level():
    with pytest.raises(ValueError, match="deficit"):
        targets(goal_type=GoalType.LOSE_FAT, deficit_level=None)


def test_deficit_level_ignored_for_maintain_and_gain_mass():
    for goal in (GoalType.MAINTAIN, GoalType.GAIN_MASS):
        assert targets(goal_type=goal, deficit_level=DeficitLevel.AGGRESSIVE) == targets(goal_type=goal, deficit_level=None)
