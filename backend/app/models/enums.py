from enum import Enum as PyEnum, StrEnum

from sqlalchemy import Enum


class Sex(StrEnum):
    MALE = "male"
    FEMALE = "female"


class ActivityLevel(StrEnum):
    SEDENTARY = "sedentary"
    LIGHT = "light"
    MODERATE = "moderate"
    ACTIVE = "active"
    VERY_ACTIVE = "very_active"


class GoalType(StrEnum):
    LOSE_FAT = "lose_fat"
    MAINTAIN = "maintain"
    GAIN_MASS = "gain_mass"


class DeficitLevel(StrEnum):
    LIGHT = "light"
    MEDIUM = "medium"
    AGGRESSIVE = "aggressive"


class MealType(StrEnum):
    BREAKFAST = "breakfast"
    LUNCH = "lunch"
    DINNER = "dinner"
    SNACK = "snack"


def pg_enum(enum_cls: type[PyEnum], name: str) -> Enum:
    # Persist member values (lowercase, as in the PG enum), not member names.
    return Enum(enum_cls, name=name, values_callable=lambda cls: [member.value for member in cls])
