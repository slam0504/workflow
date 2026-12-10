#!/usr/bin/env bash
# Automated test suite for lib/i18n.sh, locales/*.sh, and CLI i18n (Bash 3.2 compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
I18N_LIB="${REPO_ROOT}/lib/i18n.sh"
LOCALE_EN="${REPO_ROOT}/locales/en.sh"
LOCALE_ZH_TW="${REPO_ROOT}/locales/zh-TW.sh"

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"

wf_test_init_home

unset WORKFLOW_LANG LC_ALL LC_MESSAGES LANG WORKFLOW_LOCALES_DIR

# --- T0: Existence, executability, syntax, no here-doc/here-string ---
for f in "$I18N_LIB" "$LOCALE_EN" "$LOCALE_ZH_TW"; do
  if [ -x "$f" ]; then
    wf_test_pass "T0 executable: ${f#"${REPO_ROOT}/"}"
  else
    wf_test_fail "T0 executable: ${f#"${REPO_ROOT}/"}" "missing or not executable"
  fi
done

for f in "$I18N_LIB" "$LOCALE_EN" "$LOCALE_ZH_TW"; do
  rc=0
  /bin/bash -n "$f" >/dev/null 2>&1 || rc=$?
  wf_assert_rc "T0 bash -n: ${f#"${REPO_ROOT}/"}" 0 "$rc"
done

for f in "$I18N_LIB" "$LOCALE_EN" "$LOCALE_ZH_TW"; do
  if grep -nE '<<' "$f" >/dev/null 2>&1; then
    wf_test_fail "T0 no heredoc/herestring: ${f#"${REPO_ROOT}/"}" "found <<"
  else
    wf_test_pass "T0 no heredoc/herestring: ${f#"${REPO_ROOT}/"}"
  fi
done

# Helper to run a clean bash snippet with explicit env assignments
run_i18n_snippet() {
  local snippet="$1"
  shift
  env -u WORKFLOW_LANG -u LC_ALL -u LC_MESSAGES -u LANG -u WORKFLOW_LOCALES_DIR "$@" \
    /bin/bash -c "$snippet"
}

# --- T1: wf_detect_lang priority and locale variant normalization ---
check_detect() {
  local label="$1"
  local expected="$2"
  shift 2
  local out rc=0
  out=$(run_i18n_snippet "source \"${I18N_LIB}\" && wf_detect_lang" "$@") || rc=$?
  if [ "$rc" -ne 0 ]; then
    wf_test_fail "$label" "exit=${rc}"
    return 0
  fi
  wf_assert_eq "$label" "$expected" "$out"
}

check_detect "T1.1 WORKFLOW_LANG overrides LC_ALL/LC_MESSAGES/LANG" "zh-TW" \
  "LANG=en_US.UTF-8" "LC_MESSAGES=en_US.UTF-8" "LC_ALL=en_US.UTF-8" "WORKFLOW_LANG=zh-TW"
check_detect "T1.2 LC_ALL overrides LC_MESSAGES and LANG" "en" \
  "LANG=zh_TW.UTF-8" "LC_MESSAGES=zh_TW.UTF-8" "LC_ALL=en_US.UTF-8"
check_detect "T1.3 LC_MESSAGES overrides LANG" "en" \
  "LANG=zh_TW.UTF-8" "LC_MESSAGES=en_US.UTF-8"
check_detect "T1.4 LC_ALL=C overrides LANG=zh_TW.UTF-8" "en" \
  "LANG=zh_TW.UTF-8" "LC_ALL=C"

for v in "zh_TW.UTF-8" "zh_HK.UTF-8" "zh_MO" "zh-Hant" "zh-Hant-TW" "zh-TW" "zh"; do
  check_detect "T1.5 variant ${v} -> zh-TW" "zh-TW" "LANG=${v}"
done

for v in "en_US.UTF-8" "en" "C" "C.UTF-8" "POSIX"; do
  check_detect "T1.6 variant ${v} -> en" "en" "LANG=${v}"
