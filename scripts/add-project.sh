#!/usr/bin/env bash
# Register a project with the toolkit: detect its stack, then add it to repos.conf,
# the AGENTS.md registry table and a starter projects/<name>.md.
#
# Usage:
#   scripts/add-project.sh <path-to-repo> [--name short] [--jira PREFIX-] [--base branch] [--dry-run]
#   scripts/add-project.sh --remove-examples
#
# Written for bash 3.2 (macOS system bash).

set -euo pipefail

TOOLKIT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONF="${REGISTRY_CONF:-$TOOLKIT_DIR/repos.conf}"
TABLE_MD="${REGISTRY_TABLE_MD:-$TOOLKIT_DIR/AGENTS.md}"
PROJECTS_DIR="${REGISTRY_PROJECTS_DIR:-$TOOLKIT_DIR/projects}"

usage() { sed -n '5,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit "${1:-2}"; }

table_last_row() {
    awk '/^\| *Shortname *\|/ { t = 1; next } t && /^\|/ { last = NR; next } t { exit } END { if (last) print last }' "$TABLE_MD"
}

remove_examples() {
    local removed=0 short repo pfile
    while IFS='|' read -r short repo pfile _rest; do
        case "$short" in \#*|"") continue ;; esac
        case "$repo" in demo-*) ;; *) continue ;; esac
        grep -vE "^${short}\|${repo}\|" "$CONF" >"$CONF.tmp" && mv "$CONF.tmp" "$CONF"
        grep -vE "^\| *${short} *\| *${repo} *\|" "$TABLE_MD" >"$TABLE_MD.tmp" && mv "$TABLE_MD.tmp" "$TABLE_MD"
        if [ -n "$pfile" ] && [ -f "$PROJECTS_DIR/$pfile" ] && grep -q "^# ${repo}\b" "$PROJECTS_DIR/$pfile"; then
            rm "${PROJECTS_DIR:?}/${pfile:?}"
        fi
        echo "  removed example '$short' ($repo)"
        removed=$((removed + 1))
    done < <(grep -vE '^[[:space:]]*(#|$)' "$CONF")
    echo "$removed example projects removed"
}

[ $# -ge 1 ] || usage
if [ "$1" = "--remove-examples" ]; then remove_examples; exit 0; fi
case "$1" in -h|--help) usage 0 ;; esac

REPO_PATH="$(cd "$1" && pwd)"; shift
NAME="" JIRA="—" BASE="" DRY=false
while [ $# -gt 0 ]; do
    case "$1" in
        --name) NAME="$2"; shift 2 ;;
        --jira) JIRA="$2"; shift 2 ;;
        --base) BASE="$2"; shift 2 ;;
        --dry-run) DRY=true; shift ;;
        *) usage ;;
    esac
done

remote="$(git -C "$REPO_PATH" remote get-url origin 2>/dev/null || true)"
if [ -n "$remote" ]; then
    REPO="$(printf '%s' "$remote" | sed -E 's#(\.git)?/?$##; s#^.*[:/]([^/:]+/[^/]+)$#\1#')"
else
    REPO="$(basename "$REPO_PATH")"
fi
[ -n "$NAME" ] || NAME="$(basename "$REPO" | tr '[:upper:]_' '[:lower:]-')"
if [ -z "$BASE" ]; then
    BASE="$(git -C "$REPO_PATH" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##' || true)"
    [ -n "$BASE" ] || BASE="main"
fi

if grep -qE "^${NAME}\|" "$CONF"; then
    echo "'$NAME' is already in $(basename "$CONF"); pick another --name" >&2
    exit 1
fi

has() { [ -e "$REPO_PATH/$1" ]; }
has_glob() { compgen -G "$REPO_PATH/$1" >/dev/null; }
pkg_has() { has package.json && grep -q "\"$1\"" "$REPO_PATH/package.json"; }
script_has() { has package.json && python3 -c 'import json,sys; sys.exit(0 if sys.argv[2] in json.load(open(sys.argv[1])).get("scripts",{}) else 1)' "$REPO_PATH/package.json" "$1"; }

TECH="" BUILD="" CMDS=""
add_cmd() { CMDS="${CMDS}| $1 | \`$2\` |"$'\n'; }

if has pubspec.yaml; then
    fl=""; { has .fvmrc || has .fvm; } && fl="fvm "
    if grep -q 'sdk: flutter' "$REPO_PATH/pubspec.yaml"; then
        TECH="Flutter${fl:+ (FVM)}"; BUILD="${fl}flutter"
        add_cmd "Get deps" "${fl}flutter pub get"; add_cmd "Analyze" "${fl}flutter analyze"
        add_cmd "Format" "${fl}dart format ."; add_cmd "Tests" "${fl}flutter test"
    else
        TECH="Dart"; BUILD="${fl}dart"
        add_cmd "Analyze" "${fl}dart analyze"; add_cmd "Tests" "${fl}dart test"
    fi
elif has package.json; then
    pm=npm
    if has pnpm-lock.yaml; then pm=pnpm; elif has yarn.lock; then pm=yarn; elif has bun.lockb || has bun.lock; then pm=bun; fi
    fw="Node"
    if pkg_has expo || pkg_has react-native; then fw="React Native"; elif pkg_has next; then fw="Next.js"; elif pkg_has react; then fw="React"; fi
    lang=JavaScript; has tsconfig.json && lang=TypeScript
    TECH="$lang / $fw ($pm)"; BUILD="$pm"
    for s in dev build test lint typecheck format check; do
        if script_has "$s"; then add_cmd "$s" "$pm run $s"; fi
    done
