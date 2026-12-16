import strawberry
from strawberry.extensions import MaxAliasesLimiter, MaxTokensLimiter, QueryDepthLimiter
from strawberry.types import Info

from app.gql.context import Context
from app.gql.errors import log_unexpected_errors, mask_errors_extension
from app.gql.types import AuthPayload, Food, LoginInput, Profile, RegisterInput, SaveProfileInput, TokenPair, User
from app.models import User as UserModel
from app.services import auth_service, food_service, profile_service

MAX_QUERY_DEPTH = 8
# The depth limiter ignores introspection fields and never bounds width, so aliases
# multiplied through fragments could stall the single-process server.
# The standard introspection query uses no aliases and about 200 tokens.
MAX_ALIASES = 10
MAX_TOKENS = 1500


def _payload(user: UserModel) -> AuthPayload:
    access_token, refresh_token = auth_service.issue_tokens(user)
    return AuthPayload(
        user=User.from_model(user),
        tokens=TokenPair(access_token=access_token, refresh_token=refresh_token),
    )


@strawberry.type
class Query:
    @strawberry.field
    async def me(self, info: Info[Context, None]) -> User:
        user = await auth_service.authenticate(
            info.context.session_factory, info.context.request.headers.get("authorization")
        )
        return User.from_model(user)

    @strawberry.field
    async def profile(self, info: Info[Context, None]) -> Profile | None:
        user = await auth_service.authenticate(
            info.context.session_factory, info.context.request.headers.get("authorization")
        )
        view = await profile_service.get_profile(info.context.session_factory, user.id)
        return None if view is None else Profile.from_view(view)

    @strawberry.field
    async def foods(self, info: Info[Context, None], search: str = "", limit: int = 20) -> list[Food]:
        await auth_service.authenticate(info.context.session_factory, info.context.request.headers.get("authorization"))
        return [Food.from_model(food) for food in await food_service.search_foods(info.context.session_factory, search, limit)]


@strawberry.type
class Mutation:
    @strawberry.mutation
    async def register(self, info: Info[Context, None], input: RegisterInput) -> AuthPayload:
        user = await auth_service.register(info.context.session_factory, input.name, input.email, input.password)
        return _payload(user)

    @strawberry.mutation
    async def login(self, info: Info[Context, None], input: LoginInput) -> AuthPayload:
        user = await auth_service.login(info.context.session_factory, input.email, input.password)
        return _payload(user)

    @strawberry.mutation
    async def save_profile(self, info: Info[Context, None], input: SaveProfileInput) -> Profile:
        user = await auth_service.authenticate(
            info.context.session_factory, info.context.request.headers.get("authorization")
        )
        view = await profile_service.save_profile(info.context.session_factory, user.id, **vars(input))
        return Profile.from_view(view)

    @strawberry.mutation
    async def refresh_token(self, info: Info[Context, None], refresh_token: str) -> TokenPair:
        user = await auth_service.refresh(info.context.session_factory, refresh_token)
        access, refresh = auth_service.issue_tokens(user)
        return TokenPair(access_token=access, refresh_token=refresh)


class Schema(strawberry.Schema):
    def process_errors(self, errors, execution_context=None) -> None:
        log_unexpected_errors(errors)


def build_schema(query: type, mutation: type | None = None) -> strawberry.Schema:
    return Schema(
        query=query,
        mutation=mutation,
        extensions=[
            lambda: QueryDepthLimiter(max_depth=MAX_QUERY_DEPTH),
            lambda: MaxAliasesLimiter(max_alias_count=MAX_ALIASES),
            lambda: MaxTokensLimiter(max_token_count=MAX_TOKENS),
            mask_errors_extension,
        ],
    )


schema = build_schema(Query, Mutation)
