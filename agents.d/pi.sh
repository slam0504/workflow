#!/usr/bin/env bash
# Agent adapter: Pi Coding Agent

agent_pi_label() {
  printf '%s\n' "Pi"
}

agent_pi_skills_subdir() {
  printf '%s\n' ".pi/agent/skills"
}

agent_pi_cli_bin() {
  printf '%s\n' "pi"
}

agent_pi_readonly_cli() {
  printf '%s\n' "yes"
}

agent_pi_readonly_argv() {
  printf '%s\n' \
    "pi" \
    "-p" \
    "--no-session" \
    "--tools" \
    "read,grep,find,ls"
}

agent_pi_family_model() {
  local family="${1:-}"
  local tier="${2:-}"

  if [ -z "$family" ]; then
    family="claude"
  fi

  case "$tier" in
    default)
      return 0
      ;;
    high|fast|lite)
      ;;
    *)
      printf 'Error: invalid tier "%s" for pi\n' "$tier" >&2
      return 1
      ;;
  esac

  case "$family" in
    claude)
      case "$tier" in
        high) printf '%s\n' "anthropic/claude-opus-4-5" ;;
        fast) printf '%s\n' "anthropic/claude-sonnet-4-5" ;;
        lite) printf '%s\n' "anthropic/claude-haiku-4-5" ;;
      esac
      ;;
    openai)
      case "$tier" in
        high) printf '%s\n' "openai/gpt-5.4" ;;
        fast) printf '%s\n' "openai/gpt-5-mini" ;;
        lite) printf '%s\n' "openai/gpt-5-nano" ;;
      esac
      ;;
    gemini)
      case "$tier" in
        high) printf '%s\n' "google/gemini-2.5-pro" ;;
        fast) printf '%s\n' "google/gemini-2.5-flash" ;;
        lite) printf '%s\n' "google/gemini-2.5-flash-lite" ;;
      esac
      ;;
    custom)
      printf 'Error: pi family "custom" has no built-in default for tier "%s"; specify --model, WORKFLOW_PI_TIER_*, or pi_tier_* in roles.conf\n' "$tier" >&2
      return 1
      ;;
    *)
      printf 'Error: invalid pi family "%s" (expected claude|openai|gemini|custom)\n' "$family" >&2
      return 1
      ;;
  esac
}

agent_pi_tier_model() {
  local tier="${1:-}"
  local config_path="${2:-}"
  local fn_type=""
  local env_val=""
  local family=""

  fn_type=$(type -t wf_pi_resolve_model 2>/dev/null || true)
  if [ "$fn_type" = "function" ]; then
    wf_pi_resolve_model "$tier" "" "$config_path"
    return $?
  fi

  case "$tier" in
    default)
      return 0
      ;;
    high)
      env_val="${WORKFLOW_PI_TIER_HIGH:-}"
      ;;
    fast)
      env_val="${WORKFLOW_PI_TIER_FAST:-}"
      ;;
    lite)
      env_val="${WORKFLOW_PI_TIER_LITE:-}"
      ;;
    *)
      printf 'Error: invalid tier "%s" for pi\n' "$tier" >&2
      return 1
      ;;
  esac

  if [ -n "$env_val" ]; then
    printf '%s\n' "$env_val"
    return 0
  fi

  family="${WORKFLOW_PI_FAMILY:-}"
  agent_pi_family_model "$family" "$tier"
}

agent_pi_model_flag() {
  printf '%s\n' "--model"
}

agent_pi_output_mode() {
  printf '%s\n' "stdout"
}

agent_pi_rag_mode() {
  printf '%s\n' "mcp"
}

agent_pi_mcp_config_relpath() {
  printf '%s\n' ".pi/agent/mcp.json"
}

agent_pi_mcp_config_format() {
  printf '%s\n' "json"
}

agent_pi_mcp_isolation_argv() {
  local _rag_active="${1:-0}"
  local _ac_active="${2:-0}"
  local _disable_iso="${3:-0}"
  # Read-only tool restriction (--no-session --tools read,grep,find,ls) is enforced
  # in agent_pi_readonly_argv; do not emit extra flags or write tools here.
  return 0
}
