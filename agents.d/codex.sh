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
}

agent_codex_tier_model() {
  case "${1:-}" in
    high|default|fast|lite) return 0 ;;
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
