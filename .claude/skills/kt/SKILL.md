---
name: kt
description: Build, test, analyze, or start Docker for a Kotlin project
when_to_use: User asks to build, test, analyze, run detekt/ktlint or start Docker in a Kotlin project.
disable-model-invocation: false
argument-hint: "<build|test|analyze|docker> <shortname> [module] [--tests filter]"
---

## Kotlin build / test / analyze / docker

**Arguments:** $ARGUMENTS

## Project paths & JDK

Resolve project paths from `~/.claude/project-repos.json`. A Kotlin project
is any registry entry whose root contains `build.gradle` or `build.gradle.kts`.

JDK version is per-project and should be declared in the project's
`projects/{shortname}.md`. Set it before invoking Gradle:

```bash
export JAVA_HOME=$(/usr/libexec/java_home -v {version})
```

## Actions

### `build`

```bash
cd {repo-path} && ./gradlew build -x test
# Multi-module projects:
cd {repo-path} && ./gradlew :{module}:build -x test
```

On failure, suggest `./gradlew --refresh-dependencies` for dependency
errors. For compilation errors, quote the file/line and the offending type.

### `test`

```bash
# All tests:
cd {repo-path} && ./gradlew test

# A specific module:
cd {repo-path} && ./gradlew :{module}:test

# A filter (uses JUnit's `--tests`):
cd {repo-path} && ./gradlew test --tests "{filter}"

# Module + filter:
cd {repo-path} && ./gradlew :{module}:test --tests "{filter}"
```

If the project uses TestContainers, ensure Docker is running first.

Filter gotchas:
- A bare `./gradlew test --tests …` applies the filter to **every** module
  and fails with "No tests found" on the ones that don't match. Scope it to
  a module (`:{module}:test`).
- Some runners (Kotest) reject `*Glob*` filters; pass the spec's fully
  qualified class name.
- A filter that matches nothing can still exit 0 — count tests in
  `build/test-results/<task>/TEST-*.xml` before calling a run green.
- A module-scoped run doesn't compile *other* modules' tests. After changing
  a shared DTO, run `./gradlew compileTestKotlin` before pushing.
- A spec that passes in the full run but fails alone relied on another spec
  warming a cache first; initialise it in the spec's own `beforeSpec`.
- A bare `java.io.EOFException` from a test task is a corrupt
  `build/test-results/<task>/binary` left by an interrupted run, not OOM.
  Delete that directory and re-run.
- TestContainers on colima needs `DOCKER_HOST` pointed at the live socket
  (`docker context ls`) and often
  `TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/var/run/docker.sock` for Ryuk. Use
  `--no-daemon`, since a running daemon won't pick up a new `DOCKER_HOST`.

Report: total / passed / failed / skipped. For failures, show class,
method, assertion error, and the first few lines of stack trace.

### `analyze`

Detekt (common):
```bash
cd {repo-path} && ./gradlew detekt
cd {repo-path} && ./gradlew :{module}:detekt
cd {repo-path} && ./gradlew detekt --auto-correct
```

ktlint (alternative):
```bash
cd {repo-path} && ./gradlew ktlintCheck
cd {repo-path} && ./gradlew ktlintFormat
```

Not every Kotlin repo has both: `./gradlew detekt` fails with an unknown
task where only ktlint is configured. Check the build file first.

**A local `detekt` with `autoCorrect = true` silently rewrites files and
passes, while CI runs `--no-auto-correct` and fails.** Reproduce CI with
`./gradlew detekt --no-auto-correct --rerun-tasks` (without `--rerun-tasks`
the per-module tasks go UP-TO-DATE). Don't combine `--rerun-tasks` with a
test task that shares a database container — it tears the container down.
Read CI findings from the check run's annotations
(`gh api repos/{owner}/{repo}/check-runs/<id>/annotations --paginate`).

Report issues with: rule name, file:line, message, severity.

### `docker`

Starts the project's `docker-compose.yml` services (Postgres, Redis, any
stub/mock servers):

```bash
# All services:
cd {repo-path} && docker compose up -d

# Specific service:
cd {repo-path} && docker compose up -d {service}
```

After start, wait ~5s and check health:
```bash
docker compose -f {repo-path}/docker-compose.yml ps
```

If any container is unhealthy:
```bash
docker compose logs --tail=20 {service}
```

Common fixes:
- Port conflict: `docker ps` to find the claimant
- Stale volumes: `docker compose down -v && docker compose up -d`

## Process

1. Parse arguments: action, shortname, optional module/filter/flags
2. Set JDK (skip for `docker`)
3. `cd` to the resolved project path
4. Run the command
5. Report result
