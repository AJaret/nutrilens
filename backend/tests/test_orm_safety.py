import pytest
from sqlalchemy.exc import InvalidRequestError
from sqlalchemy.orm import Session

from app.models import User


async def test_server_generated_updated_at_is_fetched_without_lazy_io(session_factory):
    async with session_factory() as session:
        user = User(name="Ana", email="ana@example.com", password_hash="x")
        session.add(user)
        await session.commit()
        created = user.updated_at

        user.name = "Ana B"
        await session.commit()
        # expire_on_commit=False: a server-side onupdate value must already be loaded
        # (eager_defaults), otherwise this access triggers async lazy IO (MissingGreenlet).
        assert user.updated_at > created


def test_unloaded_relationship_raises(sync_engine):
    with Session(sync_engine) as session:
        session.add(User(name="Ana", email="ana@example.com", password_hash="x"))
        session.commit()
        loaded = session.query(User).one()
        with pytest.raises(InvalidRequestError):
            loaded.meals
