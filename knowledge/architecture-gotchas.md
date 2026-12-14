# Architecture Gotchas

Cross-project pitfalls, surprising behaviours, and non-obvious conventions
worth remembering across sessions. This file is shipped mostly empty on
purpose — fill it in as you go. The `CLAUDE.md` auto-learning section
instructs Claude to append here when it discovers something surprising.

Each entry should be:
- **One line** stating the rule or observation
- Optional follow-up lines with *why* and *how to apply*
- No speculation — only things confirmed by reading code, docs, or a real
  incident

Tool and workflow gotchas (git, GitHub, CI, hooks, Jira, Claude Code) live
in [dev-tooling-reference.md](dev-tooling-reference.md).

---

## Template entry

Use this shape when adding a new gotcha:

```
- **Short name in bold** — one-line description of the pitfall.
  Why: the reason it trips people up (past incident, protocol quirk, hidden default).
  How to apply: when/where this rule kicks in.
```

---

## General

- **Don't assume repo paths from shortnames** — the installer resolves paths
  dynamically; always read `~/.claude/project-repos.json` to get the actual path
- **Analyzer warnings are CI failures** — every project in the registry treats
  `info`/`warning`-level analyzer output as a failure. Run the local check
  command before committing; don't wait for CI.
- **Verify a fix by reverting it** — a test written alongside a fix can pass
  because another layer already handles the case. Revert, re-run, see it fail.
- **When you find a "fix" utility, check who calls it.** A helper that solves
  the bug but is only called from a script doesn't fix the running app.
- **Deploy order across repos** — ship the producer before the consumer, and
  ship backend changes that widen blast radius only after the client fix has
  adoption (mobile updates take days to weeks). Never auto-merge a PR whose
  dependency in another repo hasn't deployed.
- **A staging database can lack columns production has** (migrations run per environment).
  Check `system.columns`/`information_schema` before selecting a new column.
- **A failed query must not fall through to an empty state.** "We don't know"
  and "there is nothing" need different UI. Three branches, always: loading,
  error (with retry), data.
- **Test data for phone/SMS flows**: use the number ranges your country
  reserves for fiction and testing, never real-looking numbers.

---

## Flutter / Dart

- **Prefer `launchUrl` over gating on `canLaunchUrl`** — url_launcher's own
  README says `canLaunchUrl` can return false where `launchUrl` would work.
  Call `launchUrl` and check its `bool`.
- **`@injectable` without `@singleton` registers a factory**: `getIt<T>()`
  returns a fresh, uninitialised instance. Inside a widget under a provider,
  read the view model with `context.read<T>()`, captured before the first `await`.
- **Never derive decimal places from `double.toString()`** — it uses exponent
  notation for tiny/huge values (`1e-7`, `1e+21`) and FP artefacts
  (`0.30000000000000004`). `toStringAsFixed` also falls back to exponent form
  at `abs >= 1e21`; guard the no-dot and non-finite cases.
- **Build phone numbers with an E.164 library**, not string concatenation —
  calling codes are not always bare digits.
- **`ValueKey` on widgets inside a per-row `Row` of a `SliverList.builder`**
  causes element mismatches when the list reorders.
- **WebView reload re-submits whatever produced the page**; to retry, load a
  GET URL instead of calling `reload()`.
- **Debug asserts can mask the real exception** — e.g. a `finally` that
  touches a disposed controller throws `debugAssertNotDisposed` and replaces
  the original error. Release builds behave differently; reproduce there.
- **`envied` falls back to `Platform.environment` for missing keys**, but
  build_runner caches the failure — `build_runner clean` in the same command
  before supplying env vars. Never edit `.env*` to work around it.
- **Code generators can silently emit an incomplete file** (exit 0, no
  output). If a getter "isn't defined" for a key you can see in the source,
  diff source keys against the generated file instead of re-running.
- **Private git dependencies + HTTPS `gh` auth**: `pub get` fails with
  `Permission denied (publickey)` until
  `git config --global url."https://github.com/".insteadOf "git@github.com:"`.

### Maestro

- **`scrollUntilVisible` never refetches.** When a freshly created entity
  isn't found, force a refetch (re-enter the tab) — a longer timeout only
  searches the stale list longer. Don't gate the retry on `notVisible`;
  tall cards put new items below the fold.
- **Match copy that differs across locales with an alternation**
  (`".*(Sign in|Log in).*"`), or better, a test id.
- **Flows must end on the screen their `onFlowComplete` cleanup expects**, or
  cleanup fails after the test body passed.
- **With an Android emulator also booted, plain `maestro test` drives
  Android** and an iOS run "passes" taps with no effect. Pin `--device`
  (before `test`).
- **Fetching a URL that arrives inside an API response needs a host
  allowlist** — check scheme and hostname (exact or `.suffix`, not a bare
  `endswith`) before the fetch and on every redirect.

---

## TypeScript / Web

- **React Query: a disabled query reports `isLoading: false` with no data.**
  A permission gate reading `isLoading` hides a surface on the first render
  of a deep link. Gate on a "resolving" flag that includes the dependency.
- **Hiding a "create" CTA when a record exists needs the query settled** —
  `data ?? []` is empty while in flight, so the CTA flashes. Conjoin
  `!isLoading && !isError`. Gate a dialog's `open`, not its mount, or the
  exit animation dies when the condition flips.
- **Test mocks of a query hook must carry status flags** (`isSuccess`,
  `isError`, `isFetching`, `refetch`), or every test renders the
  never-settled branch.
