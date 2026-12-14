#!/usr/bin/env bash
# claude-toolkit installer
# Symlinks hooks into ~/.claude/hooks/, merges settings, installs project
# instructions, and discovers your project paths on disk.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_DIR="$HOME/.claude"
HOOKS_DIR="$CLAUDE_DIR/hooks"
PROJECTS_DIR="$CLAUDE_DIR/projects"
REPOS_CONF="$SCRIPT_DIR/repos.conf"

# The env var namespace used for discovered repo paths. Per-project env vars
# are emitted as ${ENV_PREFIX}_<UPPER_SHORTNAME>=/abs/path.
ENV_PREFIX="${ENV_PREFIX:-PROJECT_REPO}"

echo "=== claude-toolkit installer ==="
echo ""

# --- Prerequisites ---
# Set SKIP_CLAUDE_CHECK=1 to skip the claude CLI check (useful in CI and
# when validating the installer in an environment that doesn't run Claude).
MISSING=()
command -v jq >/dev/null 2>&1 || MISSING+=("jq")
command -v gh >/dev/null 2>&1 || MISSING+=("gh (GitHub CLI)")
if [ "${SKIP_CLAUDE_CHECK:-}" != "1" ]; then
  command -v claude >/dev/null 2>&1 || MISSING+=("claude (Claude Code CLI)")
fi

