#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PASS_COUNT=0
FAIL_COUNT=0

TMP_ROOT="$(mktemp -d)"
cleanup() {
  rm -rf -- "$TMP_ROOT"
}
trap cleanup EXIT

assert_eq() {
  local expected="$1"
  local actual="$2"
  local msg="$3"
  if [ "$expected" = "$actual" ]; then
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$msg" "$expected" "$actual" >&2
  fi
}

assert_contains() {
  local haystack="$1"
  local needle="$2"
  local msg="$3"
  if printf '%s' "$haystack" | grep -qF "$needle"; then
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf 'FAIL: %s\n  expected to contain: %s\n  actual: %s\n' "$msg" "$needle" "$haystack" >&2
  fi
}

assert_fails() {
  local msg="$1"
  shift
  if "$@" </dev/null >/dev/null 2>&1; then
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf 'FAIL: %s (expected non-zero exit)\n' "$msg" >&2
  else
    PASS_COUNT=$((PASS_COUNT + 1))
  fi
}

export HOME="$TMP_ROOT/home"
mkdir -p "$HOME/.gemini/antigravity-cli/cache" "$HOME/.gemini/antigravity-cli/brain/conv-111" "$HOME/.gemini/antigravity-cli/brain/conv-space"
export XDG_CONFIG_HOME="$HOME/.config"
export AGY_LINK_CACHE="$HOME/.gemini/antigravity-cli/cache/last_conversations.json"
export AGY_LINK_INDEX="$HOME/.config/agy-link/index"
export AGY_LINK_BRAIN_DIR="$HOME/.gemini/antigravity-cli/brain"

# Mock agy binary
MOCK_BIN="$TMP_ROOT/mock-bin"
mkdir -p "$MOCK_BIN"
cat > "$MOCK_BIN/agy" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "--conversation" ] && [ "${2:-}" = "missing-conv-id" ]; then
  printf 'error: conversation "%s" not found\n' "$2" >&2
  exit 1
fi
printf 'MOCK_AGY:%s\n' "$*"
EOF
chmod +x "$MOCK_BIN/agy"
export PATH="$MOCK_BIN:$ROOT_DIR/bin:$PATH"

# Source wrapper
# shellcheck source=../agy-link.sh disable=SC1091
source "$ROOT_DIR/agy-link.sh"

# 1. Test missing cache file
PROJ1="$TMP_ROOT/proj1"
mkdir -p "$PROJ1"
cd "$PROJ1"
assert_fails "agy-link fails when cache file is missing" agy-link

# 2. Create cache file with normal path and path with spaces
PROJ_SPACE="$TMP_ROOT/my project with spaces"
mkdir -p "$PROJ_SPACE/sub/deep"
cat > "$AGY_LINK_CACHE" <<EOF
{
  "$PROJ1": "conv-111",
  "$PROJ_SPACE": "conv-space"
}
EOF

# 3. Test agy-link from cache
out="$(agy-link)"
assert_contains "$out" "Linked $PROJ1 -> conv-111" "agy-link links from cache"
assert_eq "conv-111" "$(cat "$PROJ1/.agy-session")" ".agy-session contains conv-111"

# 4. Test overwrite protection and --force
assert_fails "agy-link refuses overwrite without --force" agy-link conv-222
agy-link --force conv-222 >/dev/null
assert_eq "conv-222" "$(cat "$PROJ1/.agy-session")" "agy-link --force overwrites"

# 5. Test path with spaces from cache
cd "$PROJ_SPACE"
out="$(agy-link)"
assert_contains "$out" "Linked $PROJ_SPACE -> conv-space" "agy-link handles spaces in path"

# 6. Test agy-status (current and inherited)
status_here="$(agy-status)"
assert_contains "$status_here" "conv-space" "agy-status shows linked ID"
cd "$PROJ_SPACE/sub/deep"
status_sub="$(agy-status)"
assert_contains "$status_sub" "inherited from parent" "agy-status notes parent inheritance"

