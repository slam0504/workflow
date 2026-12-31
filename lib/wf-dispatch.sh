#!/usr/bin/env bash
# Generic role dispatcher with readonly and anti-self-review guardrails
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning
set -euo pipefail

_wf_dispatch_script_dir() {
  local target="$1"
  local dir link
  while [ -L "$target" ]; do
    dir=$(cd -P "$(dirname "$target")" && pwd) || return 1
    link=$(readlink "$target") || return 1
    case "$link" in
      /*) target="$link" ;;
      *) target="${dir}/${link}" ;;
    esac
  done
  cd -P "$(dirname "$target")" && pwd
}

SCRIPT_DIR=$(_wf_dispatch_script_dir "${BASH_SOURCE[0]}")
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
I18N_LIB="${REPO_ROOT}/lib/i18n.sh"

if [ ! -f "$COMMON_LIB" ]; then
  printf 'Error: missing shared library: %s\n' "$COMMON_LIB" >&2
  exit 2
fi

# shellcheck source=workflow-common.sh
source "$COMMON_LIB"
if [ -f "$I18N_LIB" ]; then
  # shellcheck source=i18n.sh
  source "$I18N_LIB"
fi

usage() {
  wf_msgln dispatch.usage.header
  printf '\n'
  wf_msgln dispatch.usage.desc
  printf '\n'
  wf_msgln dispatch.usage.options_title
  wf_msgln dispatch.usage.opt_role
  wf_msgln dispatch.usage.opt_workdir
  wf_msgln dispatch.usage.opt_prompt_file
  wf_msgln dispatch.usage.opt_output
  wf_msgln dispatch.usage.opt_agent
  wf_msgln dispatch.usage.opt_tier
  wf_msgln dispatch.usage.opt_model
  wf_msgln dispatch.usage.opt_config
  wf_msgln dispatch.usage.opt_isolation
  wf_msgln dispatch.usage.opt_rag_db
  wf_msgln dispatch.usage.opt_rag_harness_root
  wf_msgln dispatch.usage.opt_dry_run
  wf_msgln dispatch.usage.opt_help
}

require_opt_val() {
  local opt="$1"
  local argc="$2"
  local val="${3:-}"
  if [ "$argc" -lt 2 ] || [ -z "$val" ]; then
    printf 'Error: %s requires a non-empty value\n' "$opt" >&2
    exit 1
  fi
}

wf_abspath() {
  local p
  local dir base prefix=""
  p=$(wf_norm_path "$1")
  if [ "$p" = "/" ]; then
    printf '/\n'
    return 0
  fi
  while [ "${#p}" -gt 1 ] && [ "${p%/}" != "$p" ]; do
    p="${p%/}"
  done
  case "$p" in
    /*) ;;
    *) p="${PWD}/${p}" ;;
  esac
  dir=$(dirname "$p")
  base=$(basename "$p")
  if [ -d "$dir" ]; then
    prefix=$(cd "$dir" && pwd)
  else
    prefix=$(wf_abspath "$dir")
  fi
  case "$base" in
    .|"") printf '%s\n' "$prefix" ;;
    ..)
      if [ "$prefix" = "/" ]; then
        printf '/\n'
      else
        dirname "$prefix"
      fi
      ;;
    *)
      if [ "$prefix" = "/" ]; then
        printf '/%s\n' "$base"
      else
        printf '%s/%s\n' "$prefix" "$base"
      fi
      ;;
  esac
}

_wf_validate_pi_readonly_cmd() {
  local arg="" next_arg=""
  local has_print=0 has_no_session=0 has_tools=0 has_model=0
  local tools_val="" rest="" item="" tool_count=0

  if [ "$#" -lt 1 ]; then
    printf 'Error: guardrail violation: empty pi readonly command\n' >&2
    return 4
  fi

  case "$1" in
    pi|*/pi) ;;
    *)
      printf 'Error: guardrail violation: invalid pi command binary "%s"\n' "$1" >&2
      return 4
      ;;
  esac

  for arg in "$@"; do
    case "$arg" in
      *rag_draft*|*stage_draft*|*rebuild*|--write|--write=*)
        printf 'Error: guardrail violation: forbidden writable RAG argument "%s" in readonly command\n' "$arg" >&2
        return 4
        ;;
    esac
  done

  shift
  while [ "$#" -gt 0 ]; do
    arg="$1"
    next_arg="${2:-}"

    case "$arg" in
      -p|--print)
        has_print=1
        shift
        ;;
      --no-session)
        has_no_session=1
        shift
        ;;
      --tools)
        if [ "$has_tools" -eq 1 ]; then
          printf 'Error: guardrail violation: duplicate --tools flag in pi readonly command\n' >&2
          return 4
        fi
        if [ "$#" -lt 2 ] || [ -z "$next_arg" ]; then
          printf 'Error: guardrail violation: --tools requires a non-empty value in pi readonly command\n' >&2
          return 4
        fi
        tools_val="$next_arg"
        case ",${tools_val}," in
          *,,*)
            printf 'Error: guardrail violation: empty tool entry in pi --tools "%s"\n' "$tools_val" >&2
            return 4
            ;;
        esac
        tool_count=0
        rest="${tools_val},"
        while [ -n "$rest" ]; do
          item="${rest%%,*}"
          rest="${rest#*,}"
          case "$item" in
            read|grep|find|ls)
              tool_count=$((tool_count + 1))
              ;;
            *)
              printf 'Error: guardrail violation: disallowed tool "%s" in pi --tools (allowed: read,grep,find,ls)\n' "$item" >&2
              return 4
              ;;
          esac
        done
        if [ "$tool_count" -lt 1 ]; then
          printf 'Error: guardrail violation: pi --tools must specify at least one readonly tool\n' >&2
          return 4
        fi
        has_tools=1
        shift 2
        ;;
      --tools=*)
        printf 'Error: guardrail violation: disallowed "--tools=..." form in pi readonly command ("%s")\n' "$arg" >&2
        return 4
        ;;
      --model|-m)
        if [ "$has_model" -eq 1 ]; then
          printf 'Error: guardrail violation: duplicate model flag "%s" in pi readonly command\n' "$arg" >&2
          return 4
        fi
        if [ "$#" -lt 2 ] || [ -z "$next_arg" ]; then
          printf 'Error: guardrail violation: %s requires a non-empty model value in pi readonly command\n' "$arg" >&2
          return 4
        fi
        if ! wf_pi_validate_model "$next_arg"; then
          printf 'Error: guardrail violation: invalid pi model "%s"\n' "$next_arg" >&2
          return 4
        fi
        has_model=1
        shift 2
        ;;
      -c|-c=*|-c?*|--continue|--continue=*|-r|-r=*|-r?*|--resume|--resume=*|--resume-session|--resume-session=*|--session|--session=*|--session-id|--session-id=*|--fork-session|--fork-session=*)
        printf 'Error: guardrail violation: forbidden continuation/session flag "%s" in pi readonly command\n' "$arg" >&2
        return 4
        ;;
      --)
        printf 'Error: guardrail violation: option terminator "--" is forbidden in pi readonly command\n' >&2
        return 4
        ;;
      *)
        printf 'Error: guardrail violation: unknown or disallowed argument "%s" in pi readonly command\n' "$arg" >&2
        return 4
        ;;
    esac
  done

  if [ "$has_print" -ne 1 ]; then
    printf 'Error: guardrail violation: pi readonly command requires -p or --print\n' >&2
    return 4
  fi
  if [ "$has_no_session" -ne 1 ]; then
    printf 'Error: guardrail violation: pi readonly command requires --no-session\n' >&2
    return 4
  fi
  if [ "$has_tools" -ne 1 ]; then
    printf 'Error: guardrail violation: pi readonly command requires --tools\n' >&2
    return 4
  fi

  return 0
}

