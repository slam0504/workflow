#!/usr/bin/env bash
# Agent 中立性自動化檢查（純 bash 3.2 相容）
# 用法：
#   check-agent-neutrality.sh [--ci] [--root <dir>] [--only <scope>]

set -u

_wf_qa_resolve_dir() {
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

QA_SCRIPT_DIR=$(_wf_qa_resolve_dir "${BASH_SOURCE[0]}")
QA_REPO_ROOT=$(cd -P "${QA_SCRIPT_DIR}/.." && pwd)
I18N_LIB="${QA_REPO_ROOT}/lib/i18n.sh"
WF_HAS_I18N=0
if [ -f "$I18N_LIB" ] && [ -r "$I18N_LIB" ]; then
    # shellcheck disable=SC1090
    source "$I18N_LIB"
    WF_HAS_I18N=1
fi

usage() {
    if [ "$WF_HAS_I18N" -eq 1 ]; then
        wf_msgln neutrality.usage.header
        printf '\n'
        wf_msgln neutrality.usage.options_title
        wf_msgln neutrality.usage.opt_ci_1
        wf_msgln neutrality.usage.opt_ci_2
        wf_msgln neutrality.usage.opt_root
        wf_msgln neutrality.usage.opt_only_1
        wf_msgln neutrality.usage.opt_only_2
        wf_msgln neutrality.usage.opt_help
    else
        printf '%s\n' \
            'Usage: check-agent-neutrality.sh [--ci] [--root <dir>] [--only <scope>]' \
            '' \
            'Options:' \
            '  --ci              CI mode: reject symlinks for config files and target files,' \
            '                    and reject missing target files.' \
            '  --root <dir>      Target root directory to scan (default: repo root).' \
            '  --only <scope>    Only scan target paths matching <scope> or <scope>/*.' \
            '                    Exits non-zero if no target matches <scope>.' \
            '  -h, --help        Show this help message.'
    fi
}

trim_ws() {
    printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

validate_relpath() {
    local p="$1" label="$2" src="$3"
    if [ -z "$p" ]; then
        printf 'ERROR: empty %s in %s\n' "$label" "$src" >&2
        exit 2
    fi
    case "$p" in
        /*|../*|*/../*|*/..|..)
            printf 'ERROR: invalid %s in %s: %s\n' "$label" "$src" "$p" >&2
            exit 2
            ;;
    esac
}

list_contains() {
    local list="$1" needle="$2" item
    [ -z "$list" ] && return 1
    while IFS= read -r item || [ -n "$item" ]; do
        [ -z "$item" ] && continue
        if [ "$item" = "$needle" ]; then
            return 0
        fi
    done < <(printf '%s' "$list")
    return 1
}

matches_scope() {
    local target="$1" scope="$2"
    if [ -z "$scope" ]; then
        return 0
    fi
    if [ "$target" = "$scope" ]; then
        return 0
    fi
    case "$target" in
        "${scope}/"*)
            return 0
            ;;
    esac
    return 1
}

scan_file() {
    local target="$1" allow_marker="$2"
    LC_ALL=C awk -v relpath="$target" -v allow_marker="$allow_marker" '
    BEGIN {
        in_block = 0
        start_line = 0
        hits = 0
        marker_err = 0
    }
    {
        line = $0
        sub(/\r$/, "", line)
        trimmed = line
        gsub(/^[ \t]+|[ \t]+$/, "", trimmed)

        if (allow_marker == 1) {
            if (trimmed == "<!-- neutrality-allow:start -->") {
                if (in_block == 1) {
                    printf "%s:%d: ERROR: nested neutrality-allow:start marker (previous opened at line %d)\n", relpath, NR, start_line > "/dev/stderr"
                    marker_err = 1
                } else {
                    in_block = 1
                    start_line = NR
                }
                next
            }
            if (trimmed == "<!-- neutrality-allow:end -->") {
                if (in_block == 0) {
                    printf "%s:%d: ERROR: unexpected neutrality-allow:end marker without matching start\n", relpath, NR > "/dev/stderr"
                    marker_err = 1
                } else {
                    in_block = 0
                    start_line = 0
                }
                next
            }
            if (in_block == 1) {
                next
            }
        }

        lc = tolower(line)
        if (lc ~ /(^|[^a-z0-9_])(claude|codex|antigravity|agy|opus|sonnet|haiku|flash_lite|flash|gemini|pro)([^a-z0-9_]|$)/) {
            printf "%s:%d: %s\n", relpath, NR, line
            hits++
        }
    }
    END {
        if (allow_marker == 1 && in_block == 1) {
            printf "%s:%d: ERROR: unclosed neutrality-allow:start marker (missing <!-- neutrality-allow:end -->)\n", relpath, start_line > "/dev/stderr"
            marker_err = 1
        }
        if (hits > 0 || marker_err > 0) {
            exit 1
        }
    }
    ' "$target"
}

ci_mode=0
root_dir=""
only_scope=""

while [ "$#" -gt 0 ]; do
    case "$1" in
        --ci)
            ci_mode=1
            shift
            ;;
        --root)
            if [ "$#" -lt 2 ] || [ -z "$2" ]; then
                printf 'ERROR: --root requires a directory argument\n' >&2
                exit 2
            fi
            root_dir="$2"
            shift 2
            ;;
        --only)
            if [ "$#" -lt 2 ] || [ -z "$2" ]; then
                printf 'ERROR: --only requires a scope argument\n' >&2
                exit 2
            fi
            only_scope="$2"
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

