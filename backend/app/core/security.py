"""Password hashing and JWT helpers."""
import asyncio
from datetime import datetime, timedelta, timezone
from uuid import UUID

import jwt
from pwdlib import PasswordHash

from app.core.config import settings

ACCESS = "access"
REFRESH = "refresh"

_password_hash = PasswordHash.recommended()
# Verified when the email is unknown so response time does not reveal which emails exist.
DUMMY_HASH = _password_hash.hash("dummy-password-for-timing")


# Argon2 is deliberately slow; run it off the event loop.
async def hash_password(password: str) -> str:
    return await asyncio.to_thread(_password_hash.hash, password)


async def verify_password(password: str, hashed_password: str) -> bool:
    return await asyncio.to_thread(_password_hash.verify, password, hashed_password)


def create_access_token(user_id: UUID) -> str:
    return _create_token(user_id, ACCESS, timedelta(minutes=settings.access_token_expire_minutes))


# shortcut: refresh tokens are stateless JWTs with no revocation or rotation, so a stolen one
# works until it expires; upgrade to stored token ids (jti) before handling real user data.
def create_refresh_token(user_id: UUID) -> str:
    return _create_token(user_id, REFRESH, timedelta(days=settings.refresh_token_expire_days))


def _create_token(user_id: UUID, token_type: str, expires_in: timedelta) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user_id),
        "type": token_type,
        "iat": int(now.timestamp()),
        "exp": int((now + expires_in).timestamp()),
    }
    return jwt.encode(payload, settings.secret_key, algorithm=settings.algorithm)


def decode_token(token: str, expected_type: str) -> UUID:
    """Return the user id, or raise jwt.InvalidTokenError / ValueError for any invalid token."""
    claims = jwt.decode(
        token,
        settings.secret_key,
        algorithms=[settings.algorithm],
        options={"require": ["sub", "type", "iat", "exp"]},
    )
    if claims["type"] != expected_type:
        raise jwt.InvalidTokenError("wrong token type")
    return UUID(claims["sub"])
