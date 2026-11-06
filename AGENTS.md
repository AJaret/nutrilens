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

Implemented scaffold only. Business flows are not implemented yet.

Already created:

- FastAPI app entrypoint in `backend/app/main.py`
- API v1 router in `backend/app/api/v1/router.py`
- endpoint modules:
  - `auth`
  - `profile`
  - `goals`
  - `foods`
  - `meals`
  - `dashboard`
  - `progress`
  - `health`
- configuration and security helpers:
  - `backend/app/core/config.py`
  - `backend/app/core/security.py`
- DB base/session:
  - `backend/app/db/base.py`
  - `backend/app/db/session.py`
- SQLAlchemy models for MVP resources
- Pydantic schemas for MVP resources
- goal calculation service in `backend/app/services/goal_service.py`
- Alembic config and initial migration
- Dockerfile for backend
- root `docker-compose.yml` for API + Postgres

Current endpoint behavior:

- `/` returns API status
- `/api/v1/health` returns health status
- all other endpoints currently return `501 Not Implemented`

## Database Models Present

- `users`
- `user_profiles`
- `user_goals`
- `foods`
- `meals`
- `meal_items`
- `weight_logs`

## Key Files To Read First

- `README.md`
- `docs/roadmap.md`
- `docker-compose.yml`
- `backend/app/main.py`
- `backend/app/api/v1/router.py`
- `backend/app/models/`
- `backend/app/schemas/`
- `backend/app/services/goal_service.py`
- `backend/alembic/versions/20260418_0001_initial_schema.py`

## Commands Useful For Continuing

From repo root (prefix with `POSTGRES_PORT=55432 API_PORT=18000` and `-p nutrilens-dev` when the default ports are busy):

- `docker compose up --build` (API migrates itself on start)
- `docker compose up -d db`, then `docker compose run --rm -e POSTGRES_DB=nutrilens_test api sh -c "pip install -q -r requirements-dev.txt && pytest -q"`
- `docker compose down -v` to leave no containers or volumes behind

Tests abort unless `POSTGRES_DB` ends with `_test`.

## Known Gaps

- No real auth flow yet
- No DB dependencies wired into endpoints yet
- No repositories/services implemented beyond goal calculation rules
- No food seed script yet
- Test suite covers only migrations and enum persistence
- No Flutter app scaffold yet
- No Next.js app scaffold yet

## Next Recommended Work

Implement the first functional slice: auth.

Target for the next agent:

1. Create DB-backed auth service and dependencies.
2. Implement `POST /auth/register`.
3. Implement `POST /auth/login`.
4. Implement `POST /auth/refresh`.
5. Implement `GET /auth/me`.
6. Add initial auth-related schemas if needed.
7. Verify API boots and auth routes work.

## Working Rules For Future Agents

- Do not expand scope beyond Phase 1 MVP unless the user asks.
- Prefer the smallest correct change.
- Keep backend logic centralized and consistent.
- Do not remove or overwrite user changes you did not make.
- Track progress in Engram (project `nutrilens`), not in this file.
- Keep the stack and architecture sections here accurate when they change.
