import asyncio
import json
import logging
import time
import uuid

import jwt
import pytest
from sqlalchemy import delete, select

from app.core import security
from app.core.config import settings
from app.models import User

REGISTER = """mutation($input: RegisterInput!) {
  register(input: $input) {
    user { id name email createdAt updatedAt }
    tokens { accessToken refreshToken tokenType }
  }
}"""
LOGIN = """mutation($input: LoginInput!) {
  login(input: $input) { user { id email } tokens { accessToken refreshToken tokenType } }
}"""
REFRESH = "mutation($t: String!) { refreshToken(refreshToken: $t) { accessToken refreshToken tokenType } }"
ME = "{ me { id name email createdAt updatedAt } }"

VALID = {"name": "Ana", "email": "ana@example.com", "password": "correct horse"}


async def gql(client, query, variables=None, token=None):
    headers = {"authorization": f"Bearer {token}"} if token else {}
    response = await client.post("/graphql", json={"query": query, "variables": variables}, headers=headers)
    return response.json()


def code_of(result):
    return result["errors"][0]["extensions"]["code"]


async def register(client, **overrides):
    return await gql(client, REGISTER, {"input": {**VALID, **overrides}})


def make_token(sub=None, type_="access", expires_in=300, key=None, algorithm=None, drop=()):
    now = int(time.time())
    claims = {"sub": sub or str(uuid.uuid4()), "type": type_, "iat": now, "exp": now + expires_in}
    for name in drop:
        claims.pop(name)
    return jwt.encode(claims, key or settings.secret_key, algorithm=algorithm or settings.algorithm)


async def delete_all_users(session_factory):
    async with session_factory() as session, session.begin():
        await session.execute(delete(User))


async def test_register_returns_normalized_user_and_tokens(client, session_factory):
    result = await register(client, name="  Ana  ", email="  Ana@Example.COM ")
    payload = result["data"]["register"]
    assert payload["user"]["name"] == "Ana"
    assert payload["user"]["email"] == "ana@example.com"
    assert payload["user"]["createdAt"] and payload["user"]["updatedAt"]
    assert payload["tokens"]["tokenType"] == "bearer"
    async with session_factory() as session:
        stored = (await session.execute(select(User))).scalar_one()
    assert stored.password_hash.startswith("$argon2")
    me = await gql(client, ME, token=payload["tokens"]["accessToken"])
    assert me["data"]["me"]["id"] == payload["user"]["id"]


@pytest.mark.parametrize(
    "overrides",
    [
        {"name": ""},
        {"name": "   "},
        {"name": "x" * 121},
        {"email": "not-an-email"},
        {"email": ""},
        {"password": "short77"},
        {"password": "p" * 129},
    ],
)
async def test_register_rejects_invalid_input(client, overrides):
    result = await register(client, **overrides)
    assert code_of(result) == "BAD_USER_INPUT"


async def test_register_accepts_boundary_lengths(client):
    assert "errors" not in await register(client, name="x" * 120, password="p" * 8)
    assert "errors" not in await register(client, email="two@example.com", password="p" * 128)


async def test_duplicate_email_including_case_variants(client):
    assert "errors" not in await register(client)
    for email in ("ana@example.com", " ANA@example.com "):
        assert code_of(await register(client, email=email)) == "EMAIL_TAKEN"


async def test_concurrent_duplicate_registration_yields_one_account(client, session_factory):
    results = await asyncio.gather(
        *(register(client, email="Race@example.com" if i % 2 else "RACE@example.com") for i in range(6))
    )
    wins = [r for r in results if "errors" not in r]
    assert len(wins) == 1
    assert all(code_of(r) == "EMAIL_TAKEN" for r in results if "errors" in r)
    async with session_factory() as session:
        assert len((await session.execute(select(User))).scalars().all()) == 1


async def test_login_normalizes_email_and_issues_tokens(client):
    await register(client)
    result = await gql(client, LOGIN, {"input": {"email": " ANA@example.com", "password": VALID["password"]}})
    assert result["data"]["login"]["user"]["email"] == "ana@example.com"
    assert result["data"]["login"]["tokens"]["tokenType"] == "bearer"


