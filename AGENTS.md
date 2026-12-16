# AGENTS.md

This file is the shared handoff context for any AI agent working in this repository.

## Project Summary

NutriLens is a calorie and nutrition tracking product for a portfolio project.

Phase 1 MVP scope:

- JWT authentication
- user profile
- calorie and macro goal calculation
- manual meal tracking
- basic food catalog
- daily dashboard
- weight and progress history

Primary stack for Phase 1:

- Mobile: Flutter
- Web: Next.js + TypeScript
- Backend: FastAPI + Strawberry GraphQL + SQLAlchemy 2.x + Alembic + JWT
- Database: PostgreSQL
- Infra: Docker Compose

## Current Repository Structure

```txt
backend/
  alembic/
  app/
docs/
mobile/
web/
.env.example
docker-compose.yml
README.md
```

## Architecture Decisions Already Taken

- Start with backend first.
- Build Phase 1 in vertical slices, not by completing all backend work before clients.
- Prioritize Flutter over web in the MVP.
- Keep the web client smaller in Phase 1.
- Use UUID primary keys.
- Store `timezone` in `user_profiles`.
- Persist `maintenance_calories` in `user_goals`.
- Store nutrition snapshots on `meal_items` so historical data does not drift if foods change later.
- Keep nutrition target calculation centralized in the backend.
- Use a small seeded food catalog first.

## Delivery Order

Recommended implementation order:

1. Auth end-to-end
2. Profile and goals end-to-end
3. Foods and meals end-to-end
4. Dashboard end-to-end
5. Weight progress end-to-end

## Backend Status

Auth, profile, goals, the food catalog, and meals are implemented over GraphQL. Dashboard and weight history flows are not.

- FastAPI app in `backend/app/main.py` with Strawberry mounted at `/graphql` (GraphiQL on).
- `backend/app/gql/`: context, error contract, GraphQL types, and schema (`register`, `login`, `refreshToken`, `me`, `profile`, `saveProfile`, `foods`, `meals`, `createMeal`, `updateMeal`, `deleteMeal`).
- `backend/app/services/auth_service.py` and `backend/app/core/security.py`: auth rules, Argon2 hashing (off the event loop), and JWT helpers.
- `backend/app/db/session.py`: async SQLAlchemy engine and session factory.
- SQLAlchemy models for all MVP resources, initial Alembic migration (applied on container start).
- Food catalog: `backend/app/data/foods.csv` (158 foods per 100 g from USDA FoodData Central, SR Legacy, public domain CC0). `python -m app.seed` upserts it by stable `uuid5(fdc_id)` ids; it runs after the migration on every start, never deletes rows, and only touches `updated_at` when a value changed. Search is in `services/food_service.py`.
- Meals: `services/meal_service.py` (create, update, delete, and the day listing); `MealType` is a GraphQL enum.
- Goal formulas in `backend/app/services/goal_service.py`; `profile_service.py` saves the profile, the weight log, and a new goal in one transaction.

Current endpoint behavior:

- `GET /` returns name, status, and `docs: "/graphql"`
- `GET /health` returns `{"status": "ok"}`
- `/graphql` exposes `register`, `login`, `refreshToken`, and `saveProfile` mutations and the `me`, `profile`, and `foods(search: "", limit: 20)` queries (Bearer access token for `me`, `profile`, `foods`, and `saveProfile`)
- `foods` returns up to `limit` (1 to 50) catalog foods per 100 g: every search word must appear in the name, in any order, case and accents ignored, simple English plurals match the singular; names starting with the text come first
- `meals(date)` (no date means today in the profile timezone), `createMeal(input, id)`, `updateMeal(id, input)`, and `deleteMeal(id)` need the Bearer access token. The client sends food ids and quantities only; the server computes each item as `food value * quantity / serving_size`, rounded to 2 decimals, and a meal total is the sum of its stored items. Repeating a `createMeal` id the user already has updates that meal, so clients can retry safely. `MealInput` is `{ mealType, consumedAt, items: [{ foodId, quantity }], notes }` for both create and update.
- A meal has 1 to 30 items, quantity 0.1 to 5000, notes up to 500 characters (trimmed, blank becomes null), and `consumedAt` with a UTC offset from 2000-01-01 to 24 hours ahead. `updateMeal` replaces the whole meal: an item with the same food and quantity as a stored one keeps its row, so editing notes or time never changes past nutrition.
- `meals(date)` returns the meals between local midnights of that date in the profile timezone (a clock-change day is 23 or 25 hours), ordered by `consumedAt`; without a profile it is `BAD_USER_INPUT`. A missing, malformed, or foreign meal id gives the same `NOT_FOUND`.
- `profile` is null until the first `saveProfile`; enums use member names on the wire (`LOSE_FAT`)
- FastAPI `/docs`, `/redoc`, `/openapi.json` are disabled