wf_validate_readonly_cmd() {
  local arg="" next_arg="" prev_arg=""
  local has_readonly=0

  case "${1:-}" in
    pi|*/pi)
      _wf_validate_pi_readonly_cmd "$@"
      return $?
      ;;
  esac

  for arg in "$@"; do
    case "$arg" in
      *rag_draft*|*stage_draft*|*rebuild*|--write|--write=*)
        printf 'Error: guardrail violation: forbidden writable RAG argument "%s" in readonly command\n' "$arg" >&2
        return 4
        ;;
    esac
  done

  while [ "$#" -gt 0 ]; do
    arg="$1"
    next_arg="${2:-}"

    case "$arg" in
      --)
        printf 'Error: guardrail violation: option terminator "--" is reserved for dispatcher and forbidden in readonly command\n' >&2
        return 4
        ;;
      -r|-r=*|-r?*|--resume|--resume=*|--resume-session|--resume-session=*|-c|-c=*|-c?*|--continue|--continue=*|--config=*|--session|--session=*|--session-id|--session-id=*|--fork-session|--fork-session=*|--from-pr|--from-pr=*|--teleport|--teleport=*|--cloud|--cloud=*|--remote|--remote=*|--remote-control|--remote-control=*)
        printf 'Error: guardrail violation: forbidden continuation/session flag "%s" in readonly command\n' "$arg" >&2
        return 4
        ;;
      --config)
        if [ "$#" -ge 2 ] && [ "$next_arg" = 'windows.sandbox="unelevated"' ]; then
          prev_arg="$next_arg"
          shift 2
          continue
        fi
        printf 'Error: guardrail violation: forbidden continuation/session flag "%s" in readonly command\n' "$arg" >&2
        return 4
        ;;
      resume|fork|attach|respawn)
        case "$prev_arg" in
          -m|--model|-o|--output-last-message|-C|--cd|--tools|--output-format|--input-format|--output-schema|--profile|--effort|--fallback-model|--color|--system-prompt|--append-system-prompt|--agent)
            ;;
          *)
            printf 'Error: guardrail violation: forbidden continuation subcommand "%s" in readonly command\n' "$arg" >&2
            return 4
            ;;
        esac
        ;;
      --dangerously-bypass-approvals-and-sandbox|--dangerously-bypass-approvals-and-sandbox=*|--dangerously-skip-permissions|--dangerously-skip-permissions=*|--allow-dangerously-skip-permissions|--allow-dangerously-skip-permissions=*|--dangerously-bypass-hook-trust|--dangerously-bypass-hook-trust=*|--approve-for-me|--approve-for-me=*|--full-auto|--full-auto=*|--yolo|--yolo=*|--trust|--trust=*|--add-dir|--add-dir=*|--allow-write|--allow-write=*|--workspace-write|--workspace-write=*|--danger-full-access|--danger-full-access=*)
        printf 'Error: guardrail violation: forbidden writable/unsafe flag "%s" in readonly command\n' "$arg" >&2
        return 4
        ;;
      --permission-mode)
        if [ "$#" -ge 2 ] && [ "$next_arg" = "plan" ]; then
          has_readonly=1
          prev_arg="$next_arg"
          shift 2
          continue
        fi
        printf 'Error: guardrail violation: --permission-mode must be "plan" (got "%s")\n' "$next_arg" >&2
        return 4
        ;;
      --permission-mode=plan)
        has_readonly=1
        ;;
      --permission-mode=*)
        printf 'Error: guardrail violation: non-readonly permission mode "%s"\n' "$arg" >&2
        return 4
        ;;
      -s|--sandbox)
        if [ "$#" -ge 2 ] && [ "$next_arg" = "read-only" ]; then
          has_readonly=1
          prev_arg="$next_arg"
          shift 2
          continue
        fi
        printf 'Error: guardrail violation: %s must be "read-only" (got "%s")\n' "$arg" "$next_arg" >&2
        return 4
        ;;
      -s=read-only|--sandbox=read-only)
        has_readonly=1
        ;;
      -s=*|--sandbox=*|-s?*)
        printf 'Error: guardrail violation: non-readonly sandbox mode "%s"\n' "$arg" >&2
        return 4
        ;;
      -m|--model)
        if [ "$#" -lt 2 ] || [ -z "$next_arg" ]; then
          printf 'Error: guardrail violation: %s requires a non-empty model value\n' "$arg" >&2
          return 4
        fi
        case "$next_arg" in
          -*|*$'\n'*|*$'\r'*)
            printf 'Error: guardrail violation: model value for %s must not start with "-" (got "%s")\n' "$arg" "$next_arg" >&2
            return 4
            ;;
        esac
        prev_arg="$next_arg"
        shift 2
        continue
        ;;
      -m=*|--model=*)
        case "${arg#*=}" in
          ""|-*|*$'\n'*|*$'\r'*)
            printf 'Error: guardrail violation: invalid model value in "%s"\n' "$arg" >&2
            return 4
            ;;
        esac
        ;;
      --read-only|--readonly)
        has_readonly=1
        ;;
    esac

    prev_arg="$arg"
    shift
  done

  if [ "$has_readonly" -ne 1 ]; then
    printf 'Error: guardrail violation: readonly command lacks explicit readonly flag evidence\n' >&2
    return 4
  fi

  return 0
}

_wf_shell_quote() {
  local val="$1"
  local sq="'"
  local out="" part=""
  if [ -z "$val" ]; then
    printf "''\n"
    return 0
  fi
  case "$val" in
    *[!A-Za-z0-9_@%+=:,./-]*)
      while :; do
        case "$val" in
          *"$sq"*)
            part="${val%%"$sq"*}"
            out="${out}${part}'\\''"
            val="${val#*"$sq"}"
            ;;
          *)
            out="${out}${val}"
            break
            ;;
        esac
      done
      printf "'%s'\n" "$out"
      ;;
    *)
      printf '%s\n' "$val"
      ;;
  esac
}

_wf_build_rag_guidance() {
  local role="$1"
  local rag_root="$2"
  local rag_db="${3:-}"
  local rag_role="$role"
  local py_bin="" quoted_py="" adapter_path="" quoted_adapter="" quoted_db="" rag_cli_cmd=""

  if [ "$rag_role" = "reviewer" ]; then
    rag_role="auditor"
  fi

  py_bin=$(wf_python_bin 2>/dev/null || printf 'python3\n')
  quoted_py=$(_wf_shell_quote "$py_bin")
  adapter_path="${rag_root}/setup/rag-lib/teamwork/tw_adapter.py"
  quoted_adapter=$(_wf_shell_quote "$adapter_path")
  if [ -n "$rag_db" ]; then
    quoted_db=$(_wf_shell_quote "$rag_db")
    rag_cli_cmd="${quoted_py} ${quoted_adapter} ${rag_role} --db ${quoted_db}"
  else
    rag_cli_cmd="${quoted_py} ${quoted_adapter} ${rag_role}"
  fi

  printf '%s\n' 'Read-Only RAG Context Guidance:'
  printf '%s\n' "- WORKFLOW_RAG_HARNESS_ROOT: ${rag_root}"
  if [ -n "$rag_db" ]; then
    printf '%s\n' "- WORKFLOW_RAG_DB: ${rag_db}"
  fi
  printf '%s\n' '- Allowed read-only MCP tools: rag_query, rag_verify'
  printf '%s\n' "- Allowed read-only CLI: ${rag_cli_cmd}"
  printf '%s\n' '- Strictly read-only: any write, draft, or index-modification operations are forbidden.'
}