done
check_detect "T1.7 empty env -> en" "en"
check_detect "T1.8 unknown fr_FR.UTF-8 -> en" "en" "WORKFLOW_LANG=fr_FR.UTF-8"

# --- T2: wf_msg / wf_msgln formatting, fallback, and security rejection ---
rc=0
out=$(run_i18n_snippet "source \"${I18N_LIB}\" && wf_msg install.usage.header demo && printf '|' && wf_msgln install.usage.options_title" "WORKFLOW_LANG=zh-TW" 2>&1) || rc=$?
wf_assert_rc "T2.1a zh-TW wf_msg/wf_msgln exit 0" 0 "$rc" "$out"
wf_assert_eq "T2.1b zh-TW wf_msg/wf_msgln output" "用法：demo [選項]|選項：" "$out"

rc=0
out=$(run_i18n_snippet "source \"${I18N_LIB}\" && wf_msg install.usage.header demo && printf '|' && wf_msgln install.usage.options_title" "WORKFLOW_LANG=en" 2>&1) || rc=$?
wf_assert_rc "T2.2a en wf_msg/wf_msgln exit 0" 0 "$rc" "$out"
wf_assert_eq "T2.2b en wf_msg/wf_msgln output" "Usage: demo [OPTIONS]|Options:" "$out"

out=$(run_i18n_snippet "source \"${I18N_LIB}\" && wf_msg nonexistent.i18n.key" "WORKFLOW_LANG=zh-TW" 2>&1)
wf_assert_eq "T2.3 unknown key falls back to key name" "nonexistent.i18n.key" "$out"

partial_dir="${WF_TEST_TMP}/partial-locales"
mkdir -p "$partial_dir"
printf '%s\n' \
  'wf_locale_lookup_partial() {' \
  '  case "${1:-}" in' \
  '    install.usage.header) printf '\''%s'\'' '\''Partial: %s'\''; return 0 ;;' \
  '    *) return 1 ;;' \
  '  esac' \
  '}' > "${partial_dir}/partial.sh"

rc=0
out=$(run_i18n_snippet "source \"${I18N_LIB}\" && wf_msg install.usage.header demo && printf '|' && wf_msg install.usage.options_title" "WORKFLOW_LOCALES_DIR=${partial_dir}" "WORKFLOW_LANG=partial" 2>&1) || rc=$?
wf_assert_rc "T2.4a partial locale exit 0" 0 "$rc" "$out"
wf_assert_eq "T2.4b partial locale falls back to en for missing key" "Partial: demo|Options:" "$out"

sec_base="${WF_TEST_TMP}/sec-test"
sec_locales="${sec_base}/locales"
mkdir -p "$sec_locales"
sec_marker="${sec_base}/pwned.marker"
printf 'touch "%s"\n' "$sec_marker" > "${sec_base}/evil.sh"

for bad_val in \
  "../evil" \
  "${sec_base}/evil" \
  "zh;id" \
  "\$(touch ${sec_marker})" \
  "-bad" \
  "_bad" \
  "zh..tw" \
  "zh tw"; do
  rc=0
  out=$(run_i18n_snippet "source \"${I18N_LIB}\" && wf_detect_lang && wf_msg install.usage.header demo" \
    "WORKFLOW_LOCALES_DIR=${sec_locales}" "WORKFLOW_LANG=${bad_val}" 2>&1) || rc=$?
  wf_assert_rc "T2.5 unsafe locale (${bad_val}) exit 0" 0 "$rc" "$out"
  wf_assert_eq "T2.5 unsafe locale (${bad_val}) no marker" "absent" "$([ -e "$sec_marker" ] && echo present || echo absent)"
  wf_assert_eq "T2.5 unsafe locale (${bad_val}) falls back to en" "en"$'\n'"Usage: demo [OPTIONS]" "$out"
done

