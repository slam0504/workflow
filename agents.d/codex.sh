#!/usr/bin/env bash
# Agent adapter: Codex

agent_codex_label() {
  printf '%s\n' "Codex"
}

agent_codex_skills_subdir() {
  printf '%s\n' ".agents/skills"
}

agent_codex_cli_bin() {
  printf '%s\n' "codex"
}

agent_codex_readonly_cli() {
  printf '%s\n' "yes"
}

agent_codex_readonly_argv() {
  local workdir="${2:-}"
  local output="${3:-}"
  local is_git=""
  local is_win=0

  printf '%s\n' \
    "codex" \
    "exec" \
    "-C" \
    "$workdir" \
    "-s" \
    "read-only" \
    "-o" \
    "$output"

  if [ -n "$workdir" ]; then
    is_git=$(git -C "$workdir" rev-parse --is-inside-work-tree 2>/dev/null || true)
  fi
  if [ "$is_git" != "true" ]; then
    printf '%s\n' "--skip-git-repo-check"
  fi

  if [ "${WF_TEST_FORCE_WINDOWS:-0}" = "1" ]; then
    is_win=1
  else
    case "${OSTYPE:-}" in
      msys*|cygwin*) is_win=1 ;;
      *)
        case "$(uname -s 2>/dev/null || true)" in
          MINGW*|MSYS*|CYGWIN*) is_win=1 ;;
        esac
        ;;
    esac
  fi
  if [ "$is_win" -eq 1 ]; then
    printf '%s\n' "--config" 'windows.sandbox="unelevated"'
  fi
}

agent_codex_tier_model() {
  case "${1:-}" in
    high)
      if [ -n "${WORKFLOW_CODEX_TIER_HIGH:-}" ]; then
        printf '%s\n' "$WORKFLOW_CODEX_TIER_HIGH"
      fi
      ;;
    default) return 0 ;;
    fast)
      if [ -n "${WORKFLOW_CODEX_TIER_FAST:-}" ]; then
        printf '%s\n' "$WORKFLOW_CODEX_TIER_FAST"
      fi
      ;;
    lite)
      if [ -n "${WORKFLOW_CODEX_TIER_LITE:-}" ]; then
        printf '%s\n' "$WORKFLOW_CODEX_TIER_LITE"
      fi
      ;;
    *)
      printf 'Error: invalid tier "%s" for codex\n' "${1:-}" >&2
      return 1
      ;;
  esac
}

agent_codex_model_flag() {
  printf '%s\n' "-m"
}

agent_codex_output_mode() {
  printf '%s\n' "file"
}

agent_codex_rag_mode() {
  printf '%s\n' "mcp"
}

agent_codex_mcp_config_relpath() {
  printf '%s\n' ".codex/config.toml"
}

agent_codex_mcp_config_format() {
  printf '%s\n' "toml"
}

agent_codex_mcp_isolation_argv() {
  local rag_active="${1:-0}"
  local ac_active="${2:-0}"
  local disable_iso="${3:-0}"
  printf '%s\n' "--ephemeral"
  if [ "$rag_active" -eq 0 ] && [ "$ac_active" -eq 0 ] && [ "$disable_iso" != "1" ]; then
    printf '%s\n' "--ignore-user-config"
  fi
}
