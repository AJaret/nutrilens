import json

import pytest

from app import seed
from tests.test_auth import code_of, gql, register

FOODS = """query($search: String!, $limit: Int!) { foods(search: $search, limit: $limit) {
  id name servingSize servingUnit calories protein carbs fat } }"""
DEFAULTS = "{ foods { name } }"


def rows(*names):
    return [
        {"fdc_id": str(1000 + i), "name": n, "calories": "10", "protein": "1.5", "carbs": "2", "fat": "0.5"}
        for i, n in enumerate(names)
    ]


@pytest.fixture
async def token(client):
    return (await register(client))["data"]["register"]["tokens"]["accessToken"]


async def search(client, token, text="", limit=20):
    result = await gql(client, FOODS, {"search": text, "limit": limit}, token=token)
    assert "errors" not in result, result
    return [f["name"] for f in result["data"]["foods"]]


async def with_foods(session_factory, *names):
    await seed.seed(session_factory, rows(*names))


async def test_foods_require_authentication(client, session_factory):
    await with_foods(session_factory, "Egg")
    assert code_of(await gql(client, DEFAULTS)) == "UNAUTHENTICATED"
    assert code_of(await gql(client, DEFAULTS, token="nope")) == "UNAUTHENTICATED"


async def test_foods_return_the_serving_and_the_macros_as_floats(client, session_factory, token):
    await with_foods(session_factory, "Egg")
    result = await gql(client, FOODS, {"search": "egg", "limit": 5}, token=token)
    assert result["data"]["foods"] == [
        {
            "id": str(seed.food_id("1000")),
            "name": "Egg",
            "servingSize": 100.0,
            "servingUnit": "g",
            "calories": 10.0,
            "protein": 1.5,
            "carbs": 2.0,
            "fat": 0.5,
        }
    ]


async def test_defaults_are_empty_search_and_twenty_results(client, session_factory, token):
    names = [f"{chr(97 + i)} food" for i in range(25)]
    await with_foods(session_factory, *reversed(names))
    result = await gql(client, DEFAULTS, token=token)
    assert [f["name"] for f in result["data"]["foods"]] == names[:20]


@pytest.mark.parametrize("text", ["", "   ", " \t\n"])
async def test_blank_search_lists_alphabetically(client, session_factory, token, text):
    await with_foods(session_factory, "Cherry", "Apple", "Banana")
    assert await search(client, token, text) == ["Apple", "Banana", "Cherry"]


async def test_search_is_case_insensitive_and_trimmed(client, session_factory, token):
    await with_foods(session_factory, "Egg, boiled", "Rice")
    for text in ("egg", "EGG", "  eGg  "):
        assert await search(client, token, text) == ["Egg, boiled"]


async def test_every_word_must_match_in_any_order(client, session_factory, token):
    await with_foods(session_factory, "Egg, boiled", "Egg, fried", "Boiled rice")
    assert await search(client, token, "boiled egg") == ["Egg, boiled"]
    assert await search(client, token, "egg boiled") == ["Egg, boiled"]
    assert await search(client, token, "boiled") == ["Boiled rice", "Egg, boiled"]
    assert await search(client, token, "egg milk") == []


async def test_commas_in_the_query_are_ignored(client, session_factory, token):
    await with_foods(session_factory, "Egg, boiled", "Egg, fried")
    assert await search(client, token, "eggs, boiled") == ["Egg, boiled"]
    assert await search(client, token, "boiled, egg") == ["Egg, boiled"]
    assert await search(client, token, ",") == ["Egg, boiled", "Egg, fried"]


async def test_matches_anywhere_in_the_name(client, session_factory, token):
    await with_foods(session_factory, "Strawberries, raw")
    assert await search(client, token, "berr") == ["Strawberries, raw"]


