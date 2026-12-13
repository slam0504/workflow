#!/usr/bin/env bash
# Automated test suite for uninstall.sh (Bash 3.2 & ShellCheck -S warning compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
INSTALLER_LIB="${REPO_ROOT}/lib/installer-lib.sh"
INSTALL_SH="${REPO_ROOT}/install.sh"
UNINSTALL_SH="${REPO_ROOT}/uninstall.sh"

# Capture real $HOME state BEFORE wf_test_init_home overrides HOME
REAL_HOME="${HOME:-}"
_snapshot_home_paths() {
  local base_home="${1:-}"
  local p entry hash
  base_home="${base_home%/}"
  for p in \
    "${base_home}/.config/workflow" \
    "${base_home}/.claude/skills" \
    "${base_home}/.agents/skills" \
    "${base_home}/.gemini/config/skills"; do
    if [ ! -e "$p" ] && [ ! -L "$p" ]; then
      printf 'absent|%s\n' "$p"
      continue
    fi
    if [ -d "$p" ]; then
      while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        if [ -L "$entry" ]; then
          printf 'symlink|%s|%s\n' "$entry" "$(readlink "$entry" 2>/dev/null || true)"
        elif [ -d "$entry" ]; then
          printf 'dir|%s\n' "$entry"
        elif [ -f "$entry" ]; then
          hash=$(cksum < "$entry" 2>/dev/null | awk '{print $1 ":" $2}')
          printf 'file|%s|%s\n' "$entry" "$hash"
        else
          printf 'other|%s\n' "$entry"
        fi
      done < <(find -H "$p" 2>/dev/null | LC_ALL=C sort)
    elif [ -L "$p" ]; then
      printf 'symlink|%s|%s\n' "$p" "$(readlink "$p" 2>/dev/null || true)"
    elif [ -f "$p" ]; then
      hash=$(cksum < "$p" 2>/dev/null | awk '{print $1 ":" $2}')
      printf 'file|%s|%s\n' "$p" "$hash"
    else
      printf 'other|%s\n' "$p"
    fi
  done
}

_snapshot_real_home() {
  _snapshot_home_paths "$REAL_HOME"
}
REAL_HOME_BEFORE=$(_snapshot_real_home)

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"

wf_test_init_home

WF_UNINST_EXTRA_TMP=""
_uninstall_test_cleanup() {
  if [ -n "${WF_UNINST_EXTRA_TMP:-}" ] && [ -d "${WF_UNINST_EXTRA_TMP}" ]; then
    chmod -R u+w "${WF_UNINST_EXTRA_TMP}" 2>/dev/null || true
    rm -rf "${WF_UNINST_EXTRA_TMP}"
  fi
  wf_test_cleanup
}
trap _uninstall_test_cleanup EXIT

if [ ! -f "$COMMON_LIB" ] || [ ! -f "$INSTALLER_LIB" ] || [ ! -x "$INSTALL_SH" ]; then
  wf_test_fail "prerequisite libs and install.sh exist" "missing prerequisite under ${REPO_ROOT}"
  wf_test_summary
  exit 1
fi
if [ ! -x "$UNINSTALL_SH" ]; then
  wf_test_fail "uninstall.sh exists and is executable" "missing or not executable: ${UNINSTALL_SH}"
  wf_test_summary
  exit 1
fi

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"
# shellcheck source=../lib/installer-lib.sh
source "$INSTALLER_LIB"

# --- 0. Static safety guards & CLI usage ---
if grep -qE 'rm[[:space:]]+-[a-zA-Z]*r|rm[[:space:]]+--recursive' "$UNINSTALL_SH"; then
  wf_test_fail "T0a static guard: uninstall.sh contains no rm -r / rm -rf" "found forbidden recursive rm"
else
  wf_test_pass "T0a static guard: uninstall.sh contains no rm -r / rm -rf"
fi

if grep -qE '<<|<<<' "$UNINSTALL_SH"; then
  wf_test_fail "T0b static guard: uninstall.sh contains no here-doc/here-string" "found << or <<<"
else
  wf_test_pass "T0b static guard: uninstall.sh contains no here-doc/here-string"
fi

rc=0
out=$("$UNINSTALL_SH" --help 2>&1) || rc=$?
wf_assert_rc "T0c --help exit 0" 0 "$rc" "$out"
wf_assert_contains "T0d --help documents --yes" "$out" "[[:space:]]--yes"
wf_assert_contains "T0e --help documents --purge-config" "$out" "[[:space:]]--purge-config"
wf_assert_contains "T0f --help documents --dry-run" "$out" "[[:space:]]--dry-run"

rc=0
out=$("$UNINSTALL_SH" --unknown-flag 2>&1) || rc=$?
wf_assert_rc "T0g unknown flag exit 1" 1 "$rc" "$out"

rc=0
out=$("$UNINSTALL_SH" --config 2>&1) || rc=$?
wf_assert_rc "T0h --config missing value exit 1" 1 "$rc" "$out"

# --- 1. Default preview mode (no --yes), explicit --dry-run, and --yes --dry-run ---
p_dir="${WF_TEST_TMP}/preview"
p_home="${p_dir}/home"
p_cfg="${p_dir}/roles.conf"
mkdir -p "$p_home"
"$INSTALL_SH" --non-interactive --agents agy,claude,codex --home "$p_home" --config "$p_cfg" >/dev/null

