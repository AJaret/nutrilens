from pathlib import Path

import pytest
from alembic import command
from alembic.config import Config
from httpx import ASGITransport, AsyncClient
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

from app.core.config import settings

# Safety: tables are truncated between tests, so refuse to run against anything
# that is not a dedicated test database.
if not settings.postgres_db.endswith("_test"):
    pytest.exit(
        f"Refusing to run: POSTGRES_DB={settings.postgres_db!r} does not end with '_test'.",
        returncode=2,
    )

from app.gql.context import Context, get_context  # noqa: E402
from app.main import app  # noqa: E402

BACKEND_DIR = Path(__file__).resolve().parents[1]


def _alembic_config() -> Config:
    config = Config(str(BACKEND_DIR / "alembic.ini"))
    config.set_main_option("script_location", str(BACKEND_DIR / "alembic"))
    return config


@pytest.fixture(scope="session", autouse=True)
def migrated_database():
    url = make_url(settings.database_url)
    admin = create_engine(url.set(database="postgres"), isolation_level="AUTOCOMMIT")
    with admin.connect() as conn:
        exists = conn.execute(
            text("SELECT 1 FROM pg_database WHERE datname = :name"), {"name": url.database}
        ).scalar()
        if not exists:
            conn.execute(text(f'CREATE DATABASE "{url.database}"'))
    admin.dispose()
    command.upgrade(_alembic_config(), "head")


@pytest.fixture(scope="session")
def alembic_config() -> Config:
    return _alembic_config()


@pytest.fixture(scope="session")
def sync_engine():
    engine = create_engine(settings.database_url)
    yield engine
    engine.dispose()


def _truncate_all(sync_engine) -> None:
    with sync_engine.begin() as conn:
        tables = conn.execute(
            text(
                "SELECT quote_ident(tablename) FROM pg_tables "
                "WHERE schemaname = 'public' AND tablename <> 'alembic_version'"
            )
        ).scalars().all()
        if tables:
            conn.execute(text(f"TRUNCATE {', '.join(tables)} RESTART IDENTITY CASCADE"))


@pytest.fixture(autouse=True)
def clean_tables(migrated_database, sync_engine):
    # Truncate on setup too: a crashed earlier run skips its teardown and would leak rows.
    _truncate_all(sync_engine)
    yield
    _truncate_all(sync_engine)


@pytest.fixture
async def session_factory():
    # NullPool: each test runs in its own event loop, and pooled async
    # connections stay bound to the loop that opened them.
    engine = create_async_engine(settings.database_url, poolclass=NullPool)
    yield async_sessionmaker(engine, expire_on_commit=False)
    await engine.dispose()


@pytest.fixture
async def client(session_factory):
    app.dependency_overrides[get_context] = lambda: Context(session_factory=session_factory)
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as http:
        yield http
    app.dependency_overrides.clear()
