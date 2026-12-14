# demo-api — Kotlin / Ktor API

Loaded by the claude-toolkit when Claude Code runs inside the `api` project.

## Stack

- **Framework:** Ktor
- **Language:** Kotlin (JVM 21)
- **Build:** Gradle (Kotlin DSL)
- **DI:** Koin
- **Database:** PostgreSQL via Exposed ORM
- **Testing:** Kotest + MockK + TestContainers
- **Base branch:** `main`
- **Jira prefix:** `API-`

## Commands

| Task            | Command                              |
|-----------------|--------------------------------------|
| Run             | `./gradlew run`                      |
| Build           | `./gradlew build`                    |
| Unit tests      | `./gradlew test`                     |
| Integration     | `./gradlew integrationTest`          |
| Lint (detekt)   | `./gradlew detekt`                   |
| Format          | `./gradlew ktlintFormat`             |
| All checks      | `./gradlew check`                    |

**Run `./gradlew check` before every commit.** It wraps tests + detekt +
ktlint. Keep detekt clean — CI treats warnings as failures.

## Conventions

- Package layout: `com.example.api.{feature}.{api|domain|data}`
- Request/response DTOs live in `api/dto/`; domain models in `domain/`
- Ktor routes registered in `plugins/Routing.kt`; per-feature routing in
  `{feature}/api/{Feature}Routes.kt`
- Every public route has a corresponding integration test with a real
  Postgres container
- `BigDecimal` for all money — never `Double` or `Float`
- Use `suspend` functions inside routes; don't block the event loop

## Branch & PR

Record what this repo's CI and hooks actually enforce — `/start` and `/pr`
read this section and it overrides the toolkit defaults.

- Branch: `{type}/{TICKET-KEY}-{slug}`
- PR title: `type: description (TICKET-KEY)`
- PR body: follow `.github/pull_request_template.md` if present (re-read it each time)
- Commit trailers: note here if the repo rejects `Co-Authored-By` lines
- Sentry slug: `demo-api`
- Deploys: note whether merging to `main` deploys straight to production

## Gotchas

- Exposed ORM's `transaction {}` block is synchronous — wrap in
  `newSuspendedTransaction` for use inside suspending code
- TestContainers start-up adds ~5s per test class; prefer shared fixtures
- `Application.configure*()` plugin functions run in order — DB and Koin
  must be wired before routing
- A local `detekt` with auto-correct passes after rewriting files; CI runs
  `--no-auto-correct`. Reproduce with `./gradlew detekt --no-auto-correct --rerun-tasks`
- Scope `--tests` filters to a module (`:{module}:test`) — a bare filter fails
  "No tests found" on every module it doesn't match
- A migration must sort after the newest one on `main`; after merging `main`
  into a long-lived branch, re-timestamp yours if CI checks migration order