elif has build.gradle.kts || has build.gradle; then
    if has_glob "*/src/main/AndroidManifest.xml" || has_glob "app/src/main/AndroidManifest.xml"; then TECH="Android (Gradle)"; else TECH="Kotlin/JVM (Gradle)"; fi
    BUILD="./gradlew"
    add_cmd "Build" "./gradlew build"; add_cmd "Tests" "./gradlew test"
    grep -rqs detekt "$REPO_PATH"/build.gradle* && add_cmd "Detekt" "./gradlew detekt"
    grep -rqs ktlint "$REPO_PATH"/build.gradle* && add_cmd "ktlint" "./gradlew ktlintCheck"
elif has Package.swift || has_glob "*.xcodeproj" || has_glob "*.xcworkspace"; then
    TECH="Swift / iOS"; BUILD="xcodebuild"
    if has Package.swift; then add_cmd "Build" "swift build"; add_cmd "Tests" "swift test"; else add_cmd "Tests" "xcodebuild test -scheme <scheme> -destination 'platform=iOS Simulator,name=<device>'"; fi
    has .swiftlint.yml && add_cmd "Lint" "swiftlint"
elif has pyproject.toml || has requirements.txt; then
    runner=""; has uv.lock && runner="uv run "; has poetry.lock && runner="poetry run "
    TECH="Python${runner:+ (${runner%% *})}"; BUILD="${runner:-python -m }pytest"
    add_cmd "Tests" "${runner}pytest"
    grep -qs ruff "$REPO_PATH/pyproject.toml" && add_cmd "Lint" "${runner}ruff check ."
    grep -qs mypy "$REPO_PATH/pyproject.toml" && add_cmd "Types" "${runner}mypy ."
elif has go.mod; then
    TECH="Go"; BUILD="go"; add_cmd "Build" "go build ./..."; add_cmd "Tests" "go test ./..."; add_cmd "Vet" "go vet ./..."
elif has Cargo.toml; then
    TECH="Rust (cargo)"; BUILD="cargo"; add_cmd "Tests" "cargo test"; add_cmd "Lint" "cargo clippy -- -D warnings"; add_cmd "Format" "cargo fmt --check"
elif has composer.json; then
    TECH="PHP (composer)"; BUILD="composer"; add_cmd "Tests" "vendor/bin/phpunit"
elif has Gemfile; then
    TECH="Ruby (bundler)"; BUILD="bundle"; add_cmd "Tests" "bundle exec rspec"
elif has_glob "*.tf"; then
    TECH="Terraform"; BUILD="terraform"; add_cmd "Validate" "terraform validate"; add_cmd "Format" "terraform fmt -check"
else
    TECH="unknown"; BUILD="—"
fi

PFILE="$NAME.md"
ROW="$NAME|$REPO|$PFILE||$TECH|$BASE|$JIRA|$BUILD"
TROW="| $NAME | $REPO | $TECH | $BASE | $JIRA | $BUILD |"

PROJECT_MD="# $REPO — $TECH

Loaded by the claude-toolkit when Claude Code runs inside the \`$NAME\` project.
Generated by \`scripts/add-project.sh\`; check the commands and add the repo's conventions.

## Stack

- **Tech:** $TECH
- **Base branch:** \`$BASE\`
- **Ticket prefix:** \`$JIRA\`

## Commands

| Task | Command |
|------|---------|
${CMDS:-| (none detected) | add the build, test and lint commands |
}
Run the lint/analyze and test commands above before every commit; CI treats warnings as failures.

## Conventions

- Read the repo's own \`CLAUDE.md\` / \`AGENTS.md\` / \`CONTRIBUTING.md\` first if it has one.
- Branch: \`{type}/{TICKET-KEY}-{slug}\`. Commit and PR title: \`type: description (TICKET-KEY)\`.
- Follow the repo's PR template if it has one (\`.github/pull_request_template.md\`).
"

if [ "$DRY" = true ]; then
    echo "repos.conf row:  $ROW"
    echo "AGENTS.md row:   $TROW"
    echo "--- projects/$PFILE ---"
    printf '%s' "$PROJECT_MD"
    exit 0
fi

[ -e "$PROJECTS_DIR/$PFILE" ] && { echo "projects/$PFILE already exists" >&2; exit 1; }
printf '%s\n' "$ROW" >>"$CONF"
printf '%s' "$PROJECT_MD" >"$PROJECTS_DIR/$PFILE"
last="$(table_last_row)"
if [ -n "$last" ]; then
    awk -v n="$last" -v row="$TROW" '{ print } NR == n { print row }' "$TABLE_MD" >"$TABLE_MD.tmp" && mv "$TABLE_MD.tmp" "$TABLE_MD"
else
    echo "  no registry table found in $(basename "$TABLE_MD"); add this row by hand: $TROW" >&2
fi

echo "Added '$NAME' ($REPO, $TECH)"
echo "  - repos.conf, AGENTS.md table, projects/$PFILE"
echo "Next: review projects/$PFILE, then run ./install.sh to link it into the project."
