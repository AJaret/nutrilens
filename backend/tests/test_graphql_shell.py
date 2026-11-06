import logging

import strawberry
from fastapi import FastAPI
from graphql import GraphQLError
from httpx import ASGITransport, AsyncClient
from sqlalchemy import text
from strawberry.fastapi import GraphQLRouter
from strawberry.types import Info

from app.gql.context import Context
from app.gql.errors import app_error
from app.gql.schema import build_schema

INTROSPECTION = "{ __schema { types { name fields { name type { name ofType { name ofType { name ofType { name } } } } } } } }"


@strawberry.type
class Node:
    value: str = "x"

    @strawberry.field
    def child(self) -> "Node":
        return Node()


@strawberry.type
class ProbeQuery:
    @strawberry.field
    def node(self) -> Node:
        return Node()

    @strawberry.field
    def boom(self) -> str:
        raise RuntimeError("SELECT secret FROM users -- Traceback (most recent call last)")

    @strawberry.field
    def expected(self) -> str:
        raise app_error("Nope", "BAD_USER_INPUT")

    @strawberry.field
    async def backend_pid(self, info: Info[Context, None]) -> int:
        async with info.context.session_factory() as session:
            await session.execute(text("SELECT pg_sleep(0.2)"))
            return (await session.execute(text("SELECT pg_backend_pid()"))).scalar_one()


async def gql(client: AsyncClient, query: str) -> dict:
    response = await client.post("/graphql", json={"query": query})
    return response.json()


async def test_root_and_health(client):
    root = (await client.get("/")).json()
    assert root["status"] == "ok" and root["docs"] == "/graphql" and root["name"]
    assert (await client.get("/health")).json() == {"status": "ok"}


async def test_fastapi_docs_are_disabled(client):
    for path in ("/docs", "/redoc", "/openapi.json"):
        assert (await client.get(path)).status_code == 404


async def test_graphiql_is_served_and_introspection_passes_depth_limit(client):
    page = await client.get("/graphql", headers={"accept": "text/html"})
    assert page.status_code == 200 and "graphiql" in page.text.lower()
    result = await gql(client, INTROSPECTION)
    assert "errors" not in result


async def test_probe_schema_behaviour(session_factory):
    app = FastAPI()
    app.include_router(
        GraphQLRouter(build_schema(ProbeQuery), context_getter=lambda: Context(session_factory)),
        prefix="/graphql",
    )
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        ok = await gql(client, "{ node { child { value } } }")
        assert ok["data"]["node"]["child"]["value"] == "x"

        too_deep = await gql(client, "{ node " + "{ child " * 9 + "{ value }" + " }" * 10)
        assert "exceeds maximum operation depth" in too_deep["errors"][0]["message"]

        masked = await client.post("/graphql", json={"query": "{ boom }"})
        error = masked.json()["errors"][0]
        assert error["message"] == "Internal server error"
        assert error["extensions"] == {"code": "INTERNAL_SERVER_ERROR"}
        assert "SELECT" not in masked.text and "Traceback" not in masked.text

        expected = (await gql(client, "{ expected }"))["errors"][0]
        assert expected["message"] == "Nope"
        assert expected["extensions"] == {"code": "BAD_USER_INPUT"}

        pids = await gql(client, "{ a: backendPid b: backendPid }")
        assert pids["data"]["a"] != pids["data"]["b"]


def test_app_error_is_a_graphql_error_with_code():
    error = app_error("m", "C")
    assert isinstance(error, GraphQLError) and error.extensions == {"code": "C"}


async def test_unexpected_errors_are_logged_without_query_text(session_factory, caplog):
    app = FastAPI()
    app.include_router(
        GraphQLRouter(build_schema(ProbeQuery), context_getter=lambda: Context(session_factory)),
        prefix="/graphql",
    )
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        with caplog.at_level(logging.ERROR):
            await gql(client, "{ boom }")
            await gql(client, "{ expected }")
    records = [r for r in caplog.records if r.levelno >= logging.ERROR]
    assert [r.getMessage() for r in records] == ["Unexpected resolver error"]
    assert records[0].exc_info and isinstance(records[0].exc_info[1], RuntimeError)
