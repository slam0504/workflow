#!/usr/bin/env bash
# Shared CLI internationalization (i18n) helper library
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning

_wf_i18n_resolve_dir() {
  local target="$1"
  local dir link
  while [ -L "$target" ]; do
    dir=$(cd -P "$(dirname "$target")" && pwd) || return 1
    link=$(readlink "$target") || return 1
    case "$link" in
      /*) target="$link" ;;
      *) target="${dir%/}/${link}" ;;
    esac
  done
  cd -P "$(dirname "$target")" && pwd
}

_wf_i18n_lib_dir=$(_wf_i18n_resolve_dir "${BASH_SOURCE[0]}")
WF_I18N_ROOT=$(cd -P "${_wf_i18n_lib_dir}/.." && pwd)
unset _wf_i18n_lib_dir

wf_i18n_locales_dir() {
  local d="${WORKFLOW_LOCALES_DIR:-${WF_I18N_ROOT}/locales}"
  while [ "${#d}" -gt 1 ]; do
    case "$d" in
      */) d="${d%/}" ;;
      *) break ;;
    esac
  done
  printf '%s\n' "$d"
}

_wf_i18n_valid_locale_id() {
  local id="${1:-}"
  case "$id" in
    "") return 1 ;;
    [A-Za-z0-9]*)
      case "$id" in
        *[!A-Za-z0-9_-]*) return 1 ;;
        *) return 0 ;;
      esac
      ;;
    *) return 1 ;;
  esac
}

_wf_i18n_normalize_raw() {
  local raw="${1:-}"
  local lower locales_dir repo_locales cand base_raw base_lower

  if [ -z "$raw" ]; then
    printf 'en\n'
    return 0
  fi

  # Reject unsafe characters and traversal patterns before any filesystem probe
  case "$raw" in
    */*|*..*|*[!A-Za-z0-9_.@-]*)
      printf 'en\n'
      return 0
      ;;
  esac

  raw="${raw%%.*}"
  raw="${raw%%@*}"
  raw="${raw//_/-}"

  case "$raw" in
    "")
      printf 'en\n'
      return 0
      ;;
    [A-Za-z0-9]*)
      case "$raw" in
        *[!A-Za-z0-9-]*)
          printf 'en\n'
          return 0
          ;;
      esac
      ;;
    *)
      printf 'en\n'
      return 0
      ;;
  esac

  lower=$(printf '%s' "$raw" | LC_ALL=C tr '[:upper:]' '[:lower:]')

  case "$lower" in
    c|posix|en|en-*)
      printf 'en\n'
      return 0
      ;;
    zh|zh-tw|zh-hk|zh-mo|zh-hant|zh-hant-*)
      printf 'zh-TW\n'
      return 0
      ;;
  esac

  locales_dir=$(wf_i18n_locales_dir)
  repo_locales="${WF_I18N_ROOT}/locales"

  for cand in "$raw" "$lower"; do
    if _wf_i18n_valid_locale_id "$cand"; then
      if [ -f "${locales_dir}/${cand}.sh" ] && [ -r "${locales_dir}/${cand}.sh" ]; then
        printf '%s\n' "$cand"
        return 0
      fi
      if [ "$locales_dir" != "$repo_locales" ] && [ -f "${repo_locales}/${cand}.sh" ] && [ -r "${repo_locales}/${cand}.sh" ]; then
        printf '%s\n' "$cand"
        return 0
      fi
    fi
  done

  case "$raw" in
    *-*)
      base_raw="${raw%%-*}"
      base_lower="${lower%%-*}"
      for cand in "$base_raw" "$base_lower"; do
        if _wf_i18n_valid_locale_id "$cand"; then
          if [ -f "${locales_dir}/${cand}.sh" ] && [ -r "${locales_dir}/${cand}.sh" ]; then
            printf '%s\n' "$cand"
            return 0
          fi
          if [ "$locales_dir" != "$repo_locales" ] && [ -f "${repo_locales}/${cand}.sh" ] && [ -r "${repo_locales}/${cand}.sh" ]; then
            printf '%s\n' "$cand"
            return 0
          fi
        fi
      done
      ;;
  esac

  printf 'en\n'
  return 0
}

wf_detect_lang() {
  local raw=""
  if [ -n "${WORKFLOW_LANG:-}" ]; then
    raw="$WORKFLOW_LANG"
  elif [ -n "${LC_ALL:-}" ]; then
    raw="$LC_ALL"
  elif [ -n "${LC_MESSAGES:-}" ]; then
    raw="$LC_MESSAGES"
  elif [ -n "${LANG:-}" ]; then
    raw="$LANG"
  fi
  _wf_i18n_normalize_raw "$raw"
}

wf_i18n_init() {
  local locales_dir repo_en custom_en locale_file

  WF_LANG=$(wf_detect_lang)
  locales_dir=$(wf_i18n_locales_dir)
  repo_en="${WF_I18N_ROOT}/locales/en.sh"
  custom_en="${locales_dir}/en.sh"

  if [ -f "$repo_en" ] && [ -r "$repo_en" ]; then
    # shellcheck disable=SC1090
    source "$repo_en"
  fi
  if [ "$custom_en" != "$repo_en" ] && [ -f "$custom_en" ] && [ -r "$custom_en" ]; then
    # shellcheck disable=SC1090
    source "$custom_en"
  fi

  if [ "$WF_LANG" != "en" ] && _wf_i18n_valid_locale_id "$WF_LANG"; then
    locale_file="${locales_dir}/${WF_LANG}.sh"
    if [ ! -f "$locale_file" ] || [ ! -r "$locale_file" ]; then
      locale_file="${WF_I18N_ROOT}/locales/${WF_LANG}.sh"
    fi
    if [ -f "$locale_file" ] && [ -r "$locale_file" ]; then
      # shellcheck disable=SC1090
      source "$locale_file"
    fi
  fi
}

wf_msg() {
  local key="${1:-}"
  local tpl="" found=0 safe_lang="" fn=""

  if [ "$#" -gt 0 ]; then
    shift
  fi

  if [ -n "${WF_LANG:-}" ] && [ "$WF_LANG" != "en" ]; then
    safe_lang="${WF_LANG//-/_}"
    fn="wf_locale_lookup_${safe_lang}"
    if declare -F "$fn" >/dev/null 2>&1; then
      if tpl=$("$fn" "$key"); then
        found=1
      fi
    fi
  fi

  if [ "$found" -eq 0 ] && declare -F wf_locale_lookup_en >/dev/null 2>&1; then
    if tpl=$(wf_locale_lookup_en "$key"); then
      found=1
    fi
  fi

  if [ "$found" -eq 0 ]; then
    tpl="$key"
  fi

  if [ "$#" -gt 0 ]; then
    # shellcheck disable=SC2059
    printf "$tpl" "$@"
  else
    printf '%s' "$tpl"
  fi
}

wf_msgln() {
  wf_msg "$@"
  printf '\n'
}

wf_i18n_init