@pytest.mark.parametrize("text", ["jalapeño", "JALAPEÑO", "jalapeño", "jalapeno"])
async def test_accents_in_the_query_are_ignored(client, session_factory, token, text):
    await with_foods(session_factory, "Jalapeno pepper, raw", "Pepper, bell")
    assert await search(client, token, text) == ["Jalapeno pepper, raw"]


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("eggs", ["Egg, boiled"]),
        ("tomatoes", ["Tomato, raw"]),
        ("berries", ["Strawberries, raw"]),
        ("peaches", ["Peach, raw"]),
        ("apples", ["Apple, raw"]),
        ("beans", ["Beans, black"]),
        ("raw tomatoes", ["Tomato, raw"]),
    ],
)
async def test_simple_plurals_match_the_singular(client, session_factory, token, text, expected):
    await with_foods(session_factory, "Egg, boiled", "Tomato, raw", "Strawberries, raw", "Peach, raw", "Apple, raw", "Beans, black")
    assert await search(client, token, text) == expected


async def test_words_of_three_letters_or_fewer_are_not_trimmed(client, session_factory, token):
    await with_foods(session_factory, "Gas oven", "Ga cooker")
    assert await search(client, token, "gas") == ["Gas oven"]


async def test_names_starting_with_the_text_come_first_then_alphabetical(client, session_factory, token):
    await with_foods(session_factory, "Wild rice", "Rice, white", "Brown rice", "Rice, brown", "Arroz")
    assert await search(client, token, "rice") == ["Rice, brown", "Rice, white", "Brown rice", "Wild rice"]


async def test_names_starting_with_the_trimmed_form_come_first(client, session_factory, token):
    await with_foods(session_factory, "Duck egg", "Egg, fried", "Egg, boiled")
    assert await search(client, token, "eggs") == ["Egg, boiled", "Egg, fried", "Duck egg"]


@pytest.mark.parametrize(
    ("text", "expected"),
    [("%", ["100% juice"]), ("_", ["a_b"]), ("\\", ["back\\slash"]), ("a_", ["a_b"]), ("%%", []), ("0%", ["100% juice"]), ("\\s", ["back\\slash"])],
)
async def test_wildcard_characters_are_literal(client, session_factory, token, text, expected):
    await with_foods(session_factory, "100% juice", "a_b", "ab", "back\\slash", "Rice")
    assert await search(client, token, text) == expected


async def test_limit_caps_the_results(client, session_factory, token):
    await with_foods(session_factory, "A", "B", "C")
    assert await search(client, token, "", 2) == ["A", "B"]
    assert await search(client, token, "", 1) == ["A"]
    assert len(await search(client, token, "", 50)) == 3


@pytest.mark.parametrize("limit", [0, -1, 51, 1000])
async def test_limit_outside_one_to_fifty_is_rejected(client, token, limit):
    result = await gql(client, FOODS, {"search": "", "limit": limit}, token=token)
    assert code_of(result) == "BAD_USER_INPUT"


async def test_search_length_is_capped_at_one_hundred(client, session_factory, token):
    await with_foods(session_factory, "a" * 100)
    assert await search(client, token, "a" * 100) == ["a" * 100]
    assert code_of(await gql(client, FOODS, {"search": "a" * 101, "limit": 5}, token=token)) == "BAD_USER_INPUT"


async def test_nul_is_rejected(client, token):
    result = await gql(client, FOODS, {"search": "egg\x00", "limit": 5}, token=token)
    assert code_of(result) == "BAD_USER_INPUT"


async def test_lone_surrogate_is_rejected(client, token):
    # ensure_ascii keeps the lone surrogate as the escaped "\ud800"; httpx json= would fail to encode it.
    body = json.dumps({"query": FOODS, "variables": {"search": "egg\ud800", "limit": 5}}, ensure_ascii=True)
    response = await client.post(
        "/graphql", content=body, headers={"content-type": "application/json", "authorization": f"Bearer {token}"}
    )
    assert code_of(response.json()) == "BAD_USER_INPUT"