- **Never hold a server-derived value as a react-hook-form field.** After
  `form.reset()` the seeding effect can't re-run and submit silently fails.
  Merge it at submit. `setValue(path, undefined)` falls back to the field's
  `defaultValue`; use `""` to clear.
- **TanStack Router drops URL search params not in `validateSearch`.** Render
  tests that mock `useSearch` can't catch it; reload for real.
- **A chart's data projection drops fields the tooltip reads** — every field
  the tooltip takes from `payload` must be in the `map()`. Nothing errors.
- **Vite Fast Refresh "incompatible exports"** — a file exporting a component
  and a utility. Move the utility to its own module.
- **Switching branches under a running Vite dev server** can leave a page
  that serves 200, never hydrates, fires no requests and logs nothing (the
  optimized-dep cache is keyed to the old lockfile). Restart the dev server.
- **A tooltip on a disabled button needs a wrapper `<span>`** — disabled
  buttons usually have `pointer-events: none`.
- **First-run dialogs can set `aria-hidden` on the whole app**, so Playwright
  role/text queries find nothing while CSS locators still match.
- **Next.js build-time env** (`env` in `next.config`, `NEXT_PUBLIC_*`) is
  inlined at build: changing it needs a rebuild, and an unset value can
  inline as the string `"undefined"` — default it to `''`.
- **`next/jest` loads your real `.env` first**, so `process.env.X || default`
  in code leaks local values into assertions. Set test env explicitly.
- **`pnpm setup` is pnpm's global installer** — a repo script named `setup`
  must be `pnpm run setup`. The bare form can corrupt the pnpm shim.
- **Phantom type errors locally with a green CI typecheck** (e.g. two copies
  of a library's types) usually mean a corrupt `node_modules`. Delete every
  `node_modules` and reinstall from the lockfile. In zsh, a nomatch glob
  aborts `rm -rf */node_modules`; use `find … -prune -exec rm -rf {} +`.
- **`tsc --noEmit` or lint under turbo can OOM** (exit 137) when dev servers
  compete for memory. Re-run alone with a larger `--max-old-space-size`.
- **Worktree dev servers inherit the main checkout's `.env`**, so a worktree
  frontend can silently talk to the main checkout's backend. Override with
  process env (it beats `.env`), not by editing `.env`.
- **Testcontainers on macOS + colima** needs `DOCKER_HOST` pointed at the
  colima socket and `TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/var/run/docker.sock`.

---

## Kotlin / JVM

- **Set `JAVA_HOME` per repo.** Under the wrong JDK, Gradle can fail with
  nothing but the version string (e.g. a bare `25.0.2`).
- **`BigDecimal`: compare with `compareTo()`**, not `equals()` (`1.0 != 1.00`).
- **A duplicate top-level key in `application.yml` replaces the earlier
  block** (SnakeYAML keeps the last). A wall of identical 500s in tests points
  at context startup; `grep -c '^<key>:'` before adding a block.
- **Koin vs jakarta `@Singleton`** — the wrong import is a silent DI failure.
  A missing `@Singleton` in Micronaut gives a cryptic `NoSuchBeanException`.
- **Exposed: raw `Table.update {}` skips entity hooks** — an `updated_at`
  maintained by an `EntityHook` stays stale. Set it yourself. In tests,
  assert persisted columns with `Table.selectAll()`, not `DAO[id]`, which
  can be served from the entity cache.
- **Exposed: lazy relations outside `transaction {}`** throw
  `TransactionClosedException`.
- **MySQL `timestamp` rounds to whole seconds** — seed tests with
  `.truncatedTo(ChronoUnit.SECONDS)` or `isAfter` comparisons flake.
- **MockK mocking `java.time`** needs `--add-opens java.base/java.time=ALL-UNNAMED`
  in the test JVM args.
- **detekt `ClassNaming`** can reject two consecutive capitals (`HTTPClient` → `HttpClient`).

---

## Python / Backend

- **Never make network calls inside a DB transaction** — HTTP or a sync
  message publish holds locks and causes deadlocks. Publish after commit.
- **Bulk `query().update()` bypasses model observers/events** in most ORMs.
- **Column renames take three deploys**: add + dual-write, migrate readers,
  drop. Keep migration PRs separate from logic PRs.
- **MySQL caps `INSTANT` ALTERs per table** (64) before a full rebuild; only
  append ENUM values (reordering is a full copy).

---

## Infrastructure / Ops

- **A cancelled deploy run is often routine** — a concurrency group keeps
  one pending run, and the next one covers your commits if "affected" is
  computed against the last deployed SHA. Prove a commit is live from the
  deployed image tag: `git merge-base --is-ancestor <sha> <tag>`.
- **No GitHub release ≠ no deploy.** If release jobs only push tags,
  `gh release list` is stale; prove a deploy from the deploy workflow run
  whose head contains the merge SHA.

---

## Messaging (Kafka)

- New event fields must be nullable — a non-nullable field breaks every
  existing consumer.
- Partition by entity id for per-entity ordering; there is no cross-partition
  ordering.
- Large payloads (> ~1 MB) time out producers — send references.
- Consumers are at-least-once: make them idempotent.
- Rebalances during rolling deploys cause lag spikes — watch the consumer
  group during deploys.

---

## Feature flags

- **An evaluation with no context is the default, not the effective value.**
  A flag can be off by default and on for one user or group; read its rules.
- **Targets inside one rule are usually ANDed; rules are ORed.** Several
  targets on one rule can match nobody.
- **A misspelled or re-prefixed flag key reads as "off" forever** — the
  client defaults it. Evaluate the exact key before shipping.
- **Re-read a flag's state before relying on it**; recorded values rot.
