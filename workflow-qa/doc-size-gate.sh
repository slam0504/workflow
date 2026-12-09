#!/bin/bash
# 跨工作流核心規範檔大小上限門禁（純 bash 3.2 相容）
# 用法：
#   doc-size-gate.sh [--staged | --ci] [--repo <dir>] [--config <relpath>]

set -u

_wf_gate_resolve_dir() {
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

GATE_SCRIPT_DIR=$(_wf_gate_resolve_dir "${BASH_SOURCE[0]}")
GATE_REPO_ROOT=$(cd -P "${GATE_SCRIPT_DIR}/.." && pwd)
I18N_LIB="${GATE_REPO_ROOT}/lib/i18n.sh"
WF_HAS_I18N=0
if [ -f "$I18N_LIB" ] && [ -r "$I18N_LIB" ]; then
    # shellcheck disable=SC1090
    source "$I18N_LIB"
    WF_HAS_I18N=1
fi

usage() {
    if [ "$WF_HAS_I18N" -eq 1 ]; then
        wf_msgln doc_gate.usage.header
        printf '\n'
        wf_msgln doc_gate.usage.modes_title
        wf_msgln doc_gate.usage.mode_staged_1
        wf_msgln doc_gate.usage.mode_staged_2
        wf_msgln doc_gate.usage.mode_staged_3
        wf_msgln doc_gate.usage.mode_ci_1
        wf_msgln doc_gate.usage.mode_ci_2
        printf '\n'
        wf_msgln doc_gate.usage.options_title
        wf_msgln doc_gate.usage.opt_repo
        wf_msgln doc_gate.usage.opt_config
        wf_msgln doc_gate.usage.opt_help
    else
        printf '%s\n' \
            'Usage: doc-size-gate.sh [--staged | --ci] [--repo <dir>] [--config <relpath>]' \
            '' \
            'Modes:' \
            '  --staged          Pre-commit mode (default): check staged blobs in git index.' \
            '                    Reads limits from HEAD:<config> first (fallback: index/worktree).' \
            '                    Allows already-oversized files if staged size <= HEAD size.' \
            '  --ci              CI mode: check working tree files against <config>.' \
            '                    Rejects symlinks and missing files.' \
            '' \
            'Options:' \
            '  --repo <dir>      Target git repository directory (default: current repo).' \
            '  --config <path>   Relative path to limits config (default: workflow-qa/doc-size-limits.conf).' \
            '  -h, --help        Show this help message.'
    fi
}

trim_ws() {
    printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

mode=""
repo_dir=""
config_rel="workflow-qa/doc-size-limits.conf"

while [ "$#" -gt 0 ]; do
    case "$1" in
        --staged)
            if [ -n "$mode" ] && [ "$mode" != "staged" ]; then
                printf 'ERROR: --staged and --ci cannot be used together\n' >&2
                exit 2
            fi
            mode="staged"
            shift
            ;;
        --ci)
            if [ -n "$mode" ] && [ "$mode" != "ci" ]; then
                printf 'ERROR: --staged and --ci cannot be used together\n' >&2
                exit 2
            fi
            mode="ci"
            shift
            ;;
        --repo)
            if [ "$#" -lt 2 ] || [ -z "$2" ]; then
                printf 'ERROR: --repo requires a directory argument\n' >&2
                exit 2
            fi
            repo_dir="$2"
            shift 2
            ;;
        --config)
            if [ "$#" -lt 2 ] || [ -z "$2" ]; then
                printf 'ERROR: --config requires a relative path argument\n' >&2
                exit 2
            fi
            config_rel="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            printf 'ERROR: unknown option: %s\n' "$1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

if [ -z "$mode" ]; then
    mode="staged"
fi

case "$config_rel" in
    /*|../*|*/../*|*/..|..)
        printf 'ERROR: --config must be a relative path inside the repository: %s\n' "$config_rel" >&2
        exit 2
        ;;
esac

if [ -n "$repo_dir" ]; then
    if [ ! -d "$repo_dir" ]; then
        printf 'ERROR: repo directory does not exist: %s\n' "$repo_dir" >&2
        exit 2
    fi
    cd "$repo_dir" || exit 2
fi

top=$(git -c core.quotePath=false rev-parse --show-toplevel 2>/dev/null) || {
    printf 'ERROR: not inside a git repository\n' >&2
    exit 2
}
cd "$top" || exit 2

cfg_src=""
cfg_raw=""

if [ "$mode" = "staged" ]; then
    if git -c core.quotePath=false cat-file -e "HEAD:${config_rel}" 2>/dev/null; then
        head_cfg_mode=$(git -c core.quotePath=false ls-tree HEAD -- "$config_rel" | awk '{print $1; exit}')
        if [ "$head_cfg_mode" = "120000" ]; then
            printf 'ERROR: config in HEAD is a symlink (forbidden): %s\n' "$config_rel" >&2
            exit 1
        fi
        cfg_src="HEAD:${config_rel}"
        cfg_raw=$(git -c core.quotePath=false show "HEAD:${config_rel}") || exit 2
    elif git -c core.quotePath=false cat-file -e ":${config_rel}" 2>/dev/null; then
        idx_cfg_mode=$(git -c core.quotePath=false ls-files -s -- "$config_rel" | awk '{print $1; exit}')
        if [ "$idx_cfg_mode" = "120000" ]; then
            printf 'ERROR: config in index is a symlink (forbidden): %s\n' "$config_rel" >&2
            exit 1
        fi
        cfg_src="index:${config_rel}"
        cfg_raw=$(git -c core.quotePath=false show ":${config_rel}") || exit 2
    elif [ -L "$config_rel" ]; then
        printf 'ERROR: config file must not be a symlink: %s\n' "$config_rel" >&2
        exit 1
    elif [ -f "$config_rel" ]; then
        cfg_src="worktree:${config_rel}"
        cfg_raw=$(cat "$config_rel") || exit 2
    else
        printf 'ERROR: config file not found: %s\n' "$config_rel" >&2
        exit 2
    fi
