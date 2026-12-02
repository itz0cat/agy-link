#!/usr/bin/env bash
# Shared helpers for agy-link commands.

agy_link_cache_file() {
  printf '%s\n' "${AGY_LINK_CACHE:-$HOME/.gemini/antigravity-cli/cache/last_conversations.json}"
}

agy_link_index_file() {
  printf '%s\n' "${AGY_LINK_INDEX:-${XDG_CONFIG_HOME:-$HOME/.config}/agy-link/index}"
}

agy_link_trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

agy_link_read_session() {
  local session_file="$1/.agy-session"
  local line=""
  [ -f "$session_file" ] || return 1
  IFS= read -r line < "$session_file" || [ -n "$line" ] || return 1
  line="${line%$'\r'}"
  agy_link_trim "$line"
  printf '\n'
}

agy_link_find_session_dir() {
  local dir="$1"
  while [ -n "$dir" ]; do
    if [ -f "$dir/.agy-session" ]; then
      printf '%s\n' "$dir"
      return 0
    fi
    if [ "$dir" = "/" ]; then
      break
    fi
    dir="$(dirname "$dir")"
  done
  return 1
}

# Pure awk fallback for flat JSON objects {"key": "value", ...}
agy_link_awk_json_get() {
  local json_file="$1"
  local target_key="$2"
  awk -v target="$target_key" '
    BEGIN { RS = ""; ORS = "" }
    {
      text = text $0
    }
    END {
      n = length(text)
      i = 1
      while (i <= n) {
        c = substr(text, i, 1)
        if (c == "\"") {
          # parse string
          s = ""
          i++
          while (i <= n) {
            ch = substr(text, i, 1)
            if (ch == "\\") {
              i++
              if (i <= n) {
                esc = substr(text, i, 1)
                if (esc == "n") s = s "\n"
                else if (esc == "t") s = s "\t"
                else if (esc == "r") s = s "\r"
                else s = s esc
              }
            } else if (ch == "\"") {
              break
            } else {
              s = s ch
            }
            i++
          }
          i++
          # skip whitespace
          while (i <= n && substr(text, i, 1) ~ /[ \t\r\n]/) i++
          if (substr(text, i, 1) == ":") {
            key = s
            i++
            while (i <= n && substr(text, i, 1) ~ /[ \t\r\n]/) i++
            if (substr(text, i, 1) == "\"") {
              val = ""
              i++
              while (i <= n) {
                ch = substr(text, i, 1)
                if (ch == "\\") {
                  i++
                  if (i <= n) {
                    esc = substr(text, i, 1)
                    if (esc == "n") val = val "\n"
                    else if (esc == "t") val = val "\t"
                    else if (esc == "r") val = val "\r"
                    else val = val esc
                  }
                } else if (ch == "\"") {
                  break
                } else {
                  val = val ch
                }
                i++
              }
              if (key == target) {
                print val
                exit 0
              }
            }
          }
        }
        i++
      }
    }
  ' "$json_file"
}

agy_link_json_get_key() {
  local json_file="$1"
  local key="$2"

  if [ ! -f "$json_file" ]; then
    return 2
  fi

  if command -v jq >/dev/null 2>&1; then
    jq -r --arg k "$key" '.[$k] // empty' "$json_file" 2>/dev/null
    return $?
  fi

  if command -v python3 >/dev/null 2>&1; then
    python3 -c '
import json, sys
try:
    with open(sys.argv[1], "r", encoding="utf-8") as f:
        data = json.load(f)
    if isinstance(data, dict):
        val = data.get(sys.argv[2], "")
        if val is not None:
            print(val)
except Exception:
    sys.exit(1)
' "$json_file" "$key"
    return $?
  fi

  if command -v awk >/dev/null 2>&1; then
    agy_link_awk_json_get "$json_file" "$key"
    return 0
  fi

  printf 'agy-link: jq is required to parse %s (no fallback parser available). Please install jq.\n' "$json_file" >&2
  return 3
}

agy_link_index_clean() {
  local index_file
  index_file="$(agy_link_index_file)"
  [ -f "$index_file" ] || return 0

  local tmp_file
  tmp_file="$(mktemp "${index_file}.XXXXXX")" || return 1

  local line id path current_id
  while IFS= read -r line || [ -n "$line" ]; do
    [ -n "$line" ] || continue
    id="${line%%$'\t'*}"
    path="${line#*$'\t'}"
    if [ -z "$id" ] || [ -z "$path" ] || [ "$id" = "$line" ]; then continue; fi
    if [ -d "$path" ] && [ -f "$path/.agy-session" ]; then
      current_id="$(agy_link_read_session "$path" 2>/dev/null || true)"
      if [ -n "$current_id" ]; then
        printf '%s\t%s\n' "$current_id" "$path" >> "$tmp_file"
      fi
    fi
  done < "$index_file"

  mv "$tmp_file" "$index_file"
}

agy_link_index_update() {
  local new_id="$1"
  local target_dir="$2"
  local index_file index_dir tmp_file
  index_file="$(agy_link_index_file)"
  index_dir="$(dirname "$index_file")"
  mkdir -p "$index_dir"

  tmp_file="$(mktemp "${index_dir}/index.XXXXXX")" || return 1

  if [ -f "$index_file" ]; then
    local line id path current_id
    while IFS= read -r line || [ -n "$line" ]; do
      [ -n "$line" ] || continue
      id="${line%%$'\t'*}"
      path="${line#*$'\t'}"
      if [ -z "$id" ] || [ -z "$path" ] || [ "$id" = "$line" ]; then continue; fi
      [ "$path" = "$target_dir" ] && continue
      if [ -d "$path" ] && [ -f "$path/.agy-session" ]; then
        current_id="$(agy_link_read_session "$path" 2>/dev/null || true)"
        if [ -n "$current_id" ]; then
          printf '%s\t%s\n' "$current_id" "$path" >> "$tmp_file"
        fi
      fi
    done < "$index_file"
  fi

  printf '%s\t%s\n' "$new_id" "$target_dir" >> "$tmp_file"
  mv "$tmp_file" "$index_file"
}

agy_link_index_remove() {
  local target_dir="$1"
  local index_file index_dir tmp_file
  index_file="$(agy_link_index_file)"
  [ -f "$index_file" ] || return 0
  index_dir="$(dirname "$index_file")"
  tmp_file="$(mktemp "${index_dir}/index.XXXXXX")" || return 1

  local line id path current_id
  while IFS= read -r line || [ -n "$line" ]; do
    [ -n "$line" ] || continue
    id="${line%%$'\t'*}"
    path="${line#*$'\t'}"
    if [ -z "$id" ] || [ -z "$path" ] || [ "$id" = "$line" ]; then continue; fi
    [ "$path" = "$target_dir" ] && continue
    if [ -d "$path" ] && [ -f "$path/.agy-session" ]; then
      current_id="$(agy_link_read_session "$path" 2>/dev/null || true)"
      if [ -n "$current_id" ]; then
        printf '%s\t%s\n' "$current_id" "$path" >> "$tmp_file"
      fi
    fi
  done < "$index_file"

  mv "$tmp_file" "$index_file"
}