_wf_validate_safe_abs_path() {
  local label="$1"
  local val="$2"

  if [ -z "$val" ]; then
    return 0
  fi

  case "$val" in
    -*)
      printf 'Error: guardrail violation: %s must not start with "-" (got "%s")\n' "$label" "$val" >&2
      return 4
      ;;
  esac

  if ! _wf_value_is_safe "$val"; then
    printf 'Error: guardrail violation: %s contains unsafe character (newline, CR, $, or backtick)\n' "$label" >&2
    return 4
  fi

  case "$val" in
    *\"*|*[[:cntrl:]]*)
      printf 'Error: guardrail violation: %s contains disallowed character (quote, backslash, or control char)\n' "$label" >&2
      return 4
      ;;
  esac

  case "$val" in
    [A-Za-z]:/*|[A-Za-z]:\\*)
      val=$(wf_norm_path "$val")
      ;;
  esac

  case "$val" in
    *\\*)
      printf 'Error: guardrail violation: %s contains disallowed character (quote, backslash, or control char)\n' "$label" >&2
      return 4
      ;;
  esac

  case "$val" in
    /*) ;;
    *)
      printf 'Error: guardrail violation: %s must be an absolute path (got "%s")\n' "$label" "$val" >&2
      return 4
      ;;
  esac

  case "$val" in
    ..|../*|*/..|*/../*)
      printf 'Error: guardrail violation: %s must not contain ".." traversal (got "%s")\n' "$label" "$val" >&2
      return 4
      ;;
  esac

  return 0
}

_wf_validate_rag_value() {
  local label="$1"
  local val="$2"

  if [ -z "$val" ]; then
    return 0
  fi

  _wf_validate_safe_abs_path "$label" "$val" || return 4

  case "$val" in
    *rag_draft*|*stage_draft*|*rebuild*|*--write*)
      printf 'Error: guardrail violation: %s contains forbidden writable RAG keyword ("%s")\n' "$label" "$val" >&2
      return 4
      ;;
  esac

  return 0
}

_wf_validate_ac_value() {
  local label="$1"
  local val="$2"
  local sq="'"

  if [ -z "$val" ]; then
    return 0
  fi

  _wf_validate_safe_abs_path "$label" "$val" || return 4

  case "$val" in
    *"$sq"*)
      printf 'Error: guardrail violation: %s contains disallowed character (single quote)\n' "$label" >&2
      return 4
      ;;
  esac

  case "$val" in
    *rebuild*|*reconcile*|*index*|*worker*)
      printf 'Error: guardrail violation: %s contains forbidden AC keyword ("%s")\n' "$label" "$val" >&2
      return 4
      ;;
  esac

  return 0
}

_wf_validate_ac_bundle() {
  local ac_root="$1"
  local ac_python="$2"
  local ac_config_dir="$3"
  local ac_local_config="$4"

  _wf_validate_ac_value "ac_root" "$ac_root" || return 4
  _wf_validate_ac_value "ac_python" "$ac_python" || return 4
  _wf_validate_ac_value "ac_config_dir" "$ac_config_dir" || return 4
  _wf_validate_ac_value "ac_local_config" "$ac_local_config" || return 4

  if [ -z "$ac_root" ]; then
    if [ -n "$ac_python" ] || [ -n "$ac_config_dir" ] || [ -n "$ac_local_config" ]; then
      printf 'Error: guardrail violation: ac_python/ac_config_dir/ac_local_config configured without ac_root\n' >&2
      return 4
    fi
  fi

  return 0
}

_wf_build_ac_guidance() {
  local role="$1"
  local ac_root="$2"
  local ac_python="$3"
  local ac_config_dir="${4:-}"
  local ac_local_config="${5:-}"
  local cli_role="" cli_req_arg=""
  local quoted_src="" quoted_python="" quoted_dir="" quoted_file="" ac_cli_cmd=""

  case "$role" in
    planner)
      cli_role="planner"
      cli_req_arg="--text TEXT"
      ;;
    auditor|reviewer)
      cli_role="auditor"
      cli_req_arg="--report FILE"
      ;;
    *)
      return 1
      ;;
  esac

  quoted_src=$(_wf_shell_quote "${ac_root}/src")
  quoted_python=$(_wf_shell_quote "$ac_python")
  ac_cli_cmd="PYTHONPATH=${quoted_src} ${quoted_python} -B -m agent_context.cli workflow ${cli_role} ${cli_req_arg}"
  if [ -n "$ac_config_dir" ]; then
    quoted_dir=$(_wf_shell_quote "$ac_config_dir")
    ac_cli_cmd="${ac_cli_cmd} --config-dir ${quoted_dir}"
  fi
  if [ -n "$ac_local_config" ]; then
    quoted_file=$(_wf_shell_quote "$ac_local_config")
    ac_cli_cmd="${ac_cli_cmd} --local-config ${quoted_file}"
  fi

  printf '%s\n' 'Read-Only Local Memory Context Guidance:'
  printf '%s\n' "- WORKFLOW_AC_ROOT: ${ac_root}"
  printf '%s\n' "- WORKFLOW_AC_PYTHON: ${ac_python}"
  if [ -n "$ac_config_dir" ]; then
    printf '%s\n' "- WORKFLOW_AC_CONFIG_DIR: ${ac_config_dir}"
  fi
  if [ -n "$ac_local_config" ]; then
    printf '%s\n' "- WORKFLOW_AC_LOCAL_CONFIG: ${ac_local_config}"
  fi
  printf '%s\n' '- Allowed read-only MCP tools: search_context, get_context'
  printf '%s\n' "- Allowed read-only CLI: ${ac_cli_cmd}"
  printf '%s\n' '- Strictly read-only: any write-back or state-modifying operation is forbidden.'
}

_wf_print_dry_run_ac() {
  local ac_guidance=""
  if [ "$AC_ACTIVE" -ne 1 ]; then
    return 0
  fi
  ac_guidance=$(_wf_build_ac_guidance "$ROLE" "$RESOLVED_AC_ROOT" "$RESOLVED_AC_PYTHON" "$RESOLVED_AC_CONFIG_DIR" "$RESOLVED_AC_LOCAL_CONFIG")
  printf '[DRY-RUN] ac: %s\n' "$AC_SUMMARY"
  printf '[DRY-RUN] ac-guidance-begin\n'
  printf '%s\n' "$ac_guidance"
  printf '[DRY-RUN] ac-guidance-end\n'
}

ROLE=""
WORKDIR=""
PROMPT_FILE=""
OUTPUT=""
AGENT_ARG=""
TIER=""
MODEL=""
CONFIG_ARG=""
ISOLATION_ARG=""
RAG_DB_ARG=""
RAG_ROOT_ARG=""
DRY_RUN=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --role)
      require_opt_val "$1" "$#" "${2:-}"
      ROLE="$2"
      shift 2
      ;;
    --workdir)
      require_opt_val "$1" "$#" "${2:-}"
      WORKDIR="$2"
      shift 2
      ;;
    --prompt-file)
      require_opt_val "$1" "$#" "${2:-}"
      PROMPT_FILE="$2"
      shift 2
      ;;
    --output)
      require_opt_val "$1" "$#" "${2:-}"
      OUTPUT="$2"
      shift 2
      ;;
    --agent)
      require_opt_val "$1" "$#" "${2:-}"
      AGENT_ARG="$2"
      shift 2
      ;;
    --tier)
      require_opt_val "$1" "$#" "${2:-}"
      TIER="$2"
      shift 2
      ;;
    --model)
      require_opt_val "$1" "$#" "${2:-}"
      MODEL="$2"
      shift 2
      ;;
    --config)
      require_opt_val "$1" "$#" "${2:-}"
      CONFIG_ARG="$2"
      shift 2
      ;;
    --isolation)
      require_opt_val "$1" "$#" "${2:-}"
      ISOLATION_ARG="$2"
      shift 2
      ;;
    --rag-db)
      require_opt_val "$1" "$#" "${2:-}"
      RAG_DB_ARG="$2"
      shift 2
      ;;
    --rag-harness-root)
      require_opt_val "$1" "$#" "${2:-}"
      RAG_ROOT_ARG="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Error: unknown option: %s\n' "$1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ -z "$ROLE" ] || [ -z "$WORKDIR" ] || [ -z "$PROMPT_FILE" ] || [ -z "$OUTPUT" ]; then
  usage >&2
  exit 1
fi

WORKDIR=$(wf_norm_path "$WORKDIR")
PROMPT_FILE=$(wf_norm_path "$PROMPT_FILE")
OUTPUT=$(wf_norm_path "$OUTPUT")
if [ -n "$CONFIG_ARG" ]; then
  CONFIG_ARG=$(wf_norm_path "$CONFIG_ARG")
fi
if [ -n "$RAG_ROOT_ARG" ]; then
  RAG_ROOT_ARG=$(wf_norm_path "$RAG_ROOT_ARG")
fi
if [ -n "$RAG_DB_ARG" ]; then
  RAG_DB_ARG=$(wf_norm_path "$RAG_DB_ARG")
fi

case "$ROLE" in
  planner|auditor|reviewer) ;;
  *)
    printf 'Error: invalid --role "%s" (expected planner|auditor|reviewer)\n' "$ROLE" >&2
    exit 1
    ;;
esac

if [ -n "$TIER" ]; then
  case "$TIER" in
    high|default|fast|lite) ;;
    *)
      printf 'Error: invalid --tier "%s" (expected high|default|fast|lite)\n' "$TIER" >&2
      exit 1
      ;;
  esac
fi

if [ -n "$MODEL" ]; then
  case "$MODEL" in
    -*|*$'\n'*|*$'\r'*)
      printf 'Error: guardrail violation: --model value must not start with "-" (got "%s")\n' "$MODEL" >&2
      exit 4
      ;;
  esac
fi

if [ -n "$RAG_ROOT_ARG" ]; then
  _wf_validate_rag_value "--rag-harness-root" "$RAG_ROOT_ARG" || exit 4
fi
if [ -n "$RAG_DB_ARG" ]; then
  _wf_validate_rag_value "--rag-db" "$RAG_DB_ARG" || exit 4
fi

if [ ! -d "$WORKDIR" ]; then
  printf 'Error: workdir not found: %s\n' "$WORKDIR" >&2
  exit 1
fi

if [ ! -f "$PROMPT_FILE" ] || [ ! -r "$PROMPT_FILE" ]; then
  printf 'Error: prompt file not found or not readable: %s\n' "$PROMPT_FILE" >&2
  exit 1
fi

WORKDIR=$(cd "$WORKDIR" && pwd)
PROMPT_FILE=$(wf_abspath "$PROMPT_FILE")
OUTPUT=$(wf_abspath "$OUTPUT")

AGENT=""
RESOLVED_CFG_FILE=""
CFG_ISOLATION=""
CFG_RAG_ROOT=""
CFG_RAG_DB=""
CFG_AC_ROOT=""
CFG_AC_PYTHON=""
CFG_AC_CONFIG_DIR=""
CFG_AC_LOCAL_CONFIG=""
if [ -n "$AGENT_ARG" ]; then
  AGENT="$AGENT_ARG"
  if [ -n "$CONFIG_ARG" ]; then
    RESOLVED_CFG_FILE="$CONFIG_ARG"
  fi
  if ! wf_load_agent "$AGENT"; then
    printf 'Error: unknown or unregistered agent "%s"\n' "$AGENT" >&2
    exit 2
  fi
else
  if [ -z "$CONFIG_ARG" ] && [ -z "${WORKFLOW_CONFIG:-}" ] && [ -z "${WORKFLOW_HOME:-}" ] && [ -f "${WORKDIR}/.workflow/roles.conf" ]; then
    CFG_FILE="${WORKDIR}/.workflow/roles.conf"
  else
    CFG_FILE=$(wf_config_path "$CONFIG_ARG")
  fi
  RESOLVED_CFG_FILE="$CFG_FILE"
  if [ ! -f "$CFG_FILE" ] || [ ! -r "$CFG_FILE" ]; then
    printf 'Error: config file not found: %s (run install.sh to create roles.conf, or pass --agent <id>)\n' "$CFG_FILE" >&2
    exit 2
  fi
  _raw_ac_root=""
  _raw_ac_python=""
  _raw_ac_config_dir=""
  _raw_ac_local_config=""
  while IFS= read -r _cfg_line || [ -n "$_cfg_line" ]; do
    _cfg_line="${_cfg_line%$'\r'}"
    case "$_cfg_line" in
      ac_root=*)
        _raw_ac_root="${_cfg_line#ac_root=}"
        if _wf_value_is_safe "$_raw_ac_root"; then
          case "$_raw_ac_root" in
            [A-Za-z]:/*|[A-Za-z]:\\*) _raw_ac_root=$(wf_norm_path "$_raw_ac_root") ;;
          esac
        fi
        _wf_validate_ac_value "ac_root" "$_raw_ac_root" || exit 4
        ;;
      ac_python=*)
        _raw_ac_python="${_cfg_line#ac_python=}"
        if _wf_value_is_safe "$_raw_ac_python"; then
          case "$_raw_ac_python" in
            [A-Za-z]:/*|[A-Za-z]:\\*) _raw_ac_python=$(wf_norm_path "$_raw_ac_python") ;;
          esac
        fi
        _wf_validate_ac_value "ac_python" "$_raw_ac_python" || exit 4
        ;;
      ac_config_dir=*)
        _raw_ac_config_dir="${_cfg_line#ac_config_dir=}"
        if _wf_value_is_safe "$_raw_ac_config_dir"; then
          case "$_raw_ac_config_dir" in
            [A-Za-z]:/*|[A-Za-z]:\\*) _raw_ac_config_dir=$(wf_norm_path "$_raw_ac_config_dir") ;;
          esac
        fi
        _wf_validate_ac_value "ac_config_dir" "$_raw_ac_config_dir" || exit 4
        ;;
      ac_local_config=*)
        _raw_ac_local_config="${_cfg_line#ac_local_config=}"
        if _wf_value_is_safe "$_raw_ac_local_config"; then
          case "$_raw_ac_local_config" in
            [A-Za-z]:/*|[A-Za-z]:\\*) _raw_ac_local_config=$(wf_norm_path "$_raw_ac_local_config") ;;
          esac
        fi
        _wf_validate_ac_value "ac_local_config" "$_raw_ac_local_config" || exit 4
        ;;
    esac
  done < "$CFG_FILE"
  if ! _wf_validate_ac_bundle "$_raw_ac_root" "$_raw_ac_python" "$_raw_ac_config_dir" "$_raw_ac_local_config"; then
    exit 4
  fi
  CFG_AC_ROOT="$_raw_ac_root"
  CFG_AC_PYTHON="$_raw_ac_python"
  CFG_AC_CONFIG_DIR="$_raw_ac_config_dir"
  CFG_AC_LOCAL_CONFIG="$_raw_ac_local_config"
  if ! wf_cfg_validate "$CFG_FILE"; then
    exit 2
  fi

  if [ "$ROLE" = "reviewer" ]; then
    AGENT=$(wf_cfg_get "$CFG_FILE" "role.reviewer" 2>/dev/null || true)
    if [ -z "$AGENT" ]; then
      AGENT=$(wf_cfg_get "$CFG_FILE" "role.auditor" 2>/dev/null || true)
    fi
  else
    AGENT=$(wf_cfg_get "$CFG_FILE" "role.${ROLE}" 2>/dev/null || true)
  fi

  if [ -z "$AGENT" ]; then
    printf 'Error: role.%s is not configured in %s\n' "$ROLE" "$CFG_FILE" >&2
    exit 2
  fi

  AGENTS_CSV=$(wf_cfg_get "$CFG_FILE" "agents" 2>/dev/null || true)
  if ! _wf_csv_contains "$AGENTS_CSV" "$AGENT"; then
    printf 'Error: guardrail violation: resolved agent "%s" for role "%s" is not in agents (%s)\n' "$AGENT" "$ROLE" "$AGENTS_CSV" >&2
    exit 4
  fi

  if ! wf_load_agent "$AGENT"; then
    printf 'Error: failed to load registered agent "%s"\n' "$AGENT" >&2
    exit 2
  fi

  CFG_RAG_ROOT=$(wf_cfg_get "$CFG_FILE" "rag_harness_root" 2>/dev/null || true)
  CFG_RAG_DB=$(wf_cfg_get "$CFG_FILE" "rag_db_path" 2>/dev/null || true)
  CFG_ISOLATION=$(wf_cfg_get "$CFG_FILE" "isolation" 2>/dev/null || true)
fi

EFFECTIVE_ISOLATION=""
if [ -n "$ISOLATION_ARG" ]; then
  if ! wf_valid_isolation "$ISOLATION_ARG"; then
    printf 'Error: invalid --isolation "%s" (expected auto|external-cli|host-subtask)\n' "$ISOLATION_ARG" >&2
    exit 1
  fi
  EFFECTIVE_ISOLATION="$ISOLATION_ARG"
elif [ -n "${WORKFLOW_ISOLATION:-}" ]; then
  if ! wf_valid_isolation "$WORKFLOW_ISOLATION"; then
    printf 'Error: invalid WORKFLOW_ISOLATION "%s" (expected auto|external-cli|host-subtask)\n' "$WORKFLOW_ISOLATION" >&2
    exit 1
  fi
  EFFECTIVE_ISOLATION="$WORKFLOW_ISOLATION"
elif [ -n "$CFG_ISOLATION" ]; then
  if ! wf_valid_isolation "$CFG_ISOLATION"; then
    printf 'Error: invalid isolation "%s" in config (expected auto|external-cli|host-subtask)\n' "$CFG_ISOLATION" >&2
    exit 2
  fi
  EFFECTIVE_ISOLATION="$CFG_ISOLATION"
fi

RESOLVED_RAG_ROOT=""
if [ -n "$RAG_ROOT_ARG" ]; then
  RESOLVED_RAG_ROOT="$RAG_ROOT_ARG"
elif [ -n "${WORKFLOW_RAG_HARNESS_ROOT:-}" ]; then
  RESOLVED_RAG_ROOT="$WORKFLOW_RAG_HARNESS_ROOT"
elif [ -n "$CFG_RAG_ROOT" ]; then
  RESOLVED_RAG_ROOT="$CFG_RAG_ROOT"
fi

RESOLVED_RAG_DB=""
if [ -n "$RAG_DB_ARG" ]; then
  RESOLVED_RAG_DB="$RAG_DB_ARG"
elif [ -n "${WORKFLOW_RAG_DB:-}" ]; then
  RESOLVED_RAG_DB="$WORKFLOW_RAG_DB"
elif [ -n "$CFG_RAG_DB" ]; then
  RESOLVED_RAG_DB="$CFG_RAG_DB"
fi

if [ -n "$RESOLVED_RAG_ROOT" ]; then
  RESOLVED_RAG_ROOT=$(wf_norm_path "$RESOLVED_RAG_ROOT")
  _wf_validate_rag_value "rag_harness_root" "$RESOLVED_RAG_ROOT" || exit 4
  while [ "${#RESOLVED_RAG_ROOT}" -gt 1 ]; do
    case "$RESOLVED_RAG_ROOT" in
      */) RESOLVED_RAG_ROOT="${RESOLVED_RAG_ROOT%/}" ;;
      *) break ;;
    esac
  done