async def test_login_failures_are_indistinguishable(client):
    await register(client)
    wrong = await gql(client, LOGIN, {"input": {"email": VALID["email"], "password": "wrong password"}})
    unknown = await gql(client, LOGIN, {"input": {"email": "nobody@example.com", "password": "wrong password"}})
    assert code_of(wrong) == code_of(unknown) == "INVALID_CREDENTIALS"
    assert wrong["errors"][0]["message"] == unknown["errors"][0]["message"]


async def test_unknown_email_still_verifies_against_dummy_hash(client, monkeypatch):
    seen = []
    real_verify = security.verify_password

    async def spy(password, hashed):
        seen.append(hashed)
        return await real_verify(password, hashed)

    monkeypatch.setattr("app.services.auth_service.verify_password", spy)
    await gql(client, LOGIN, {"input": {"email": "nobody@example.com", "password": "whatever123"}})
    assert seen == [security.DUMMY_HASH]


async def test_password_hashing_runs_in_a_thread(monkeypatch):
    calls = []
    real = asyncio.to_thread

    async def spy(func, *args, **kwargs):
        calls.append(func)
        return await real(func, *args, **kwargs)

    monkeypatch.setattr(asyncio, "to_thread", spy)
    hashed = await security.hash_password("a password")
    assert await security.verify_password("a password", hashed)
    assert len(calls) == 2


async def test_me_requires_authentication(client):
    result = await gql(client, ME)
    assert code_of(result) == "UNAUTHENTICATED"
    response = await client.post("/graphql", json={"query": ME}, headers={"authorization": "Basic abc"})
    assert code_of(response.json()) == "UNAUTHENTICATED"


def bad_tokens(type_="access", sub=None):
    # Every variant except "random user" and "non-uuid sub" carries a real user's id, so only
    # token verification can reject it; a random sub would be rejected by the user lookup anyway.
    return {
        "expired": make_token(sub=sub, type_=type_, expires_in=-10),
        "malformed": "not.a.jwt",
        "wrong signature": make_token(sub=sub, type_=type_, key="x" * 40),
        "other algorithm": make_token(sub=sub, type_=type_, algorithm="HS512"),
        "non-uuid sub": make_token(type_=type_, sub="not-a-uuid"),
        "missing exp": make_token(sub=sub, type_=type_, drop=("exp",)),
        "missing type": make_token(sub=sub, drop=("type",)),
        "random user": make_token(type_=type_),
    }


async def registered_user_id(client):
    return (await register(client))["data"]["register"]["user"]["id"]


@pytest.mark.parametrize("name", list(bad_tokens()))
async def test_me_rejects_bad_tokens(client, name):
    user_id = await registered_user_id(client)
    # Positive control: the same sub is accepted with a valid token.
    assert "errors" not in await gql(client, ME, token=make_token(sub=user_id))
    assert code_of(await gql(client, ME, token=bad_tokens("access", user_id)[name])) == "UNAUTHENTICATED"


async def test_me_rejects_refresh_token_used_as_access(client):
    tokens = (await register(client))["data"]["register"]["tokens"]
    assert code_of(await gql(client, ME, token=tokens["refreshToken"])) == "UNAUTHENTICATED"


async def test_refresh_returns_usable_pair(client):
    tokens = (await register(client))["data"]["register"]["tokens"]
    refreshed = (await gql(client, REFRESH, {"t": tokens["refreshToken"]}))["data"]["refreshToken"]
    assert refreshed["tokenType"] == "bearer"
    assert "errors" not in await gql(client, ME, token=refreshed["accessToken"])


async def test_refresh_rejects_access_token_used_as_refresh(client):
    tokens = (await register(client))["data"]["register"]["tokens"]
    assert code_of(await gql(client, REFRESH, {"t": tokens["accessToken"]})) == "UNAUTHENTICATED"


@pytest.mark.parametrize("name", list(bad_tokens()))
async def test_refresh_rejects_bad_tokens(client, name):
    user_id = await registered_user_id(client)
    assert "errors" not in await gql(client, REFRESH, {"t": make_token(sub=user_id, type_="refresh")})
    token = bad_tokens("refresh", user_id)[name]
    assert code_of(await gql(client, REFRESH, {"t": token})) == "UNAUTHENTICATED"