# --- T3: Custom WORKFLOW_LOCALES_DIR (ja) & symlinked script resolution ---
ja_dir="${WF_TEST_TMP}/ja-locales"
mkdir -p "$ja_dir"
printf '%s\n' \
  'wf_locale_lookup_ja() {' \
  '  case "${1:-}" in' \
  '    install.usage.header) printf '\''%s'\'' '\''使い方: %s [オプション]'\''; return 0 ;;' \
  '    *) return 1 ;;' \
  '  esac' \
  '}' > "${ja_dir}/ja.sh"

rc=0
out=$(run_i18n_snippet "source \"${I18N_LIB}\" && wf_msg install.usage.header demo && printf '|' && wf_msg install.usage.options_title" \
  "WORKFLOW_LOCALES_DIR=${ja_dir}" "WORKFLOW_LANG=ja" 2>&1) || rc=$?
wf_assert_rc "T3.1a custom ja.sh exit 0" 0 "$rc" "$out"
wf_assert_eq "T3.1b custom ja.sh translates header and falls back to en" "使い方: demo [オプション]|Options:" "$out"

rc=0
out=$(run_i18n_snippet "source \"${I18N_LIB}\" && wf_detect_lang" \
  "WORKFLOW_LOCALES_DIR=${ja_dir}" "WORKFLOW_LANG=ja_JP.UTF-8" 2>&1) || rc=$?
wf_assert_rc "T3.2a subtag ja_JP.UTF-8 exit 0" 0 "$rc" "$out"
wf_assert_eq "T3.2b subtag ja_JP.UTF-8 resolves to ja" "ja" "$out"

rc=0
out=$(env -u LC_ALL -u LC_MESSAGES -u LANG WORKFLOW_LOCALES_DIR="$ja_dir" WORKFLOW_LANG="ja" /bin/bash "${REPO_ROOT}/install.sh" --help 2>&1) || rc=$?
wf_assert_rc "T3.3a install.sh --help with custom ja exit 0" 0 "$rc" "$out"
wf_assert_contains "T3.3b install.sh --help with ja prints Japanese header" "$out" "使い方:"
wf_assert_contains "T3.3c install.sh --help with ja falls back to Options:" "$out" "Options:"

sym_bin="${WF_TEST_TMP}/sym-bin"
mkdir -p "$sym_bin"
ln -s "${REPO_ROOT}/install.sh" "${sym_bin}/wf-install"
rc=0
out=$(env -u LC_ALL -u LC_MESSAGES -u LANG WORKFLOW_LANG="zh-TW" /bin/bash "${sym_bin}/wf-install" --help 2>&1) || rc=$?
wf_assert_rc "T3.4a symlinked install.sh --help exit 0" 0 "$rc" "$out"
wf_assert_contains "T3.4b symlinked install.sh resolves locales zh-TW" "$out" "用法："

# --- T4: All 8 CLI scripts --help in zh-TW and en ---
cli_list=(
  "install.sh|--agents|--non-interactive|--dry-run|--status|--ac-root|--ac-python|--ac-config-dir|--ac-local-config"
  "uninstall.sh|--yes|--purge-config|--dry-run"
  "lib/wf-dispatch.sh|--role|--workdir|--prompt-file|--output"
  "git-branch-workflow/skill/scripts/invoke-reviewer.sh|--workdir|--topic|--phase|--output"
  "teamwork-workflow/skill/scripts/invoke-planner.sh|--workdir|--request|--output"
  "teamwork-workflow/skill/scripts/invoke-auditor.sh|--mode|--workdir|--request|--milestones|--output"
  "workflow-qa/check-agent-neutrality.sh|--ci|--root|--only"
  "workflow-qa/doc-size-gate.sh|--staged|--ci|--repo|--config"
)

