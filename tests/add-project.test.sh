#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK:?}"' EXIT
fails=0
check() { if eval "$2"; then echo "ok - $1"; else echo "FAIL - $1"; fails=$((fails + 1)); fi; }

cp "$ROOT/repos.conf" "$ROOT/AGENTS.md" "$WORK/"
mkdir -p "$WORK/projects" && cp "$ROOT"/projects/*.md "$WORK/projects/"
export REGISTRY_CONF="$WORK/repos.conf" REGISTRY_TABLE_MD="$WORK/AGENTS.md" REGISTRY_PROJECTS_DIR="$WORK/projects"

mkdir -p "$WORK/repos/shop-app" "$WORK/repos/web-ui"
printf 'name: shop\ndependencies:\n  flutter:\n    sdk: flutter\n' >"$WORK/repos/shop-app/pubspec.yaml"
: >"$WORK/repos/shop-app/.fvmrc"
printf '{"dependencies":{"next":"15"},"scripts":{"lint":"x","test":"y"}}\n' >"$WORK/repos/web-ui/package.json"
: >"$WORK/repos/web-ui/pnpm-lock.yaml"; : >"$WORK/repos/web-ui/tsconfig.json"
git -C "$WORK/repos/web-ui" init -q && git -C "$WORK/repos/web-ui" remote add origin git@github.com:acme/web-ui.git

bash "$ROOT/scripts/add-project.sh" --remove-examples >/dev/null
check "examples removed from repos.conf" '! grep -q "|demo-" "$REGISTRY_CONF"'
check "examples removed from table" '! grep -q "| demo-" "$REGISTRY_TABLE_MD"'

bash "$ROOT/scripts/add-project.sh" "$WORK/repos/shop-app" --jira SHOP- >/dev/null
bash "$ROOT/scripts/add-project.sh" "$WORK/repos/web-ui" >/dev/null
check "flutter + fvm detected" 'grep -q "^shop-app|shop-app|shop-app.md||Flutter (FVM)|main|SHOP-|fvm flutter$" "$REGISTRY_CONF"'
check "owner/repo from remote, pnpm + next" 'grep -q "^web-ui|acme/web-ui|web-ui.md||TypeScript / Next.js (pnpm)|" "$REGISTRY_CONF"'
check "only existing scripts listed" 'grep -q "pnpm run lint" "$WORK/projects/web-ui.md" && ! grep -q "pnpm run build" "$WORK/projects/web-ui.md"'
check "duplicate name refused" '! bash "$ROOT/scripts/add-project.sh" "$WORK/repos/web-ui" >/dev/null 2>&1'
check "registry stays in sync" 'bash "$ROOT/scripts/check-registry-sync.sh" >/dev/null'

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
