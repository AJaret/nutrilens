import jwt
from email_validator import EmailNotValidError, validate_email
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from app.core.security import (
    ACCESS,
    DUMMY_HASH,
    REFRESH,
    create_access_token,
    create_refresh_token,
    decode_token,
    hash_password,
    verify_password,
)
from app.gql.errors import app_error
from app.models import User

SessionFactory = async_sessionmaker[AsyncSession]

NAME_MAX = 120
PASSWORD_MIN, PASSWORD_MAX = 8, 128
UNIQUE_VIOLATION = "23505"


def _bad_input(message: str):
    return app_error(message, "BAD_USER_INPUT")


def _unauthenticated():
    return app_error("Authentication required", "UNAUTHENTICATED")


def _reject_unsafe_text(*values: str) -> None:
    # NUL breaks PostgreSQL text and a lone surrogate cannot be encoded as UTF-8; both would surface as 500s.
    for value in values:
        if "\x00" in value:
            raise _bad_input("Text must not contain NUL characters")
        try:
            value.encode("utf-8")
        except UnicodeEncodeError:
            raise _bad_input("Text must be valid Unicode") from None


def _canonical_email(email: str) -> str:
    # One canonical form for both register and login; strip+lower alone misses NFC and IDNA mapping.
    return validate_email(email.strip().lower(), check_deliverability=False).normalized


def _validate_registration(name: str, email: str, password: str) -> tuple[str, str]:
    _reject_unsafe_text(name, email, password)
    name = name.strip()
    if not 1 <= len(name) <= NAME_MAX:
        raise _bad_input(f"Name must be 1 to {NAME_MAX} characters")
    try:
        email = _canonical_email(email)
    except EmailNotValidError:
        raise _bad_input("Email is not valid") from None
    if not PASSWORD_MIN <= len(password) <= PASSWORD_MAX:
        raise _bad_input(f"Password must be {PASSWORD_MIN} to {PASSWORD_MAX} characters")
    return name, email


def issue_tokens(user: User) -> tuple[str, str]:
    return create_access_token(user.id), create_refresh_token(user.id)


async def register(session_factory: SessionFactory, name: str, email: str, password: str) -> User:
    name, email = _validate_registration(name, email, password)
    user = User(name=name, email=email, password_hash=await hash_password(password))
    try:
        async with session_factory() as session, session.begin():
            session.add(user)
    except IntegrityError as error:
        # The unique index decides under concurrent registrations; a pre-check alone would race.
        if getattr(error.orig, "sqlstate", None) != UNIQUE_VIOLATION:
            raise
        raise app_error("Email is already registered", "EMAIL_TAKEN") from None
    return user


async def login(session_factory: SessionFactory, email: str, password: str) -> User:
    _reject_unsafe_text(email, password)
    invalid = app_error("Invalid email or password", "INVALID_CREDENTIALS")
    if len(password) > PASSWORD_MAX:
        raise invalid
    try:
        canonical = _canonical_email(email)
    except EmailNotValidError:
        canonical = None
    user = None
    if canonical is not None:
        async with session_factory() as session:
            user = (await session.execute(select(User).where(User.email == canonical))).scalar_one_or_none()
    password_ok = await verify_password(password, user.password_hash if user else DUMMY_HASH)
    if user is None or not password_ok:
        raise invalid
    return user


async def _user_from_token(session_factory: SessionFactory, token: str, token_type: str) -> User:
    try:
        user_id = decode_token(token, token_type)
    except (jwt.InvalidTokenError, ValueError):
        raise _unauthenticated() from None
    async with session_factory() as session:
        user = await session.get(User, user_id)
    if user is None:
        raise _unauthenticated()
    return user


async def refresh(session_factory: SessionFactory, refresh_token: str) -> User:
    return await _user_from_token(session_factory, refresh_token, REFRESH)


async def authenticate(session_factory: SessionFactory, authorization: str | None) -> User:
    scheme, _, token = (authorization or "").partition(" ")
    if scheme.lower() != "bearer" or not token:
        raise _unauthenticated()
    return await _user_from_token(session_factory, token.strip(), ACCESS)
