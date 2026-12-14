---
name: server
description: Test, analyze, or start Docker for the server project
when_to_use: User asks to run tests, analyze or start Docker for the server project.
disable-model-invocation: false
argument-hint: "<test|analyze|docker> [test-path or filter]"
---

## Server

**Arguments:** $ARGUMENTS

**Path:** resolve from `~/.claude/project-repos.json` using shortname
`server`. The example registry ships a Python / FastAPI project; adjust the
commands below if your `server` shortname points at a different stack.

All commands assume `uv` is installed. If the project uses a different
runner (poetry, pip, docker compose exec), update `projects/server.md` and
this file together.

## Actions

### `test`

```bash
# All tests:
cd {server-path} && uv run pytest

# Specific file:
cd {server-path} && uv run pytest tests/{path}.py

# Filter (substring match on test id):
cd {server-path} && uv run pytest -k "{filter}"

# With coverage:
cd {server-path} && uv run pytest --cov=app --cov-report=term
```

### `analyze`

Ruff + mypy:
```bash
cd {server-path} && uv run ruff check .
cd {server-path} && uv run ruff format --check .
cd {server-path} && uv run mypy app
```

Fix with:
```bash
cd {server-path} && uv run ruff check --fix .
cd {server-path} && uv run ruff format .
```

### `docker`

If the project ships a `docker-compose.yml` for local dev (Postgres, Redis,
LocalStack, etc.):

```bash
cd {server-path} && docker compose up -d
```

**From a git worktree**, `docker compose exec` against the main checkout's
stack runs the main checkout's code, not yours, and the repo's compose file
usually has fixed host ports, container names and networks. Run the worktree
in its own compose project kept outside the repo: its own `-p` name
(prefixed with your user on a shared host), a private network, no published
ports, and absolute bind mounts into the worktree. Always pass
`-p <yours> -f <yours>`, and tear down only your project. `nice` the process
inside the `exec`, not the `docker compose` CLI.

Migrations (example with Alembic):
```bash
cd {server-path} && uv run alembic upgrade head
```

## Process

1. Parse arguments: action (`test` / `analyze` / `docker`), optional test filter
2. If `docker` action and containers aren't running, start them first
3. Run the command
4. Report result (summary of passed/failed, or first analyzer errors)
