#!/usr/bin/env bash
set -euo pipefail

REPO_OWNER="itz0cat"
REPO_NAME="agy-link"
INSTALL_DIR="${AGY_LINK_HOME:-$HOME/.local/share/agy-link}"
# shellcheck disable=SC2016
SOURCE_LINE='[ -f "$HOME/.local/share/agy-link/agy-link.sh" ] && source "$HOME/.local/share/agy-link/agy-link.sh"'

SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
fi

cleanup_dir=""
cleanup() {
  if [ -n "$cleanup_dir" ] && [ -d "$cleanup_dir" ]; then
    rm -rf -- "$cleanup_dir"
  fi
}
trap cleanup EXIT

if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/agy-link.sh" ] && [ -d "$SCRIPT_DIR/bin" ]; then
  src_dir="$SCRIPT_DIR"
else
  cleanup_dir="$(mktemp -d)"
  if command -v curl >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
    curl -fsSL "https://github.com/${REPO_OWNER}/${REPO_NAME}/archive/refs/heads/main.tar.gz" \
      | tar -xz -C "$cleanup_dir" --strip-components=1
    src_dir="$cleanup_dir"
  elif command -v git >/dev/null 2>&1; then
    git clone --depth 1 "https://github.com/${REPO_OWNER}/${REPO_NAME}.git" "$cleanup_dir/repo"
    src_dir="$cleanup_dir/repo"
  else
    printf 'agy-link installer: need curl+tar or git to download files.\n' >&2
    exit 1
  fi
fi

mkdir -p "$INSTALL_DIR/bin" "$INSTALL_DIR/lib"
cp "$src_dir/agy-link.sh" "$INSTALL_DIR/agy-link.sh"
cp "$src_dir/lib/common.sh" "$INSTALL_DIR/lib/common.sh"
cp "$src_dir/bin/agy-link" "$INSTALL_DIR/bin/agy-link"
cp "$src_dir/bin/agy-unlink" "$INSTALL_DIR/bin/agy-unlink"
cp "$src_dir/bin/agy-status" "$INSTALL_DIR/bin/agy-status"
cp "$src_dir/bin/agy-list" "$INSTALL_DIR/bin/agy-list"
cp "$src_dir/uninstall.sh" "$INSTALL_DIR/uninstall.sh"

chmod +x \
  "$INSTALL_DIR/bin/agy-link" \
  "$INSTALL_DIR/bin/agy-unlink" \
  "$INSTALL_DIR/bin/agy-status" \
  "$INSTALL_DIR/bin/agy-list" \
  "$INSTALL_DIR/uninstall.sh"

add_source_line() {
  local rc_file="$1"
  if [ ! -f "$rc_file" ]; then
    touch "$rc_file"
  fi
  if grep -qF "agy-link/agy-link.sh" "$rc_file" 2>/dev/null; then
    printf 'Already configured in %s\n' "$rc_file"
    return 0
  fi
  if [ -s "$rc_file" ]; then
    local last_char=""
    last_char="$(tail -c 1 "$rc_file" || true)"
    if [ -n "$last_char" ]; then
      printf '\n' >> "$rc_file"
    fi
  fi
  printf '%s\n' "$SOURCE_LINE" >> "$rc_file"
  printf 'Added source line to %s\n' "$rc_file"
}

add_source_line "$HOME/.bashrc"
add_source_line "$HOME/.zshrc"

printf '\nInstalled agy-link to %s\n' "$INSTALL_DIR"
printf 'Restart your shell or run:\n  source "%s/agy-link.sh"\n' "$INSTALL_DIR"
