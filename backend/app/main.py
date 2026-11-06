from fastapi import FastAPI
from strawberry.fastapi import GraphQLRouter

from app.core.config import settings
from app.gql.context import get_context
from app.gql.schema import schema

app = FastAPI(
    title=settings.project_name,
    version="0.1.0",
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)
app.include_router(
    GraphQLRouter(schema, context_getter=get_context, graphql_ide="graphiql"),
    prefix="/graphql",
)


@app.get("/")
def read_root() -> dict[str, str]:
    return {"name": settings.project_name, "status": "ok", "docs": "/graphql"}


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}
