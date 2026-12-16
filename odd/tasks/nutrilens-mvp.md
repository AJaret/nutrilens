# NutriLens Phase 1 MVP

Engram mirror: topic `odd/nutrilens-mvp/tasks`, project `nutrilens`.

## Objective

Ship a working calorie and nutrition tracker: GraphQL backend plus Flutter app, end to end, as the main portfolio project for a January 2027 job search.

## Problem and why

The repository holds an 843-line FastAPI scaffold that has never worked end to end: the initial migration fails on a fresh database and password hashing fails on a fresh build. There is no client code.

## Scope

- In: JWT auth, profile, goal calculation, seeded food catalog, manual meals, daily dashboard, weight history; Flutter client for all of it.
- Out: web client (and the CORS it needs); everything listed as out of scope in `docs/roadmap.md`.
- End of MVP: English README with captures or GIF, architecture diagram, one-command run, technical decisions; deployed API; APK on GitHub Releases.

## Constraints and decisions

- Stack: Python, FastAPI, Strawberry GraphQL at `/graphql`, SQLAlchemy 2 async with psycopg, Alembic, PostgreSQL 16. Flutter client uses `graphql_flutter`. It already brings the `http` package, so no other HTTP library. No use-case classes or duplicate models while the rules live in the backend.
- REST remains only for `GET /` and `GET /health`.
- `PyJWT` replaces `python-jose`; `pwdlib[argon2]` replaces `passlib`.
- Open one database session per resolver: async field resolvers can run concurrently, so a request-wide session is unsafe.
- Stateless refresh tokens with no server-side revocation for the MVP; document this in the README.
- GraphiQL and introspection stay enabled publicly as portfolio documentation, protected by depth, alias, and token limits (depth alone does not bound introspection width).
- The server computes meal item nutrition from food and quantity, and snapshots the food name.
- Claude implements; the owner supervises and tests on an Android phone. No emulator is possible on the dev machine (Xen VM without `/dev/kvm`).

## Working mode

- TDD: on. Source: owner's global configuration (Strict TDD Mode). Runner: `pytest` inside the compose `api` service.
- Delivery: commit directly to `main`, no pull requests. The owner asked for this on 2026-12-15; it was misread as approval to open a PR, and corrected on 2026-12-16. It replaces the earlier plan of one PR per slice.
- Commits: Conventional Commits, no AI attribution.
- RDD: off (global), so no native review. Each slice gets an independent diff review.

## Checklist

### Slice 1: Foundation and auth

- [x] T1.1 Repair the foundation: migration, enum values, startup migrations, DB healthcheck. Route: delegated (2+ non-trivial files).
- [x] T1.2 Replace REST stubs with the GraphQL schema shell, keeping `/` and `/health`. Route: delegated.
- [x] T1.3 Auth: `register`, `login`, `refreshToken`, `me`. Route: delegated.
- [x] T1.4 Install Flutter and Android tooling.
- [x] T1.5 Flutter scaffold with login, register, and persisted session.
- [ ] T1.6 CI and first deployment. CI comes from H5; deployment is blocked on the owner's Render and Neon accounts. Add a database connect timeout for Neon.

### Slice 1 hardening (approved 2026-11-08)

Route: delegated, one sequential writer per task (2+ non-trivial files each), then an independent review.

- [x] H1 `.gitignore`: anchor `/lib/` so `mobile/lib/` is tracked; ignore `.env.*` except `.env.example`, `key.properties`, `*.jks`, `*.keystore`.
- [x] H2 Schema in the initial migration: `birth_date` replaces `age`; drop `user_profiles.weight_kg` (latest weight log is current weight); `deficit_level` nullable and required only for `lose_fat`; drop `meals.total_*`; `meal_items.food_name` NOT NULL replaces `custom_food_name`; CHECK constraints; composite `(user_id, time)` indexes; `lazy="raise"` and `eager_defaults`.
- [x] H3 Goal formulas: adults only (18+), reject `lose_fat` below BMI 18.5, target never above maintenance on a deficit, protein capped at 35% and fat at 30% of target calories, invariant tests.
- [x] H4 Ops and minor auth fixes: `.dockerignore`, non-root image, Postgres bound to 127.0.0.1, `pool_pre_ping`, `hide_parameters`, NUL and lone-surrogate input rejected as `BAD_USER_INPUT`, test isolation fixes, README commands with `-p`.
- [x] H5 Backend CI on GitHub Actions (tests only, no deployment).

### Slice 2: Profile and goals

