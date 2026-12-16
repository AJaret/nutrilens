from datetime import date, datetime
from decimal import Decimal

import strawberry

from app.models import Food as FoodModel
from app.models import Meal as MealModel
from app.models import MealItem as MealItemModel
from app.models import User as UserModel
from app.models.enums import ActivityLevel, DeficitLevel, GoalType, MealType, Sex
from app.services.profile_service import ProfileView

for _enum in (Sex, ActivityLevel, GoalType, DeficitLevel, MealType):
    strawberry.enum(_enum)


@strawberry.type
class User:
    id: strawberry.ID
    name: str
    email: str
    created_at: datetime
    updated_at: datetime

    @classmethod
    def from_model(cls, user: UserModel) -> "User":
        return cls(
            id=strawberry.ID(str(user.id)),
            name=user.name,
            email=user.email,
            created_at=user.created_at,
            updated_at=user.updated_at,
        )


@strawberry.type
class TokenPair:
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


@strawberry.type
class AuthPayload:
    user: User
    tokens: TokenPair


@strawberry.input
class RegisterInput:
    name: str
    email: str
    password: str


@strawberry.input
class LoginInput:
    email: str
    password: str


@strawberry.input
class SaveProfileInput:
    birth_date: date
    sex: Sex
    height_cm: float
    activity_level: ActivityLevel
    goal_type: GoalType
    timezone: str
    deficit_level: DeficitLevel | None = None
    weight_kg: float | None = None


@strawberry.type
class Goal:
    maintenance_calories: float
    target_calories: float
    target_protein: float
    target_carbs: float
    target_fat: float
    calculated_at: datetime


@strawberry.type
class Profile:
    birth_date: date
    sex: Sex
    height_cm: float
    activity_level: ActivityLevel
    goal_type: GoalType
    deficit_level: DeficitLevel | None
    timezone: str
    weight_kg: float | None
    goal: Goal

    @classmethod
    def from_view(cls, view: ProfileView) -> "Profile":
        profile, goal = view.profile, view.goal
        # Float on the wire is deliberate: Strawberry would send Decimal as a string.
        return cls(
            birth_date=profile.birth_date,
            sex=profile.sex,
            height_cm=float(profile.height_cm),
            activity_level=profile.activity_level,
            goal_type=profile.goal_type,
            deficit_level=profile.deficit_level,
            timezone=profile.timezone,
            weight_kg=None if view.weight_kg is None else float(view.weight_kg),
            goal=Goal(
                maintenance_calories=float(goal.maintenance_calories),
                target_calories=float(goal.target_calories),
                target_protein=float(goal.target_protein),
                target_carbs=float(goal.target_carbs),
                target_fat=float(goal.target_fat),
                calculated_at=goal.calculated_at,
            ),
        )


@strawberry.type
class Food:
    id: strawberry.ID
    name: str
    serving_size: float
    serving_unit: str
    calories: float
    protein: float
    carbs: float
    fat: float

    @classmethod
    def from_model(cls, food: FoodModel) -> "Food":
        # Float on the wire is deliberate, as for Profile.
        return cls(
            id=strawberry.ID(str(food.id)),
            name=food.name,
            serving_size=float(food.serving_size),
            serving_unit=food.serving_unit,
            calories=float(food.calories),
            protein=float(food.protein),
            carbs=float(food.carbs),
            fat=float(food.fat),
        )


@strawberry.input
class MealItemInput:
    food_id: strawberry.ID
    quantity: float


@strawberry.input
class MealInput:
    meal_type: MealType
    consumed_at: datetime
    items: list[MealItemInput]
    notes: str | None = None


@strawberry.type
class MealItem:
    id: strawberry.ID
    food_id: strawberry.ID | None
    food_name: str
    quantity: float
    unit: str
    calories: float
    protein: float
    carbs: float
    fat: float

    @classmethod
    def from_model(cls, item: MealItemModel) -> "MealItem":
        # Float on the wire is deliberate, as for Profile.
        return cls(
            id=strawberry.ID(str(item.id)),
            food_id=None if item.food_id is None else strawberry.ID(str(item.food_id)),
            food_name=item.food_name,
            quantity=float(item.quantity),
            unit=item.unit,
            calories=float(item.calories),
            protein=float(item.protein),
            carbs=float(item.carbs),
            fat=float(item.fat),
        )


@strawberry.type
class Meal:
    id: strawberry.ID
    meal_type: MealType
    consumed_at: datetime
    notes: str | None
    items: list[MealItem]
    calories: float
    protein: float
    carbs: float
    fat: float

    @classmethod
    def from_model(cls, meal: MealModel) -> "Meal":
        items = sorted(meal.items, key=lambda item: (item.food_name, item.id))
        # Totals add the stored Decimals and convert once, so they match the rounded items exactly.
        return cls(
            id=strawberry.ID(str(meal.id)),
            meal_type=meal.meal_type,
            consumed_at=meal.consumed_at,
            notes=meal.notes,
            items=[MealItem.from_model(item) for item in items],
            calories=float(sum((i.calories for i in items), Decimal(0))),
            protein=float(sum((i.protein for i in items), Decimal(0))),
            carbs=float(sum((i.carbs for i in items), Decimal(0))),
            fat=float(sum((i.fat for i in items), Decimal(0))),
        )
