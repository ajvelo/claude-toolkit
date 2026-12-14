# demo-server — Python / FastAPI service

Loaded by the claude-toolkit when Claude Code runs inside the `server`
project.

## Stack

- **Framework:** FastAPI (ASGI via uvicorn)
- **Language:** Python 3.12
- **Package manager:** uv (replaces pip/poetry/pyenv)
- **ORM:** SQLAlchemy 2 async
- **Testing:** pytest + pytest-asyncio + httpx
- **Base branch:** `main`
- **Jira prefix:** `SRV-`

## Commands

| Task              | Command                                      |
|-------------------|----------------------------------------------|
| Dev               | `uv run uvicorn app.main:app --reload`       |
| Run tests         | `uv run pytest`                              |
| Coverage          | `uv run pytest --cov=app --cov-report=term`  |
| Lint              | `uv run ruff check .`                        |
| Format            | `uv run ruff format .`                       |
| Typecheck         | `uv run mypy app`                            |
| All checks        | `uv run ruff check . && uv run mypy app && uv run pytest` |

**Run the full check command before every commit.** Mypy is strict-mode.

## Conventions

- Feature layout: `app/{feature}/{router.py,service.py,models.py,schemas.py}`
- `router.py` = FastAPI router + DTO wiring
- `service.py` = business logic (pure functions where possible)
- `models.py` = SQLAlchemy ORM models
- `schemas.py` = Pydantic v2 request/response models
- Tests live in `tests/{feature}/test_{file}.py`
- All DB access goes through async sessions — no sync queries in request paths
- Use `Depends` for auth and session injection; don't pull from global state

## Branch & PR

Record what this repo's CI and hooks actually enforce — `/start` and `/pr`
read this section and it overrides the toolkit defaults.

- Branch: `{type}/{TICKET-KEY}-{slug}`
- PR title: `type: description (TICKET-KEY)`
- PR body: follow `.github/pull_request_template.md` if present (re-read it each time)
- Commit trailers: note here if the repo rejects `Co-Authored-By` lines
- Sentry slug: `demo-server`
- Deploys: note whether merging to `main` deploys straight to production

## Gotchas

- FastAPI's `Depends` is evaluated per-request; expensive deps should cache
  at app scope with `lru_cache`
- SQLAlchemy 2 async requires `AsyncSession` everywhere — mixing sync and
  async sessions silently deadlocks
- Pydantic v2 renamed `Config` → `model_config` and `validator` → `field_validator`
- `uv` locks happen in `uv.lock` — commit it; don't edit by hand
- From a git worktree, run tests in an isolated `docker compose -p <you>`
  project, not `docker compose exec` against the main checkout's stack
  (see `/server`)
- Never make network calls inside a DB transaction — publish after commit