else
    if [ -L "$config_rel" ]; then
        printf 'ERROR: config file must not be a symlink in --ci mode: %s\n' "$config_rel" >&2
        exit 1
    elif [ ! -f "$config_rel" ]; then
        printf 'ERROR: config file not found: %s\n' "$config_rel" >&2
        exit 2
    fi
    cfg_src="worktree:${config_rel}"
    cfg_raw=$(cat "$config_rel") || exit 2
fi

cfg_clean=$(printf '%s\n' "$cfg_raw" | tr -d '\r')
entries=""
entry_count=0

while IFS= read -r raw_line || [ -n "$raw_line" ]; do
    trimmed=$(trim_ws "$raw_line")
    case "$trimmed" in
        ''|\#*)
            continue
            ;;
    esac
    case "$trimmed" in
        *=*)
            ;;
        *)
            printf 'ERROR: malformed config line in %s (expected key=value): %s\n' "$cfg_src" "$trimmed" >&2
            exit 2
            ;;
    esac

    target=$(trim_ws "${trimmed%=*}")
    limit_val=$(trim_ws "${trimmed##*=}")

    if [ -z "$target" ]; then
        printf 'ERROR: empty target path in %s: %s\n' "$cfg_src" "$trimmed" >&2
        exit 2
    fi
    case "$target" in
        /*|../*|*/../*|*/..|..)
            printf 'ERROR: invalid target path in %s: %s\n' "$cfg_src" "$target" >&2
            exit 2
            ;;
    esac

    case "$limit_val" in
        ''|*[!0-9]*)
            printf 'ERROR: invalid limit "%s" for "%s" in %s (must be a positive integer)\n' "$limit_val" "$target" "$cfg_src" >&2
            exit 2
            ;;
    esac

    if [ "${#limit_val}" -gt 12 ]; then
        printf 'ERROR: limit "%s" for "%s" in %s exceeds 12 digits (overflow guard)\n' "$limit_val" "$target" "$cfg_src" >&2
        exit 2
    fi

    # Strip leading zeros before numeric comparison so bash never misreads anything
    limit_norm=$(printf '%s' "$limit_val" | sed 's/^0*//')
    if [ -z "$limit_norm" ] || [ "$limit_norm" -le 0 ]; then
        printf 'ERROR: limit "%s" for "%s" in %s must be greater than 0\n' "$limit_val" "$target" "$cfg_src" >&2
        exit 2
    fi

    entries="${entries}${target}=${limit_norm}
"
    entry_count=$((entry_count + 1))
done < <(printf '%s\n' "$cfg_clean")

if [ "$entry_count" -eq 0 ]; then
    printf 'ERROR: no valid limit entries found in %s\n' "$cfg_src" >&2
    exit 2
fi

fail=0

while IFS= read -r entry || [ -n "$entry" ]; do
    [ -z "$entry" ] && continue
    target="${entry%=*}"
    limit="${entry##*=}"

    if [ "$mode" = "staged" ]; then
        if git -c core.quotePath=false cat-file -e ":${target}" 2>/dev/null; then
            staged_mode=$(git -c core.quotePath=false ls-files -s -- "$target" | awk '{print $1; exit}')
            if [ "$staged_mode" = "120000" ]; then
                printf 'ERROR: %s is staged as a symlink (symlinks are forbidden)\n' "$target" >&2
                fail=1
                continue
            fi

            new_size=$(git -c core.quotePath=false cat-file -s ":${target}")
            if git -c core.quotePath=false cat-file -e "HEAD:${target}" 2>/dev/null; then
                old_size=$(git -c core.quotePath=false cat-file -s "HEAD:${target}")
                has_head=1
            else
                old_size=0
                has_head=0
            fi

            if [ "$new_size" -le "$limit" ]; then
                printf 'OK: %s %s <= %s bytes (staged, config: %s)\n' "$target" "$new_size" "$limit" "$cfg_src"
            elif [ "$has_head" -eq 1 ] && [ "$new_size" -le "$old_size" ]; then
                printf 'OK: %s %s bytes exceeds limit %s, allowed because not larger than HEAD (%s -> %s, config: %s)\n' \
                    "$target" "$new_size" "$limit" "$old_size" "$new_size" "$cfg_src"
            else
                printf 'ERROR: %s staged size %s bytes exceeds limit %s bytes (HEAD=%s -> staged=%s, config: %s)\n' \
                    "$target" "$new_size" "$limit" "$old_size" "$new_size" "$cfg_src" >&2
                fail=1
            fi
        else
            printf 'OK: %s not present in index (skipped in --staged mode)\n' "$target"
        fi
    else
        if [ -L "$target" ]; then
            printf 'ERROR: %s is a symlink (symlinks are forbidden in --ci mode)\n' "$target" >&2
            fail=1
        elif [ ! -f "$target" ]; then
            printf 'ERROR: %s does not exist (config: %s)\n' "$target" "$cfg_src" >&2
            fail=1
        else
            size=$(( $(wc -c < "$target") ))
            if [ "$size" -gt "$limit" ]; then
                printf 'ERROR: %s size %s bytes exceeds limit %s bytes (config: %s)\n' \
                    "$target" "$size" "$limit" "$cfg_src" >&2
                fail=1
            else
                printf 'OK: %s %s <= %s bytes (config: %s)\n' "$target" "$size" "$limit" "$cfg_src"
            fi
        fi
    fi
done < <(printf '%s' "$entries")

exit "$fail"