fi

if [ -n "$RESOLVED_RAG_DB" ]; then
  RESOLVED_RAG_DB=$(wf_norm_path "$RESOLVED_RAG_DB")
  _wf_validate_rag_value "rag_db" "$RESOLVED_RAG_DB" || exit 4
  if [ -z "$RESOLVED_RAG_ROOT" ]; then
    printf 'Error: guardrail violation: rag_db is configured without rag_harness_root\n' >&2
    exit 4
  fi
fi

RAG_ACTIVE=0
RAG_SUMMARY=""
if [ -n "$RESOLVED_RAG_ROOT" ]; then
  if wf_rag_harness_ok "$RESOLVED_RAG_ROOT"; then
    RAG_ACTIVE=1
    export WORKFLOW_RAG_HARNESS_ROOT="$RESOLVED_RAG_ROOT"
    if [ -n "$RESOLVED_RAG_DB" ]; then
      export WORKFLOW_RAG_DB="$RESOLVED_RAG_DB"
      RAG_SUMMARY="root=${RESOLVED_RAG_ROOT} db=${RESOLVED_RAG_DB}"
    else
      unset WORKFLOW_RAG_DB 2>/dev/null || true
      RAG_SUMMARY="root=${RESOLVED_RAG_ROOT} mode=cli"
    fi
  else
    wf_msgln dispatch.rag.missing_harness_warn "$RESOLVED_RAG_ROOT" >&2
    unset WORKFLOW_RAG_HARNESS_ROOT WORKFLOW_RAG_DB 2>/dev/null || true
  fi
