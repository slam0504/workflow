#!/usr/bin/env bash
# Agent adapter: Antigravity (AGY)

agent_agy_label() {
  printf '%s\n' "Antigravity (AGY)"
}

agent_agy_skills_subdir() {
  printf '%s\n' ".gemini/config/skills"
}

agent_agy_cli_bin() {
  printf '%s\n' "agy"
}

agent_agy_readonly_cli() {
  printf '%s\n' "unverified"
}

agent_agy_readonly_argv() {
  printf 'Error: agy has no verified readonly CLI (use host-subtask isolation)\n' >&2
  return 1
}

agent_agy_tier_model() {
  case "${1:-}" in
    high) printf '%s\n' "pro" ;;
    default) return 0 ;;
    fast) printf '%s\n' "flash" ;;
    lite) printf '%s\n' "flash_lite" ;;
    *)
      printf 'Error: invalid tier "%s" for agy\n' "${1:-}" >&2
      return 1
      ;;
  esac
}

agent_agy_model_flag() {
  return 0
}

agent_agy_output_mode() {
  printf '%s\n' "none"
}

agent_agy_rag_mode() {
  printf '%s\n' "mcp"
}

agent_agy_mcp_config_relpath() {
  printf '%s\n' ".gemini/config/mcp_config.json"
}

agent_agy_mcp_config_format() {
  printf '%s\n' "json"
}
