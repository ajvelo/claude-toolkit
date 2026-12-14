# demo-web — TypeScript / Next.js

Loaded by the claude-toolkit when Claude Code runs inside the `web` project.

## Stack

- **Framework:** Next.js (App Router)
- **Language:** TypeScript (strict)
- **Package manager:** pnpm (workspaces)
- **Styling:** Tailwind CSS
- **Testing:** Vitest (unit) + Playwright (E2E)
- **Base branch:** `main`
- **Jira prefix:** `WEB-`

## Commands

| Task              | Command                           |
|-------------------|-----------------------------------|
| Dev               | `pnpm dev`                        |
| Build             | `pnpm build`                      |
| Unit tests        | `pnpm test`                       |
| E2E tests         | `pnpm playwright test`            |
| Lint              | `pnpm lint`                       |
| Typecheck         | `pnpm typecheck`                  |
| Format            | `pnpm format`                     |
| All checks        | `pnpm run check`                  |

**Run `pnpm run check` before every commit.** It runs format, lint, and
typecheck in one pass. CI fails on any warning.

## Conventions

- Route segments live in `app/` following Next.js App Router conventions
- Shared components in `components/`
- Server actions in `app/**/_actions.ts`
- Data fetching: prefer React Server Components; client components are `"use client"` only when needed
- API routes in `app/api/`
- Types live alongside code — only extract to `types/` when shared across features
- Tests mirror source paths (`foo.ts` → `foo.test.ts`)

## Branch & PR

Record what this repo's CI and hooks actually enforce — `/start` and `/pr`
read this section and it overrides the toolkit defaults.

- Branch: `{type}/{TICKET-KEY}-{slug}`
- PR title: `type: description (TICKET-KEY)`
- PR body: follow `.github/pull_request_template.md` if present (re-read it each time)
- Commit trailers: note here if the repo rejects `Co-Authored-By` lines
- Sentry slug: `demo-web`
- Deploys: note whether merging to `main` deploys staging, production or both

## Gotchas

- Environment variables prefixed `NEXT_PUBLIC_` are exposed to the client
  bundle — never put secrets behind that prefix
- Server components cannot use hooks or client-only APIs
- Dynamic route params are async in the App Router — `await params`
- `next.config.js` image domains must be allow-listed for remote `<Image>`
- `pnpm run check` may call `format` (rewriting files) rather than
  `format:check`, and may run no tests — run `pnpm test` too, and treat a
  clean `git status` afterwards as the formatting evidence
- Switching branches under a running `pnpm dev` can leave a page that never
  hydrates — restart the dev server after a checkout