fi

RESOLVED_AC_ROOT=""
if [ -n "${WORKFLOW_AC_ROOT:-}" ]; then
  RESOLVED_AC_ROOT="$WORKFLOW_AC_ROOT"
elif [ -n "$CFG_AC_ROOT" ]; then
  RESOLVED_AC_ROOT="$CFG_AC_ROOT"
fi
if [ -n "$RESOLVED_AC_ROOT" ] && _wf_value_is_safe "$RESOLVED_AC_ROOT"; then
  case "$RESOLVED_AC_ROOT" in
    [A-Za-z]:/*|[A-Za-z]:\\*) RESOLVED_AC_ROOT=$(wf_norm_path "$RESOLVED_AC_ROOT") ;;
  esac
fi

RESOLVED_AC_PYTHON=""
if [ -n "${WORKFLOW_AC_PYTHON:-}" ]; then
  RESOLVED_AC_PYTHON="$WORKFLOW_AC_PYTHON"
elif [ -n "$CFG_AC_PYTHON" ]; then
  RESOLVED_AC_PYTHON="$CFG_AC_PYTHON"
fi
if [ -n "$RESOLVED_AC_PYTHON" ] && _wf_value_is_safe "$RESOLVED_AC_PYTHON"; then
  case "$RESOLVED_AC_PYTHON" in
    [A-Za-z]:/*|[A-Za-z]:\\*) RESOLVED_AC_PYTHON=$(wf_norm_path "$RESOLVED_AC_PYTHON") ;;
  esac
fi

RESOLVED_AC_CONFIG_DIR=""
if [ -n "${WORKFLOW_AC_CONFIG_DIR:-}" ]; then
  RESOLVED_AC_CONFIG_DIR="$WORKFLOW_AC_CONFIG_DIR"
elif [ -n "$CFG_AC_CONFIG_DIR" ]; then
  RESOLVED_AC_CONFIG_DIR="$CFG_AC_CONFIG_DIR"
fi
if [ -n "$RESOLVED_AC_CONFIG_DIR" ] && _wf_value_is_safe "$RESOLVED_AC_CONFIG_DIR"; then
  case "$RESOLVED_AC_CONFIG_DIR" in
    [A-Za-z]:/*|[A-Za-z]:\\*) RESOLVED_AC_CONFIG_DIR=$(wf_norm_path "$RESOLVED_AC_CONFIG_DIR") ;;
  esac
fi

RESOLVED_AC_LOCAL_CONFIG=""
if [ -n "${WORKFLOW_AC_LOCAL_CONFIG:-}" ]; then
  RESOLVED_AC_LOCAL_CONFIG="$WORKFLOW_AC_LOCAL_CONFIG"
elif [ -n "$CFG_AC_LOCAL_CONFIG" ]; then
  RESOLVED_AC_LOCAL_CONFIG="$CFG_AC_LOCAL_CONFIG"
fi
if [ -n "$RESOLVED_AC_LOCAL_CONFIG" ] && _wf_value_is_safe "$RESOLVED_AC_LOCAL_CONFIG"; then
  case "$RESOLVED_AC_LOCAL_CONFIG" in
    [A-Za-z]:/*|[A-Za-z]:\\*) RESOLVED_AC_LOCAL_CONFIG=$(wf_norm_path "$RESOLVED_AC_LOCAL_CONFIG") ;;
  esac
fi

if ! _wf_validate_ac_bundle "$RESOLVED_AC_ROOT" "$RESOLVED_AC_PYTHON" "$RESOLVED_AC_CONFIG_DIR" "$RESOLVED_AC_LOCAL_CONFIG"; then
  exit 4
fi

if [ -n "$RESOLVED_AC_ROOT" ]; then
  while [ "${#RESOLVED_AC_ROOT}" -gt 1 ]; do
    case "$RESOLVED_AC_ROOT" in
      */) RESOLVED_AC_ROOT="${RESOLVED_AC_ROOT%/}" ;;
      *) break ;;
    esac
  done
