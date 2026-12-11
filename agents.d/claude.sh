#!/usr/bin/env bash
# Agent adapter: Claude Code

agent_claude_label() {
  printf '%s\n' "Claude Code"
}

agent_claude_skills_subdir() {
  printf '%s\n' ".claude/skills"
}

agent_claude_cli_bin() {
  printf '%s\n' "claude"
}

agent_claude_readonly_cli() {
  printf '%s\n' "yes"
}

agent_claude_readonly_argv() {
  printf '%s\n' \
    "claude" \
    "-p" \
    "--permission-mode" \
    "plan" \
    "--tools" \
    "Read,Glob,Grep" \
    "--output-format" \
    "text" \
    "--no-session-persistence"
}

agent_claude_tier_model() {
  case "${1:-}" in
    high) printf '%s\n' "opus" ;;
    default) return 0 ;;
    fast) printf '%s\n' "sonnet" ;;
    lite) printf '%s\n' "haiku" ;;
    *)
      printf 'Error: invalid tier "%s" for claude\n' "${1:-}" >&2
      return 1
      ;;
  esac
}

agent_claude_model_flag() {
  printf '%s\n' "--model"
}

agent_claude_output_mode() {
  printf '%s\n' "stdout"
}

agent_claude_rag_mode() {
  printf '%s\n' "mcp"
}

agent_claude_mcp_config_relpath() {
  printf '%s\n' ".claude.json"
}

agent_claude_mcp_config_format() {
  printf '%s\n' "json"
}

agent_claude_mcp_isolation_argv() {
  local rag_active="${1:-0}"
  local ac_active="${2:-0}"
  local disable_iso="${3:-0}"
  if [ "$rag_active" -eq 0 ] && [ "$ac_active" -eq 0 ] && [ "$disable_iso" != "1" ]; then
    printf '%s\n' "--strict-mcp-config"
  fi
}
