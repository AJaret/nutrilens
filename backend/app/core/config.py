from functools import lru_cache

from pydantic import model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


DEFAULT_SECRET_KEY = "change-me-in-dev"
MIN_PRODUCTION_SECRET_LENGTH = 32
RELAXED_ENVIRONMENTS = {"development", "test"}


class Settings(BaseSettings):
    project_name: str = "NutriLens API"

    postgres_db: str = "nutrilens"
    postgres_user: str = "nutrilens"
    postgres_password: str = "nutrilens"
    postgres_host: str = "localhost"
    postgres_port: int = 5432

    # Fail closed: only an explicit development or test value may use a weak secret.
    environment: str = "production"
    secret_key: str = DEFAULT_SECRET_KEY
    access_token_expire_minutes: int = 30
    refresh_token_expire_days: int = 7
    algorithm: str = "HS256"

    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", case_sensitive=False)

    @model_validator(mode="after")
    def reject_weak_production_secret(self) -> "Settings":
        if self.environment.strip().lower() not in RELAXED_ENVIRONMENTS and (
            self.secret_key == DEFAULT_SECRET_KEY or len(self.secret_key) < MIN_PRODUCTION_SECRET_LENGTH
        ):
            raise ValueError(
                f"SECRET_KEY must be a non-default value of at least {MIN_PRODUCTION_SECRET_LENGTH} characters outside development and test"
            )
        return self

    @property
    def database_url(self) -> str:
        return (
            f"postgresql+psycopg://{self.postgres_user}:{self.postgres_password}"
            f"@{self.postgres_host}:{self.postgres_port}/{self.postgres_db}"
        )


@lru_cache
def get_settings() -> Settings:
    return Settings()


settings = get_settings()