fi

AC_ACTIVE=0
AC_SUMMARY=""
if [ -n "$RESOLVED_AC_ROOT" ]; then
  if [ -d "$RESOLVED_AC_ROOT" ] && [ -d "${RESOLVED_AC_ROOT}/src/agent_context" ] && [ -n "$RESOLVED_AC_PYTHON" ] && [ -f "$RESOLVED_AC_PYTHON" ] && [ -x "$RESOLVED_AC_PYTHON" ]; then
    AC_ACTIVE=1
    export WORKFLOW_AC_ROOT="$RESOLVED_AC_ROOT"
    export WORKFLOW_AC_PYTHON="$RESOLVED_AC_PYTHON"
    AC_SUMMARY="root=${RESOLVED_AC_ROOT}"
    if [ -n "$RESOLVED_AC_CONFIG_DIR" ]; then
      export WORKFLOW_AC_CONFIG_DIR="$RESOLVED_AC_CONFIG_DIR"
      AC_SUMMARY="${AC_SUMMARY} config_dir=${RESOLVED_AC_CONFIG_DIR}"
    else
      unset WORKFLOW_AC_CONFIG_DIR 2>/dev/null || true
    fi
    if [ -n "$RESOLVED_AC_LOCAL_CONFIG" ]; then
      export WORKFLOW_AC_LOCAL_CONFIG="$RESOLVED_AC_LOCAL_CONFIG"
      AC_SUMMARY="${AC_SUMMARY} local_config=${RESOLVED_AC_LOCAL_CONFIG}"
    else
      unset WORKFLOW_AC_LOCAL_CONFIG 2>/dev/null || true
    fi
  else
    printf 'Warning: agent-context runtime missing or invalid (root=%s); continuing without local memory context\n' "$RESOLVED_AC_ROOT" >&2
    unset WORKFLOW_AC_ROOT WORKFLOW_AC_PYTHON WORKFLOW_AC_CONFIG_DIR WORKFLOW_AC_LOCAL_CONFIG 2>/dev/null || true
  fi
fi

READONLY_CLI=$("agent_${AGENT}_readonly_cli" || true)

USE_HOST_SUBTASK=0
if [ "$READONLY_CLI" = "unverified" ]; then
  if [ "$EFFECTIVE_ISOLATION" != "external-cli" ]; then
    USE_HOST_SUBTASK=1
  fi
elif [ "$READONLY_CLI" = "yes" ]; then
  case "$EFFECTIVE_ISOLATION" in
    host-subtask)
      USE_HOST_SUBTASK=1
      ;;
    auto)
      CLI_BIN_PROBE=$("agent_${AGENT}_cli_bin" || true)
      if [ -n "$CLI_BIN_PROBE" ] && wf_resolve_cli_bin "$CLI_BIN_PROBE" >/dev/null 2>&1; then
        USE_HOST_SUBTASK=0
      else
        USE_HOST_SUBTASK=1
      fi
      ;;
    ""|external-cli)
      USE_HOST_SUBTASK=0
      ;;
  esac
fi

