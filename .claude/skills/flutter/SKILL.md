---
name: flutter
description: Build, test, or analyze a Flutter project
when_to_use: User asks to run tests, analyze or build in a Flutter project.
disable-model-invocation: false
argument-hint: "<build|test|analyze> <shortname> [test-path]"
---

## Flutter Build / Test / Analyze

**Arguments:** $ARGUMENTS

Resolve project paths from `~/.claude/project-repos.json`. Any registry
entry with `pubspec.yaml` at the root is treated as a Flutter project.

## Actions

### `build`

```bash
cd {repo-path} && fvm flutter build
```

If the build fails on missing dependencies, run `fvm flutter pub get` first.
If codegen outputs are missing (`*.g.dart`, `*.freezed.dart`), run:

```bash
fvm dart run build_runner build --delete-conflicting-outputs
```

If the project wraps code generation in a `Makefile` or script target,
prefer that target.

### `test`

```bash
# all tests
cd {repo-path} && fvm flutter test

# a single file or pattern
fvm flutter test path/to/some_test.dart
```

Projects with `Makefile` usually expose `make test` — prefer when present.

- **A new test file can break an unrelated test on CI only.** `very_good
  test --optimization` bundles every file into one isolate, ordered
  alphabetically on macOS but by hash on Linux, so a leaked GetIt
  registration surfaces elsewhere. Look for `registerSingleton` in `setUp`
  without a matching reset; each file should `await getIt.reset()`.
- **Pure logic can be tested without the app's test config**: keep it free of
  Flutter imports and run `fvm dart test <file>`, which skips
  `flutter_test_config.dart` (and the DI graph it loads).
- Two concurrent Gradle builds (`flutter run` + `flutter build apk`) share
  one Android output dir and corrupt each other — wait for one to finish.

### `analyze`

```bash
cd {repo-path} && fvm flutter analyze
```

**Fix every analyzer diagnostic**, including `info`-level warnings (import
ordering, unnecessary lambdas, discarded futures) — CI treats them all as
failures.

If the project's validate target runs `dart fix --apply`, it can rewrite
files outside your diff. Check `git diff --name-only` afterwards and stage
only what you meant to change. Don't run `flutter clean` on a branch whose
generated files are committed — it deletes them all.

An iOS `** BUILD FAILED **` followed by a wall of deprecation warnings
usually hides a Dart compile error further down
(`Target kernel_snapshot_program failed`) — scroll past the warnings,
often to a stale generated l10n getter.

## Process

1. Parse arguments: action, project shortname, optional test path
2. Read `~/.claude/project-repos.json` to resolve the project path
3. `cd` to the path
4. Run the command
5. Report success/failure with error details (trimmed to the relevant lines)