- [x] T2.1 Profile mutation and query; goal recalculation with tests covering the ported formulas; reject future birth dates and unknown timezones as `BAD_USER_INPUT`.
- [x] T2.2 App redesign, requested by the owner on 2026-12-15 because the stock Material look is too plain: agree the visual direction first, then a shared theme and components, applied to login, register, and home. Must come before any new screen.
- [x] T2.2b App architecture, requested by the owner on 2026-12-16: Cubit (`flutter_bloc`) for state, code grouped by feature with domain, data, and presentation layers. No visible change. Must come before onboarding. Route: file moves inline, then one delegated writer (2+ non-trivial files).
- [x] T2.3 Flutter onboarding flow, built on the new design. One question per screen: goal, pace (fat loss only), sex and birth date, height and weight, activity; then the calculated goal. Signed-in users without a profile cannot reach home until it is saved. Going back keeps the answers. The device supplies the timezone. The app never recalculates or repeats the backend formulas. Home shows the daily calorie goal. Route: one delegated writer (2+ non-trivial files).

### Slice 3: Foods and meals

- [x] T3.1 Food catalog seed and search. About 150 common foods per 100 g, taken from USDA FoodData Central SR Legacy with their FDC id. `python -m app.seed` upserts them with stable ids and runs after migrations on start. `foods(search, limit)` needs a signed-in user. Route: one delegated writer (2+ non-trivial files); the parent checks every value against the source.
- [x] T3.2 Meal CRUD with server-computed nutrition and name snapshots. No migration: H2 already added `meal_items.food_name`. Route: one delegated writer (2+ non-trivial files). Rules:
  - `meals(date)`, `createMeal(input)`, `updateMeal(id, input)`, `deleteMeal(id)`, signed-in users only. The client sends only food ids and quantities; nutrition is `food value * quantity / serving_size`, rounded to 2 decimals per item. Meal totals are the sum of the stored item values.
  - `updateMeal` replaces the whole meal. An item with the same food and quantity as a stored one keeps its stored row, so editing a note or time never changes past nutrition; any other item is computed from the current catalog.
  - A day runs between local midnights in the profile timezone. Reading meals without a profile is `BAD_USER_INPUT`.
  - A missing, malformed, or foreign meal id gives the same `NOT_FOUND`. An unknown or malformed food id is `BAD_USER_INPUT`.
  - Limits: 1 to 30 items, quantity 0.1 to 5000, notes up to 500 characters, `consumedAt` with an offset, from 2000-01-01 to 24 hours ahead.
- [x] T3.3 Flutter daily meal view and add-meal flow. Route: API change inline, then one delegated mobile writer (2+ non-trivial files). Rules:
  - API: `createMeal(input, id)` takes an optional UUID from the client. Repeating an id the user already has updates that meal instead of adding another, so a retry after a lost response cannot duplicate it and keeps any change made before the retry. Another user's id is `NOT_FOUND`. `meals` without a date means today in the profile timezone, so the app never works out the day.
  - Home lists today's meals with their totals, adds a meal, and deletes one after a confirmation. The glass stays empty until T4.2.
  - Add meal: type, foods with grams, save. A failed save keeps the draft and its id.
  - Food search is the first event-based Bloc: it waits for a pause in typing and ignores late answers.
  - Not included: editing a meal, choosing another time or day.

### Slice 4: Dashboard

- [ ] T4.1 Daily summary including `targetCalories`, using the profile timezone for "today".
- [ ] T4.2 Flutter dashboard.

### Slice 5: Weight progress

- [ ] T5.1 Weight logs and history.
- [ ] T5.2 Flutter history and trend chart.

### Release

- [ ] T6.1 English README, GIF, architecture diagram, technical decisions.
- [ ] T6.0 App icon and splash screen in the Jugo style (both are still the Flutter defaults).
- [ ] T6.2 APK built by GitHub Actions and attached to a Release.
- [ ] T6.3 Final deployment check.

## Progress and evidence

