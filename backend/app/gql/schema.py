import strawberry
from strawberry.extensions import QueryDepthLimiter

from app.gql.errors import mask_errors_extension

MAX_QUERY_DEPTH = 8


@strawberry.type
class Query:
    @strawberry.field
    def ping(self) -> str:
        return "pong"


def build_schema(query: type, mutation: type | None = None) -> strawberry.Schema:
    return strawberry.Schema(
        query=query,
        mutation=mutation,
        extensions=[lambda: QueryDepthLimiter(max_depth=MAX_QUERY_DEPTH), mask_errors_extension],
    )


schema = build_schema(Query)
