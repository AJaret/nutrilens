import pytest
from pydantic import ValidationError

from app.core.config import DEFAULT_SECRET_KEY, Settings


def build(**values) -> Settings:
    return Settings(_env_file=None, **values)


def test_environment_defaults_to_development_and_allows_default_secret():
    settings = build(secret_key=DEFAULT_SECRET_KEY)
    assert settings.environment == "development"


@pytest.mark.parametrize("secret", [DEFAULT_SECRET_KEY, "a" * 31])
def test_production_rejects_weak_secret(secret):
    with pytest.raises(ValidationError):
        build(environment="production", secret_key=secret)


def test_production_accepts_strong_secret():
    assert build(environment="production", secret_key="a" * 32).environment == "production"
