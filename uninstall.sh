#!/usr/bin/env bash
set -euo pipefail

INSTALL_DIR="${AGY_LINK_HOME:-$HOME/.local/share/agy-link}"
INDEX_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/agy-link"

remove_source_line() {
  local rc_file="$1"
  [ -f "$rc_file" ] || return 0
  if ! grep -qF "agy-link/agy-link.sh" "$rc_file" 2>/dev/null; then
    return 0
  fi
  local tmp_file
  tmp_file="$(mktemp "${rc_file}.XXXXXX")"
  grep -vF "agy-link/agy-link.sh" "$rc_file" > "$tmp_file" || true
  mv "$tmp_file" "$rc_file"
  printf 'Removed source line from %s\n' "$rc_file"
}

remove_source_line "$HOME/.bashrc"
remove_source_line "$HOME/.zshrc"

if [ -d "$INSTALL_DIR" ]; then
  rm -rf -- "$INSTALL_DIR"
  printf 'Removed %s\n' "$INSTALL_DIR"
fi

if [ "${1:-}" = "--purge" ] && [ -d "$INDEX_DIR" ]; then
  rm -rf -- "$INDEX_DIR"
  printf 'Removed %s\n' "$INDEX_DIR"
elif [ -d "$INDEX_DIR" ]; then
  printf 'Kept index at %s (pass --purge to remove it).\n' "$INDEX_DIR"
fi

printf 'Uninstalled agy-link. Restart your shell to clear the agy function.\n'