- 2026-11-06: Plan approved. Branch `feat/graphql-auth-foundation` created.
- 2026-11-06: T1.1 done in `f0a9842`. RED: fresh-DB migration failed with `DuplicateObject sex_enum`, then enum insert failed with `invalid input value for enum meal_type_enum: "BREAKFAST"`. GREEN: migration round trip and ORM enum test pass; fresh `up --build` migrated itself and `/api/v1/health` answered; the production `CMD` ran on `PORT=9999`; pytest aborts when `POSTGRES_DB` lacks the `_test` suffix.
- 2026-11-06: T1.2 done in `64959d7`. RED: conftest import failed with `No module named app.gql`. GREEN: shell tests cover depth rejection, masked errors with `INTERNAL_SERVER_ERROR`, per-resolver sessions, GraphiQL, and disabled FastAPI docs.
- 2026-11-06: T1.3 done in `34c719b`. RED: collection errors on missing `DEFAULT_SECRET_KEY` and auth modules. GREEN: 48 tests pass. Fresh `down -v`, `up --build -d`, `/health`, register, login, and `me` via `/graphql` all worked on ports 55432 and 18000; `down -v` left nothing behind.
- 2026-11-06: Slice 1 review fixes (one pass, six confirmed findings), one commit each. Settings guard (`c26bd89`): 13 of 20 settings tests failed RED, then inverted to fail closed (unset or any non-development/test value needs a strong secret; default environment is now production, compose sets development). Error logging (`75aa31c`): RED showed the plaintext password in caplog; custom `process_errors` logs only unexpected errors with a fixed message. Also `alembic/env.py` now passes `disable_existing_loggers=False`, because the in-process upgrade in conftest had silenced all app loggers and made log tests vacuous. Alias and token limits (`89a46ac`): RED, the fragment-multiplied introspection document (n=16) executed instead of being rejected; now MaxAliasesLimiter(10) and MaxTokensLimiter(1500), standard introspection still passes. Login email (`39b8e4c`): RED, fullwidth, ideographic-stop and NFD emails registered but failed login; both paths share one canonical function. Bad-token tests (`bc07d05`): now use a real user's sub plus positive controls; mutants with signature or exp verification off fail 6 cases (before, all passed). Healthcheck (`1be97ad`): `pg_isready -h localhost`; not unit-testable, not reproduced, verified only by a fresh `up --build` reaching healthy.
- 2026-11-06: After the fixes: `down -v`, `up --build -d`, `/health`, register, login, and `me` through `/graphql` worked on ports 55432 and 18000; 72 tests pass; final `down -v` left no containers or volumes.

- 2026-11-08: Hardening writers H1-H5 committed (not yet checked off, review pending): H1 `5827e18`, H2 `f838c9b`, H3 `751c0e3`, H4 `2725672` `6ecaf20` `ffceac1` `ba668bc` `20fcf6f`, H5 `1ee74b3`. Workflow paused by the owner (out of tokens) before the independent review; writer RED/GREEN evidence not yet checked by the parent. Isolated compose project removed with `down -v`.

- 2026-12-15: Independent review of `499e606..1ee74b3` (risk, reliability, operations); no blockers. No separate refuter: the parent checked findings against code and by running tests. Fixed in `8493665`, `132755f`, `f3b6f67`, `cb84a15`, `6c137c1`. RED: 10 tests failed (zero or negative height and weight, non-positive maintenance, deleting a user with a profile). GREEN: 135 tests pass. Refuted by test: `lazy="raise"` does not break ORM cascades. Accepted as is: API port on all interfaces (phone testing), up to 0.005 g of rounding over the macro caps, duplicate push and pull_request CI runs. Fresh `up --build` before the fixes: migration, `/health`, register, login, and `me` worked on ports 55432 and 18000; `down -v` afterwards.
- 2026-12-15: H5 done. Branch pushed; GitHub Actions run 49601569370 passed on `2bb4f00` with 135 tests.

- 2026-12-15: The owner removed the deadline; scope is unchanged. Slice 1 PR opened: https://github.com/AJaret/nutrilens/pull/1
- 2026-12-15: T1.4 done. Flutter 3.50.3 and Temurin JDK 17 in `~/development`, Android SDK in `~/Android/Sdk` (platform 36, build-tools 36.0.0, NDK 28.2.13676358), exported from `~/.bashrc`. A throwaway app passed analyze and its test and built a release APK (first build about 8 minutes).

- 2026-12-15: T1.5 implemented on `feat/mobile-auth` (`aa97cc8`, `e6341c6`, `067cc74`); route: one delegated writer, reviewed by the parent. The owner asked for Android first with code that also works on iOS, so the `ios/` folder is included; it has not been built (needs Xcode). 46 tests and analyze pass. Parent review fixed a refresh that could restore tokens after logout (RED, then GREEN). The real client passed register, login, error codes, token refresh, offline, and expired session against the live API from the server. On the owner's emulator (Android 15) the APK installed and the login screen rendered; the full walkthrough is pending because the emulator connection dropped.

- 2026-12-15: T1.5 done. Emulator walkthrough (Android 15, debug APK, local API) passed: validation, register, restart keeps the session, server unreachable, retry, log out, wrong password, log in, dark theme; no password or token in logcat. It found two defects the fakes hid, each fixed RED then GREEN: secure storage was read before the Flutter binding existed and the error was swallowed as signed out (`7118bd2`), and field errors stayed after correction (`9d09d7c`). 48 tests pass. The emulator froze with hardware graphics and works with software graphics. iOS is still not built.

