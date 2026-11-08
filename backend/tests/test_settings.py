import pytest
from pydantic import ValidationError

from app.core.config import DEFAULT_SECRET_KEY, Settings


SETTING_ENV_VARS = [
    "PROJECT_NAME",
    "POSTGRES_DB",
    "POSTGRES_USER",
    "POSTGRES_PASSWORD",
    "POSTGRES_HOST",
    "POSTGRES_PORT",
    "ENVIRONMENT",
    "SECRET_KEY",
    "ACCESS_TOKEN_EXPIRE_MINUTES",
    "REFRESH_TOKEN_EXPIRE_DAYS",
    "ALGORITHM",
]


@pytest.fixture(autouse=True)
def isolated_env(monkeypatch):
    # Ambient container or shell values must not decide what these tests assert.
    for name in SETTING_ENV_VARS:
        monkeypatch.delenv(name, raising=False)


def build(**values) -> Settings:
    return Settings(_env_file=None, **values)


@pytest.mark.parametrize("environment", ["development", "test", " Development ", "TEST"])
def test_explicit_development_and_test_allow_default_secret(environment):
    assert build(environment=environment, secret_key=DEFAULT_SECRET_KEY)


def test_unset_environment_fails_closed(monkeypatch):
    monkeypatch.delenv("ENVIRONMENT", raising=False)
    with pytest.raises(ValidationError):
        build(secret_key=DEFAULT_SECRET_KEY)
    assert build(secret_key="a" * 32).environment == "production"


@pytest.mark.parametrize("environment", ["production", "Production", "PRODUCTION", "prod", " production ", "staging", ""])
@pytest.mark.parametrize("secret", [DEFAULT_SECRET_KEY, "a" * 31])
def test_any_non_development_environment_rejects_weak_secret(environment, secret):
    with pytest.raises(ValidationError):
        build(environment=environment, secret_key=secret)


def test_production_accepts_strong_secret():
    assert build(environment="production", secret_key="a" * 32).environment == "production"
