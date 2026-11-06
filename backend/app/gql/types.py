from datetime import datetime

import strawberry

from app.models import User as UserModel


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