for entry in "${cli_list[@]}"; do
  rel_path="${entry%%|*}"
  flags_pipe="${entry#*|}"
  script_path="${REPO_ROOT}/${rel_path}"

  rc=0
  out_zh=$(env -u LC_ALL -u LC_MESSAGES -u LANG -u WORKFLOW_LOCALES_DIR WORKFLOW_LANG="zh-TW" /bin/bash "$script_path" --help 2>&1) || rc=$?
  wf_assert_rc "T4 zh-TW --help exit 0: ${rel_path}" 0 "$rc" "$out_zh"
  wf_assert_contains "T4 zh-TW --help has 用法: ${rel_path}" "$out_zh" "用法"
  wf_assert_not_contains "T4 zh-TW --help has no Usage:: ${rel_path}" "$out_zh" "Usage:"

  missing_flag=""
  rest_flags="${flags_pipe}|"
  while [ -n "$rest_flags" ]; do
    flg="${rest_flags%%|*}"
    rest_flags="${rest_flags#*|}"
    [ -n "$flg" ] || continue
    case "$out_zh" in
      *"$flg"*) ;;
      *) missing_flag="${missing_flag} ${flg}" ;;
    esac
  done
  wf_assert_eq "T4 zh-TW --help preserves flags: ${rel_path}" "" "$missing_flag"

  rc=0
  out_en=$(env -u LC_ALL -u LC_MESSAGES -u WORKFLOW_LOCALES_DIR LANG="zh_TW.UTF-8" WORKFLOW_LANG="en" /bin/bash "$script_path" --help 2>&1) || rc=$?
  wf_assert_rc "T4 en --help exit 0: ${rel_path}" 0 "$rc" "$out_en"
  wf_assert_contains "T4 en --help has Usage:: ${rel_path}" "$out_en" "Usage:"
  wf_assert_not_contains "T4 en --help has no 用法: ${rel_path}" "$out_en" "用法"

  missing_flag=""
  rest_flags="${flags_pipe}|"
  while [ -n "$rest_flags" ]; do
    flg="${rest_flags%%|*}"
    rest_flags="${rest_flags#*|}"
    [ -n "$flg" ] || continue
    case "$out_en" in
      *"$flg"*) ;;
      *) missing_flag="${missing_flag} ${flg}" ;;
    esac
  done
  wf_assert_eq "T4 en --help preserves flags: ${rel_path}" "" "$missing_flag"
done

# --- T5: Unknown option writes localized usage to stderr and exits non-zero ---
for entry in "${cli_list[@]}"; do
  rel_path="${entry%%|*}"
  script_path="${REPO_ROOT}/${rel_path}"
  err_file="${WF_TEST_TMP}/stderr.log"
  rc=0
  env -u LC_ALL -u LC_MESSAGES -u LANG -u WORKFLOW_LOCALES_DIR WORKFLOW_LANG="zh-TW" /bin/bash "$script_path" --unknown-opt >/dev/null 2>"$err_file" || rc=$?
  err_text=$(cat "$err_file")
  wf_assert_rc_nonzero "T5 unknown-opt nonzero: ${rel_path}" "$rc" "$err_text"
  wf_assert_contains "T5 unknown-opt stderr has zh-TW usage: ${rel_path}" "$err_text" "用法"
done

# --- T6: install.sh interactive zh-TW / en override, machine tokens, standalone QA fallback ---
int_zh_home="${WF_TEST_TMP}/int-zh-home"
mkdir -p "$int_zh_home"
rc=0
out=$(printf 'claude\n\n\n\n\n\n' | env -u WORKFLOW_LANG -u LC_ALL -u LC_MESSAGES -u WORKFLOW_LOCALES_DIR LANG="zh_TW.UTF-8" /bin/bash "${REPO_ROOT}/install.sh" --home "$int_zh_home" 2>&1) || rc=$?
wf_assert_rc "T6.1a interactive zh-TW exit 0" 0 "$rc" "$out"
wf_assert_contains "T6.1b interactive zh-TW shows 可用" "$out" "可用"
wf_assert_contains "T6.1c interactive zh-TW shows 選擇" "$out" "選擇"
wf_assert_contains "T6.1d interactive zh-TW shows 預設" "$out" "預設"
wf_assert_contains "T6.1e interactive zh-TW shows isolation notice" "$out" "唯讀|隔離"
wf_assert_eq "T6.1f interactive zh-TW wrote roles.conf" "present" "$([ -f "${int_zh_home}/.config/workflow/roles.conf" ] && echo present || echo absent)"

