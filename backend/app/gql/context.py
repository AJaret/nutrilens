from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker
from strawberry.fastapi import BaseContext

from app.db.session import session_factory


class Context(BaseContext):
    # A factory, not a session: async resolvers run concurrently, so each one
    # opens its own session instead of sharing one across the request.
    def __init__(self, session_factory: async_sessionmaker[AsyncSession]) -> None:
        super().__init__()
        self.session_factory = session_factory


def get_context() -> Context:
    return Context(session_factory=session_factory)
