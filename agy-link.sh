# shellcheck shell=bash
# agy-link shell integration (bash & zsh compatible)
# Source this file from ~/.bashrc or ~/.zshrc.

_agy_link_init_path() {
  local script_dir=""
  if [ -n "${BASH_SOURCE[0]:-}" ]; then
    script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"
  elif [ -n "${ZSH_VERSION:-}" ]; then
    # shellcheck disable=SC2296
    script_dir="$(cd -- "$(dirname -- "${(%):-%x}")" 2>/dev/null && pwd)"
  else
    script_dir="${AGY_LINK_HOME:-$HOME/.local/share/agy-link}"
  fi

  local bin_dir="$script_dir/bin"
  if [ -d "$bin_dir" ]; then
    case ":$PATH:" in
      *":$bin_dir:"*) ;;
      *) export PATH="$bin_dir:$PATH" ;;
    esac
  fi
}

_agy_link_init_path
unset -f _agy_link_init_path

agy() {
  local passthrough=0
  local arg=""
  local first_arg="${1:-}"

  case "$first_arg" in
    acp|agent|agents|changelog|conversations|help|install|mcp|mic-serve|models|plugin|plugins|remote-control|update|usage)
      passthrough=1
      ;;
  esac

  if [ "$passthrough" -eq 0 ]; then
    for arg in "$@"; do
      case "$arg" in
        --conversation|--conversation=*|-c|--continue|-r|-r=*|--resume|--resume=*|--new-project|--help|-h|--version|-v)
          passthrough=1
          break
          ;;
      esac
    done
  fi

  if [ "$passthrough" -eq 1 ]; then
    command agy "$@"
    return $?
  fi

  local dir="$PWD"
  local session_dir=""
  while [ -n "$dir" ]; do
    if [ -f "$dir/.agy-session" ]; then
      session_dir="$dir"
      break
    fi
    if [ "$dir" = "/" ]; then
      break
    fi
    dir="$(dirname -- "$dir")"
  done

  if [ -z "$session_dir" ]; then
    command agy "$@"
    return $?
  fi

  local session_id=""
  IFS= read -r session_id < "$session_dir/.agy-session" || true
  session_id="${session_id//$'\r'/}"
  session_id="${session_id#"${session_id%%[![:space:]]*}"}"
  session_id="${session_id%"${session_id##*[![:space:]]}"}"

  if [ -z "$session_id" ]; then
    printf 'agy-link: warning: %s/.agy-session is empty; running plain agy.\n' "$session_dir" >&2
    command agy "$@"
    return $?
  fi

  command agy --conversation "$session_id" "$@"
  local rc=$?

  if [ "$rc" -ne 0 ]; then
    local brain_dir="${AGY_LINK_BRAIN_DIR:-$HOME/.gemini/antigravity-cli/brain}"
    if [ ! -d "$brain_dir/$session_id" ]; then
      printf 'agy-link: warning: conversation "%s" was not found (agy exited %d).\n' "$session_id" "$rc" >&2
      if [ -t 0 ] && [ -t 2 ]; then
        local reply=""
        printf 'Unlink %s/.agy-session? [y/N] ' "$session_dir" >&2
        IFS= read -r reply || true
        case "$reply" in
          y|Y|yes|YES)
            if command -v agy-unlink >/dev/null 2>&1; then
              (cd -- "$session_dir" && agy-unlink)
            else
              rm -f -- "$session_dir/.agy-session"
              printf 'agy-link: unlinked %s\n' "$session_dir" >&2
            fi
            ;;
        esac
      fi
    fi
  fi

  return "$rc"
}
