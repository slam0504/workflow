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
    "${base_home}/.agents/skills"; do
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

REAL_HOME_AFTER=$(_snapshot_real_home)
wf_assert_eq "T7d real HOME untouched" "$REAL_HOME_BEFORE" "$REAL_HOME_AFTER"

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

wf_test_summary 147
