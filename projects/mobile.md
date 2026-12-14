# demo-mobile — Flutter mobile app

Loaded by the claude-toolkit when Claude Code runs inside the `mobile`
project.

## Stack

- **Framework:** Flutter (managed via FVM — use `fvm flutter ...`)
- **Language:** Dart 3
- **State management:** Riverpod (example — adjust to your pick)
- **Routing:** go_router
- **Testing:** `flutter_test` + `integration_test`
- **Base branch:** `main`
- **Jira prefix:** `MOB-`

## Commands

| Task             | Command                                   |
|------------------|-------------------------------------------|
| Dev              | `fvm flutter run`                         |
| Unit tests       | `fvm flutter test`                        |
| Integration      | `fvm flutter test integration_test`       |
| Analyze          | `fvm flutter analyze`                     |
| Format           | `fvm dart format .`                       |
| Build iOS        | `fvm flutter build ipa --release`         |
| Build Android    | `fvm flutter build appbundle --release`   |
| All checks       | `fvm flutter analyze && fvm flutter test` |

**Run `fvm flutter analyze && fvm flutter test` before every commit.** CI
treats `info` diagnostics as failures.

## Conventions

- Widgets live in `lib/features/{feature}/widgets/`
- Feature state in `lib/features/{feature}/state/` as Riverpod providers
- Data layer in `lib/data/` — repositories + models + DTOs
- Shared UI primitives in `lib/ui/` (design-system widgets)
- Tests mirror `lib/` paths under `test/`

## Branch & PR

Record what this repo's CI and hooks actually enforce — `/start` and `/pr`
read this section and it overrides the toolkit defaults.

- Branch: `{type}/{TICKET-KEY}-{slug}`
- PR title: `type: description (TICKET-KEY)`
- PR body: follow `.github/pull_request_template.md` if present (re-read it each time)
- Commit trailers: note here if the repo rejects `Co-Authored-By` lines
- Sentry slug: `demo-mobile`
- Deploys: store releases roll out over days to weeks; a fix isn't proven until the fixed version carries traffic

## Gotchas

- Never edit `lib/l10n/app*.arb` or generated `app_localizations*.dart` by
  hand — use the translation workflow (create keys, sync, regenerate)
- `fvm flutter clean` wipes generated code; re-run codegen afterward
  (`fvm dart run build_runner build --delete-conflicting-outputs`)
- Keep generated files (`*.g.dart`, `*.freezed.dart`) out of manual edits —
  always regenerate
- `very_good test --optimization` runs every file in one isolate (alphabetical
  on macOS, hash order on Linux CI), so a leaked GetIt registration can fail
  an unrelated test only on CI — reset GetIt in each file
- Running the iOS build dirties `project.pbxproj`, `Podfile.lock` and friends
  — revert them before committing