int_en_home="${WF_TEST_TMP}/int-en-home"
mkdir -p "$int_en_home"
rc=0
out=$(printf 'claude\n\n\n\n\n\n' | env -u LC_ALL -u LC_MESSAGES -u WORKFLOW_LOCALES_DIR LANG="zh_TW.UTF-8" WORKFLOW_LANG="en" /bin/bash "${REPO_ROOT}/install.sh" --home "$int_en_home" 2>&1) || rc=$?
wf_assert_rc "T6.2a interactive en override exit 0" 0 "$rc" "$out"
wf_assert_contains "T6.2b interactive en shows Available AI agents" "$out" "Available AI agents"
wf_assert_contains "T6.2c interactive en shows Default role assignment" "$out" "Default role assignment"

compat_home="${WF_TEST_TMP}/compat-home"
mkdir -p "$compat_home"
rc=0
out=$(env -u LC_ALL -u LC_MESSAGES -u LANG WORKFLOW_LANG="zh-TW" /bin/bash "${REPO_ROOT}/install.sh" --non-interactive --agents claude --home "$compat_home" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.3a dry-run under zh-TW exit 0" 0 "$rc" "$out"
wf_assert_contains "T6.3b dry-run under zh-TW keeps [DRY-RUN]" "$out" '\[DRY-RUN\]'

env -u LC_ALL -u LC_MESSAGES -u LANG WORKFLOW_LANG="zh-TW" /bin/bash "${REPO_ROOT}/install.sh" --non-interactive --agents claude --home "$compat_home" >/dev/null
rc=0
out=$(env -u LC_ALL -u LC_MESSAGES -u LANG WORKFLOW_LANG="zh-TW" /bin/bash "${REPO_ROOT}/install.sh" --status --home "$compat_home" 2>&1) || rc=$?
wf_assert_rc "T6.3c status under zh-TW exit 0" 0 "$rc" "$out"
wf_assert_contains "T6.3d status under zh-TW keeps claude/teamwork-workflow: ok" "$out" "claude/teamwork-workflow:[[:space:]]*ok"

rc=0
out=$(env -u LC_ALL -u LC_MESSAGES -u LANG WORKFLOW_LANG="zh-TW" /bin/bash "${REPO_ROOT}/uninstall.sh" --home "$compat_home" 2>&1) || rc=$?
wf_assert_rc "T6.3e uninstall preview under zh-TW exit 0" 0 "$rc" "$out"
wf_assert_contains "T6.3f uninstall preview keeps DRY-RUN" "$out" "DRY-RUN"
wf_assert_contains "T6.3g uninstall preview keeps with --yes" "$out" "with --yes"

standalone_dir="${WF_TEST_TMP}/standalone-qa"
mkdir -p "$standalone_dir"
cp "${REPO_ROOT}/workflow-qa/check-agent-neutrality.sh" "${standalone_dir}/check-agent-neutrality.sh"
cp "${REPO_ROOT}/workflow-qa/doc-size-gate.sh" "${standalone_dir}/doc-size-gate.sh"

rc=0
out=$(env -u LC_ALL -u LC_MESSAGES -u LANG WORKFLOW_LANG="zh-TW" /bin/bash "${standalone_dir}/check-agent-neutrality.sh" --help 2>&1) || rc=$?
wf_assert_rc "T6.4a standalone check-agent-neutrality.sh --help exit 0" 0 "$rc" "$out"
wf_assert_contains "T6.4b standalone check-agent-neutrality.sh fallback Usage:" "$out" "Usage:"

rc=0
out=$(env -u LC_ALL -u LC_MESSAGES -u LANG WORKFLOW_LANG="zh-TW" /bin/bash "${standalone_dir}/doc-size-gate.sh" --help 2>&1) || rc=$?
wf_assert_rc "T6.4c standalone doc-size-gate.sh --help exit 0" 0 "$rc" "$out"
wf_assert_contains "T6.4d standalone doc-size-gate.sh fallback Usage:" "$out" "Usage:"

wf_test_summary 167
