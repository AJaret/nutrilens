# NutriLens

NutriLens is a calorie and nutrition tracking platform with a FastAPI backend, a Flutter mobile app, and a lightweight Next.js web client.

## MVP Focus

Phase 1 is intentionally centered on a usable product, not an oversized first release.

- JWT authentication
- User profile and calorie goal calculation
- Seeded food catalog (about 150 common foods, USDA FoodData Central, SR Legacy, public domain CC0)
- Manual meal tracking
- Daily dashboard
- Weight and progress history

## Recommended Delivery Order

Build the MVP in vertical slices instead of finishing an entire layer first.

1. Authentication end-to-end
2. Profile and goal calculation end-to-end
3. Foods and meals end-to-end
4. Daily dashboard end-to-end
5. Weight progress end-to-end

## Repository Structure

```txt
backend/
  app/
  alembic/
  Dockerfile
  requirements.txt
docs/
mobile/
web/
docker-compose.yml
```

## Quick Start

1. Optionally copy `.env.example` to `.env`; every variable has a working default.
2. Run `docker compose up --build`. The API applies migrations and seeds the food catalog on start (`python -m app.seed` does the same by hand and is safe to repeat).
3. Open `http://localhost:8000/graphql` for GraphiQL; `GET /health` returns the liveness status.

Use the isolated form (`-p nutrilens-dev` plus port overrides) only when 8000 or 5432 are taken or other projects run on this machine; otherwise plain `docker compose` works. The Postgres port is published on 127.0.0.1 only, the API port on all interfaces.

```bash
POSTGRES_PORT=55432 API_PORT=18000 docker compose -p nutrilens-dev up --build
```

The initial migration was rewritten in November 2026. A local database created before that keeps the old schema: run `docker compose down -v` once to recreate it (this deletes its data).

## Tests

CI: `.github/workflows/backend-ci.yml` runs the backend suite on every push and pull request (tests only, no deployment).

Tests run against a dedicated `nutrilens_test` database, which the test setup creates, migrates, and truncates between tests. The run aborts if `POSTGRES_DB` does not end with `_test`.

```bash
docker compose up -d db   # isolated: POSTGRES_PORT=55432 API_PORT=18000 docker compose -p nutrilens-dev up -d db
docker compose run --rm -e POSTGRES_DB=nutrilens_test api sh -c "pip install -q -r requirements-dev.txt && python -m pytest -q"   # same prefix when isolated
```

With the isolated form, put the same `POSTGRES_PORT=55432 API_PORT=18000` prefix and `-p nutrilens-dev` on both commands, and stop with `POSTGRES_PORT=55432 API_PORT=18000 docker compose -p nutrilens-dev down -v` (plain `docker compose down -v` otherwise). The container runs as a non-root user, so dev dependencies install into the user site, hence `python -m pytest`.

## Not Medical Advice

Calorie and macro targets are estimates from the Mifflin-St Jeor equation and fixed rules, not medical advice. Consult a professional before making major diet changes.

## Backend Today

- FastAPI + Strawberry GraphQL at `/graphql` (GraphiQL enabled, query depth limited to 8, at most 10 aliases and 1500 tokens per document)
- Async SQLAlchemy 2.x, Alembic migrations applied on start
- SQLAlchemy models and a nutrition target calculation service
- JWT auth: `register`, `login`, `refreshToken`, and `me` (Argon2 password hashing, stateless refresh tokens with no revocation)
- Profile and goals: `profile` and `saveProfile`, with calorie and macro targets recalculated on every save
- Food catalog and meals: `foods`, `meals`, `createMeal`, `updateMeal`, and `deleteMeal`, with nutrition computed on the server
- The rest follows the plan in `odd/tasks/nutrilens-mvp.md`
- Set a `SECRET_KEY` of 32+ characters when deploying; the app refuses to start with a weak key unless `ENVIRONMENT` is explicitly `development` or `test` (it defaults to production)

Detailed planning notes live in `docs/roadmap.md`.