if [ -z "$root_dir" ]; then
    script_dir=$(cd -P "$(dirname "$0")" && pwd) || exit 2
    root_dir=$(cd -P "${script_dir}/.." && pwd) || exit 2
fi

if [ ! -d "$root_dir" ]; then
    printf 'ERROR: root directory does not exist: %s\n' "$root_dir" >&2
    exit 2
fi
cd "$root_dir" || exit 2

targets_rel="workflow-qa/neutrality-targets.conf"
allowlist_rel="workflow-qa/neutrality-allowlist.conf"

if [ "$ci_mode" -eq 1 ]; then
    if [ -L "$targets_rel" ]; then
        printf 'ERROR: targets config must not be a symlink in --ci mode: %s\n' "$targets_rel" >&2
        exit 1
    fi
    if [ -L "$allowlist_rel" ]; then
        printf 'ERROR: allowlist config must not be a symlink in --ci mode: %s\n' "$allowlist_rel" >&2
        exit 1
    fi
fi

if [ ! -f "$targets_rel" ]; then
    printf 'ERROR: targets config not found: %s\n' "$targets_rel" >&2
    exit 2
fi

targets_raw=$(cat "$targets_rel") || exit 2
targets_clean=$(printf '%s\n' "$targets_raw" | tr -d '\r')

targets=""
target_count=0
while IFS= read -r raw_line || [ -n "$raw_line" ]; do
    trimmed=$(trim_ws "$raw_line")
    case "$trimmed" in
        ''|\#*)
            continue
            ;;
    esac
    validate_relpath "$trimmed" "target path" "$targets_rel"
    targets="${targets}${trimmed}
"
    target_count=$((target_count + 1))
done < <(printf '%s\n' "$targets_clean")

if [ "$target_count" -eq 0 ]; then
    printf 'ERROR: no target entries found in %s\n' "$targets_rel" >&2
    exit 2
fi

file_allows=""
marker_allows=""

if [ -e "$allowlist_rel" ]; then
    if [ ! -f "$allowlist_rel" ]; then
        printf 'ERROR: allowlist config is not a regular file: %s\n' "$allowlist_rel" >&2
        exit 2
    fi
    allow_raw=$(cat "$allowlist_rel") || exit 2
    allow_clean=$(printf '%s\n' "$allow_raw" | tr -d '\r')
    while IFS= read -r raw_line || [ -n "$raw_line" ]; do
        trimmed=$(trim_ws "$raw_line")
        case "$trimmed" in
            ''|\#*)
                continue
                ;;
        esac
        case "$trimmed" in
            file:*)
                allow_path=$(trim_ws "${trimmed#file:}")
                validate_relpath "$allow_path" "allowlist file path" "$allowlist_rel"
                file_allows="${file_allows}${allow_path}
"
                ;;
            marker:*)
                allow_path=$(trim_ws "${trimmed#marker:}")
                validate_relpath "$allow_path" "allowlist marker path" "$allowlist_rel"
                marker_allows="${marker_allows}${allow_path}
"
                ;;
            block:*)
                allow_path=$(trim_ws "${trimmed#block:}")
                validate_relpath "$allow_path" "allowlist block path" "$allowlist_rel"
                marker_allows="${marker_allows}${allow_path}
"
                ;;
            *)
                printf 'ERROR: malformed allowlist entry in %s (expected file:/marker:/block:): %s\n' "$allowlist_rel" "$trimmed" >&2
                exit 2
                ;;
        esac
    done < <(printf '%s\n' "$allow_clean")
fi

scope_clean="${only_scope#./}"
while :; do
    case "$scope_clean" in
        */)
            [ "$scope_clean" = "/" ] && break
            scope_clean="${scope_clean%/}"
            ;;
        *)
            break
            ;;
    esac
done

checked_count=0
exempted_count=0
fail=0

while IFS= read -r target || [ -n "$target" ]; do
    [ -z "$target" ] && continue
    if ! matches_scope "$target" "$scope_clean"; then
        continue
    fi
    checked_count=$((checked_count + 1))

    if [ "$ci_mode" -eq 1 ] && [ -L "$target" ]; then
        printf 'ERROR: %s is a symlink (symlinks are forbidden in --ci mode)\n' "$target" >&2
        fail=1
        continue
    fi

    if [ ! -f "$target" ]; then
        printf 'ERROR: target file does not exist: %s\n' "$target" >&2
        fail=1
        continue
    fi

    if list_contains "$file_allows" "$target"; then
        exempted_count=$((exempted_count + 1))
        continue
    fi

    allow_marker=0
    if list_contains "$marker_allows" "$target"; then
        allow_marker=1
    fi

    if ! scan_file "$target" "$allow_marker"; then
        fail=1
    fi
done < <(printf '%s' "$targets")

if [ -n "$scope_clean" ] && [ "$checked_count" -eq 0 ]; then
    printf 'ERROR: no targets matched --only scope: %s\n' "$only_scope" >&2
    exit 2
fi

if [ "$fail" -ne 0 ]; then
    printf 'ERROR: agent-neutrality check failed (%d targets checked)\n' "$checked_count" >&2
    exit 1
fi

printf 'OK: agent-neutrality check passed (%d targets checked, %d exempted by file allowlist)\n' \
    "$checked_count" "$exempted_count"
exit 0
