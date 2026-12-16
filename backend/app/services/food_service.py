import unicodedata

from sqlalchemy import case, or_, select

from app.gql.errors import app_error
from app.models import Food
from app.services.auth_service import SessionFactory, reject_unsafe_text

SEARCH_MAX = 100
LIMIT_RANGE = (1, 50)


def _bad_input(message: str):
    return app_error(message, "BAD_USER_INPUT")


def _singular(word: str) -> str:
    if len(word) > 3:
        for ending in ("ies", "es", "s"):
            if word.endswith(ending):
                return word[: -len(ending)]
    return word


def _words(search: str) -> list[str]:
    # Catalog names are plain ASCII, so dropping accents from the query is enough to match them.
    decomposed = unicodedata.normalize("NFKD", search)
    return "".join(c for c in decomposed if not unicodedata.combining(c)).lower().replace(",", " ").split()


async def search_foods(session_factory: SessionFactory, search: str, limit: int) -> list[Food]:
    reject_unsafe_text(search)
    if len(search) > SEARCH_MAX:
        raise _bad_input(f"Search must be at most {SEARCH_MAX} characters")
    if not LIMIT_RANGE[0] <= limit <= LIMIT_RANGE[1]:
        raise _bad_input(f"Limit must be between {LIMIT_RANGE[0]} and {LIMIT_RANGE[1]}")
    words = [_singular(word) for word in _words(search)]
    query = select(Food)
    for word in words:
        query = query.where(Food.name.icontains(word, autoescape=True))
    if words:
        typed = " ".join(_words(search))
        starts = or_(Food.name.istartswith(typed, autoescape=True), Food.name.istartswith(" ".join(words), autoescape=True))
        query = query.order_by(case((starts, 0), else_=1))
    # shortcut: sequential scan with ILIKE, fine for a few hundred rows; add a trigram index when the catalog grows to thousands.
    query = query.order_by(Food.name, Food.id).limit(limit)
    async with session_factory() as session:
        return list((await session.execute(query)).scalars())