if [ "$USE_HOST_SUBTASK" -eq 1 ]; then
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '[DRY-RUN] agent: %s\n' "$AGENT"
    printf '[DRY-RUN] isolation: host-subtask\n'
    printf '[DRY-RUN] workdir: %s\n' "$WORKDIR"
    printf '[DRY-RUN] prompt-file: %s\n' "$PROMPT_FILE"
    printf '[DRY-RUN] output: %s\n' "$OUTPUT"
    if [ "$RAG_ACTIVE" -eq 1 ]; then
      printf '[DRY-RUN] rag: %s\n' "$RAG_SUMMARY"
    fi
    _wf_print_dry_run_ac
    exit 0
  fi
  RAG_GUIDANCE=""
  RAG_GUIDANCE_STDERR=0
  if [ "$RAG_ACTIVE" -eq 1 ]; then
    if [ -w "$PROMPT_FILE" ]; then
      if ! grep -qF 'Read-Only RAG Context Guidance:' "$PROMPT_FILE" 2>/dev/null; then
        RAG_GUIDANCE=$(_wf_build_rag_guidance "$ROLE" "$RESOLVED_RAG_ROOT" "$RESOLVED_RAG_DB")
        printf '\n\n%s\n' "$RAG_GUIDANCE" >> "$PROMPT_FILE"
      fi
    else
      RAG_GUIDANCE=$(_wf_build_rag_guidance "$ROLE" "$RESOLVED_RAG_ROOT" "$RESOLVED_RAG_DB")
      RAG_GUIDANCE_STDERR=1
    fi
  fi
  AC_GUIDANCE=""
  AC_GUIDANCE_STDERR=0
  if [ "$AC_ACTIVE" -eq 1 ]; then
    if [ -w "$PROMPT_FILE" ]; then
      if ! grep -qF 'Read-Only Local Memory Context Guidance:' "$PROMPT_FILE" 2>/dev/null; then
        AC_GUIDANCE=$(_wf_build_ac_guidance "$ROLE" "$RESOLVED_AC_ROOT" "$RESOLVED_AC_PYTHON" "$RESOLVED_AC_CONFIG_DIR" "$RESOLVED_AC_LOCAL_CONFIG")
        printf '\n\n%s\n' "$AC_GUIDANCE" >> "$PROMPT_FILE"
      fi
    else
      AC_GUIDANCE=$(_wf_build_ac_guidance "$ROLE" "$RESOLVED_AC_ROOT" "$RESOLVED_AC_PYTHON" "$RESOLVED_AC_CONFIG_DIR" "$RESOLVED_AC_LOCAL_CONFIG")
      AC_GUIDANCE_STDERR=1
    fi
  fi
  printf '[HOST-SUBTASK] agent: %s\n' "$AGENT" >&2
  printf '[HOST-SUBTASK] isolation: host-subtask\n' >&2
  printf '[HOST-SUBTASK] workdir: %s\n' "$WORKDIR" >&2
  printf '[HOST-SUBTASK] prompt-file: %s\n' "$PROMPT_FILE" >&2
  printf '[HOST-SUBTASK] output: %s\n' "$OUTPUT" >&2
  if [ "$RAG_ACTIVE" -eq 1 ]; then
    printf '[HOST-SUBTASK] rag: %s\n' "$RAG_SUMMARY" >&2
    if [ "$RAG_GUIDANCE_STDERR" -eq 1 ]; then
      printf '[HOST-SUBTASK] rag-guidance-begin\n' >&2
      printf '%s\n' "$RAG_GUIDANCE" >&2
      printf '[HOST-SUBTASK] rag-guidance-end\n' >&2
    fi
  fi
  if [ "$AC_ACTIVE" -eq 1 ]; then
    printf '[HOST-SUBTASK] ac: %s\n' "$AC_SUMMARY" >&2
    if [ "$AC_GUIDANCE_STDERR" -eq 1 ]; then
      printf '[HOST-SUBTASK] ac-guidance-begin\n' >&2
      printf '%s\n' "$AC_GUIDANCE" >&2
      printf '[HOST-SUBTASK] ac-guidance-end\n' >&2
    fi
  fi
  if [ "$READONLY_CLI" = "unverified" ]; then
    printf 'Notice: agent "%s" has no verified readonly CLI (readonly_cli=unverified). 需由 host 開獨立唯讀子任務執行（不得於同一實作對話自我審查），並將結果寫入上述 output 路徑。\n' "$AGENT" >&2
  elif [ "$AGENT" = "pi" ]; then
    printf 'Notice: isolation=%s for agent "%s". 需由 host 透過 pi-subagents 開獨立唯讀子任務執行（不得於同一實作對話自我審查），並將結果寫入上述 output 路徑。\n' "${EFFECTIVE_ISOLATION:-host-subtask}" "$AGENT" >&2
  else
    printf 'Notice: isolation=%s for agent "%s". 需由 host 開獨立唯讀子任務執行（不得於同一實作對話自我審查），並將結果寫入上述 output 路徑。\n' "${EFFECTIVE_ISOLATION:-host-subtask}" "$AGENT" >&2
  fi
  exit 5
fi

if [ "$READONLY_CLI" != "yes" ]; then
  printf 'Error: guardrail violation: agent "%s" declared unsupported readonly_cli="%s"\n' "$AGENT" "$READONLY_CLI" >&2
  exit 4
fi

CLI_BIN=$("agent_${AGENT}_cli_bin" || true)
if [ -z "$CLI_BIN" ]; then
  printf 'Error: guardrail violation: agent "%s" has empty cli_bin\n' "$AGENT" >&2
  exit 4
fi

OUTPUT_MODE=$(wf_agent_output_mode "$AGENT" || true)
case "$OUTPUT_MODE" in
  stdout|file) ;;
  *)
    printf 'Error: guardrail violation: unsupported output_mode "%s" for agent "%s"\n' "$OUTPUT_MODE" "$AGENT" >&2
    exit 4
    ;;
esac

OUT_PARENT=$(dirname "$OUTPUT")

PROMPT_TMP=""
TMP_OUT=""
_wf_dispatch_cleanup() {
  if [ -n "${PROMPT_TMP:-}" ]; then
    rm -f "$PROMPT_TMP"
  fi
  if [ -n "${TMP_OUT:-}" ]; then
    rm -f "$TMP_OUT"
  fi
}
trap _wf_dispatch_cleanup EXIT

# File-mode CLIs must never write into the last published output.
AGENT_OUTPUT="$OUTPUT"
if [ "$DRY_RUN" -eq 0 ]; then
  mkdir -p "$OUT_PARENT"
  if [ -d "$OUTPUT" ]; then
    printf 'Error: output is a directory: %s\n' "$OUTPUT" >&2
    exit 1
  fi
  if [ "$OUTPUT_MODE" = file ]; then
    TMP_OUT=$(mktemp "${OUT_PARENT}/.wf-dispatch.tmp.XXXXXX")
    AGENT_OUTPUT="$TMP_OUT"
  fi
fi

RAW_ARGV=""
if ! RAW_ARGV=$("agent_${AGENT}_readonly_argv" "$ROLE" "$WORKDIR" "$AGENT_OUTPUT"); then
  printf 'Error: guardrail violation: agent_%s_readonly_argv failed\n' "$AGENT" >&2
  exit 4
fi

CMD=()
NL=$'\n'
if [ -n "$RAW_ARGV" ]; then
  REST="${RAW_ARGV}${NL}"
  while [ -n "$REST" ]; do
    LINE="${REST%%"${NL}"*}"
    REST="${REST#*"${NL}"}"
    CMD+=("$LINE")
  done
fi

if [ "${#CMD[@]}" -eq 0 ]; then
  printf 'Error: guardrail violation: agent "%s" returned empty readonly_argv\n' "$AGENT" >&2
  exit 4
fi

if [ "${CMD[0]}" != "$CLI_BIN" ]; then
  printf 'Error: guardrail violation: CMD[0] ("%s") does not match cli_bin ("%s")\n' "${CMD[0]}" "$CLI_BIN" >&2
  exit 4
fi

MCP_ISO_FN="agent_${AGENT}_mcp_isolation_argv"
if [ "$(type -t "$MCP_ISO_FN" 2>/dev/null || true)" = "function" ]; then
  RAW_MCP_ARGV=""
  if ! RAW_MCP_ARGV=$("$MCP_ISO_FN" "$RAG_ACTIVE" "$AC_ACTIVE" "${WORKFLOW_DISABLE_MCP_ISOLATION:-0}"); then
    printf 'Error: guardrail violation: %s failed\n' "$MCP_ISO_FN" >&2
    exit 4
  fi
  if [ -n "$RAW_MCP_ARGV" ]; then
    REST="${RAW_MCP_ARGV}${NL}"
    while [ -n "$REST" ]; do
      LINE="${REST%%"${NL}"*}"
      REST="${REST#*"${NL}"}"
      if [ -n "$LINE" ]; then
        CMD+=("$LINE")
      fi
    done
  fi
