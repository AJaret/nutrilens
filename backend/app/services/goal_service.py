from decimal import Decimal, ROUND_HALF_UP
from typing import Optional

from app.models.enums import ActivityLevel, DeficitLevel, GoalType, Sex

ACTIVITY_MULTIPLIERS = {
    ActivityLevel.SEDENTARY: Decimal("1.20"),
    ActivityLevel.LIGHT: Decimal("1.375"),
    ActivityLevel.MODERATE: Decimal("1.55"),
    ActivityLevel.ACTIVE: Decimal("1.725"),
    ActivityLevel.VERY_ACTIVE: Decimal("1.90"),
}

PROTEIN_MULTIPLIERS = {
    GoalType.LOSE_FAT: Decimal("2.00"),
    GoalType.MAINTAIN: Decimal("1.80"),
    GoalType.GAIN_MASS: Decimal("1.80"),
}

FAT_MULTIPLIER = Decimal("0.80")
MAX_PROTEIN_CALORIE_SHARE = Decimal("0.35")
MAX_FAT_CALORIE_SHARE = Decimal("0.30")

MIN_AGE = 18
MIN_BMI_FOR_FAT_LOSS = Decimal("18.5")
# shortcut: one floor for both sexes; a sex-specific floor (often cited as 1500 kcal for men) is unverified, check before changing.
MIN_FAT_LOSS_CALORIES = Decimal("1200")

DEFICIT_ADJUSTMENTS = {
    DeficitLevel.LIGHT: Decimal("300"),
    DeficitLevel.MEDIUM: Decimal("500"),
    DeficitLevel.AGGRESSIVE: Decimal("700"),
}

SURPLUS_BY_GOAL = {
    GoalType.GAIN_MASS: Decimal("250"),
}


def calculate_targets(*, sex: Sex, age: int, height_cm: Decimal, weight_kg: Decimal, activity_level: ActivityLevel, goal_type: GoalType, deficit_level: Optional[DeficitLevel] = None) -> dict[str, Decimal]:
    if age < MIN_AGE:
        raise ValueError(f"Targets are only calculated for adults (minimum age {MIN_AGE}).")
    if height_cm <= 0 or weight_kg <= 0:
        raise ValueError("Height and weight must be positive.")
    if goal_type == GoalType.LOSE_FAT:
        bmi = weight_kg / (height_cm / Decimal("100")) ** 2
        if bmi < MIN_BMI_FOR_FAT_LOSS:
            raise ValueError(f"A fat loss goal is not allowed below a BMI of {MIN_BMI_FOR_FAT_LOSS}.")
    maintenance_calories = calculate_maintenance_calories(
        sex=sex,
        age=age,
        height_cm=height_cm,
        weight_kg=weight_kg,
        activity_level=activity_level,
    )
    if maintenance_calories <= 0:
        raise ValueError("These measurements do not produce a positive maintenance value.")
    target_calories = adjust_calories(
        maintenance_calories=maintenance_calories,
        goal_type=goal_type,
        deficit_level=deficit_level,
    )
    target_protein = quantize(min(weight_kg * PROTEIN_MULTIPLIERS[goal_type], MAX_PROTEIN_CALORIE_SHARE * target_calories / Decimal("4")))
    target_fat = quantize(min(weight_kg * FAT_MULTIPLIER, MAX_FAT_CALORIE_SHARE * target_calories / Decimal("9")))
    protein_calories = target_protein * Decimal("4")
    fat_calories = target_fat * Decimal("9")
    remaining_calories = target_calories - protein_calories - fat_calories
    target_carbs = quantize(remaining_calories / Decimal("4"))

    return {
        "maintenance_calories": maintenance_calories,
        "target_calories": target_calories,
        "target_protein": target_protein,
        "target_carbs": target_carbs,
        "target_fat": target_fat,
    }


def calculate_maintenance_calories(*, sex: Sex, age: int, height_cm: Decimal, weight_kg: Decimal, activity_level: ActivityLevel) -> Decimal:
    if sex == Sex.MALE:
        bmr = Decimal("10") * weight_kg + Decimal("6.25") * height_cm - Decimal("5") * Decimal(age) + Decimal("5")
    else:
        bmr = Decimal("10") * weight_kg + Decimal("6.25") * height_cm - Decimal("5") * Decimal(age) - Decimal("161")

    return quantize(bmr * ACTIVITY_MULTIPLIERS[activity_level])


def adjust_calories(*, maintenance_calories: Decimal, goal_type: GoalType, deficit_level: Optional[DeficitLevel] = None) -> Decimal:
    if goal_type == GoalType.LOSE_FAT:
        if deficit_level is None:
            raise ValueError("deficit_level is required for a fat loss goal.")
        floored = max(maintenance_calories - DEFICIT_ADJUSTMENTS[deficit_level], MIN_FAT_LOSS_CALORIES)
        return quantize(min(maintenance_calories, floored))
    if goal_type == GoalType.GAIN_MASS:
        return quantize(maintenance_calories + SURPLUS_BY_GOAL[goal_type])
    return quantize(maintenance_calories)


def quantize(value: Decimal) -> Decimal:
    return value.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