async def test_tokens_of_deleted_user_are_rejected(client, session_factory):
    tokens = (await register(client))["data"]["register"]["tokens"]
    await delete_all_users(session_factory)
    assert code_of(await gql(client, ME, token=tokens["accessToken"])) == "UNAUTHENTICATED"
    assert code_of(await gql(client, REFRESH, {"t": tokens["refreshToken"]})) == "UNAUTHENTICATED"


async def test_schema_never_exposes_password_hash(client):
    result = await gql(client, '{ __type(name: "User") { fields { name } } }')
    names = {f["name"] for f in result["data"]["__type"]["fields"]}
    assert names == {"id", "name", "email", "createdAt", "updatedAt"}


async def test_failed_requests_never_log_passwords(client, caplog):
    secret = "PLAINTEXT-pw-123"
    inline = f'mutation {{ login(input: {{email: "nobody@example.com", password: "{secret}"}}) {{ user {{ id }} }} }}'
    inline_register = (
        f'mutation {{ register(input: {{name: "Ana", email: "bad", password: "{secret}"}}) {{ user {{ id }} }} }}'
    )
    missing_field = {"input": {"password": secret}}
    with caplog.at_level(logging.DEBUG):
        assert code_of(await gql(client, inline)) == "INVALID_CREDENTIALS"
        assert code_of(await gql(client, inline_register)) == "BAD_USER_INPUT"
        assert "errors" in await gql(client, LOGIN, missing_field)
    assert secret not in caplog.text


@pytest.mark.parametrize(
    "email",
    ["ana@exａmple.com", "ana@例。com", "josé@example.com"],
    ids=["fullwidth", "ideographic full stop", "NFD"],
)
async def test_login_matches_the_email_exactly_as_registered(client, email):
    assert "errors" not in await register(client, email=email)
    result = await gql(client, LOGIN, {"input": {"email": email, "password": VALID["password"]}})
    assert "errors" not in result


async def test_login_with_an_invalid_email_is_an_ordinary_failure(client, monkeypatch):
    seen = []
    real_verify = security.verify_password

    async def spy(password, hashed):
        seen.append(hashed)
        return await real_verify(password, hashed)

    monkeypatch.setattr("app.services.auth_service.verify_password", spy)
    result = await gql(client, LOGIN, {"input": {"email": "not-an-email", "password": "whatever123"}})
    assert code_of(result) == "INVALID_CREDENTIALS"
    assert seen == [security.DUMMY_HASH]


async def raw_gql(client, query, variables):
    # ensure_ascii keeps a lone surrogate as the escaped form "\ud800"; httpx json= would fail to encode it.
    body = json.dumps({"query": query, "variables": variables}, ensure_ascii=True)
    response = await client.post("/graphql", content=body, headers={"content-type": "application/json"})
    return response.json()


UNSAFE_CHARS = ["\x00", "\ud800"]


@pytest.mark.parametrize("bad", UNSAFE_CHARS)
@pytest.mark.parametrize("field", ["name", "email", "password"])
async def test_register_rejects_nul_and_lone_surrogate(client, field, bad):
    values = {**VALID, field: VALID[field] + bad + "x" * 8}
    result = await raw_gql(client, REGISTER, {"input": values})
    assert code_of(result) == "BAD_USER_INPUT"
    # The message proves the text guard fired, not email validation.
    assert result["errors"][0]["message"].startswith("Text must")


@pytest.mark.parametrize("bad", UNSAFE_CHARS)
@pytest.mark.parametrize("field", ["email", "password"])
async def test_login_rejects_nul_and_lone_surrogate(client, field, bad):
    values = {"email": VALID["email"], "password": VALID["password"]}
    values[field] = values[field] + bad
    result = await raw_gql(client, LOGIN, {"input": values})
    assert code_of(result) == "BAD_USER_INPUT"
    # The message proves the text guard fired, not email validation.
    assert result["errors"][0]["message"].startswith("Text must")