fi

RESOLVED_MODEL=""
if [ -n "$MODEL" ]; then
  RESOLVED_MODEL="$MODEL"
elif [ -n "$TIER" ] && [ "$TIER" != "default" ]; then
  if [ -n "$RESOLVED_CFG_FILE" ]; then
    if ! RESOLVED_MODEL=$(wf_tier_model "$AGENT" "$TIER" "$RESOLVED_CFG_FILE"); then
      exit 1
    fi
  else
    if ! RESOLVED_MODEL=$(wf_tier_model "$AGENT" "$TIER"); then
      exit 1
    fi
  fi
fi

if [ -n "$RESOLVED_MODEL" ]; then
  case "$RESOLVED_MODEL" in
    -*|*$'\n'*|*$'\r'*)
      printf 'Error: guardrail violation: resolved model value must not start with "-" (got "%s")\n' "$RESOLVED_MODEL" >&2
      exit 4
      ;;
  esac
  if [ "$AGENT" = "pi" ]; then
    if ! wf_pi_validate_model "$RESOLVED_MODEL"; then
      printf 'Error: guardrail violation: invalid pi model "%s"\n' "$RESOLVED_MODEL" >&2
      exit 4
    fi
  fi
  MODEL_FLAG=""
  if ! MODEL_FLAG=$(wf_agent_model_flag "$AGENT"); then
    printf 'Error: guardrail violation: wf_agent_model_flag failed for agent "%s"\n' "$AGENT" >&2
    exit 4
  fi
  if [ -n "$MODEL_FLAG" ]; then
    case "$MODEL_FLAG" in
      -m|--model) ;;
      *)
        printf 'Error: guardrail violation: disallowed model_flag "%s" (only -m or --model allowed)\n' "$MODEL_FLAG" >&2
        exit 4
        ;;
    esac
    CMD+=("$MODEL_FLAG" "$RESOLVED_MODEL")
  fi
fi

if ! wf_validate_readonly_cmd "${CMD[@]}"; then
  exit 4
fi

PI_MCP_AVAIL=1
if [ "$AGENT" = "pi" ]; then
  PI_MCP_AVAIL=$(wf_pi_mcp_available)
fi

if [ "$DRY_RUN" -eq 1 ]; then
  printf '[DRY-RUN] agent: %s\n' "$AGENT"
  printf '[DRY-RUN] isolation: external-cli\n'
  printf '[DRY-RUN] workdir: %s\n' "$WORKDIR"
  printf '[DRY-RUN] prompt-file: %s\n' "$PROMPT_FILE"
  printf '[DRY-RUN] output: %s\n' "$OUTPUT"
  printf '[DRY-RUN] command:'
  printf ' %q' "${CMD[@]}"
  printf ' < <prompt>\n'
  if [ "$AGENT" = "pi" ]; then
    if [ "$PI_MCP_AVAIL" = "1" ]; then
      printf '[DRY-RUN] pi-mcp: available\n'
    else
      printf '[DRY-RUN] pi-mcp: unavailable (degraded-prefetch)\n'
    fi
  fi
  if [ "$RAG_ACTIVE" -eq 1 ]; then
    printf '[DRY-RUN] rag: %s\n' "$RAG_SUMMARY"
  fi
  _wf_print_dry_run_ac
  exit 0
fi

RESOLVED_CLI_BIN=""
if ! RESOLVED_CLI_BIN=$(wf_resolve_cli_bin "$CLI_BIN"); then
  printf 'Error: required CLI "%s" for agent "%s" not found in PATH\n' "$CLI_BIN" "$AGENT" >&2
  exit 3
fi
CMD[0]="$RESOLVED_CLI_BIN"

PI_REPORT_FILE="$PROMPT_FILE"
if [ "${WORKFLOW_PI_REPORT_FILE+x}" = "x" ]; then
  PI_REPORT_FILE="$WORKFLOW_PI_REPORT_FILE"
fi

PROMPT_TMP=$(mktemp "${OUT_PARENT}/.wf-prompt.tmp.XXXXXX")
cat "$PROMPT_FILE" > "$PROMPT_TMP"
if [ "$RAG_ACTIVE" -eq 1 ]; then
  RAG_GUIDANCE=$(_wf_build_rag_guidance "$ROLE" "$RESOLVED_RAG_ROOT" "$RESOLVED_RAG_DB")
  printf '\n\n%s\n' "$RAG_GUIDANCE" >> "$PROMPT_TMP"
  if [ "$AGENT" = "pi" ] && [ "$PI_MCP_AVAIL" != "1" ]; then
    PI_RAG_PREFETCH=$(wf_pi_prefetch_rag "$ROLE" "$RESOLVED_RAG_ROOT" "$RESOLVED_RAG_DB" "$PROMPT_FILE" "$PI_REPORT_FILE")
    printf '\n\n%s\n' "$PI_RAG_PREFETCH" >> "$PROMPT_TMP"
  fi
fi
if [ "$AC_ACTIVE" -eq 1 ]; then
  AC_GUIDANCE=$(_wf_build_ac_guidance "$ROLE" "$RESOLVED_AC_ROOT" "$RESOLVED_AC_PYTHON" "$RESOLVED_AC_CONFIG_DIR" "$RESOLVED_AC_LOCAL_CONFIG")
  printf '\n\n%s\n' "$AC_GUIDANCE" >> "$PROMPT_TMP"
  if [ "$AGENT" = "pi" ] && [ "$PI_MCP_AVAIL" != "1" ]; then
    PI_AC_PREFETCH=$(wf_pi_prefetch_ac "$ROLE" "$RESOLVED_AC_ROOT" "$RESOLVED_AC_PYTHON" "$PROMPT_FILE" "$PI_REPORT_FILE" "$RESOLVED_AC_CONFIG_DIR" "$RESOLVED_AC_LOCAL_CONFIG" "$WORKDIR")
    printf '\n\n%s\n' "$PI_AC_PREFETCH" >> "$PROMPT_TMP"
  fi
fi

case "$OUTPUT_MODE" in
  stdout)
    TMP_OUT=$(mktemp "${OUT_PARENT}/.wf-dispatch.tmp.XXXXXX")
    rc=0
    (
      cd "$WORKDIR" || exit 1
      "${CMD[@]}" < "$PROMPT_TMP" > "$TMP_OUT"
    ) || rc=$?
    rm -f "$PROMPT_TMP"
    PROMPT_TMP=""
    if [ "$rc" -ne 0 ]; then
      rm -f "$TMP_OUT"
      TMP_OUT=""
      exit "$rc"
    fi
    if [ ! -s "$TMP_OUT" ]; then
      rm -f "$TMP_OUT"
      TMP_OUT=""
      printf 'Error: agent "%s" (%s) produced empty output\n' "$AGENT" "$CLI_BIN" >&2
      exit 1
    fi
    mv "$TMP_OUT" "$OUTPUT"
    TMP_OUT=""
    ;;
  file)
    ("${CMD[@]}" < "$PROMPT_TMP")
    if [ ! -f "$TMP_OUT" ] || [ -L "$TMP_OUT" ] || [ ! -s "$TMP_OUT" ]; then
      printf 'Error: agent "%s" (%s) produced missing or empty output file: %s\n' "$AGENT" "$CLI_BIN" "$OUTPUT" >&2
      exit 1
    fi
    mv "$TMP_OUT" "$OUTPUT"
    TMP_OUT=""
    ;;
esac
