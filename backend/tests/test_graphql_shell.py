import logging
import time

import strawberry
from fastapi import FastAPI
from graphql import GraphQLError, get_introspection_query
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


def fragment_multiplied_introspection(n: int) -> str:
    def level(prefix: str, field: str, child: str) -> str:
        return " ".join(f"{prefix}{i}: {field} {{ ...{child} }}" for i in range(n))

    return (
        "{ __schema { ...S } } "
        f"fragment S on __Schema {{ {level('t', 'types', 'T')} }} "
        f"fragment T on __Type {{ {level('f', 'fields', 'F')} }} "
        f"fragment F on __Field {{ {' '.join(f'y{i}: type {{ name }}' for i in range(n))} }}"
    )


async def test_width_attacks_on_introspection_are_rejected_before_execution(client):
    started = time.monotonic()
    aliased = await gql(client, fragment_multiplied_introspection(16))
    assert "aliases" in aliased["errors"][0]["message"].lower()
    assert "data" not in aliased or aliased["data"] is None

    unaliased = await gql(client, "{ " + "__typename " * 3000 + "}")
    assert "token" in unaliased["errors"][0]["message"].lower()
    assert time.monotonic() - started < 1.5


async def test_standard_introspection_query_still_passes_the_limits(client):
    query = get_introspection_query(
        descriptions=True,
        input_value_deprecation=True,
        specified_by_url=True,
        schema_description=True,
        directive_is_repeatable=True,
    )
    result = await gql(client, query)
    assert "errors" not in result