Conventions:

- Expected errors are `GraphQLError` with `extensions.code` (see `app/gql/errors.py`); anything else is masked as `INTERNAL_SERVER_ERROR`.
- Query cost is limited by depth (8), aliases (10), and tokens (1500); the depth limiter alone ignores introspection fields and width.
- Error codes: `BAD_USER_INPUT`, `EMAIL_TAKEN`, `INVALID_CREDENTIALS`, `NOT_FOUND`, `UNAUTHENTICATED`.
- Refresh tokens are stateless with no revocation (documented shortcut in `core/security.py`).
- The app refuses to start with the default or a short (under 32 characters) `SECRET_KEY` unless `ENVIRONMENT` is explicitly `development` or `test` (case-insensitive); an unset `ENVIRONMENT` counts as production. Compose sets `development` by default.
- Each resolver opens its own session from `info.context.session_factory`; never share one `AsyncSession` across a request.

## Database Models Present

- `users`
- `user_profiles`
- `user_goals`
- `foods`
- `meals`
- `meal_items`
- `weight_logs`

## Mobile Architecture

`mobile/lib/core/` holds what features share (API client, tokens, theme). Each feature lives in `mobile/lib/features/<name>/`:

- `domain/`: plain models and the repository interface. No Flutter or GraphQL.
- `data/`: the repository implementation over `ApiClient`.
- `presentation/`: cubits (`flutter_bloc`) and screens. Screens never call the API directly.

Use a Cubit by default, and a Bloc only when events need handling such as debounce (food search is the one Bloc). Keep `setState` for state only one widget cares about. Do not add use-case classes, duplicate models, or another HTTP library (`graphql_flutter` already brings one). `core` never imports a feature. Check `isClosed` before emitting after an await in screen-scoped cubits.

## Mobile Design

New screens use `mobile/lib/core/ui/theme.dart` (colours, component styles) and `mobile/lib/core/ui/juice.dart` (waves, drawings). One full colour per screen, Sora font, light theme only, and no invented data. `mobile/test/design_test.dart` checks small screens, contrast, and tap targets: add each new screen to it.

## Key Files To Read First

- `README.md`
- `odd/tasks/nutrilens-mvp.md` (plan and checklist)
- `docs/roadmap.md`
- `docker-compose.yml`
- `backend/app/main.py`
- `backend/app/gql/`
- `backend/app/services/auth_service.py`
- `backend/app/core/security.py`
- `backend/app/models/`
- `backend/app/services/goal_service.py`
- `backend/alembic/versions/20260418_0001_initial_schema.py`
- `backend/tests/conftest.py`

## Commands Useful For Continuing

From repo root (prefix with `POSTGRES_PORT=55432 API_PORT=18000` and `-p nutrilens-dev` when the default ports are busy; the container runs as non-root, hence `python -m pytest`):

- `docker compose up --build` (API migrates and seeds the catalog itself on start)
- `docker compose exec api python -m app.seed` re-runs the seed by hand
- `docker compose up -d db`, then `docker compose run --rm -e POSTGRES_DB=nutrilens_test api sh -c "pip install -q -r requirements-dev.txt && python -m pytest -q"`
- `docker compose down -v` to leave no containers or volumes behind

Tests abort unless `POSTGRES_DB` ends with `_test`.

## Known Gaps

- No refresh token revocation; no rate limiting on login
- Test suite covers migrations, enum persistence, the GraphQL shell, auth, profile and goals, settings, the food catalog, seeding, food search, and meals
- Flutter app covers auth, onboarding, and today's meals (list, add, delete); the saved profile cannot be edited yet; a meal cannot be edited and its day and time cannot be chosen; not yet built or run on iOS
- No Next.js app scaffold yet

## Next Recommended Work

Follow `odd/tasks/nutrilens-mvp.md`. Next: daily summary (T4.1).

## Working Rules For Future Agents

- Do not expand scope beyond Phase 1 MVP unless the user asks.
- Prefer the smallest correct change.
- Keep backend logic centralized and consistent.
- Do not remove or overwrite user changes you did not make.
- Track progress in Engram (project `nutrilens`), not in this file.
- Keep the stack and architecture sections here accurate when they change.