- 2026-12-15: T2.1 done in `170ce4c` on `feat/profile-goals`; route: one delegated writer, reviewed and rerun by the parent. `saveProfile` takes an optional `weightKg` (required the first time) and writes a weight log only when the weight changes; each save keeps goal history. RED: missing `profile_service` module. GREEN: 176 tests pass; removing the user-row lock makes the concurrent first-save test fail. Verified against the live API: null profile, save, read, update, rejections. Logging weight in T5.1 must also recalculate the goal. Slice 2 is split: the API is its own PR, the redesign and onboarding follow.

- 2026-12-15: T2.2 done in `68e1a55` on `feat/app-redesign`; route: one delegated writer, reviewed by the parent. The owner chose "Jugo 1" from mock-ups (https://claude.ai/artifact/WZSfhfXsrGKea6M1gjepRT, private): one full colour per screen, waves, Sora font, light theme only. `mobile/lib/theme.dart` holds colours and component styles; `mobile/lib/juice.dart` holds the drawings. The glass is drawn empty: T4.2 fills it with calories, one layer per macro, with neutral colours for meals so they do not read as macros. RED: missing home copy, wrong font, 1304 px overflow with a long name. GREEN: 67 tests, including contrast, tap targets, small screen with double text size, and keyboard. On the Android 15 emulator: validation, register, and restart work; nothing secret in logcat.

- 2026-12-16: T2.2b done on `refactor/mobile-architecture`: file moves in `86d7f64`, cubits and repository in `d2a118f`. Route: moves inline, then one delegated writer, reviewed and rerun by the parent. RED: six test files failed to compile without `SessionCubit` and `AuthRepository`. GREEN: analyze clean, 72 tests pass (67 before, no expectation weakened), debug APK builds. New tests: a failed login keeps the typed email, one request per double submit, closing a form cubit mid-request. Pending: walkthrough on the emulator, which was not connected.

- 2026-12-16: T2.3 done in `12ae511` on `feat/onboarding`; route: one delegated writer, reviewed by the parent. RED: 11 test files failed to load without the profile feature. Parent review found two more defects, each fixed RED then GREEN: changing an answer while saving cleared the busy state and allowed a second save, and steps shared one scroll position. GREEN: 155 tests. On the Android 15 emulator against the local API: register, every step, system back, empty fields, server rejection below BMI 18.5, save while offline then retry, result (1742 kcal, checked by hand against the formula), restart, log out, wrong password, log in, offline and retry; no password or token in logcat. This walkthrough also covers the cubit change of T2.2b. An earlier T2.2b walkthrough that day was void: the APK install had failed for lack of emulator storage and the old build was tested. Check `lastUpdateTime` after each install; a full emulator needs the app uninstalled first.

- 2026-12-16: T3.1 done in `673d9e3` on `feat/food-catalog`; route: one delegated writer, reviewed and rerun by the parent. 158 foods; the parent compared every value with the USDA files: no mismatch. RED: missing `seed` module; later, commas in a query found nothing. GREEN: 227 tests. On the running API: the restart seeded the empty table, a second seed changed no row, searches and the unauthenticated error work. Names are English only, so Spanish searches find nothing. Trimming plurals is loose ("peas" also finds "Peach"), accepted for a small catalog.

- 2026-12-16: T3.2 done in `ba6f31d` on `feat/meals`; route: one delegated writer, reviewed and rerun by the parent. RED: missing `meal_service`, then 65 failures before the schema was wired. GREEN: 295 tests. On the running API with two users: nutrition checked by hand, a 23:30 meal in Mexico City stays on its local day, a note edit keeps the items, another user's meal is `NOT_FOUND`, and 40 simultaneous edits left one consistent meal. The concurrent case has no automated test. `createMeal` has no duplicate protection: a retry after a lost response can log the meal twice, so T3.3 must handle it.

- 2026-12-16: T3.3 done in `8b64df6` (API) and `0abc457` (app); route: API inline, app by one delegated writer, reviewed by the parent. API RED: 6 tests; GREEN: 301. App RED: missing meals feature; GREEN: 249 tests (155 before), analyze clean. Parent review on the Android 15 emulator found that discarding after a lost reply hid a meal the server had stored (fixed RED then GREEN) and that dialogs used the stock style. Walkthrough passed: search, no results, gram limits, two foods, a reply dropped on purpose then retried with a change (one meal in the database), discard, delete, search offline and retry, restart, log out; no password or token in logcat. An ended session on a pushed screen is covered only by a widget test.

## Next step

T4.1: daily summary. Try the iOS build on the owner's Mac when convenient.