rc=0
out=$("$UNINSTALL_SH" --home "$p_home" --config "$p_cfg" 2>&1) || rc=$?
wf_assert_rc "T1a default preview (no --yes) exit 0" 0 "$rc" "$out"
wf_assert_contains "T1b default preview prints DRY-RUN" "$out" "DRY-RUN"
wf_assert_contains "T1c default preview reminds --yes" "$out" "with --yes"
wf_assert_contains "T1d default preview lists claude/teamwork-workflow" "$out" "${p_home}/\\.claude/skills/teamwork-workflow"
wf_assert_eq "T1e default preview keeps claude/teamwork-workflow link" "ok" "$(wf_symlink_state "${p_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T1f default preview keeps codex/bdd-acceptance link" "ok" "$(wf_symlink_state "${p_home}/.agents/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"
wf_assert_eq "T1g default preview keeps agy/git-branch-workflow link" "ok" "$(wf_symlink_state "${p_home}/.agents/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill")"
wf_assert_eq "T1h default preview keeps roles.conf" "present" "$([ -f "$p_cfg" ] && echo present || echo absent)"

rc=0
out=$("$UNINSTALL_SH" --dry-run --purge-config --home "$p_home" --config "$p_cfg" 2>&1) || rc=$?
wf_assert_rc "T1i --dry-run --purge-config exit 0" 0 "$rc" "$out"
wf_assert_contains "T1j --dry-run --purge-config previews config removal" "$out" "$p_cfg"
wf_assert_eq "T1k --dry-run --purge-config keeps roles.conf" "present" "$([ -f "$p_cfg" ] && echo present || echo absent)"
wf_assert_eq "T1l --dry-run --purge-config keeps symlinks" "ok" "$(wf_symlink_state "${p_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"

rc=0
out=$("$UNINSTALL_SH" --yes --dry-run --purge-config --home "$p_home" --config "$p_cfg" 2>&1) || rc=$?
wf_assert_rc "T1m --yes --dry-run --purge-config exit 0" 0 "$rc" "$out"
wf_assert_eq "T1n --yes --dry-run keeps symlinks intact" "ok" "$(wf_symlink_state "${p_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T1o --yes --dry-run keeps roles.conf intact" "present" "$([ -f "$p_cfg" ] && echo present || echo absent)"

# --- 2. Execute --yes without --purge-config ---
rc=0
out=$("$UNINSTALL_SH" --yes --home "$p_home" --config "$p_cfg" 2>&1) || rc=$?
wf_assert_rc "T2a --yes (no purge) exit 0" 0 "$rc" "$out"
wf_assert_eq "T2b claude/teamwork-workflow removed" "missing" "$(wf_symlink_state "${p_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T2c claude/git-branch-workflow removed" "missing" "$(wf_symlink_state "${p_home}/.claude/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill")"
wf_assert_eq "T2d claude/bdd-acceptance removed" "missing" "$(wf_symlink_state "${p_home}/.claude/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"
wf_assert_eq "T2e codex/teamwork-workflow removed" "missing" "$(wf_symlink_state "${p_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T2f codex/git-branch-workflow removed" "missing" "$(wf_symlink_state "${p_home}/.agents/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill")"
wf_assert_eq "T2g codex/bdd-acceptance removed" "missing" "$(wf_symlink_state "${p_home}/.agents/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"
wf_assert_eq "T2h agy/teamwork-workflow removed" "missing" "$(wf_symlink_state "${p_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T2i agy/git-branch-workflow removed" "missing" "$(wf_symlink_state "${p_home}/.agents/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill")"
wf_assert_eq "T2j agy/bdd-acceptance removed" "missing" "$(wf_symlink_state "${p_home}/.agents/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"
wf_assert_eq "T2k roles.conf preserved without --purge-config" "present" "$([ -f "$p_cfg" ] && echo present || echo absent)"
wf_assert_contains "T2l output informs config preserved" "$out" "purge-config|preserved|keep|KEEP"

# Idempotent rerun after --yes (config still present, links already missing)
rc=0
out=$("$UNINSTALL_SH" --yes --home "$p_home" --config "$p_cfg" 2>&1) || rc=$?
wf_assert_rc "T2m idempotent --yes rerun exit 0" 0 "$rc" "$out"
wf_assert_contains "T2n idempotent --yes rerun reports missing" "$out" "missing"
wf_assert_eq "T2o idempotent --yes rerun still preserves roles.conf" "present" "$([ -f "$p_cfg" ] && echo present || echo absent)"

# --- 3. Execute --yes --purge-config + idempotent rerun after purge ---
pc_dir="${WF_TEST_TMP}/purge"
pc_home="${pc_dir}/home"
pc_cfg="${pc_dir}/roles.conf"
mkdir -p "$pc_home"
"$INSTALL_SH" --non-interactive --agents claude,codex --home "$pc_home" --config "$pc_cfg" >/dev/null

rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$pc_home" --config "$pc_cfg" 2>&1) || rc=$?
wf_assert_rc "T3a --yes --purge-config exit 0" 0 "$rc" "$out"
wf_assert_eq "T3b claude/teamwork-workflow removed" "missing" "$(wf_symlink_state "${pc_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T3c codex/bdd-acceptance removed" "missing" "$(wf_symlink_state "${pc_home}/.agents/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"
wf_assert_eq "T3d roles.conf removed with --purge-config" "absent" "$([ -e "$pc_cfg" ] || [ -L "$pc_cfg" ] && echo present || echo absent)"

# Repeated uninstall after purge must be idempotent (exit 0)
rc=0
out=$("$UNINSTALL_SH" --home "$pc_home" --config "$pc_cfg" 2>&1) || rc=$?
wf_assert_rc "T3e preview after purge exit 0 (idempotent)" 0 "$rc" "$out"

rc=0
out=$("$UNINSTALL_SH" --yes --home "$pc_home" --config "$pc_cfg" 2>&1) || rc=$?
wf_assert_rc "T3f --yes after purge exit 0 (idempotent)" 0 "$rc" "$out"

rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$pc_home" --config "$pc_cfg" 2>&1) || rc=$?
wf_assert_rc "T3g --yes --purge-config after purge exit 0 (idempotent)" 0 "$rc" "$out"

# --- 4. Safe preservation: regular file, directory, foreign link, broken link, other skill ---
keep_dir="${WF_TEST_TMP}/safe-keep"
keep_home="${keep_dir}/home"
keep_cfg="${keep_dir}/roles.conf"
ext_dir="${keep_dir}/external-target"
mkdir -p "$keep_home" "$ext_dir"
printf 'external-secret\n' > "${ext_dir}/secret.txt"

"$INSTALL_SH" --non-interactive --agents claude,codex --home "$keep_home" --config "$keep_cfg" >/dev/null

# Mutate targets: keep claude/teamwork-workflow and codex/bdd-acceptance as valid repo links
rm -f "${keep_home}/.claude/skills/git-branch-workflow"
printf 'precious-regular-file\n' > "${keep_home}/.claude/skills/git-branch-workflow"

rm -f "${keep_home}/.claude/skills/bdd-acceptance"
mkdir -p "${keep_home}/.claude/skills/bdd-acceptance"
printf 'precious-dir-file\n' > "${keep_home}/.claude/skills/bdd-acceptance/note.txt"

printf 'other-skill-data\n' > "${keep_home}/.claude/skills/other-user-skill"

rm -f "${keep_home}/.agents/skills/teamwork-workflow"
ln -s "$ext_dir" "${keep_home}/.agents/skills/teamwork-workflow"

rm -f "${keep_home}/.agents/skills/git-branch-workflow"
ln -s "${keep_dir}/does-not-exist-anywhere" "${keep_home}/.agents/skills/git-branch-workflow"

rc=0
out=$("$UNINSTALL_SH" --yes --home "$keep_home" --config "$keep_cfg" 2>&1) || rc=$?
wf_assert_rc "T4a safe-keep --yes exit 0" 0 "$rc" "$out"
wf_assert_eq "T4b valid repo link claude/teamwork-workflow removed" "missing" "$(wf_symlink_state "${keep_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T4c valid repo link codex/bdd-acceptance removed" "missing" "$(wf_symlink_state "${keep_home}/.agents/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"
wf_assert_eq "T4d regular file preserved intact" "precious-regular-file" "$(cat "${keep_home}/.claude/skills/git-branch-workflow")"
wf_assert_eq "T4e directory and contents preserved intact" "precious-dir-file" "$(cat "${keep_home}/.claude/skills/bdd-acceptance/note.txt")"
wf_assert_eq "T4f unrelated other skill file preserved intact" "other-skill-data" "$(cat "${keep_home}/.claude/skills/other-user-skill")"
wf_assert_eq "T4g foreign symlink preserved" "$ext_dir" "$(readlink "${keep_home}/.agents/skills/teamwork-workflow")"
wf_assert_eq "T4h external target content untouched" "external-secret" "$(cat "${ext_dir}/secret.txt")"
wf_assert_eq "T4i broken symlink preserved" "${keep_dir}/does-not-exist-anywhere" "$(readlink "${keep_home}/.agents/skills/git-branch-workflow")"
wf_assert_contains "T4j output explicitly reports kept/preserved items" "$out" "KEEP|preserved|skip"
wf_assert_eq "T4k repo source dir still intact" "present" "$([ -d "${REPO_ROOT}/teamwork-workflow/skill" ] && echo present || echo absent)"

# Also verify wrong-skill symlink, foreign file symlink, and circular symlink are preserved
wrong_dir="${WF_TEST_TMP}/wrong-skill-link"
wrong_home="${wrong_dir}/home"
wrong_cfg="${wrong_dir}/roles.conf"
ext_file="${wrong_dir}/external-file.txt"
mkdir -p "$wrong_home"
printf 'external-file-content\n' > "$ext_file"
"$INSTALL_SH" --non-interactive --agents claude --home "$wrong_home" --config "$wrong_cfg" >/dev/null
rm -f "${wrong_home}/.claude/skills/teamwork-workflow"
ln -s "${REPO_ROOT}/bdd-acceptance/skill" "${wrong_home}/.claude/skills/teamwork-workflow"
rm -f "${wrong_home}/.claude/skills/git-branch-workflow"
ln -s "$ext_file" "${wrong_home}/.claude/skills/git-branch-workflow"
rm -f "${wrong_home}/.claude/skills/bdd-acceptance"
ln -s "${wrong_home}/.claude/skills/loop_b" "${wrong_home}/.claude/skills/bdd-acceptance"
ln -s "${wrong_home}/.claude/skills/bdd-acceptance" "${wrong_home}/.claude/skills/loop_b"

rc=0
out=$("$UNINSTALL_SH" --yes --home "$wrong_home" --config "$wrong_cfg" 2>&1) || rc=$?
wf_assert_rc "T4l foreign/wrong/circular symlinks --yes exit 0" 0 "$rc" "$out"
wf_assert_eq "T4m wrong-skill symlink preserved" "${REPO_ROOT}/bdd-acceptance/skill" "$(readlink "${wrong_home}/.claude/skills/teamwork-workflow")"
wf_assert_eq "T4n foreign file symlink preserved" "$ext_file" "$(readlink "${wrong_home}/.claude/skills/git-branch-workflow")"
wf_assert_eq "T4o external file content untouched" "external-file-content" "$(cat "$ext_file")"
wf_assert_eq "T4p circular symlink preserved without hang" "${wrong_home}/.claude/skills/loop_b" "$(readlink "${wrong_home}/.claude/skills/bdd-acceptance")"

# Also verify missing skills_dir (manually removed beforehand) is idempotent exit 0
miss_dir="${WF_TEST_TMP}/missing-skills-dir"
miss_home="${miss_dir}/home"
miss_cfg="${miss_dir}/roles.conf"
mkdir -p "$miss_home"
wf_cfg_write "$miss_cfg" "$REPO_ROOT" "claude" "claude" "claude" "claude" "teamwork-workflow"
rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$miss_home" --config "$miss_cfg" 2>&1) || rc=$?
wf_assert_rc "T4q missing skills_dir uninstall exit 0" 0 "$rc" "$out"
wf_assert_eq "T4r missing skills_dir config purged" "absent" "$([ -e "$miss_cfg" ] || [ -L "$miss_cfg" ] && echo present || echo absent)"

# --- 5. Malicious scenarios ---
# T5a: skills_dir itself is a symlink pointing to an external directory containing a valid repo symlink
mal1_dir="${WF_TEST_TMP}/mal-symlink-skills-dir"
mal1_home="${mal1_dir}/home"
mal1_ext="${mal1_dir}/external-skills"
mal1_cfg="${mal1_dir}/roles.conf"
mkdir -p "${mal1_home}/.claude" "$mal1_ext"
ln -s "$mal1_ext" "${mal1_home}/.claude/skills"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${mal1_ext}/teamwork-workflow"
printf 'ext-keep\n' > "${mal1_ext}/keep.txt"
wf_cfg_write "$mal1_cfg" "$REPO_ROOT" "claude" "claude" "claude" "claude" "teamwork-workflow"

rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$mal1_home" --config "$mal1_cfg" 2>&1) || rc=$?
wf_assert_rc "T5a symlinked skills_dir rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5b symlink inside external dir NOT deleted" "ok" "$(wf_symlink_state "${mal1_ext}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T5c external dir file untouched" "ext-keep" "$(cat "${mal1_ext}/keep.txt")"
wf_assert_eq "T5d skills_dir symlink itself untouched" "$mal1_ext" "$(readlink "${mal1_home}/.claude/skills")"
wf_assert_eq "T5e roles.conf preserved on unsafe skills_dir error" "present" "$([ -f "$mal1_cfg" ] && echo present || echo absent)"

# T5f: parent component of skills_dir (.claude) is a symlink
mal2_dir="${WF_TEST_TMP}/mal-symlink-parent"
mal2_home="${mal2_dir}/home"
mal2_ext="${mal2_dir}/external-claude"
mal2_cfg="${mal2_dir}/roles.conf"
mkdir -p "$mal2_home" "${mal2_ext}/skills"
ln -s "$mal2_ext" "${mal2_home}/.claude"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${mal2_ext}/skills/teamwork-workflow"
wf_cfg_write "$mal2_cfg" "$REPO_ROOT" "claude" "claude" "claude" "claude" "teamwork-workflow"

rc=0
out=$("$UNINSTALL_SH" --yes --home "$mal2_home" --config "$mal2_cfg" 2>&1) || rc=$?
wf_assert_rc "T5f symlinked parent (.claude) rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5g symlink inside external parent dir NOT deleted" "ok" "$(wf_symlink_state "${mal2_ext}/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"

# T5h: WORKFLOW_SKILLS_DIR_CLAUDE is a symlink or contains .. traversal
mal3_dir="${WF_TEST_TMP}/mal-env-skills-dir"
mal3_home="${mal3_dir}/home"
mal3_ext="${mal3_dir}/external-env"
mal3_cfg="${mal3_dir}/roles.conf"
mkdir -p "$mal3_home" "$mal3_ext"
ln -s "$mal3_ext" "${mal3_dir}/env-link"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${mal3_ext}/teamwork-workflow"
wf_cfg_write "$mal3_cfg" "$REPO_ROOT" "claude" "claude" "claude" "claude" "teamwork-workflow"

rc=0
out=$(WORKFLOW_SKILLS_DIR_CLAUDE="${mal3_dir}/env-link" "$UNINSTALL_SH" --yes --home "$mal3_home" --config "$mal3_cfg" 2>&1) || rc=$?
wf_assert_rc "T5h symlinked WORKFLOW_SKILLS_DIR_CLAUDE rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5i symlink inside WORKFLOW_SKILLS_DIR_CLAUDE target NOT deleted" "ok" "$(wf_symlink_state "${mal3_ext}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"

rc=0
out=$(WORKFLOW_SKILLS_DIR_CLAUDE="${mal3_dir}/home/../external-env" "$UNINSTALL_SH" --yes --home "$mal3_home" --config "$mal3_cfg" 2>&1) || rc=$?
wf_assert_rc "T5j traversal in WORKFLOW_SKILLS_DIR_CLAUDE rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5k traversal target NOT deleted" "ok" "$(wf_symlink_state "${mal3_ext}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"

# T5l: roles.conf points repo_root to a different external directory
mal4_dir="${WF_TEST_TMP}/mal-foreign-repo-root"
mal4_home="${mal4_dir}/home"
mal4_fake_repo="${mal4_dir}/fake-repo"
mal4_cfg="${mal4_dir}/roles.conf"
mkdir -p "${mal4_home}/.claude/skills" "${mal4_fake_repo}/teamwork-workflow/skill"
ln -s "${mal4_fake_repo}/teamwork-workflow/skill" "${mal4_home}/.claude/skills/teamwork-workflow"
wf_cfg_write "$mal4_cfg" "$mal4_fake_repo" "claude" "claude" "claude" "claude" "teamwork-workflow"

rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$mal4_home" --config "$mal4_cfg" 2>&1) || rc=$?
wf_assert_rc "T5l foreign repo_root rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5m foreign repo symlink NOT deleted" "${mal4_fake_repo}/teamwork-workflow/skill" "$(readlink "${mal4_home}/.claude/skills/teamwork-workflow")"
wf_assert_eq "T5n foreign repo_root roles.conf NOT purged" "present" "$([ -f "$mal4_cfg" ] && echo present || echo absent)"

# T5o: roles.conf has repo_root with .. traversal
mal5_dir="${WF_TEST_TMP}/mal-traversal-repo-root"
mal5_home="${mal5_dir}/home"
mal5_cfg="${mal5_dir}/roles.conf"
mkdir -p "${mal5_home}/.claude/skills"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${mal5_home}/.claude/skills/teamwork-workflow"
repo_base=$(basename "$REPO_ROOT")
{
  printf 'version=1\n'
  printf 'repo_root=%s/../%s\n' "$REPO_ROOT" "$repo_base"
  printf 'agents=claude\n'
  printf 'role.host=claude\n'
  printf 'role.planner=claude\n'
  printf 'role.auditor=claude\n'
  printf 'skills=teamwork-workflow\n'
} > "$mal5_cfg"

rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$mal5_home" --config "$mal5_cfg" 2>&1) || rc=$?
wf_assert_rc "T5o repo_root with .. traversal rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5p symlink untouched on repo_root traversal" "ok" "$(wf_symlink_state "${mal5_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T5q traversal roles.conf NOT purged" "present" "$([ -f "$mal5_cfg" ] && echo present || echo absent)"

# T5r: roles.conf contains $ injection
mal6_dir="${WF_TEST_TMP}/mal-dollar-injection"
mal6_home="${mal6_dir}/home"
mal6_cfg="${mal6_dir}/roles.conf"
mkdir -p "${mal6_home}/.claude/skills"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${mal6_home}/.claude/skills/teamwork-workflow"
{
  printf 'version=1\n'
  printf 'repo_root=%s/$(id)\n' "$REPO_ROOT"
  printf 'agents=claude\n'
  printf 'role.host=claude\n'
  printf 'role.planner=claude\n'
  printf 'role.auditor=claude\n'
  printf 'skills=teamwork-workflow\n'
} > "$mal6_cfg"

rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$mal6_home" --config "$mal6_cfg" 2>&1) || rc=$?
wf_assert_rc "T5r roles.conf with $ injection rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5s symlink untouched on $ injection" "ok" "$(wf_symlink_state "${mal6_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T5t injected roles.conf NOT purged" "present" "$([ -f "$mal6_cfg" ] && echo present || echo absent)"

# T5u: roles.conf contains malicious skill traversal (skills=../escape)
mal7_dir="${WF_TEST_TMP}/mal-skill-traversal"
mal7_home="${mal7_dir}/home"
mal7_cfg="${mal7_dir}/roles.conf"
mkdir -p "${mal7_home}/.claude/skills"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${mal7_home}/.claude/escape"
{
  printf 'version=1\n'
  printf 'repo_root=%s\n' "$REPO_ROOT"
  printf 'agents=claude\n'
  printf 'role.host=claude\n'
  printf 'role.planner=claude\n'
  printf 'role.auditor=claude\n'
  printf 'skills=../escape\n'
} > "$mal7_cfg"

rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$mal7_home" --config "$mal7_cfg" 2>&1) || rc=$?
wf_assert_rc "T5u skills=../escape rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5v escape symlink untouched" "ok" "$(wf_symlink_state "${mal7_home}/.claude/escape" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T5w bad-skills roles.conf NOT purged" "present" "$([ -f "$mal7_cfg" ] && echo present || echo absent)"

# T5x: --config points to symlink (valid target) with --yes --purge-config
mal8_dir="${WF_TEST_TMP}/mal-symlink-config"
mal8_home="${mal8_dir}/home"
mal8_real_cfg="${mal8_dir}/real-roles.conf"
mal8_link_cfg="${mal8_dir}/link-roles.conf"
mkdir -p "$mal8_home"
"$INSTALL_SH" --non-interactive --agents claude --skills teamwork-workflow --home "$mal8_home" --config "$mal8_real_cfg" >/dev/null
ln -s "$mal8_real_cfg" "$mal8_link_cfg"

rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$mal8_home" --config "$mal8_link_cfg" 2>&1) || rc=$?
wf_assert_rc "T5x symlink --config rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5y symlink --config NOT deleted" "$mal8_real_cfg" "$(readlink "$mal8_link_cfg")"
wf_assert_eq "T5z real config target NOT deleted" "present" "$([ -f "$mal8_real_cfg" ] && echo present || echo absent)"
wf_assert_eq "T5aa skill symlink untouched on symlink config" "ok" "$(wf_symlink_state "${mal8_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"

# T5ab: --config points to broken symlink with --yes --purge-config
mal9_link_cfg="${mal8_dir}/broken-link.conf"
ln -s "${mal8_dir}/no-such-file" "$mal9_link_cfg"
rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$mal8_home" --config "$mal9_link_cfg" 2>&1) || rc=$?
wf_assert_rc "T5ab broken symlink --config rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5ac broken symlink --config NOT deleted" "${mal8_dir}/no-such-file" "$(readlink "$mal9_link_cfg")"

# T5ad: --config points to a directory with --yes --purge-config
mal10_cfg_dir="${mal8_dir}/cfg-as-dir"
mkdir -p "$mal10_cfg_dir"
printf 'inside-dir\n' > "${mal10_cfg_dir}/keep.txt"
rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$mal8_home" --config "$mal10_cfg_dir" 2>&1) || rc=$?
wf_assert_rc "T5ad directory --config rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5ae directory --config untouched" "inside-dir" "$(cat "${mal10_cfg_dir}/keep.txt")"

# T5af: --config points to unrelated regular file with --yes --purge-config
mal11_plain="${mal8_dir}/unrelated.txt"
printf 'do-not-delete-me\n' > "$mal11_plain"
rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$mal8_home" --config "$mal11_plain" 2>&1) || rc=$?
wf_assert_rc "T5af unrelated regular file --config rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5ag unrelated regular file NOT deleted" "do-not-delete-me" "$(cat "$mal11_plain")"

# T5ah: mixed safe+unsafe agents pre-flight prevents partial removal
mal12_dir="${WF_TEST_TMP}/mal-mixed-agents"
mal12_home="${mal12_dir}/home"
mal12_ext="${mal12_dir}/ext-codex"
mal12_cfg="${mal12_dir}/roles.conf"
mkdir -p "${mal12_home}/.claude/skills" "${mal12_home}/.agents" "$mal12_ext"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${mal12_home}/.claude/skills/teamwork-workflow"
ln -s "$mal12_ext" "${mal12_home}/.agents/skills"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${mal12_ext}/teamwork-workflow"
wf_cfg_write "$mal12_cfg" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "teamwork-workflow"
rc=0
out=$("$UNINSTALL_SH" --yes --purge-config --home "$mal12_home" --config "$mal12_cfg" 2>&1) || rc=$?
wf_assert_rc "T5ah mixed safe+unsafe agents rejected with exit 2" 2 "$rc" "$out"
wf_assert_eq "T5ai pre-flight preserves safe agent link on abort" "ok" "$(wf_symlink_state "${mal12_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T5aj pre-flight preserves unsafe agent link on abort" "ok" "$(wf_symlink_state "${mal12_ext}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T5ak pre-flight preserves config on abort" "present" "$([ -f "$mal12_cfg" ] && echo present || echo absent)"

# T5al: roles.conf missing skills key with --yes --purge-config
mal13_dir="${WF_TEST_TMP}/mal-missing-skills"
mal13_home="${mal13_dir}/home"
mal13_cfg="${mal13_dir}/roles.conf"
mal13_err="${mal13_dir}/stderr.log"
mkdir -p "$mal13_home"
"$INSTALL_SH" --non-interactive --agents claude --home "$mal13_home" --config "$mal13_cfg" >/dev/null
{
  printf 'version=1\n'
  printf 'repo_root=%s\n' "$REPO_ROOT"
  printf 'agents=claude\n'
  printf 'role.host=claude\n'
  printf 'role.planner=claude\n'
  printf 'role.auditor=claude\n'
} > "$mal13_cfg"

rc=0
"$UNINSTALL_SH" --yes --purge-config --home "$mal13_home" --config "$mal13_cfg" >/dev/null 2>"$mal13_err" || rc=$?
err=$(cat "$mal13_err")
wf_assert_rc "T5al missing skills key rejected with exit 2" 2 "$rc" "$err"
wf_assert_contains "T5am missing skills error mentions skills on stderr" "$err" "skills"
wf_assert_eq "T5an missing skills roles.conf NOT purged" "present" "$([ -f "$mal13_cfg" ] && echo present || echo absent)"
wf_assert_eq "T5ao missing skills preserves claude/teamwork-workflow" "ok" "$(wf_symlink_state "${mal13_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T5ap missing skills preserves claude/git-branch-workflow" "ok" "$(wf_symlink_state "${mal13_home}/.claude/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill")"
wf_assert_eq "T5aq missing skills preserves claude/bdd-acceptance" "ok" "$(wf_symlink_state "${mal13_home}/.claude/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"

# T5ar: roles.conf empty skills= with --yes --purge-config
mal14_dir="${WF_TEST_TMP}/mal-empty-skills"
mal14_home="${mal14_dir}/home"
mal14_cfg="${mal14_dir}/roles.conf"
mal14_err="${mal14_dir}/stderr.log"
mkdir -p "$mal14_home"
"$INSTALL_SH" --non-interactive --agents claude --home "$mal14_home" --config "$mal14_cfg" >/dev/null
{
  printf 'version=1\n'
  printf 'repo_root=%s\n' "$REPO_ROOT"
  printf 'agents=claude\n'
  printf 'role.host=claude\n'
  printf 'role.planner=claude\n'
  printf 'role.auditor=claude\n'
  printf 'skills=\n'
} > "$mal14_cfg"

rc=0
"$UNINSTALL_SH" --yes --purge-config --home "$mal14_home" --config "$mal14_cfg" >/dev/null 2>"$mal14_err" || rc=$?
err=$(cat "$mal14_err")
wf_assert_rc "T5ar empty skills= rejected with exit 2" 2 "$rc" "$err"
wf_assert_contains "T5as empty skills= error mentions skills on stderr" "$err" "skills"
wf_assert_eq "T5at empty skills= roles.conf NOT purged" "present" "$([ -f "$mal14_cfg" ] && echo present || echo absent)"
wf_assert_eq "T5au empty skills= preserves claude/teamwork-workflow" "ok" "$(wf_symlink_state "${mal14_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T5av empty skills= preserves claude/git-branch-workflow" "ok" "$(wf_symlink_state "${mal14_home}/.claude/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill")"
wf_assert_eq "T5aw empty skills= preserves claude/bdd-acceptance" "ok" "$(wf_symlink_state "${mal14_home}/.claude/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"

# --- 6. Legitimate WORKFLOW_SKILLS_DIR_* override ---
env_dir="${WF_TEST_TMP}/env-override"
env_home="${env_dir}/home"
env_cfg="${env_dir}/roles.conf"
env_claude="${env_dir}/custom-claude-skills"
mkdir -p "$env_home" "$env_claude"
WORKFLOW_SKILLS_DIR_CLAUDE="$env_claude" "$INSTALL_SH" --non-interactive --agents claude --skills teamwork-workflow --home "$env_home" --config "$env_cfg" >/dev/null
wf_assert_eq "T6a custom skills dir installed" "ok" "$(wf_symlink_state "${env_claude}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"

rc=0
out=$(WORKFLOW_SKILLS_DIR_CLAUDE="$env_claude" "$UNINSTALL_SH" --yes --purge-config --home "$env_home" --config "$env_cfg" 2>&1) || rc=$?
wf_assert_rc "T6b uninstall with WORKFLOW_SKILLS_DIR_CLAUDE exit 0" 0 "$rc" "$out"
wf_assert_eq "T6c custom skills dir symlink removed" "missing" "$(wf_symlink_state "${env_claude}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T6d custom install config purged" "absent" "$([ -e "$env_cfg" ] || [ -L "$env_cfg" ] && echo present || echo absent)"

# --- 7. Real $HOME sentinel self-test and verification ---
sent_home="${WF_TEST_TMP}/sentinel-fixture"
mkdir -p "${sent_home}/.config/workflow" "${sent_home}/.claude/skills/custom" "${sent_home}/.agents/skills"
printf 'initial-cfg\n' > "${sent_home}/.config/workflow/roles.conf"
printf 'nested-v1\n' > "${sent_home}/.claude/skills/custom/nested.txt"
ln -s "/tmp/sentinel-target-1" "${sent_home}/.agents/skills/my_link"

sent_snap1=$(_snapshot_home_paths "$sent_home")
printf 'tampered-cfg\n' > "${sent_home}/.config/workflow/roles.conf"
sent_snap2=$(_snapshot_home_paths "$sent_home")
wf_assert_ne "T7a sentinel detects modified roles.conf" "$sent_snap1" "$sent_snap2"

printf 'nested-v2\n' > "${sent_home}/.claude/skills/custom/nested.txt"
sent_snap3=$(_snapshot_home_paths "$sent_home")
wf_assert_ne "T7b sentinel detects modified nested skill file" "$sent_snap2" "$sent_snap3"

rm -f "${sent_home}/.agents/skills/my_link"
sent_snap4=$(_snapshot_home_paths "$sent_home")
wf_assert_ne "T7c sentinel detects deleted symlink" "$sent_snap3" "$sent_snap4"

# --- 8. Windows drive path normalization for --home / --config ---
rc=0
win_un_out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --home 'C:\Gas\win-home' --config 'C:/Gas/win-cfg/roles.conf' 2>&1) || rc=$?
wf_assert_rc "T8a uninstall.sh missing Windows config path exits 0" 0 "$rc" "$win_un_out"
wf_assert_contains "T8b uninstall.sh normalizes Windows --config to /c/..." "$win_un_out" '/c/Gas/win-cfg/roles\.conf'
wf_assert_not_contains "T8c uninstall.sh never produces /C:/" "$win_un_out" '/[Cc]:/'

# --- 9. Shared ~/.agents/skills deduplication and single-agent scope ---
dedup_dir="${WF_TEST_TMP}/shared-dedup"
dedup_home="${dedup_dir}/home"
dedup_cfg="${dedup_dir}/roles.conf"
mkdir -p "$dedup_home"
"$INSTALL_SH" --non-interactive --agents agy,codex --home "$dedup_home" --config "$dedup_cfg" >/dev/null
printf 'keep-shared-custom\n' > "${dedup_home}/.agents/skills/other-user-skill"

rc=0
out=$("$UNINSTALL_SH" --home "$dedup_home" --config "$dedup_cfg" 2>&1) || rc=$?
wf_assert_rc "T9a agy,codex shared preview exit 0" 0 "$rc" "$out"
dry_count=$(printf '%s\n' "$out" | grep -c '^\[DRY-RUN\] remove symlink ' || true)
wf_assert_eq "T9b agy,codex shared preview removes each skill once (3)" "3" "$dry_count"
wf_assert_contains "T9c agy,codex shared preview keeps first agent agy" "$out" 'agy/teamwork-workflow'
wf_assert_not_contains "T9d agy,codex shared preview skips duplicate codex" "$out" 'codex/'

rc=0
out=$("$UNINSTALL_SH" --yes --home "$dedup_home" --config "$dedup_cfg" 2>&1) || rc=$?
wf_assert_rc "T9e agy,codex shared --yes exit 0" 0 "$rc" "$out"
rem_count=$(printf '%s\n' "$out" | grep -c '^\[REMOVED\] ' || true)
wf_assert_eq "T9f agy,codex shared --yes removes 3 symlinks" "3" "$rem_count"
wf_assert_not_contains "T9g agy,codex shared --yes prints no missing skip" "$out" '\[SKIP\].*: missing'
wf_assert_not_contains "T9h agy,codex shared --yes does not mention codex/" "$out" 'codex/'
wf_assert_eq "T9i agy,codex shared teamwork-workflow removed" "missing" "$(wf_symlink_state "${dedup_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T9j agy,codex shared git-branch-workflow removed" "missing" "$(wf_symlink_state "${dedup_home}/.agents/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill")"
wf_assert_eq "T9k agy,codex shared bdd-acceptance removed" "missing" "$(wf_symlink_state "${dedup_home}/.agents/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"
wf_assert_eq "T9l agy,codex shared non-repo file preserved" "keep-shared-custom" "$(cat "${dedup_home}/.agents/skills/other-user-skill")"

# Single-agent roles.conf scope precision (agy only, claude present in same HOME)
s1_dir="${WF_TEST_TMP}/single-agy"
s1_home="${s1_dir}/home"
s1_cfg="${s1_dir}/roles.conf"
mkdir -p "$s1_home"
"$INSTALL_SH" --non-interactive --agents agy,claude --home "$s1_home" --config "$s1_cfg" >/dev/null
printf 'keep-agy-custom\n' > "${s1_home}/.agents/skills/custom-keep"
wf_cfg_write "$s1_cfg" "$REPO_ROOT" "agy" "agy" "agy" "agy" "teamwork-workflow,git-branch-workflow,bdd-acceptance"

rc=0
out=$("$UNINSTALL_SH" --yes --home "$s1_home" --config "$s1_cfg" 2>&1) || rc=$?
wf_assert_rc "T9m single-agent agy --yes exit 0" 0 "$rc" "$out"
wf_assert_eq "T9n single-agent agy removes .agents/skills/teamwork-workflow" "missing" "$(wf_symlink_state "${s1_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T9o single-agent agy preserves .claude/skills/teamwork-workflow" "ok" "$(wf_symlink_state "${s1_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_not_contains "T9p single-agent agy output does not mention claude/" "$out" 'claude/'
wf_assert_eq "T9q single-agent agy preserves non-repo item" "keep-agy-custom" "$(cat "${s1_home}/.agents/skills/custom-keep")"

# Single-agent roles.conf scope precision (codex only, claude present in same HOME)
s2_dir="${WF_TEST_TMP}/single-codex"
s2_home="${s2_dir}/home"
s2_cfg="${s2_dir}/roles.conf"
mkdir -p "$s2_home"
"$INSTALL_SH" --non-interactive --agents claude,codex --home "$s2_home" --config "$s2_cfg" >/dev/null
wf_cfg_write "$s2_cfg" "$REPO_ROOT" "codex" "codex" "codex" "codex" "teamwork-workflow,git-branch-workflow,bdd-acceptance"

rc=0
out=$("$UNINSTALL_SH" --yes --home "$s2_home" --config "$s2_cfg" 2>&1) || rc=$?
wf_assert_rc "T9r single-agent codex --yes exit 0" 0 "$rc" "$out"
wf_assert_eq "T9s single-agent codex removes .agents/skills/teamwork-workflow" "missing" "$(wf_symlink_state "${s2_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T9t single-agent codex preserves .claude/skills/teamwork-workflow" "ok" "$(wf_symlink_state "${s2_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_not_contains "T9u single-agent codex output does not mention claude/ or agy/" "$out" '(claude|agy)/'

# Distinct target_path when WORKFLOW_SKILLS_DIR_AGY is overridden (no over-dedup)
split_dir="${WF_TEST_TMP}/split-agy-codex"
split_home="${split_dir}/home"
split_agy="${split_dir}/custom-agy-skills"
split_cfg="${split_dir}/roles.conf"
mkdir -p "$split_home" "$split_agy"
WORKFLOW_SKILLS_DIR_AGY="$split_agy" "$INSTALL_SH" --non-interactive --agents agy,codex --skills teamwork-workflow --home "$split_home" --config "$split_cfg" >/dev/null

rc=0
out=$(WORKFLOW_SKILLS_DIR_AGY="$split_agy" "$UNINSTALL_SH" --yes --home "$split_home" --config "$split_cfg" 2>&1) || rc=$?
wf_assert_rc "T9v split WORKFLOW_SKILLS_DIR_AGY --yes exit 0" 0 "$rc" "$out"
wf_assert_eq "T9w split removes custom agy symlink" "missing" "$(wf_symlink_state "${split_agy}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T9x split removes codex .agents/skills symlink" "missing" "$(wf_symlink_state "${split_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"

# --- 10. Legacy ~/.gemini/config/skills safe cleanup ---
# (a) Default preview (no --yes) and --yes --dry-run list legacy symlinks without deleting
l1_dir="${WF_TEST_TMP}/leg-preview"
l1_home="${l1_dir}/home"
l1_cfg="${l1_dir}/roles.conf"
mkdir -p "$l1_home"
"$INSTALL_SH" --non-interactive --agents agy --home "$l1_home" --config "$l1_cfg" >/dev/null
mkdir -p "${l1_home}/.gemini/config/skills"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  ln -s "${REPO_ROOT}/${skill}/skill" "${l1_home}/.gemini/config/skills/${skill}"
done

rc=0
out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --home "$l1_home" --config "$l1_cfg" 2>&1) || rc=$?
wf_assert_rc "T10a1 legacy default preview exit 0" 0 "$rc" "$out"
wf_assert_contains "T10a2 legacy default preview lists legacy teamwork-workflow with [DRY-RUN]" "$out" "\\[DRY-RUN\\].*${l1_home}/\\.gemini/config/skills/teamwork-workflow"
wf_assert_contains "T10a3 legacy default preview keeps with --yes token" "$out" "with --yes"
wf_assert_eq "T10a4 legacy default preview keeps teamwork-workflow" "ok" "$(wf_symlink_state "${l1_home}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10a5 legacy default preview keeps git-branch-workflow" "ok" "$(wf_symlink_state "${l1_home}/.gemini/config/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill")"
wf_assert_eq "T10a6 legacy default preview keeps bdd-acceptance" "ok" "$(wf_symlink_state "${l1_home}/.gemini/config/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"

rc=0
out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --dry-run --home "$l1_home" --config "$l1_cfg" 2>&1) || rc=$?
wf_assert_rc "T10a7 legacy --yes --dry-run exit 0" 0 "$rc" "$out"
wf_assert_contains "T10a8 legacy --yes --dry-run lists legacy bdd-acceptance with [DRY-RUN]" "$out" "\\[DRY-RUN\\].*${l1_home}/\\.gemini/config/skills/bdd-acceptance"
wf_assert_eq "T10a9 legacy --yes --dry-run keeps legacy teamwork-workflow" "ok" "$(wf_symlink_state "${l1_home}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10a10 legacy --yes --dry-run keeps legacy bdd-acceptance" "ok" "$(wf_symlink_state "${l1_home}/.gemini/config/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"
wf_assert_eq "T10a11 legacy --yes --dry-run keeps new .agents/skills/teamwork-workflow" "ok" "$(wf_symlink_state "${l1_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"

# (b) --yes removes all WF_ALL_SKILLS legacy repo symlinks even when roles.conf skills is a subset
l2_dir="${WF_TEST_TMP}/leg-subset"
l2_home="${l2_dir}/home"
l2_cfg="${l2_dir}/roles.conf"
mkdir -p "$l2_home"
"$INSTALL_SH" --non-interactive --agents agy --skills teamwork-workflow --home "$l2_home" --config "$l2_cfg" >/dev/null
mkdir -p "${l2_home}/.gemini/config/skills"
printf '{"mcpServers":{}}\n' > "${l2_home}/.gemini/config/mcp_config.json"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  ln -s "${REPO_ROOT}/${skill}/skill" "${l2_home}/.gemini/config/skills/${skill}"
done

rc=0
out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --home "$l2_home" --config "$l2_cfg" 2>&1) || rc=$?
wf_assert_rc "T10b1 legacy subset --yes exit 0" 0 "$rc" "$out"
wf_assert_eq "T10b2 new .agents/skills/teamwork-workflow removed" "missing" "$(wf_symlink_state "${l2_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10b3 legacy teamwork-workflow removed" "absent" "$([ -e "${l2_home}/.gemini/config/skills/teamwork-workflow" ] || [ -L "${l2_home}/.gemini/config/skills/teamwork-workflow" ] && echo present || echo absent)"
wf_assert_eq "T10b4 legacy git-branch-workflow removed despite roles.conf subset" "absent" "$([ -e "${l2_home}/.gemini/config/skills/git-branch-workflow" ] || [ -L "${l2_home}/.gemini/config/skills/git-branch-workflow" ] && echo present || echo absent)"
wf_assert_eq "T10b5 legacy bdd-acceptance removed despite roles.conf subset" "absent" "$([ -e "${l2_home}/.gemini/config/skills/bdd-acceptance" ] || [ -L "${l2_home}/.gemini/config/skills/bdd-acceptance" ] && echo present || echo absent)"
wf_assert_eq "T10b6 legacy skills directory itself preserved" "present" "$([ -d "${l2_home}/.gemini/config/skills" ] && echo present || echo absent)"
wf_assert_eq "T10b7 mcp_config.json preserved untouched" '{"mcpServers":{}}' "$(cat "${l2_home}/.gemini/config/mcp_config.json")"

# (c) Third-party files, dirs, foreign/broken/wrong-skill symlinks preserved without error
l3_dir="${WF_TEST_TMP}/leg-third-party"
l3_home="${l3_dir}/home"
l3_cfg="${l3_dir}/roles.conf"
l3_ext="${l3_dir}/ext-target"
mkdir -p "$l3_home" "$l3_ext"
printf 'ext-secret\n' > "${l3_ext}/secret.txt"
"$INSTALL_SH" --non-interactive --agents agy --home "$l3_home" --config "$l3_cfg" >/dev/null
mkdir -p "${l3_home}/.gemini/config/skills/third-party-dir"
printf 'tp-file\n' > "${l3_home}/.gemini/config/skills/third-party.txt"
printf 'tp-dir-note\n' > "${l3_home}/.gemini/config/skills/third-party-dir/note.txt"
ln -s "$l3_ext" "${l3_home}/.gemini/config/skills/teamwork-workflow"
ln -s "${l3_dir}/no-such-target" "${l3_home}/.gemini/config/skills/git-branch-workflow"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${l3_home}/.gemini/config/skills/bdd-acceptance"

rc=0
out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --home "$l3_home" --config "$l3_cfg" 2>&1) || rc=$?
wf_assert_rc "T10c1 legacy third-party/foreign/broken/wrong-skill --yes exit 0" 0 "$rc" "$out"
wf_assert_eq "T10c2 legacy third-party file preserved" "tp-file" "$(cat "${l3_home}/.gemini/config/skills/third-party.txt")"
wf_assert_eq "T10c3 legacy third-party dir preserved" "tp-dir-note" "$(cat "${l3_home}/.gemini/config/skills/third-party-dir/note.txt")"
wf_assert_eq "T10c4 legacy foreign symlink preserved" "$l3_ext" "$(readlink "${l3_home}/.gemini/config/skills/teamwork-workflow")"
wf_assert_eq "T10c5 legacy external target untouched" "ext-secret" "$(cat "${l3_ext}/secret.txt")"
wf_assert_eq "T10c6 legacy broken symlink preserved" "${l3_dir}/no-such-target" "$(readlink "${l3_home}/.gemini/config/skills/git-branch-workflow")"
wf_assert_eq "T10c7 legacy wrong-skill symlink preserved" "${REPO_ROOT}/teamwork-workflow/skill" "$(readlink "${l3_home}/.gemini/config/skills/bdd-acceptance")"

l3b_dir="${WF_TEST_TMP}/leg-third-party-slots"
l3b_home="${l3b_dir}/home"
l3b_cfg="${l3b_dir}/roles.conf"
mkdir -p "$l3b_home"
"$INSTALL_SH" --non-interactive --agents agy --home "$l3b_home" --config "$l3b_cfg" >/dev/null
mkdir -p "${l3b_home}/.gemini/config/skills/git-branch-workflow"
printf 'reg-at-skill\n' > "${l3b_home}/.gemini/config/skills/teamwork-workflow"
printf 'dir-at-skill\n' > "${l3b_home}/.gemini/config/skills/git-branch-workflow/inside.txt"
ln -s "${REPO_ROOT}/bdd-acceptance/skill" "${l3b_home}/.gemini/config/skills/bdd-acceptance"

rc=0
out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --home "$l3b_home" --config "$l3b_cfg" 2>&1) || rc=$?
wf_assert_rc "T10c8 legacy file/dir at skill slots --yes exit 0" 0 "$rc" "$out"
wf_assert_eq "T10c9 legacy regular file at skill slot preserved" "reg-at-skill" "$(cat "${l3b_home}/.gemini/config/skills/teamwork-workflow")"
wf_assert_eq "T10c10 legacy dir at skill slot preserved" "dir-at-skill" "$(cat "${l3b_home}/.gemini/config/skills/git-branch-workflow/inside.txt")"
wf_assert_eq "T10c11 legacy valid repo link bdd-acceptance removed" "absent" "$([ -e "${l3b_home}/.gemini/config/skills/bdd-acceptance" ] || [ -L "${l3b_home}/.gemini/config/skills/bdd-acceptance" ] && echo present || echo absent)"

# (d) WORKFLOW_SKILLS_DIR_AGY equivalent to legacy path (trailing / and /tmp vs /private/tmp) skips duplicate legacy cleanup
l4_dir="${WF_TEST_TMP}/leg-equiv-slash"
l4_home="${l4_dir}/home"
l4_cfg="${l4_dir}/roles.conf"
mkdir -p "$l4_home"
WORKFLOW_SKILLS_DIR_AGY="${l4_home}/.gemini/config/skills/" "$INSTALL_SH" --non-interactive --agents agy --skills teamwork-workflow --home "$l4_home" --config "$l4_cfg" >/dev/null
printf 'tp-keep\n' > "${l4_home}/.gemini/config/skills/keep-tp.txt"
ln -s "${REPO_ROOT}/bdd-acceptance/skill" "${l4_home}/.gemini/config/skills/bdd-acceptance"

rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_AGY="${l4_home}/.gemini/config/skills/" "$UNINSTALL_SH" --home "$l4_home" --config "$l4_cfg" 2>&1) || rc=$?
wf_assert_rc "T10d1 equivalent trailing-slash preview exit 0" 0 "$rc" "$out"
wf_assert_not_contains "T10d2 equivalent trailing-slash preview skips duplicate legacy line" "$out" "legacy symlink"
eq_dry_cnt=$(printf '%s\n' "$out" | grep -c '^\[DRY-RUN\] remove symlink ' || true)
wf_assert_eq "T10d3 equivalent trailing-slash preview lists 1 planned removal" "1" "$eq_dry_cnt"

rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_AGY="${l4_home}/.gemini/config/skills/" "$UNINSTALL_SH" --yes --home "$l4_home" --config "$l4_cfg" 2>&1) || rc=$?
wf_assert_rc "T10d4 equivalent trailing-slash --yes exit 0" 0 "$rc" "$out"
wf_assert_not_contains "T10d5 equivalent trailing-slash --yes skips legacy cleanup" "$out" "removed legacy symlink"
wf_assert_eq "T10d6 equivalent trailing-slash removes planned teamwork-workflow" "missing" "$(wf_symlink_state "${l4_home}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10d7 equivalent trailing-slash preserves third-party file" "tp-keep" "$(cat "${l4_home}/.gemini/config/skills/keep-tp.txt")"
wf_assert_eq "T10d8 equivalent trailing-slash leaves non-planned bdd-acceptance untouched" "ok" "$(wf_symlink_state "${l4_home}/.gemini/config/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"

tmp_l4=$(mktemp -d /tmp/wf-uninst-equiv.XXXXXX)
WF_UNINST_EXTRA_TMP="$tmp_l4"
phys_l4=$(cd -P "$tmp_l4" && pwd)
WORKFLOW_SKILLS_DIR_AGY="${phys_l4}/.gemini/config/skills/" "$INSTALL_SH" --non-interactive --agents agy --skills teamwork-workflow --home "$tmp_l4" --config "${tmp_l4}/roles.conf" >/dev/null
printf 'tmp-tp\n' > "${tmp_l4}/.gemini/config/skills/tp.txt"
ln -s "${REPO_ROOT}/bdd-acceptance/skill" "${tmp_l4}/.gemini/config/skills/bdd-acceptance"

rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_AGY="${phys_l4}/.gemini/config/skills/" "$UNINSTALL_SH" --yes --home "$tmp_l4" --config "${tmp_l4}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T10d9 /tmp vs /private/tmp override --yes exit 0" 0 "$rc" "$out"
wf_assert_not_contains "T10d10 /tmp vs /private/tmp override skips legacy cleanup" "$out" "removed legacy symlink"
wf_assert_eq "T10d11 /tmp vs /private/tmp override removes planned teamwork-workflow" "missing" "$(wf_symlink_state "${tmp_l4}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10d12 /tmp vs /private/tmp override preserves third-party file" "tmp-tp" "$(cat "${tmp_l4}/.gemini/config/skills/tp.txt")"
wf_assert_eq "T10d13 /tmp vs /private/tmp override leaves non-planned bdd-acceptance untouched" "ok" "$(wf_symlink_state "${tmp_l4}/.gemini/config/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"

# /tmp home (macOS /tmp -> /private/tmp whitelist) with absent .gemini and non-equivalent agy path succeeds
mkdir -p "${tmp_l4}/absent-home"
"$INSTALL_SH" --non-interactive --agents agy --skills teamwork-workflow --home "${tmp_l4}/absent-home" --config "${tmp_l4}/absent.conf" >/dev/null
rc=0
out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --home "${tmp_l4}/absent-home" --config "${tmp_l4}/absent.conf" 2>&1) || rc=$?
wf_assert_rc "T10d14 /tmp home with absent .gemini exits 0" 0 "$rc" "$out"
wf_assert_eq "T10d15 /tmp home with absent .gemini removes .agents/skills link" "missing" "$(wf_symlink_state "${tmp_l4}/absent-home/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
rm -rf "$tmp_l4"
WF_UNINST_EXTRA_TMP=""

# (e) Pre-flight atomic abort (exit 2) when legacy dir or parent is unsafe symlink or non-dir
l5_dir="${WF_TEST_TMP}/leg-unsafe-dir"
l5_home="${l5_dir}/home"
l5_cfg="${l5_dir}/roles.conf"
l5_ext="${l5_dir}/ext-skills"
mkdir -p "$l5_home" "$l5_ext"
"$INSTALL_SH" --non-interactive --agents agy,claude --home "$l5_home" --config "$l5_cfg" >/dev/null
mkdir -p "${l5_home}/.gemini/config"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${l5_ext}/teamwork-workflow"
printf 'ext-keep\n' > "${l5_ext}/keep.txt"
ln -s "$l5_ext" "${l5_home}/.gemini/config/skills"

rc=0
out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --purge-config --home "$l5_home" --config "$l5_cfg" 2>&1) || rc=$?
wf_assert_rc "T10e1 symlinked legacy dir aborted with exit 2" 2 "$rc" "$out"
wf_assert_eq "T10e2 symlinked legacy dir preserves new .agents/skills link" "ok" "$(wf_symlink_state "${l5_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10e3 symlinked legacy dir preserves new .claude/skills link" "ok" "$(wf_symlink_state "${l5_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10e4 symlinked legacy dir preserves external link" "ok" "$(wf_symlink_state "${l5_ext}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10e5 symlinked legacy dir preserves external file" "ext-keep" "$(cat "${l5_ext}/keep.txt")"
wf_assert_eq "T10e6 symlinked legacy dir preserves roles.conf" "present" "$([ -f "$l5_cfg" ] && echo present || echo absent)"

l5b_dir="${WF_TEST_TMP}/leg-unsafe-gemini"
l5b_home="${l5b_dir}/home"
l5b_cfg="${l5b_dir}/roles.conf"
l5b_ext="${l5b_dir}/ext-gemini"
mkdir -p "$l5b_home" "${l5b_ext}/config/skills"
"$INSTALL_SH" --non-interactive --agents agy --home "$l5b_home" --config "$l5b_cfg" >/dev/null
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${l5b_ext}/config/skills/teamwork-workflow"
ln -s "$l5b_ext" "${l5b_home}/.gemini"

rc=0
out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --purge-config --home "$l5b_home" --config "$l5b_cfg" 2>&1) || rc=$?
wf_assert_rc "T10e7 symlinked parent .gemini aborted with exit 2" 2 "$rc" "$out"
wf_assert_eq "T10e8 symlinked parent .gemini preserves new .agents/skills link" "ok" "$(wf_symlink_state "${l5b_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10e9 symlinked parent .gemini preserves external link" "ok" "$(wf_symlink_state "${l5b_ext}/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10e10 symlinked parent .gemini preserves roles.conf" "present" "$([ -f "$l5b_cfg" ] && echo present || echo absent)"

l5c_dir="${WF_TEST_TMP}/leg-unsafe-config"
l5c_home="${l5c_dir}/home"
l5c_cfg="${l5c_dir}/roles.conf"
l5c_ext="${l5c_dir}/ext-config"
mkdir -p "$l5c_home" "${l5c_ext}/skills"
"$INSTALL_SH" --non-interactive --agents agy --home "$l5c_home" --config "$l5c_cfg" >/dev/null
mkdir -p "${l5c_home}/.gemini"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${l5c_ext}/skills/teamwork-workflow"
ln -s "$l5c_ext" "${l5c_home}/.gemini/config"

rc=0
out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --purge-config --home "$l5c_home" --config "$l5c_cfg" 2>&1) || rc=$?
wf_assert_rc "T10e11 symlinked parent .gemini/config aborted with exit 2" 2 "$rc" "$out"
wf_assert_eq "T10e12 symlinked parent .gemini/config preserves new .agents/skills link" "ok" "$(wf_symlink_state "${l5c_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10e13 symlinked parent .gemini/config preserves external link" "ok" "$(wf_symlink_state "${l5c_ext}/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10e14 symlinked parent .gemini/config preserves roles.conf" "present" "$([ -f "$l5c_cfg" ] && echo present || echo absent)"

l5d_dir="${WF_TEST_TMP}/leg-not-a-dir"
l5d_home="${l5d_dir}/home"
l5d_cfg="${l5d_dir}/roles.conf"
mkdir -p "$l5d_home"
"$INSTALL_SH" --non-interactive --agents agy --home "$l5d_home" --config "$l5d_cfg" >/dev/null
mkdir -p "${l5d_home}/.gemini/config"
printf 'not-a-dir-content\n' > "${l5d_home}/.gemini/config/skills"

rc=0
out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --purge-config --home "$l5d_home" --config "$l5d_cfg" 2>&1) || rc=$?
wf_assert_rc "T10e15 non-directory legacy path aborted with exit 2" 2 "$rc" "$out"
wf_assert_eq "T10e16 non-directory legacy path preserves new .agents/skills link" "ok" "$(wf_symlink_state "${l5d_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10e17 non-directory legacy path preserves regular file" "not-a-dir-content" "$(cat "${l5d_home}/.gemini/config/skills")"
wf_assert_eq "T10e18 non-directory legacy path preserves roles.conf" "present" "$([ -f "$l5d_cfg" ] && echo present || echo absent)"

# Ancestor .gemini is an external symlink while config/skills is absent and WORKFLOW_SKILLS_DIR_AGY is safe
l5e_dir="${WF_TEST_TMP}/leg-unsafe-gemini-absent"
l5e_home="${l5e_dir}/home"
l5e_safe_agy="${l5e_dir}/safe-agy-skills"
l5e_cfg="${l5e_dir}/roles.conf"
l5e_ext="${l5e_dir}/ext-gemini-empty"
mkdir -p "$l5e_home" "$l5e_safe_agy" "$l5e_ext"
WORKFLOW_SKILLS_DIR_AGY="$l5e_safe_agy" "$INSTALL_SH" --non-interactive --agents agy --home "$l5e_home" --config "$l5e_cfg" >/dev/null
ln -s "$l5e_ext" "${l5e_home}/.gemini"

rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_AGY="$l5e_safe_agy" "$UNINSTALL_SH" --yes --purge-config --home "$l5e_home" --config "$l5e_cfg" 2>&1) || rc=$?
wf_assert_rc "T10e19 symlinked .gemini with absent config/skills aborted with exit 2" 2 "$rc" "$out"
wf_assert_contains "T10e20 symlinked .gemini with absent config/skills reports unsafe legacy dir" "$out" "refusing unsafe or symlinked legacy agy skills directory"
wf_assert_eq "T10e21 symlinked .gemini with absent config/skills preserves safe agy link" "ok" "$(wf_symlink_state "${l5e_safe_agy}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10e22 symlinked .gemini with absent config/skills preserves roles.conf" "present" "$([ -f "$l5e_cfg" ] && echo present || echo absent)"

# --home itself is an external symlink while .gemini is absent and WORKFLOW_SKILLS_DIR_AGY is safe
l5f_dir="${WF_TEST_TMP}/leg-unsafe-home-absent"
l5f_real_home="${l5f_dir}/real-home"
l5f_link_home="${l5f_dir}/link-home"
l5f_safe_agy="${l5f_dir}/safe-agy-skills"
l5f_cfg="${l5f_dir}/roles.conf"
mkdir -p "$l5f_real_home" "$l5f_safe_agy"
ln -s "$l5f_real_home" "$l5f_link_home"
WORKFLOW_SKILLS_DIR_AGY="$l5f_safe_agy" "$INSTALL_SH" --non-interactive --agents agy --home "$l5f_real_home" --config "$l5f_cfg" >/dev/null

rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_AGY="$l5f_safe_agy" "$UNINSTALL_SH" --yes --purge-config --home "$l5f_link_home" --config "$l5f_cfg" 2>&1) || rc=$?
wf_assert_rc "T10e23 symlinked --home with absent .gemini aborted with exit 2" 2 "$rc" "$out"
wf_assert_eq "T10e24 symlinked --home with absent .gemini preserves safe agy link" "ok" "$(wf_symlink_state "${l5f_safe_agy}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10e25 symlinked --home with absent .gemini preserves roles.conf" "present" "$([ -f "$l5f_cfg" ] && echo present || echo absent)"

# (f) roles.conf without agy (claude,codex) does not trigger legacy cleanup
l6_dir="${WF_TEST_TMP}/leg-non-agy"
l6_home="${l6_dir}/home"
l6_cfg="${l6_dir}/roles.conf"
mkdir -p "$l6_home"
"$INSTALL_SH" --non-interactive --agents claude,codex --home "$l6_home" --config "$l6_cfg" >/dev/null
mkdir -p "${l6_home}/.gemini/config/skills"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  ln -s "${REPO_ROOT}/${skill}/skill" "${l6_home}/.gemini/config/skills/${skill}"
done

rc=0
out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --home "$l6_home" --config "$l6_cfg" 2>&1) || rc=$?
wf_assert_rc "T10f1 non-agy (claude,codex) --yes exit 0" 0 "$rc" "$out"
wf_assert_eq "T10f2 non-agy removes .claude/skills/teamwork-workflow" "missing" "$(wf_symlink_state "${l6_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10f3 non-agy removes .agents/skills/teamwork-workflow" "missing" "$(wf_symlink_state "${l6_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10f4 non-agy preserves legacy teamwork-workflow" "ok" "$(wf_symlink_state "${l6_home}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10f5 non-agy preserves legacy git-branch-workflow" "ok" "$(wf_symlink_state "${l6_home}/.gemini/config/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill")"
wf_assert_eq "T10f6 non-agy preserves legacy bdd-acceptance" "ok" "$(wf_symlink_state "${l6_home}/.gemini/config/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"
wf_assert_not_contains "T10f7 non-agy output does not mention legacy" "$out" "legacy"

# (g) WORKFLOW_SKILLS_DIR_CODEX equivalent to legacy path with agents=agy,codex skips duplicate legacy cleanup
l7_dir="${WF_TEST_TMP}/leg-codex-equiv"
l7_home="${l7_dir}/home"
l7_cfg="${l7_dir}/roles.conf"
mkdir -p "${l7_home}/.agents/skills" "${l7_home}/.gemini/config/skills"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${l7_home}/.agents/skills/teamwork-workflow"
printf 'tp-agy-keep\n' > "${l7_home}/.agents/skills/keep-agy-tp.txt"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${l7_home}/.gemini/config/skills/teamwork-workflow"
ln -s "${REPO_ROOT}/bdd-acceptance/skill" "${l7_home}/.gemini/config/skills/bdd-acceptance"
printf 'tp-codex-keep\n' > "${l7_home}/.gemini/config/skills/keep-codex-tp.txt"
wf_cfg_write "$l7_cfg" "$REPO_ROOT" "agy,codex" "agy" "agy" "codex" "teamwork-workflow"

rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_CODEX="${l7_home}/.gemini/config/skills" "$UNINSTALL_SH" --home "$l7_home" --config "$l7_cfg" 2>&1) || rc=$?
wf_assert_rc "T10g1 codex-legacy-equiv preview exit 0" 0 "$rc" "$out"
wf_assert_not_contains "T10g2 codex-legacy-equiv preview skips duplicate legacy line" "$out" "legacy symlink"
l7_dry_cnt=$(printf '%s\n' "$out" | grep -c '^\[DRY-RUN\] remove symlink ' || true)
wf_assert_eq "T10g3 codex-legacy-equiv preview lists 2 planned removals" "2" "$l7_dry_cnt"
l7_dup_cnt=$(printf '%s\n' "$out" | grep -cF "${l7_home}/.gemini/config/skills/teamwork-workflow" || true)
wf_assert_eq "T10g4 codex-legacy-equiv preview prints legacy path once" "1" "$l7_dup_cnt"

rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_CODEX="${l7_home}/.gemini/config/skills" "$UNINSTALL_SH" --yes --home "$l7_home" --config "$l7_cfg" 2>&1) || rc=$?
wf_assert_rc "T10g5 codex-legacy-equiv --yes exit 0" 0 "$rc" "$out"
wf_assert_not_contains "T10g6 codex-legacy-equiv --yes skips legacy cleanup" "$out" "removed legacy symlink"
l7_rem_cnt=$(printf '%s\n' "$out" | grep -c '^\[REMOVED\] ' || true)
wf_assert_eq "T10g7 codex-legacy-equiv --yes removes 2 planned symlinks" "2" "$l7_rem_cnt"
wf_assert_eq "T10g8 codex-legacy-equiv removes agy .agents/skills/teamwork-workflow" "missing" "$(wf_symlink_state "${l7_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10g9 codex-legacy-equiv removes codex .gemini/config/skills/teamwork-workflow" "missing" "$(wf_symlink_state "${l7_home}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T10g10 codex-legacy-equiv preserves agy third-party file" "tp-agy-keep" "$(cat "${l7_home}/.agents/skills/keep-agy-tp.txt")"
wf_assert_eq "T10g11 codex-legacy-equiv preserves codex third-party file" "tp-codex-keep" "$(cat "${l7_home}/.gemini/config/skills/keep-codex-tp.txt")"
wf_assert_eq "T10g12 codex-legacy-equiv leaves non-planned bdd-acceptance untouched" "ok" "$(wf_symlink_state "${l7_home}/.gemini/config/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"

# Final real $HOME protection check (covers T1 through T10)
REAL_HOME_AFTER=$(_snapshot_real_home)
wf_assert_eq "T7d real HOME untouched" "$REAL_HOME_BEFORE" "$REAL_HOME_AFTER"

wf_test_summary 235