# 7. Test agy wrapper passthrough
res="$(agy --dangerously-skip-permissions)"
assert_eq "MOCK_AGY:--conversation conv-space --dangerously-skip-permissions" "$res" "wrapper injects --conversation and passes flags"

res_c="$(agy -c)"
assert_eq "MOCK_AGY:-c" "$res_c" "wrapper does not double-inject on -c"

res_conv="$(agy --conversation custom-999 --model fast)"
assert_eq "MOCK_AGY:--conversation custom-999 --model fast" "$res_conv" "wrapper does not double-inject on --conversation"

res_subcmd="$(agy conversations list)"
assert_eq "MOCK_AGY:conversations list" "$res_subcmd" "wrapper passes through subcommands"

# 8. Test agy-list and stale cleanup
STALE_DIR="$TMP_ROOT/stale"
mkdir -p "$STALE_DIR"
cd "$STALE_DIR"
agy-link conv-stale >/dev/null
cd "$TMP_ROOT"
rm -rf -- "$STALE_DIR"
list_out="$(agy-list)"
assert_contains "$list_out" "conv-222" "agy-list shows proj1"
assert_contains "$list_out" "$PROJ_SPACE" "agy-list shows space path"
if printf '%s' "$list_out" | grep -qF "conv-stale"; then
  FAIL_COUNT=$((FAIL_COUNT + 1))
  printf 'FAIL: agy-list should clean stale entries\n' >&2
else
  PASS_COUNT=$((PASS_COUNT + 1))
fi

# 9. Test agy-unlink
cd "$PROJ1"
unlink_out="$(agy-unlink)"
assert_contains "$unlink_out" "Unlinked $PROJ1" "agy-unlink removes link"
if [ -f "$PROJ1/.agy-session" ]; then
  FAIL_COUNT=$((FAIL_COUNT + 1))
  printf 'FAIL: .agy-session should be deleted\n' >&2
else
  PASS_COUNT=$((PASS_COUNT + 1))
fi
res_unlinked="$(agy --help)"
assert_eq "MOCK_AGY:--help" "$res_unlinked" "wrapper runs plain agy when unlinked"

# 10. Test gitignore integration
GIT_PROJ="$TMP_ROOT/git-proj"
mkdir -p "$GIT_PROJ"
git -C "$GIT_PROJ" init -q
cd "$GIT_PROJ"
agy-link --gitignore conv-git >/dev/null
assert_contains "$(cat "$GIT_PROJ/.gitignore")" ".agy-session" "--gitignore adds .agy-session"

# 11. Test pure awk JSON fallback
# shellcheck source=../lib/common.sh disable=SC1091
source "$ROOT_DIR/lib/common.sh"
awk_val="$(agy_link_awk_json_get "$AGY_LINK_CACHE" "$PROJ_SPACE")"
assert_eq "conv-space" "$awk_val" "awk JSON fallback parses keys with spaces"

# 12. Test install.sh idempotency and uninstall.sh
export AGY_LINK_HOME="$HOME/.local/share/agy-link"
"$ROOT_DIR/install.sh" >/dev/null
"$ROOT_DIR/install.sh" >/dev/null
bashrc_count="$(grep -cF "agy-link/agy-link.sh" "$HOME/.bashrc")"
zshrc_count="$(grep -cF "agy-link/agy-link.sh" "$HOME/.zshrc")"
assert_eq "1" "$bashrc_count" "install.sh is idempotent for .bashrc"
assert_eq "1" "$zshrc_count" "install.sh is idempotent for .zshrc"

"$ROOT_DIR/uninstall.sh" --purge >/dev/null
bashrc_after="$(grep -cF "agy-link/agy-link.sh" "$HOME/.bashrc" || true)"
assert_eq "0" "$bashrc_after" "uninstall.sh removes source line"
if [ -d "$AGY_LINK_HOME" ]; then
  FAIL_COUNT=$((FAIL_COUNT + 1))
  printf 'FAIL: uninstall.sh should remove install dir\n' >&2
else
  PASS_COUNT=$((PASS_COUNT + 1))
fi

printf 'Tests finished: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
[ "$FAIL_COUNT" -eq 0 ]