if [ ${#MISSING[@]} -gt 0 ]; then
  echo "ERROR: Missing prerequisites:"
  for dep in "${MISSING[@]}"; do
    echo "  - $dep"
  done
  echo ""
  echo "  brew install jq gh"
  echo "  Claude Code: https://code.claude.com/docs/en/overview"
  exit 1
fi

# --- Directories ---
mkdir -p "$HOOKS_DIR"
echo "[1/6] Directories ready"

# --- Hooks ---
echo "[2/6] Symlinking hooks..."
for hook in "$SCRIPT_DIR/hooks/"*.sh; do
  name=$(basename "$hook")
  target="$HOOKS_DIR/$name"
  if [ -L "$target" ]; then
    rm "$target"
  elif [ -f "$target" ]; then
    echo "  WARNING: $target exists (not a symlink). Backing up to ${target}.bak"
    mv "$target" "${target}.bak"
  fi
  ln -s "$hook" "$target"
  echo "  $name -> linked"
done
chmod +x "$SCRIPT_DIR/hooks/"*.sh

# --- /ship-pipeline CLI wrappers on PATH ---
BIN_DIR="$HOME/.local/bin"
mkdir -p "$BIN_DIR"
chmod +x "$SCRIPT_DIR/scripts/"*.sh
for pair in "ship-state.sh:ship-state" "ship-loop.sh:ship-loop" "ship-loop.sh:ship-up" "ship-loop.sh:ship-down" \
            "ship-loop.sh:ship-work" "ship-watch.sh:ship-watch" "ship-tick.sh:ship-tick" "ship-publish.sh:ship-publish" \
            "ship-qa.sh:ship-qa" "ship-media.sh:ship-media" "ship-jira.sh:ship-jira"; do
  src="$SCRIPT_DIR/scripts/${pair%%:*}"
  target="$BIN_DIR/${pair##*:}"
  [ -f "$src" ] || continue
  if [ -L "$target" ]; then
    rm "$target"
  elif [ -e "$target" ]; then
    echo "  WARNING: $target exists (not a symlink). Leaving it alone."
    continue
  fi
  ln -s "$src" "$target"
done
echo "  /ship-pipeline commands linked into $BIN_DIR"
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) echo "  WARNING: $BIN_DIR is not on your PATH. Add: export PATH=\"\$HOME/.local/bin:\$PATH\"" ;;
esac

# --- Settings merge ---
echo "[3/6] Configuring hooks in settings.json..."
SETTINGS_FILE="$CLAUDE_DIR/settings.json"
TEMPLATE="$SCRIPT_DIR/templates/settings.json"

if [ -f "$SETTINGS_FILE" ]; then
  EXISTING=$(cat "$SETTINGS_FILE")
  HOOKS_JSON=$(jq '.hooks' "$TEMPLATE")
  STATUSLINE_JSON=$(jq '.statusLine' "$TEMPLATE")
  PERMISSIONS_JSON=$(jq '.permissions' "$TEMPLATE")

  echo "$EXISTING" | jq \
    --argjson hooks "$HOOKS_JSON" \
    --argjson statusLine "$STATUSLINE_JSON" \
    --argjson permissions "$PERMISSIONS_JSON" \
    '. + {hooks: $hooks, statusLine: $statusLine, permissions: $permissions}' \
    > "${SETTINGS_FILE}.tmp" && mv "${SETTINGS_FILE}.tmp" "$SETTINGS_FILE"
  echo "  Merged hooks into existing settings.json"
else
  cp "$TEMPLATE" "$SETTINGS_FILE"
  echo "  Created settings.json from template"
fi

# --- Repo discovery ---
echo "[4/6] Discovering repo locations..."
ENV_PREFIX="$ENV_PREFIX" bash "$SCRIPT_DIR/scripts/discover-repos.sh" "$@"

ENV_FILE="$CLAUDE_DIR/project-repos.env"
# shellcheck source=/dev/null
[ -f "$ENV_FILE" ] && source "$ENV_FILE"

# --- Project instruction symlinks ---
echo "[5/6] Installing project-specific instructions..."
LINKED=0
# shellcheck disable=SC2034  # github_repo is part of the record but unused here
while IFS='|' read -r shortname github_repo project_file rest; do
  [[ "$shortname" =~ ^#.*$ || -z "$shortname" ]] && continue
  shortname=$(echo "$shortname" | xargs)
  project_file=$(echo "$project_file" | xargs)
  [ -z "$project_file" ] && continue

  varname="${ENV_PREFIX}_$(echo "$shortname" | tr '[:lower:]' '[:upper:]' | tr '-' '_')"
  repo_path="${!varname:-}"

  if [ -z "$repo_path" ] || [ ! -d "$repo_path" ]; then
    continue
  fi

  encoded=$(echo "$repo_path" | sed 's|/|-|g')
  target_dir="$PROJECTS_DIR/$encoded"
  mkdir -p "$target_dir"

  source_file="$SCRIPT_DIR/projects/$project_file"
  target_file="$target_dir/CLAUDE.md"

  if [ ! -f "$source_file" ]; then
    continue
  fi

  if [ -L "$target_file" ]; then
    rm "$target_file"
  elif [ -f "$target_file" ]; then
    if ! grep -q "claude-toolkit" "$target_file" 2>/dev/null; then
      echo "  WARNING: $target_file exists with custom content. Skipping $shortname."
      continue
    fi
    rm "$target_file"
  fi

  ln -s "$source_file" "$target_file"
  echo "  $shortname -> $target_file"
  LINKED=$((LINKED + 1))
done < "$REPOS_CONF"
echo "  $LINKED project instruction files linked"

if [ -x "$SCRIPT_DIR/scripts/check-registry-sync.sh" ]; then
  if ! SYNC_OUT=$("$SCRIPT_DIR/scripts/check-registry-sync.sh" 2>&1); then
    echo ""
    echo "  WARNING: the AGENTS.md registry table and repos.conf disagree:"
    printf '%s\n' "$SYNC_OUT" | sed 's/^/    /'
  fi
fi

# --- Summary ---
echo ""
echo "[6/6] Installation complete!"
echo ""
SKILL_COUNT=$(find "$SCRIPT_DIR/.claude/skills" -name "SKILL.md" 2>/dev/null | wc -l | tr -d ' ')
AGENT_COUNT=$(find "$SCRIPT_DIR/.claude/agents" -name "*.md" 2>/dev/null | wc -l | tr -d ' ')
HOOK_COUNT=$(find "$SCRIPT_DIR/hooks" -name "*.sh" | wc -l | tr -d ' ')

echo "=== Installed ==="
echo "  - $HOOK_COUNT hooks symlinked to ~/.claude/hooks/"
echo "  - $LINKED project instructions symlinked to ~/.claude/projects/"
echo "  - Hook config merged into ~/.claude/settings.json"
echo "  - $SKILL_COUNT skills available (.claude/skills/)"
echo "  - $AGENT_COUNT agents available (.claude/agents/)"
echo "  - Repo paths resolved to ~/.claude/project-repos.env + .json"
echo ""
echo "=== Customising repo paths ==="
echo "  Repos are auto-discovered in \$HOME, \$HOME/code, \$HOME/projects, etc."
echo "    export PROJECT_REPOS_DIR=/path/to/your/repos && ./install.sh"
echo "    ./install.sh --search-dir /custom/path"
echo "    ./install.sh --deep-scan     # scan git remotes (slower)"
echo "  Per-repo overrides go in ~/.claude/project-repos.local.env, e.g.:"
echo "    ${ENV_PREFIX}_API=/custom/path/to/api-repo"
echo ""
echo "=== Next steps ==="
echo "  1. Edit repos.conf and the registry table in AGENTS.md to list your projects,"
echo "     then re-run ./install.sh (scripts/check-registry-sync.sh checks they agree)"
echo "  2. Edit projects/*.md to describe each project's stack and conventions"
echo "  3. (Optional) Configure MCP servers (see docs/MCP-SETUP.md)"
echo "  4. Start Claude Code from this directory:  claude"
echo ""
