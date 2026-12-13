#!/usr/bin/env bash
# Automated test suite for lib/installer-lib.sh and install.sh (Bash 3.2 compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
INSTALLER_LIB="${REPO_ROOT}/lib/installer-lib.sh"
INSTALL_SH="${REPO_ROOT}/install.sh"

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

if [ ! -f "$COMMON_LIB" ]; then
  wf_test_fail "lib/workflow-common.sh exists" "missing: ${COMMON_LIB}"
  wf_test_summary
  exit 1
fi
if [ ! -f "$INSTALLER_LIB" ]; then
  wf_test_fail "lib/installer-lib.sh exists" "missing: ${INSTALLER_LIB}"
  wf_test_summary
  exit 1
fi
if [ ! -x "$INSTALL_SH" ]; then
  wf_test_fail "install.sh exists and is executable" "missing or not executable: ${INSTALL_SH}"
  wf_test_summary
  exit 1
fi

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"
# shellcheck source=../lib/installer-lib.sh
source "$INSTALLER_LIB"

# --- 1. Unit tests for lib/installer-lib.sh ---
wf_assert_eq "T1a WF_ALL_SKILLS constant" "teamwork-workflow,git-branch-workflow,bdd-acceptance" "$WF_ALL_SKILLS"

src_tw=$(wf_skill_source_dir "$REPO_ROOT" "teamwork-workflow")
wf_assert_eq "T1b wf_skill_source_dir teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill" "$src_tw"

rc=0
out=$(wf_skill_source_dir "$REPO_ROOT" "nonexistent-skill" 2>&1) || rc=$?
wf_assert_rc_nonzero "T1c wf_skill_source_dir rejects unknown skill" "$rc" "$out"

rc=0
out=$(wf_skill_source_dir "$REPO_ROOT" "../etc" 2>&1) || rc=$?
wf_assert_rc_nonzero "T1d wf_skill_source_dir rejects path traversal" "$rc" "$out"

rc=0
out=$(wf_validate_skills_csv "$REPO_ROOT" "teamwork-workflow,bdd-acceptance" 2>&1) || rc=$?
wf_assert_rc "T1e wf_validate_skills_csv accepts valid subset" 0 "$rc" "$out"

rc=0
out=$(wf_validate_skills_csv "$REPO_ROOT" "teamwork-workflow,evil-skill" 2>&1) || rc=$?
wf_assert_rc_nonzero "T1f wf_validate_skills_csv rejects invalid skill" "$rc" "$out"

rc=0
out=$(wf_validate_skills_csv "$REPO_ROOT" "" 2>&1) || rc=$?
wf_assert_rc_nonzero "T1g wf_validate_skills_csv rejects empty csv" "$rc" "$out"

# Path boundary helper wf_path_within_dir
bound_dir="${WF_TEST_TMP}/bound/skills"
mkdir -p "$bound_dir"
outside_dir="${WF_TEST_TMP}/bound/outside"
mkdir -p "$outside_dir"
ln -s "$outside_dir" "${bound_dir}/escape_dir"

rc=0
wf_path_within_dir "$bound_dir" "${bound_dir}/teamwork-workflow" || rc=$?
wf_assert_rc "T1h wf_path_within_dir accepts direct child" 0 "$rc"

rc=0
wf_path_within_dir "$bound_dir" "$bound_dir" || rc=$?
wf_assert_rc_nonzero "T1i wf_path_within_dir rejects dir itself" "$rc"

rc=0
wf_path_within_dir "$bound_dir" "${WF_TEST_TMP}/bound/skills-other/x" || rc=$?
wf_assert_rc_nonzero "T1j wf_path_within_dir rejects sibling prefix" "$rc"

rc=0
wf_path_within_dir "$bound_dir" "${bound_dir}/../outside/x" || rc=$?
wf_assert_rc_nonzero "T1k wf_path_within_dir rejects .. traversal" "$rc"

ln -s "${outside_dir}" "${bound_dir}/valid_leaf_link"
rc=0
wf_path_within_dir "$bound_dir" "${bound_dir}/valid_leaf_link" || rc=$?
wf_assert_rc "T1l wf_path_within_dir accepts leaf symlink inside dir" 0 "$rc"

rc=0
wf_path_within_dir "$bound_dir" "${bound_dir}/escape_dir/target" || rc=$?
wf_assert_rc_nonzero "T1m wf_path_within_dir rejects symlinked parent escape" "$rc"

# wf_symlink_state
state_dir="${WF_TEST_TMP}/states"
mkdir -p "$state_dir"
wf_assert_eq "T1n state missing" "missing" "$(wf_symlink_state "${state_dir}/none" "$src_tw")"

ln -s "$src_tw" "${state_dir}/ok_link"
wf_assert_eq "T1o state ok" "ok" "$(wf_symlink_state "${state_dir}/ok_link" "$src_tw")"

ln -s "${REPO_ROOT}/bdd-acceptance/skill" "${state_dir}/foreign_link"
wf_assert_eq "T1p state conflict-foreign-link (other target)" "conflict-foreign-link" "$(wf_symlink_state "${state_dir}/foreign_link" "$src_tw")"

ln -s "${WF_TEST_TMP}/does-not-exist" "${state_dir}/broken_link"
wf_assert_eq "T1q state conflict-foreign-link (broken link)" "conflict-foreign-link" "$(wf_symlink_state "${state_dir}/broken_link" "$src_tw")"

printf 'hello\n' > "${state_dir}/reg_file"
wf_assert_eq "T1r state conflict-file (regular file)" "conflict-file" "$(wf_symlink_state "${state_dir}/reg_file" "$src_tw")"

mkdir -p "${state_dir}/reg_dir"
wf_assert_eq "T1s state conflict-file (directory)" "conflict-file" "$(wf_symlink_state "${state_dir}/reg_dir" "$src_tw")"

ln -s "${state_dir}/loop_b" "${state_dir}/loop_a"
ln -s "${state_dir}/loop_a" "${state_dir}/loop_b"
wf_assert_eq "T1y state conflict-foreign-link (circular symlink)" "conflict-foreign-link" "$(wf_symlink_state "${state_dir}/loop_a" "$src_tw")"

# wf_backup_path non-colliding
bak_test="${state_dir}/bak_target"
printf 'keep-me\n' > "$bak_test"
bak1=$(wf_backup_path "$bak_test")
wf_assert_eq "T1t original removed after mv backup" "missing" "$(wf_symlink_state "$bak_test" "$src_tw")"
wf_assert_eq "T1u backup preserves content" "keep-me" "$(cat "$bak1")"

# Collision test: backup twice at same target path preserves both backups
printf 'second-ver\n' > "$bak_test"
now_ep=$(date +%s)
printf 'pre-existing\n' > "${bak_test}.bak.${now_ep}"
bak2=$(wf_backup_path "$bak_test")
wf_assert_ne "T1v collision backup picks distinct path" "${bak_test}.bak.${now_ep}" "$bak2"
wf_assert_eq "T1w collision backup preserves pre-existing bak" "pre-existing" "$(cat "${bak_test}.bak.${now_ep}")"
wf_assert_eq "T1x collision backup preserves second content" "second-ver" "$(cat "$bak2")"

# --- Helper to verify installed links ---
assert_link_points_to() {
  local label="$1"
  local link_path="$2"
  local expected_src="$3"
  local st
  st=$(wf_symlink_state "$link_path" "$expected_src")
  wf_assert_eq "$label" "ok" "$st"
}

# --- 2. Non-interactive 3-Agent, 2-Agent, 1-Agent combinations ---
run_combo_test() {
  local label="$1"
  local agents_csv="$2"
  local exp_host="$3"
  local exp_planner="$4"
  local exp_auditor="$5"
  local case_dir="${WF_TEST_TMP}/combo-${label}"
  local case_home="${case_dir}/home"
  local case_cfg="${case_dir}/roles.conf"
  local rc=0 out="" agent skill sdir tlink

  mkdir -p "$case_home"
  out=$("$INSTALL_SH" --non-interactive --agents "$agents_csv" --home "$case_home" --config "$case_cfg" 2>&1) || rc=$?
  wf_assert_rc "T2-${label} install exit 0" 0 "$rc" "$out"

  rc=0
  out=$(wf_cfg_validate "$case_cfg" 2>&1) || rc=$?
  wf_assert_rc "T2-${label} roles.conf validates" 0 "$rc" "$out"
  wf_assert_eq "T2-${label} role.host" "$exp_host" "$(wf_cfg_get "$case_cfg" role.host)"
  wf_assert_eq "T2-${label} role.planner" "$exp_planner" "$(wf_cfg_get "$case_cfg" role.planner)"
  wf_assert_eq "T2-${label} role.auditor" "$exp_auditor" "$(wf_cfg_get "$case_cfg" role.auditor)"

  local rest="${agents_csv},"
  while [ -n "$rest" ]; do
    agent="${rest%%,*}"
    rest="${rest#*,}"
    [ -n "$agent" ] || continue
    sdir=$(wf_agent_skills_dir "$agent" "$case_home")
    for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
      tlink="${sdir}/${skill}"
      assert_link_points_to "T2-${label} ${agent}/${skill} link" "$tlink" "${REPO_ROOT}/${skill}/skill"
    done
  done
}

run_combo_test "3agent" "agy,claude,codex" "agy" "claude" "codex"
run_combo_test "2agent_cc" "claude,codex" "claude" "claude" "codex"
run_combo_test "2agent_ac" "agy,codex" "agy" "agy" "codex"
run_combo_test "2agent_ag" "agy,claude" "agy" "agy" "claude"
run_combo_test "1agent_claude" "claude" "claude" "claude" "claude"
run_combo_test "1agent_codex" "codex" "codex" "codex" "codex"
run_combo_test "1agent_agy" "agy" "agy" "agy" "agy"

# Check unselected agents did not get skills created in 1-agent claude
wf_assert_eq "T2-1agent_claude no codex skills dir" "absent" "$([ -e "${WF_TEST_TMP}/combo-1agent_claude/home/.agents/skills" ] && echo present || echo absent)"
wf_assert_eq "T2-1agent_claude no agy skills dir" "absent" "$([ -e "${WF_TEST_TMP}/combo-1agent_claude/home/.agents/skills" ] && echo present || echo absent)"
wf_assert_eq "T2-1agent_claude no legacy agy skills dir" "absent" "$([ -e "${WF_TEST_TMP}/combo-1agent_claude/home/.gemini/config/skills" ] && echo present || echo absent)"

# Explicit role & skill overrides in non-interactive mode
ov_dir="${WF_TEST_TMP}/override-install"
ov_home="${ov_dir}/home"
ov_cfg="${ov_dir}/roles.conf"
mkdir -p "$ov_home"
rc=0
out=$("$INSTALL_SH" --non-interactive --agents agy,claude,codex --host claude --planner codex --auditor agy --reviewer claude --skills teamwork-workflow,bdd-acceptance --home "$ov_home" --config "$ov_cfg" 2>&1) || rc=$?
wf_assert_rc "T2-ov explicit role and skill override install" 0 "$rc" "$out"
wf_assert_eq "T2-ov host" "claude" "$(wf_cfg_get "$ov_cfg" role.host)"
wf_assert_eq "T2-ov planner" "codex" "$(wf_cfg_get "$ov_cfg" role.planner)"
wf_assert_eq "T2-ov auditor" "agy" "$(wf_cfg_get "$ov_cfg" role.auditor)"
wf_assert_eq "T2-ov reviewer" "claude" "$(wf_cfg_get "$ov_cfg" role.reviewer)"
wf_assert_eq "T2-ov skills" "teamwork-workflow,bdd-acceptance" "$(wf_cfg_get "$ov_cfg" skills)"
assert_link_points_to "T2-ov claude/teamwork-workflow" "${ov_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
wf_assert_eq "T2-ov claude/git-branch-workflow not installed" "missing" "$(wf_symlink_state "${ov_home}/.claude/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill")"

# Non-interactive validation errors (exit 2)
rc=0
out=$("$INSTALL_SH" --non-interactive --home "$ov_home" --config "$ov_cfg" 2>&1) || rc=$?
wf_assert_rc "T2-err missing --agents returns exit 2" 2 "$rc" "$out"

rc=0
out=$("$INSTALL_SH" --non-interactive --agents unknown --home "$ov_home" --config "${ov_dir}/bad1.conf" 2>&1) || rc=$?
wf_assert_rc "T2-err unknown agent returns exit 2" 2 "$rc" "$out"

rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --auditor codex --home "$ov_home" --config "${ov_dir}/bad2.conf" 2>&1) || rc=$?
wf_assert_rc "T2-err role not in agents returns exit 2" 2 "$rc" "$out"

# --- 3. Interactive mode (piped stdin) ---
# 3a: 3-agent using numbers and Enter for all defaults
int1_dir="${WF_TEST_TMP}/int-3agent"
int1_home="${int1_dir}/home"
int1_cfg="${int1_dir}/roles.conf"
mkdir -p "$int1_home"
rc=0
out=$(printf '1,2,3\n\n\n\n\n\n' | "$INSTALL_SH" --home "$int1_home" --config "$int1_cfg" 2>&1) || rc=$?
wf_assert_rc "T3a interactive 3-agent defaults exit 0" 0 "$rc" "$out"
wf_assert_eq "T3a interactive agents" "agy,claude,codex" "$(wf_cfg_get "$int1_cfg" agents)"
wf_assert_eq "T3a interactive host" "agy" "$(wf_cfg_get "$int1_cfg" role.host)"
wf_assert_eq "T3a interactive planner" "claude" "$(wf_cfg_get "$int1_cfg" role.planner)"
wf_assert_eq "T3a interactive auditor" "codex" "$(wf_cfg_get "$int1_cfg" role.auditor)"
assert_link_points_to "T3a interactive codex/bdd-acceptance" "${int1_home}/.agents/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill"

# 3b: 2-agent custom role override
int2_dir="${WF_TEST_TMP}/int-2agent"
int2_home="${int2_dir}/home"
int2_cfg="${int2_dir}/roles.conf"
mkdir -p "$int2_home"
rc=0
out=$(printf 'claude,codex\ncodex\nclaude\ncodex\nclaude\n\n' | "$INSTALL_SH" --home "$int2_home" --config "$int2_cfg" 2>&1) || rc=$?
wf_assert_rc "T3b interactive 2-agent custom roles exit 0" 0 "$rc" "$out"
wf_assert_eq "T3b interactive host" "codex" "$(wf_cfg_get "$int2_cfg" role.host)"
wf_assert_eq "T3b interactive planner" "claude" "$(wf_cfg_get "$int2_cfg" role.planner)"
wf_assert_eq "T3b interactive auditor" "codex" "$(wf_cfg_get "$int2_cfg" role.auditor)"
wf_assert_eq "T3b interactive reviewer" "claude" "$(wf_cfg_get "$int2_cfg" role.reviewer)"

# 3c: 1-agent partial skills + single-agent isolation hint
int3_dir="${WF_TEST_TMP}/int-1agent"
int3_home="${int3_dir}/home"
int3_cfg="${int3_dir}/roles.conf"
mkdir -p "$int3_home"
rc=0
out=$(printf 'claude\n\n\n\n\nteamwork-workflow,git-branch-workflow\n' | "$INSTALL_SH" --home "$int3_home" --config "$int3_cfg" 2>&1) || rc=$?
wf_assert_rc "T3c interactive 1-agent partial skills exit 0" 0 "$rc" "$out"
wf_assert_contains "T3c interactive 1-agent shows isolation notice" "$out" "read-only|isolated|唯讀|隔離"
wf_assert_eq "T3c interactive skills" "teamwork-workflow,git-branch-workflow" "$(wf_cfg_get "$int3_cfg" skills)"
assert_link_points_to "T3c claude/teamwork-workflow" "${int3_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
wf_assert_eq "T3c bdd-acceptance not installed" "missing" "$(wf_symlink_state "${int3_home}/.claude/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill")"

# 3d: interactive invalid role (not in selected agents) fails
int_bad_dir="${WF_TEST_TMP}/int-bad"
mkdir -p "$int_bad_dir"
rc=0
out=$(printf 'claude\ncodex\n' | "$INSTALL_SH" --home "$int_bad_dir" --config "${int_bad_dir}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T3d interactive invalid role returns exit 2" 2 "$rc" "$out"

# --- 4. Idempotent re-run ---
idem_home="${WF_TEST_TMP}/combo-3agent/home"
idem_cfg="${WF_TEST_TMP}/combo-3agent/roles.conf"
rc=0
out=$("$INSTALL_SH" --non-interactive --agents agy,claude,codex --home "$idem_home" --config "$idem_cfg" 2>&1) || rc=$?
wf_assert_rc "T4a idempotent rerun exit 0" 0 "$rc" "$out"
wf_assert_contains "T4b idempotent output marks unchanged" "$out" "unchanged"
bak_cnt=$(find "$idem_home" -name '*.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T4c idempotent rerun creates zero backups" "0" "$bak_cnt"
assert_link_points_to "T4d idempotent link still ok" "${idem_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
bak_cfg_cnt=$(find "${WF_TEST_TMP}/combo-3agent" -name '*.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T4e idempotent rerun creates zero config backups" "0" "$bak_cfg_cnt"
wf_assert_contains "T4f idempotent output marks config unchanged" "$out" "unchanged.*config"

# --- 5. Conflict refusal (no --backup) + pre-flight atomicity ---
conf_dir="${WF_TEST_TMP}/conflict"
conf_home="${conf_dir}/home"
conf_cfg="${conf_dir}/roles.conf"
mkdir -p "${conf_home}/.agents/skills"
printf 'precious-file\n' > "${conf_home}/.agents/skills/teamwork-workflow"

rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude,codex --home "$conf_home" --config "$conf_cfg" 2>&1) || rc=$?
wf_assert_rc_nonzero_contains "T5a conflict regular file rejected with path" "$rc" "$out" "${conf_home}/.agents/skills/teamwork-workflow"
wf_assert_eq "T5b conflict regular file preserved" "precious-file" "$(cat "${conf_home}/.agents/skills/teamwork-workflow")"
wf_assert_eq "T5c pre-flight prevents partial claude symlink" "missing" "$(wf_symlink_state "${conf_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill")"
wf_assert_eq "T5d pre-flight prevents writing roles.conf" "absent" "$([ -e "$conf_cfg" ] && echo present || echo absent)"

# Directory conflict + preserve existing valid roles.conf
conf2_dir="${WF_TEST_TMP}/conflict-dir"
conf2_home="${conf2_dir}/home"
conf2_cfg="${conf2_dir}/roles.conf"
mkdir -p "${conf2_home}/.claude/skills/bdd-acceptance"
printf 'dir-item\n' > "${conf2_home}/.claude/skills/bdd-acceptance/note.txt"
wf_cfg_write "$conf2_cfg" "$REPO_ROOT" "codex" "codex" "codex" "codex" "teamwork-workflow"

rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --home "$conf2_home" --config "$conf2_cfg" 2>&1) || rc=$?
wf_assert_rc_nonzero_contains "T5e conflict directory rejected with path" "$rc" "$out" "${conf2_home}/.claude/skills/bdd-acceptance"
wf_assert_eq "T5f conflict dir contents preserved" "dir-item" "$(cat "${conf2_home}/.claude/skills/bdd-acceptance/note.txt")"
wf_assert_eq "T5g existing roles.conf preserved on conflict" "codex" "$(wf_cfg_get "$conf2_cfg" agents)"

# Foreign symlink conflict
conf3_dir="${WF_TEST_TMP}/conflict-link"
conf3_home="${conf3_dir}/home"
conf3_cfg="${conf3_dir}/roles.conf"
mkdir -p "${conf3_home}/.claude/skills"
ln -s "${WF_TEST_TMP}/external-target" "${conf3_home}/.claude/skills/git-branch-workflow"
rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --home "$conf3_home" --config "$conf3_cfg" 2>&1) || rc=$?
wf_assert_rc_nonzero_contains "T5h conflict foreign symlink rejected with path" "$rc" "$out" "${conf3_home}/.claude/skills/git-branch-workflow"
wf_assert_eq "T5i foreign symlink target preserved" "${WF_TEST_TMP}/external-target" "$(readlink "${conf3_home}/.claude/skills/git-branch-workflow")"

# Circular symlink conflict
loop_dir="${WF_TEST_TMP}/conflict-loop"
loop_home="${loop_dir}/home"
loop_cfg="${loop_dir}/roles.conf"
mkdir -p "${loop_home}/.claude/skills"
ln -s "${loop_home}/.claude/skills/loop_b" "${loop_home}/.claude/skills/teamwork-workflow"
ln -s "${loop_home}/.claude/skills/teamwork-workflow" "${loop_home}/.claude/skills/loop_b"
rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --home "$loop_home" --config "$loop_cfg" 2>&1) || rc=$?
wf_assert_rc_nonzero_contains "T5j circular symlink conflict rejected without hang" "$rc" "$out" "${loop_home}/.claude/skills/teamwork-workflow"

# Config file conflict: arbitrary existing file (real run & --dry-run)
cfg_conf_dir="${WF_TEST_TMP}/cfg-conflict-txt"
cfg_conf_home="${cfg_conf_dir}/home"
cfg_conf_file="${cfg_conf_dir}/existing.txt"
mkdir -p "$cfg_conf_home"
printf 'user-notes-keep\n' > "$cfg_conf_file"
rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --home "$cfg_conf_home" --config "$cfg_conf_file" 2>&1) || rc=$?
wf_assert_rc_nonzero_contains "T5k config existing.txt rejected with path" "$rc" "$out" "$cfg_conf_file"
wf_assert_eq "T5l existing.txt content preserved" "user-notes-keep" "$(cat "$cfg_conf_file")"
wf_assert_eq "T5m pre-flight prevents creating symlinks on config conflict" "absent" "$([ -e "${cfg_conf_home}/.claude" ] && echo present || echo absent)"

rc=0
out=$("$INSTALL_SH" --non-interactive --dry-run --agents claude --home "$cfg_conf_home" --config "$cfg_conf_file" 2>&1) || rc=$?
wf_assert_rc_nonzero_contains "T5n --dry-run config existing.txt rejected without --backup" "$rc" "$out" "$cfg_conf_file"
wf_assert_eq "T5o --dry-run preserves existing.txt" "user-notes-keep" "$(cat "$cfg_conf_file")"

# Config file conflict: different roles.conf (real run & --dry-run)
cfg_diff_dir="${WF_TEST_TMP}/cfg-conflict-diff"
cfg_diff_home="${cfg_diff_dir}/home"
cfg_diff_file="${cfg_diff_dir}/roles.conf"
mkdir -p "$cfg_diff_home"
wf_cfg_write "$cfg_diff_file" "$REPO_ROOT" "codex" "codex" "codex" "codex" "teamwork-workflow"
rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --home "$cfg_diff_home" --config "$cfg_diff_file" 2>&1) || rc=$?
wf_assert_rc_nonzero_contains "T5p different roles.conf rejected with path" "$rc" "$out" "$cfg_diff_file"
wf_assert_eq "T5q different roles.conf preserved" "codex" "$(wf_cfg_get "$cfg_diff_file" agents)"
wf_assert_eq "T5r pre-flight prevents creating claude symlinks on different config conflict" "absent" "$([ -e "${cfg_diff_home}/.claude" ] && echo present || echo absent)"

rc=0
out=$("$INSTALL_SH" --non-interactive --dry-run --agents claude --home "$cfg_diff_home" --config "$cfg_diff_file" 2>&1) || rc=$?
wf_assert_rc_nonzero_contains "T5s --dry-run different roles.conf rejected without --backup" "$rc" "$out" "$cfg_diff_file"

# Config file conflict: symlink at config path
cfg_link_dir="${WF_TEST_TMP}/cfg-conflict-link"
cfg_link_home="${cfg_link_dir}/home"
cfg_link_file="${cfg_link_dir}/roles.conf"
mkdir -p "$cfg_link_home"
ln -s "$cfg_diff_file" "$cfg_link_file"
rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --home "$cfg_link_home" --config "$cfg_link_file" 2>&1) || rc=$?
wf_assert_rc_nonzero_contains "T5t symlink config rejected with path" "$rc" "$out" "$cfg_link_file"
wf_assert_eq "T5u pre-flight prevents creating symlinks on symlink config conflict" "absent" "$([ -e "${cfg_link_home}/.claude" ] && echo present || echo absent)"

# --- 6. --backup mode ---
rc=0
out=$("$INSTALL_SH" --non-interactive --backup --agents claude,codex --home "$conf_home" --config "$conf_cfg" 2>&1) || rc=$?
wf_assert_rc "T6a --backup resolves regular file conflict" 0 "$rc" "$out"
assert_link_points_to "T6b --backup creates new codex/teamwork-workflow link" "${conf_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
bak_file=$(find "${conf_home}/.agents/skills" -maxdepth 1 -name 'teamwork-workflow.bak.*' | head -n 1)
wf_assert_ne "T6c --backup created .bak file" "" "$bak_file"
wf_assert_eq "T6d --backup file preserves original content" "precious-file" "$(cat "$bak_file")"

rc=0
out=$("$INSTALL_SH" --non-interactive --backup --agents claude --home "$conf3_home" --config "$conf3_cfg" 2>&1) || rc=$?
wf_assert_rc "T6e --backup resolves foreign symlink conflict" 0 "$rc" "$out"
assert_link_points_to "T6f --backup creates new claude/git-branch-workflow link" "${conf3_home}/.claude/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill"
bak_link=$(find "${conf3_home}/.claude/skills" -maxdepth 1 -name 'git-branch-workflow.bak.*' | head -n 1)
wf_assert_ne "T6g --backup created .bak for foreign symlink" "" "$bak_link"
wf_assert_eq "T6h --backup foreign symlink keeps original link target" "${WF_TEST_TMP}/external-target" "$(readlink "$bak_link")"

# --dry-run --backup and real --backup for conflicting config files
rc=0
out=$("$INSTALL_SH" --non-interactive --dry-run --backup --agents claude --home "$cfg_conf_home" --config "$cfg_conf_file" 2>&1) || rc=$?
wf_assert_rc "T6i --dry-run --backup on existing.txt exit 0" 0 "$rc" "$out"
wf_assert_contains "T6j --dry-run --backup prints config backup preview" "$out" "\\[DRY-RUN\\] backup ${cfg_conf_file} -> ${cfg_conf_file}\\.bak\\."
wf_assert_eq "T6k --dry-run --backup keeps existing.txt untouched" "user-notes-keep" "$(cat "$cfg_conf_file")"

rc=0
out=$("$INSTALL_SH" --non-interactive --backup --agents claude --home "$cfg_conf_home" --config "$cfg_conf_file" 2>&1) || rc=$?
wf_assert_rc "T6l --backup overwrites existing.txt after backup" 0 "$rc" "$out"
bak_txt=$(find "$cfg_conf_dir" -maxdepth 1 -name 'existing.txt.bak.*' | head -n 1)
wf_assert_ne "T6m --backup created existing.txt.bak.*" "" "$bak_txt"
wf_assert_eq "T6n --backup existing.txt.bak preserves original content" "user-notes-keep" "$(cat "$bak_txt")"
wf_assert_eq "T6o --backup writes new config agents" "claude" "$(wf_cfg_get "$cfg_conf_file" agents)"
assert_link_points_to "T6p --backup installs claude skill link" "${cfg_conf_home}/.claude/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"

rc=0
out=$("$INSTALL_SH" --non-interactive --backup --agents claude --home "$cfg_diff_home" --config "$cfg_diff_file" 2>&1) || rc=$?
wf_assert_rc "T6q --backup replaces different roles.conf after backup" 0 "$rc" "$out"
bak_diff=$(find "$cfg_diff_dir" -maxdepth 1 -name 'roles.conf.bak.*' | head -n 1)
wf_assert_ne "T6r --backup created roles.conf.bak.*" "" "$bak_diff"
wf_assert_eq "T6s --backup roles.conf.bak preserves old agents" "codex" "$(wf_cfg_get "$bak_diff" agents)"
wf_assert_eq "T6t --backup new roles.conf has new agents" "claude" "$(wf_cfg_get "$cfg_diff_file" agents)"

# --- 7. --dry-run mode ---
dry_dir="${WF_TEST_TMP}/dry-run"
dry_home="${dry_dir}/home"
dry_cfg="${dry_dir}/cfg/roles.conf"
mkdir -p "$dry_home"
rc=0
out=$("$INSTALL_SH" --non-interactive --dry-run --agents agy,claude,codex --home "$dry_home" --config "$dry_cfg" 2>&1) || rc=$?
wf_assert_rc "T7a --dry-run exit 0" 0 "$rc" "$out"
wf_assert_contains "T7b --dry-run output mentions DRY-RUN and ln -s" "$out" "DRY-RUN.*ln -s"
wf_assert_contains "T7c --dry-run output mentions config path" "$out" "$dry_cfg"
wf_assert_eq "T7d --dry-run does not create config file" "absent" "$([ -e "$dry_cfg" ] && echo present || echo absent)"
wf_assert_eq "T7e --dry-run does not create claude skills dir" "absent" "$([ -e "${dry_home}/.claude" ] && echo present || echo absent)"

# --dry-run with conflict and no --backup still rejects
dry_conf_home="${dry_dir}/conf-home"
mkdir -p "${dry_conf_home}/.claude/skills"
printf 'stay\n' > "${dry_conf_home}/.claude/skills/teamwork-workflow"
rc=0
out=$("$INSTALL_SH" --non-interactive --dry-run --agents claude --home "$dry_conf_home" --config "${dry_dir}/conf.conf" 2>&1) || rc=$?
wf_assert_rc_nonzero_contains "T7f --dry-run without --backup rejects conflict" "$rc" "$out" "${dry_conf_home}/.claude/skills/teamwork-workflow"

# --dry-run --backup previews backup without moving
rc=0
out=$("$INSTALL_SH" --non-interactive --dry-run --backup --agents claude --home "$dry_conf_home" --config "${dry_dir}/conf.conf" 2>&1) || rc=$?
wf_assert_rc "T7g --dry-run --backup exit 0" 0 "$rc" "$out"
wf_assert_contains "T7h --dry-run --backup mentions DRY-RUN mv" "$out" "DRY-RUN.*mv"
wf_assert_eq "T7i --dry-run --backup leaves conflict file untouched" "stay" "$(cat "${dry_conf_home}/.claude/skills/teamwork-workflow")"

# --- 8. --status mode ---
st_dir="${WF_TEST_TMP}/status-test"
st_home="${st_dir}/home"
st_cfg="${st_dir}/roles.conf"
mkdir -p "$st_home"

# Missing config -> exit 2
rc=0
out=$("$INSTALL_SH" --status --home "$st_home" --config "$st_cfg" 2>&1) || rc=$?
wf_assert_rc "T8a --status missing config returns exit 2" 2 "$rc" "$out"

# Installed -> shows summary and all ok
"$INSTALL_SH" --non-interactive --agents claude,codex --home "$st_home" --config "$st_cfg" >/dev/null
rc=0
out=$("$INSTALL_SH" --status --home "$st_home" --config "$st_cfg" 2>&1) || rc=$?
wf_assert_rc "T8b --status installed returns exit 0" 0 "$rc" "$out"
wf_assert_contains "T8c --status shows agents" "$out" "claude,codex"
wf_assert_contains "T8d --status shows claude/teamwork-workflow ok" "$out" "claude/teamwork-workflow:[[:space:]]*ok"
wf_assert_contains "T8e --status shows codex/bdd-acceptance ok" "$out" "codex/bdd-acceptance:[[:space:]]*ok"

# Remove one symlink -> shows missing
rm "${st_home}/.claude/skills/bdd-acceptance"
rc=0
out=$("$INSTALL_SH" --status --home "$st_home" --config "$st_cfg" 2>&1) || rc=$?
wf_assert_rc "T8f --status with missing link returns exit 0" 0 "$rc" "$out"
wf_assert_contains "T8g --status shows missing for removed link" "$out" "claude/bdd-acceptance:[[:space:]]*missing"

# Replace one symlink with file -> shows conflict-file
rm "${st_home}/.agents/skills/teamwork-workflow"
printf 'blocking\n' > "${st_home}/.agents/skills/teamwork-workflow"
out=$("$INSTALL_SH" --status --home "$st_home" --config "$st_cfg" 2>&1)
wf_assert_contains "T8h --status shows conflict-file" "$out" "codex/teamwork-workflow:[[:space:]]*conflict-file"

# Replace one symlink with foreign symlink -> shows conflict-foreign-link
rm "${st_home}/.agents/skills/git-branch-workflow"
ln -s "${WF_TEST_TMP}/other-target" "${st_home}/.agents/skills/git-branch-workflow"
out=$("$INSTALL_SH" --status --home "$st_home" --config "$st_cfg" 2>&1)
wf_assert_contains "T8i --status shows conflict-foreign-link" "$out" "codex/git-branch-workflow:[[:space:]]*conflict-foreign-link"

# --- 9. WORKFLOW_SKILLS_DIR_* environment variable overrides ---
env_dir="${WF_TEST_TMP}/env-skills"
env_home="${env_dir}/home"
env_cfg="${env_dir}/roles.conf"
mkdir -p "$env_home"
WORKFLOW_SKILLS_DIR_AGY="${env_dir}/custom-agy"
WORKFLOW_SKILLS_DIR_CLAUDE="${env_dir}/custom-claude"
WORKFLOW_SKILLS_DIR_CODEX="${env_dir}/custom-codex"
export WORKFLOW_SKILLS_DIR_AGY WORKFLOW_SKILLS_DIR_CLAUDE WORKFLOW_SKILLS_DIR_CODEX

rc=0
out=$("$INSTALL_SH" --non-interactive --agents agy,claude,codex --home "$env_home" --config "$env_cfg" 2>&1) || rc=$?
wf_assert_rc "T9a install respects WORKFLOW_SKILLS_DIR_* overrides" 0 "$rc" "$out"
assert_link_points_to "T9b WORKFLOW_SKILLS_DIR_AGY link" "${WORKFLOW_SKILLS_DIR_AGY}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
assert_link_points_to "T9c WORKFLOW_SKILLS_DIR_CLAUDE link" "${WORKFLOW_SKILLS_DIR_CLAUDE}/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill"
assert_link_points_to "T9d WORKFLOW_SKILLS_DIR_CODEX link" "${WORKFLOW_SKILLS_DIR_CODEX}/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill"
wf_assert_eq "T9e default home claude dir untouched when overridden" "absent" "$([ -e "${env_home}/.claude" ] && echo present || echo absent)"
wf_assert_eq "T9g default home agents dir untouched when overridden" "absent" "$([ -e "${env_home}/.agents" ] && echo present || echo absent)"

out=$("$INSTALL_SH" --status --home "$env_home" --config "$env_cfg" 2>&1)
wf_assert_contains "T9f --status respects WORKFLOW_SKILLS_DIR_*" "$out" "agy/teamwork-workflow:[[:space:]]*ok"

unset WORKFLOW_SKILLS_DIR_AGY WORKFLOW_SKILLS_DIR_CLAUDE WORKFLOW_SKILLS_DIR_CODEX

# Partial override: WORKFLOW_SKILLS_DIR_AGY differs from codex default (.agents/skills) -> both installed
env_home2="${env_dir}/home2"
env_cfg2="${env_dir}/roles2.conf"
mkdir -p "$env_home2"
WORKFLOW_SKILLS_DIR_AGY="${env_dir}/only-agy"
export WORKFLOW_SKILLS_DIR_AGY
rc=0
out=$("$INSTALL_SH" --non-interactive --agents agy,codex --home "$env_home2" --config "$env_cfg2" 2>&1) || rc=$?
wf_assert_rc "T9h partial WORKFLOW_SKILLS_DIR_AGY override with agy,codex exit 0" 0 "$rc" "$out"
assert_link_points_to "T9i partial override installs agy to custom dir" "${WORKFLOW_SKILLS_DIR_AGY}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
assert_link_points_to "T9j partial override installs codex to .agents/skills" "${env_home2}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
unset WORKFLOW_SKILLS_DIR_AGY

# --- 10. Real $HOME sentinel self-test and verification ---
sent_home="${WF_TEST_TMP}/sentinel-fixture"
mkdir -p "${sent_home}/.config/workflow" "${sent_home}/.claude/skills/custom" "${sent_home}/.agents/skills/empty_dir" "${sent_home}/.gemini/config/skills"
printf 'initial-config-data\n' > "${sent_home}/.config/workflow/roles.conf"
printf 'nested-v1\n' > "${sent_home}/.claude/skills/custom/nested.txt"
ln -s "/tmp/some-sentinel-target" "${sent_home}/.agents/skills/my_link"
ln -s "/tmp/some-sentinel-target" "${sent_home}/.gemini/config/skills/my_link"

sent_snap1=$(_snapshot_home_paths "$sent_home")
printf 'tampered-config-data\n' > "${sent_home}/.config/workflow/roles.conf"
sent_snap2=$(_snapshot_home_paths "$sent_home")
wf_assert_ne "T10a sentinel detects modified existing roles.conf content" "$sent_snap1" "$sent_snap2"

printf 'nested-v2\n' > "${sent_home}/.claude/skills/custom/nested.txt"
sent_snap3=$(_snapshot_home_paths "$sent_home")
wf_assert_ne "T10b sentinel detects modified nested skill file content" "$sent_snap2" "$sent_snap3"

# --- 11. Windows drive path helpers & --home/--config normalization in --dry-run ---
wf_assert_eq "T11a _wf_norm_win_drive_path C:/..." "/c/Gas/home" "$(_wf_norm_win_drive_path 'C:/Gas/home')"
wf_assert_eq "T11b _wf_norm_win_drive_path C:\\..." "/c/Gas/home" "$(_wf_norm_win_drive_path 'C:\Gas\home')"
wf_assert_eq "T11c _wf_norm_win_drive_path empty stays empty" "" "$(_wf_norm_win_drive_path '')"
wf_assert_eq "T11d _wf_norm_win_drive_path preserves POSIX backslash" '/tmp/bad\dir' "$(_wf_norm_win_drive_path '/tmp/bad\dir')"

rc=0
win_home_dry=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --agents claude \
  --home 'C:\Gas\win-home' --config 'C:/Gas/win-cfg/roles.conf' 2>&1) || rc=$?
wf_assert_rc "T11e install.sh --dry-run accepts Windows --home/--config" 0 "$rc" "$win_home_dry"
wf_assert_contains "T11f install.sh --dry-run normalizes --config" "$win_home_dry" 'Config path: /c/Gas/win-cfg/roles\.conf'
wf_assert_contains "T11g install.sh --dry-run normalizes --home" "$win_home_dry" '/c/Gas/win-home/\.claude/skills/'
wf_assert_not_contains "T11h install.sh --dry-run never produces /C:/" "$win_home_dry" '/[Cc]:/'

# --- 12. Shared target_path deduplication (agy,codex) ---
dedup_dir="${WF_TEST_TMP}/dedup-agy-codex"
dedup_home="${dedup_dir}/home"
dedup_cfg="${dedup_dir}/roles.conf"
mkdir -p "$dedup_home"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --agents agy,codex --home "$dedup_home" --config "$dedup_cfg" 2>&1) || rc=$?
wf_assert_rc "T12a agy,codex --dry-run exit 0" 0 "$rc" "$out"
dry_tw_cnt=$(printf '%s\n' "$out" | grep -cF "[DRY-RUN] ln -s ${REPO_ROOT}/teamwork-workflow/skill ${dedup_home}/.agents/skills/teamwork-workflow" || true)
wf_assert_eq "T12b agy,codex --dry-run prints teamwork-workflow ln -s once" "1" "$dry_tw_cnt"
dry_total_cnt=$(printf '%s\n' "$out" | grep -cF "[DRY-RUN] ln -s " || true)
wf_assert_eq "T12c agy,codex --dry-run prints 3 total ln -s lines" "3" "$dry_total_cnt"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy,codex --home "$dedup_home" --config "$dedup_cfg" 2>&1) || rc=$?
wf_assert_rc "T12d agy,codex install exit 0" 0 "$rc" "$out"
ok_tw_cnt=$(printf '%s\n' "$out" | grep -cF "${dedup_home}/.agents/skills/teamwork-workflow" || true)
wf_assert_eq "T12e agy,codex install writes teamwork-workflow link once" "1" "$ok_tw_cnt"
unchanged_cnt=$(printf '%s\n' "$out" | grep -cF "[OK] (unchanged) ${dedup_home}/.agents/skills/" || true)
wf_assert_eq "T12f agy,codex fresh install emits zero unchanged lines" "0" "$unchanged_cnt"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$dedup_home" --config "$dedup_cfg" 2>&1) || rc=$?
wf_assert_rc "T12g agy,codex --status exit 0" 0 "$rc" "$out"
wf_assert_contains "T12h --status keeps agy/teamwork-workflow" "$out" "agy/teamwork-workflow:[[:space:]]*ok"
wf_assert_contains "T12i --status keeps codex/teamwork-workflow" "$out" "codex/teamwork-workflow:[[:space:]]*ok"
wf_assert_contains "T12j --status keeps agy/bdd-acceptance" "$out" "agy/bdd-acceptance:[[:space:]]*ok"
wf_assert_contains "T12k --status keeps codex/bdd-acceptance" "$out" "codex/bdd-acceptance:[[:space:]]*ok"

dedup_conf_home="${dedup_dir}/conf-home"
dedup_conf_cfg="${dedup_dir}/conf.conf"
mkdir -p "${dedup_conf_home}/.agents/skills"
printf 'shared-conflict\n' > "${dedup_conf_home}/.agents/skills/teamwork-workflow"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy,codex --home "$dedup_conf_home" --config "$dedup_conf_cfg" 2>&1) || rc=$?
wf_assert_rc_nonzero_contains "T12l agy,codex conflict rejects with path" "$rc" "$out" "${dedup_conf_home}/.agents/skills/teamwork-workflow"
conf_err_cnt=$(printf '%s\n' "$out" | grep -cF "Error: conflict (conflict-file) at ${dedup_conf_home}/.agents/skills/teamwork-workflow" || true)
wf_assert_eq "T12m agy,codex conflict reports error once" "1" "$conf_err_cnt"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --backup --agents agy,codex --home "$dedup_conf_home" --config "$dedup_conf_cfg" 2>&1) || rc=$?
wf_assert_rc "T12n agy,codex --dry-run --backup exit 0" 0 "$rc" "$out"
dry_mv_cnt=$(printf '%s\n' "$out" | grep -cF "[DRY-RUN] mv ${dedup_conf_home}/.agents/skills/teamwork-workflow " || true)
wf_assert_eq "T12o agy,codex --dry-run --backup prints mv once" "1" "$dry_mv_cnt"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --backup --agents agy,codex --home "$dedup_conf_home" --config "$dedup_conf_cfg" 2>&1) || rc=$?
wf_assert_rc "T12p agy,codex --backup exit 0" 0 "$rc" "$out"
bak_tw_cnt=$(find "${dedup_conf_home}/.agents/skills" -maxdepth 1 -name 'teamwork-workflow.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T12q agy,codex --backup creates one backup file" "1" "$bak_tw_cnt"
real_mv_cnt=$(printf '%s\n' "$out" | grep -cF "[BACKUP] mv ${dedup_conf_home}/.agents/skills/teamwork-workflow " || true)
wf_assert_eq "T12r agy,codex --backup prints [BACKUP] mv once" "1" "$real_mv_cnt"

# --- 13. Legacy agy skills cleanup (~/.gemini/config/skills) ---
# Unit tests for shared legacy cleanup helpers in lib/installer-lib.sh
if [ "$(type -t wf_legacy_agy_skills_dir 2>/dev/null || true)" = "function" ]; then
  wf_assert_eq "T13u1 wf_legacy_agy_skills_dir strips trailing slash" \
    "${WF_TEST_TMP}/u-home/.gemini/config/skills" \
    "$(wf_legacy_agy_skills_dir "${WF_TEST_TMP}/u-home/")"
  wf_assert_eq "T13u2 wf_legacy_agy_skills_dir normalizes Windows drive path" \
    "/c/Users/demo/.gemini/config/skills" \
    "$(wf_legacy_agy_skills_dir 'C:\Users\demo\')"
else
  wf_test_fail "T13u1 wf_legacy_agy_skills_dir strips trailing slash" "function wf_legacy_agy_skills_dir missing"
  wf_test_fail "T13u2 wf_legacy_agy_skills_dir normalizes Windows drive path" "function wf_legacy_agy_skills_dir missing"
fi

equiv_real="${WF_TEST_TMP}/equiv-real"
equiv_sym="${WF_TEST_TMP}/equiv-sym"
mkdir -p "${equiv_real}/.gemini/config/skills"
ln -s "$equiv_real" "$equiv_sym"

if [ "$(type -t wf_paths_equivalent 2>/dev/null || true)" = "function" ]; then
  rc=0
  wf_paths_equivalent "${equiv_real}/.gemini/config/skills/" "${equiv_real}/.gemini/config/./skills" || rc=$?
  wf_assert_rc "T13u3 wf_paths_equivalent matches trailing slash and /./" 0 "$rc"

  rc=0
  wf_paths_equivalent "${equiv_sym}/.gemini/config/skills" "${equiv_real}/.gemini/config/skills" || rc=$?
  wf_assert_rc "T13u4 wf_paths_equivalent matches symlinked home" 0 "$rc"

  rc=0
  wf_paths_equivalent "${equiv_real}/.agents/skills" "${equiv_real}/.gemini/config/skills" || rc=$?
  wf_assert_rc_nonzero "T13u5 wf_paths_equivalent distinguishes distinct dirs" "$rc"
else
  wf_test_fail "T13u3 wf_paths_equivalent matches trailing slash and /./" "function wf_paths_equivalent missing"
  wf_test_fail "T13u4 wf_paths_equivalent matches symlinked home" "function wf_paths_equivalent missing"
  wf_test_fail "T13u5 wf_paths_equivalent distinguishes distinct dirs" "function wf_paths_equivalent missing"
fi

unsafe_base="${WF_TEST_TMP}/unsafe-sym-unit"
mkdir -p "${unsafe_base}/real/.gemini/config/skills" "${unsafe_base}/outside/skills"
mkdir -p "${unsafe_base}/leaf-link/.gemini/config"
ln -s "${unsafe_base}/outside/skills" "${unsafe_base}/leaf-link/.gemini/config/skills"
mkdir -p "${unsafe_base}/parent-link/.gemini"
ln -s "${unsafe_base}/outside" "${unsafe_base}/parent-link/.gemini/config"

if [ "$(type -t wf_path_has_unsafe_symlink_component 2>/dev/null || true)" = "function" ]; then
  rc=0
  wf_path_has_unsafe_symlink_component "${unsafe_base}/real/.gemini/config/skills" || rc=$?
  wf_assert_rc "T13u6 wf_path_has_unsafe_symlink_component allows real dir" 1 "$rc"

  rc=0
  wf_path_has_unsafe_symlink_component "${unsafe_base}/leaf-link/.gemini/config/skills" || rc=$?
  wf_assert_rc "T13u7 wf_path_has_unsafe_symlink_component rejects symlink leaf dir" 0 "$rc"

  rc=0
  wf_path_has_unsafe_symlink_component "${unsafe_base}/parent-link/.gemini/config/skills" || rc=$?
  wf_assert_rc "T13u8 wf_path_has_unsafe_symlink_component rejects symlink parent dir" 0 "$rc"

  rc=0
  wf_path_has_unsafe_symlink_component "${unsafe_base}/real/.gemini/../.gemini/config/skills" || rc=$?
  wf_assert_rc "T13u9 wf_path_has_unsafe_symlink_component rejects .. traversal" 0 "$rc"
else
  wf_test_fail "T13u6 wf_path_has_unsafe_symlink_component allows real dir" "function wf_path_has_unsafe_symlink_component missing"
  wf_test_fail "T13u7 wf_path_has_unsafe_symlink_component rejects symlink leaf dir" "function wf_path_has_unsafe_symlink_component missing"
  wf_test_fail "T13u8 wf_path_has_unsafe_symlink_component rejects symlink parent dir" "function wf_path_has_unsafe_symlink_component missing"
  wf_test_fail "T13u9 wf_path_has_unsafe_symlink_component rejects .. traversal" "function wf_path_has_unsafe_symlink_component missing"
fi

# (a) Installing agy removes repo-owned legacy symlinks, installs new ~/.agents/skills, preserves legacy dir & mcp_config.json
leg_a_dir="${WF_TEST_TMP}/leg-a"
leg_a_home="${leg_a_dir}/home"
leg_a_cfg="${leg_a_dir}/roles.conf"
mkdir -p "${leg_a_home}/.gemini/config/skills"
printf '{"mcpServers":{}}\n' > "${leg_a_home}/.gemini/config/mcp_config.json"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  ln -s "${REPO_ROOT}/${skill}/skill" "${leg_a_home}/.gemini/config/skills/${skill}"
done

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy --home "$leg_a_home" --config "$leg_a_cfg" 2>&1) || rc=$?
wf_assert_rc "T13a1 install agy with legacy symlinks exit 0" 0 "$rc" "$out"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  assert_link_points_to "T13a2 new .agents/skills/${skill} link ok" "${leg_a_home}/.agents/skills/${skill}" "${REPO_ROOT}/${skill}/skill"
  wf_assert_eq "T13a3 legacy ${skill} symlink removed" "absent" "$([ -e "${leg_a_home}/.gemini/config/skills/${skill}" ] || [ -L "${leg_a_home}/.gemini/config/skills/${skill}" ] && echo present || echo absent)"
done
wf_assert_eq "T13a4 legacy skills directory itself preserved" "present" "$([ -d "${leg_a_home}/.gemini/config/skills" ] && echo present || echo absent)"
wf_assert_eq "T13a5 mcp_config.json preserved untouched" '{"mcpServers":{}}' "$(cat "${leg_a_home}/.gemini/config/mcp_config.json")"

# (b) Third-party files, dirs, foreign/broken/wrong-skill/circular symlinks preserved without conflict or --backup
leg_b_dir="${WF_TEST_TMP}/leg-b"
leg_b_home="${leg_b_dir}/home"
leg_b_cfg="${leg_b_dir}/roles.conf"
leg_b_ext="${leg_b_dir}/external-skill"
mkdir -p "${leg_b_home}/.gemini/config/skills/custom-third-party" "$leg_b_ext"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${leg_b_home}/.gemini/config/skills/teamwork-workflow"
printf 'third-party-file\n' > "${leg_b_home}/.gemini/config/skills/git-branch-workflow"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${leg_b_home}/.gemini/config/skills/bdd-acceptance"
printf 'keep-dir\n' > "${leg_b_home}/.gemini/config/skills/custom-third-party/note.txt"
ln -s "${leg_b_dir}/nonexistent-target" "${leg_b_home}/.gemini/config/skills/broken-link"
ln -s "$leg_b_ext" "${leg_b_home}/.gemini/config/skills/foreign-link"
ln -s "${leg_b_home}/.gemini/config/skills/loop-b" "${leg_b_home}/.gemini/config/skills/loop-a"
ln -s "${leg_b_home}/.gemini/config/skills/loop-a" "${leg_b_home}/.gemini/config/skills/loop-b"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy --home "$leg_b_home" --config "$leg_b_cfg" 2>&1) || rc=$?
wf_assert_rc "T13b1 install agy with legacy third-party entries exits 0 without conflict" 0 "$rc" "$out"
wf_assert_eq "T13b2 legacy repo-owned teamwork-workflow removed" "absent" "$([ -e "${leg_b_home}/.gemini/config/skills/teamwork-workflow" ] || [ -L "${leg_b_home}/.gemini/config/skills/teamwork-workflow" ] && echo present || echo absent)"
wf_assert_eq "T13b3 legacy regular file git-branch-workflow preserved" "third-party-file" "$(cat "${leg_b_home}/.gemini/config/skills/git-branch-workflow")"
wf_assert_eq "T13b4 legacy wrong-skill symlink bdd-acceptance preserved" "${REPO_ROOT}/teamwork-workflow/skill" "$(readlink "${leg_b_home}/.gemini/config/skills/bdd-acceptance")"
wf_assert_eq "T13b5 legacy third-party directory preserved" "keep-dir" "$(cat "${leg_b_home}/.gemini/config/skills/custom-third-party/note.txt")"
wf_assert_eq "T13b6 legacy broken symlink preserved" "present" "$([ -L "${leg_b_home}/.gemini/config/skills/broken-link" ] && echo present || echo absent)"
wf_assert_eq "T13b7 legacy foreign symlink preserved" "$leg_b_ext" "$(readlink "${leg_b_home}/.gemini/config/skills/foreign-link")"
wf_assert_eq "T13b8 legacy circular symlink preserved" "present" "$([ -L "${leg_b_home}/.gemini/config/skills/loop-a" ] && echo present || echo absent)"
leg_b_bak_cnt=$(find "${leg_b_home}/.gemini/config/skills" -maxdepth 1 -name '*.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T13b9 zero .bak files created in legacy dir" "0" "$leg_b_bak_cnt"

# Even when --backup is passed for a new-path conflict, legacy third-party entries are never backed up or touched
leg_b2_home="${leg_b_dir}/home-bak"
leg_b2_cfg="${leg_b_dir}/roles-bak.conf"
mkdir -p "${leg_b2_home}/.agents/skills" "${leg_b2_home}/.gemini/config/skills"
printf 'new-path-conflict\n' > "${leg_b2_home}/.agents/skills/teamwork-workflow"
printf 'legacy-keep\n' > "${leg_b2_home}/.gemini/config/skills/git-branch-workflow"
ln -s "$leg_b_ext" "${leg_b2_home}/.gemini/config/skills/bdd-acceptance"
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --backup --agents agy --home "$leg_b2_home" --config "$leg_b2_cfg" 2>&1) || rc=$?
wf_assert_rc "T13b10 --backup install with legacy third-party entries exits 0" 0 "$rc" "$out"
leg_b2_bak_cnt=$(find "${leg_b2_home}/.gemini/config/skills" -maxdepth 1 -name '*.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T13b11 --backup never creates .bak files in legacy dir" "0" "$leg_b2_bak_cnt"
wf_assert_eq "T13b12 --backup preserves legacy regular file" "legacy-keep" "$(cat "${leg_b2_home}/.gemini/config/skills/git-branch-workflow")"

# (c) --dry-run prints [DRY-RUN] preview and does not delete legacy symlinks
leg_c_dir="${WF_TEST_TMP}/leg-c"
leg_c_home="${leg_c_dir}/home"
leg_c_cfg="${leg_c_dir}/roles.conf"
mkdir -p "${leg_c_home}/.gemini/config/skills"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${leg_c_home}/.gemini/config/skills/teamwork-workflow"
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --agents agy --home "$leg_c_home" --config "$leg_c_cfg" 2>&1) || rc=$?
wf_assert_rc "T13c1 --dry-run with legacy symlink exits 0" 0 "$rc" "$out"
wf_assert_contains "T13c2 --dry-run previews legacy symlink removal with [DRY-RUN]" "$out" "\\[DRY-RUN\\].*${leg_c_home}/\\.gemini/config/skills/teamwork-workflow"
assert_link_points_to "T13c3 --dry-run does not delete legacy symlink" "${leg_c_home}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"

# (d) WORKFLOW_SKILLS_DIR_AGY pointing to legacy path (trailing slash, /tmp vs /private/tmp, symlinked home) skips cleanup
leg_d1_dir="${WF_TEST_TMP}/leg-d1"
leg_d1_home="${leg_d1_dir}/home"
leg_d1_cfg="${leg_d1_dir}/roles.conf"
mkdir -p "$leg_d1_home"
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_AGY="${leg_d1_home}/.gemini/config/skills/" "$INSTALL_SH" --non-interactive --agents agy --home "$leg_d1_home" --config "$leg_d1_cfg" 2>&1) || rc=$?
wf_assert_rc "T13d1 WORKFLOW_SKILLS_DIR_AGY=legacy/ exit 0" 0 "$rc" "$out"
assert_link_points_to "T13d2 WORKFLOW_SKILLS_DIR_AGY=legacy/ keeps installed teamwork-workflow" "${leg_d1_home}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
assert_link_points_to "T13d3 WORKFLOW_SKILLS_DIR_AGY=legacy/ keeps installed bdd-acceptance" "${leg_d1_home}/.gemini/config/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill"

tmp_d2=$(mktemp -d /tmp/wf-m3-equiv.XXXXXX)
phys_d2=$(cd -P "$tmp_d2" && pwd)
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_AGY="${phys_d2}/.gemini/config/skills/" "$INSTALL_SH" --non-interactive --agents agy --home "$tmp_d2" --config "${tmp_d2}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T13d4 /tmp vs /private/tmp override exit 0" 0 "$rc" "$out"
assert_link_points_to "T13d5 /tmp vs /private/tmp keeps installed teamwork-workflow" "${tmp_d2}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
assert_link_points_to "T13d6 /tmp vs /private/tmp keeps installed git-branch-workflow" "${tmp_d2}/.gemini/config/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill"
rm -rf "$tmp_d2"

leg_d3_real="${WF_TEST_TMP}/leg-d3-real"
leg_d3_sym="${WF_TEST_TMP}/leg-d3-sym"
mkdir -p "$leg_d3_real"
ln -s "$leg_d3_real" "$leg_d3_sym"
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_AGY="${leg_d3_real}/.gemini/config/skills/" "$INSTALL_SH" --non-interactive --agents agy --home "$leg_d3_sym" --config "${WF_TEST_TMP}/leg-d3.conf" 2>&1) || rc=$?
wf_assert_rc "T13d7 symlinked home override exit 0" 0 "$rc" "$out"
assert_link_points_to "T13d8 symlinked home override keeps installed teamwork-workflow" "${leg_d3_real}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"

# (e) Single skill install (--skills teamwork-workflow) still cleans all WF_ALL_SKILLS repo symlinks in legacy dir
leg_e_dir="${WF_TEST_TMP}/leg-e"
leg_e_home="${leg_e_dir}/home"
leg_e_cfg="${leg_e_dir}/roles.conf"
mkdir -p "${leg_e_home}/.gemini/config/skills"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  ln -s "${REPO_ROOT}/${skill}/skill" "${leg_e_home}/.gemini/config/skills/${skill}"
done
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy --skills teamwork-workflow --home "$leg_e_home" --config "$leg_e_cfg" 2>&1) || rc=$?
wf_assert_rc "T13e1 single-skill agy install exits 0" 0 "$rc" "$out"
assert_link_points_to "T13e2 new teamwork-workflow link ok" "${leg_e_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
wf_assert_eq "T13e3 unselected git-branch-workflow not installed in .agents/skills" "missing" "$(wf_symlink_state "${leg_e_home}/.agents/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill")"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  wf_assert_eq "T13e4 legacy ${skill} cleaned across all WF_ALL_SKILLS" "absent" "$([ -e "${leg_e_home}/.gemini/config/skills/${skill}" ] || [ -L "${leg_e_home}/.gemini/config/skills/${skill}" ] && echo present || echo absent)"
done

# (f) Pre-flight conflict failure never deletes any legacy symlink
leg_f_dir="${WF_TEST_TMP}/leg-f"
leg_f_home="${leg_f_dir}/home"
leg_f_cfg="${leg_f_dir}/roles.conf"
mkdir -p "${leg_f_home}/.agents/skills" "${leg_f_home}/.gemini/config/skills"
printf 'blocking-new-path\n' > "${leg_f_home}/.agents/skills/teamwork-workflow"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  ln -s "${REPO_ROOT}/${skill}/skill" "${leg_f_home}/.gemini/config/skills/${skill}"
done
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy --home "$leg_f_home" --config "$leg_f_cfg" 2>&1) || rc=$?
wf_assert_rc_nonzero "T13f1 pre-flight conflict exits non-zero" "$rc" "$out"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  assert_link_points_to "T13f2 pre-flight failure preserves legacy ${skill}" "${leg_f_home}/.gemini/config/skills/${skill}" "${REPO_ROOT}/${skill}/skill"
done

# (g) Agents without agy (claude,codex) do not trigger legacy cleanup
leg_g_dir="${WF_TEST_TMP}/leg-g"
leg_g_home="${leg_g_dir}/home"
leg_g_cfg="${leg_g_dir}/roles.conf"
mkdir -p "${leg_g_home}/.gemini/config/skills"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  ln -s "${REPO_ROOT}/${skill}/skill" "${leg_g_home}/.gemini/config/skills/${skill}"
done
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude,codex --home "$leg_g_home" --config "$leg_g_cfg" 2>&1) || rc=$?
wf_assert_rc "T13g1 claude,codex install exits 0" 0 "$rc" "$out"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  assert_link_points_to "T13g2 non-agy install preserves legacy ${skill}" "${leg_g_home}/.gemini/config/skills/${skill}" "${REPO_ROOT}/${skill}/skill"
done

# (h) Safety: symlinked legacy dir or symlinked parent refuses traversal and preserves external links
leg_h1_dir="${WF_TEST_TMP}/leg-h1"
leg_h1_home="${leg_h1_dir}/home"
leg_h1_cfg="${leg_h1_dir}/roles.conf"
leg_h1_out="${leg_h1_dir}/outside-skills"
mkdir -p "${leg_h1_home}/.gemini/config" "$leg_h1_out"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${leg_h1_out}/teamwork-workflow"
ln -s "$leg_h1_out" "${leg_h1_home}/.gemini/config/skills"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy --home "$leg_h1_home" --config "$leg_h1_cfg" 2>&1) || rc=$?
wf_assert_rc "T13h1 symlinked legacy dir skips safely with exit 0" 0 "$rc" "$out"
wf_assert_contains "T13h2 symlinked legacy dir emits [WARN]" "$out" "\\[WARN\\]"
assert_link_points_to "T13h3 new .agents/skills/teamwork-workflow still installed" "${leg_h1_home}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
assert_link_points_to "T13h4 external symlink inside symlinked legacy dir NOT deleted" "${leg_h1_out}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
wf_assert_eq "T13h5 legacy dir symlink itself preserved" "present" "$([ -L "${leg_h1_home}/.gemini/config/skills" ] && echo present || echo absent)"

if [ "$(type -t wf_cleanup_legacy_agy_skills 2>/dev/null || true)" = "function" ]; then
  rc=0
  out=$(wf_cleanup_legacy_agy_skills "$REPO_ROOT" "$leg_h1_home" 0 1 2>&1) || rc=$?
  wf_assert_rc "T13h6 strict_unsafe=1 returns exit 2 on symlinked legacy dir" 2 "$rc" "$out"
  assert_link_points_to "T13h7 strict_unsafe=1 preserves external symlink" "${leg_h1_out}/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
else
  wf_test_fail "T13h6 strict_unsafe=1 returns exit 2 on symlinked legacy dir" "function wf_cleanup_legacy_agy_skills missing"
  wf_test_fail "T13h7 strict_unsafe=1 preserves external symlink" "function wf_cleanup_legacy_agy_skills missing"
fi

leg_h2_dir="${WF_TEST_TMP}/leg-h2"
leg_h2_home="${leg_h2_dir}/home"
leg_h2_cfg="${leg_h2_dir}/roles.conf"
leg_h2_out="${leg_h2_dir}/outside-config"
mkdir -p "${leg_h2_home}/.gemini" "${leg_h2_out}/skills"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${leg_h2_out}/skills/teamwork-workflow"
ln -s "$leg_h2_out" "${leg_h2_home}/.gemini/config"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy --home "$leg_h2_home" --config "$leg_h2_cfg" 2>&1) || rc=$?
wf_assert_rc "T13h8 symlinked parent .gemini/config skips safely with exit 0" 0 "$rc" "$out"
assert_link_points_to "T13h9 external link under symlinked parent NOT deleted" "${leg_h2_out}/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"

# --- 14. Cross-agent legacy protection (B2) & bidirectional agy,codex shrink retention (B1) ---
# Unit checks for wf_legacy_agy_cleanup_status with protected active agent directories
u14_home="${WF_TEST_TMP}/u14-prot-home"
mkdir -p "${u14_home}/.gemini/config/skills"
u14_nl=$'\n'
wf_assert_eq "T14u1 wf_legacy_agy_cleanup_status returns skip-equivalent when protected list contains legacy dir" \
  "skip-equivalent" \
  "$(wf_legacy_agy_cleanup_status "$u14_home" "${u14_home}/.agents/skills${u14_nl}${u14_home}/.gemini/config/skills/")"
wf_assert_eq "T14u2 wf_legacy_agy_cleanup_status returns ready when protected list excludes legacy dir" \
  "ready" \
  "$(wf_legacy_agy_cleanup_status "$u14_home" "${u14_home}/.agents/skills${u14_nl}${u14_home}/.claude/skills")"
wf_assert_eq "T14u3 wf_legacy_agy_cleanup_status accepts multiple positional protected dir args" \
  "skip-equivalent" \
  "$(wf_legacy_agy_cleanup_status "$u14_home" "${u14_home}/.agents/skills" "${u14_home}/.gemini/config/skills")"

# (B2a) WORKFLOW_SKILLS_DIR_CODEX=<home>/.gemini/config/skills with --agents agy,codex --dry-run
b2_dir="${WF_TEST_TMP}/b2-codex-legacy"
b2_home="${b2_dir}/home"
b2_cfg="${b2_dir}/roles.conf"
mkdir -p "${b2_home}/.gemini/config/skills"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${b2_home}/.gemini/config/skills/teamwork-workflow"

rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_CODEX="${b2_home}/.gemini/config/skills" "$INSTALL_SH" --non-interactive --dry-run --agents agy,codex --home "$b2_home" --config "$b2_cfg" 2>&1) || rc=$?
wf_assert_rc "T14a1 B2a WORKFLOW_SKILLS_DIR_CODEX=legacy --agents agy,codex --dry-run exit 0" 0 "$rc" "$out"
wf_assert_not_contains "T14a2 B2a --dry-run never previews removing Codex legacy symlink" "$out" "\\[DRY-RUN\\] remove legacy symlink"
wf_assert_contains "T14a3 B2a --dry-run accepts existing Codex symlink as unchanged" "$out" "\\[OK\\] \\(unchanged\\) ${b2_home}/\\.gemini/config/skills/teamwork-workflow"

rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_CODEX="${b2_home}/.gemini/config/skills/" "$INSTALL_SH" --non-interactive --dry-run --agents agy,codex --home "$b2_home" --config "$b2_cfg" 2>&1) || rc=$?
wf_assert_rc "T14a4 B2a trailing-slash WORKFLOW_SKILLS_DIR_CODEX=legacy/ --dry-run exit 0" 0 "$rc" "$out"
wf_assert_not_contains "T14a5 B2a trailing-slash --dry-run never previews removing legacy symlink" "$out" "\\[DRY-RUN\\] remove legacy symlink"

# (B2b) Real install with WORKFLOW_SKILLS_DIR_CODEX=<home>/.gemini/config/skills keeps both Codex & AGY intact
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_CODEX="${b2_home}/.gemini/config/skills" "$INSTALL_SH" --non-interactive --agents agy,codex --home "$b2_home" --config "$b2_cfg" 2>&1) || rc=$?
wf_assert_rc "T14b1 B2b WORKFLOW_SKILLS_DIR_CODEX=legacy --agents agy,codex install exit 0" 0 "$rc" "$out"
wf_assert_not_contains "T14b2 B2b install never removes Codex legacy symlink" "$out" "removed legacy symlink"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  assert_link_points_to "T14b3 B2b codex .gemini/config/skills/${skill} intact" "${b2_home}/.gemini/config/skills/${skill}" "${REPO_ROOT}/${skill}/skill"
  assert_link_points_to "T14b4 B2b agy .agents/skills/${skill} intact" "${b2_home}/.agents/skills/${skill}" "${REPO_ROOT}/${skill}/skill"
done

rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_CODEX="${b2_home}/.gemini/config/skills" "$INSTALL_SH" --status --home "$b2_home" --config "$b2_cfg" 2>&1) || rc=$?
wf_assert_rc "T14b5 B2b --status exit 0" 0 "$rc" "$out"
wf_assert_contains "T14b6 B2b --status reports agy/teamwork-workflow ok" "$out" "agy/teamwork-workflow:[[:space:]]*ok"
wf_assert_contains "T14b7 B2b --status reports codex/teamwork-workflow ok" "$out" "codex/teamwork-workflow:[[:space:]]*ok"

tmp_b2=$(mktemp -d /tmp/wf-p7-codex-equiv.XXXXXX)
phys_b2=$(cd -P "$tmp_b2" && pwd)
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_SKILLS_DIR_CODEX="${phys_b2}/.gemini/config/skills/" "$INSTALL_SH" --non-interactive --agents agy,codex --skills teamwork-workflow --home "$tmp_b2" --config "${tmp_b2}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T14b8 B2b /tmp vs /private/tmp WORKFLOW_SKILLS_DIR_CODEX install exit 0" 0 "$rc" "$out"
assert_link_points_to "T14b9 B2b /tmp vs /private/tmp codex link intact" "${tmp_b2}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
assert_link_points_to "T14b10 B2b /tmp vs /private/tmp agy link intact" "${tmp_b2}/.agents/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
rm -rf "$tmp_b2"

# (B1a) Shrink agy,codex -> codex retains shared .agents/skills links, drops agy from --status, and leaves legacy dir untouched
b1a_dir="${WF_TEST_TMP}/b1a-shrink-to-codex"
b1a_home="${b1a_dir}/home"
b1a_cfg="${b1a_dir}/roles.conf"
mkdir -p "${b1a_home}/.gemini/config/skills"
printf 'keep-legacy-tp\n' > "${b1a_home}/.gemini/config/skills/third-party.txt"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy,codex --home "$b1a_home" --config "$b1a_cfg" 2>&1) || rc=$?
wf_assert_rc "T14c1 B1a initial agy,codex install exit 0" 0 "$rc" "$out"
ln -s "${REPO_ROOT}/teamwork-workflow/skill" "${b1a_home}/.gemini/config/skills/teamwork-workflow"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --backup --agents codex --home "$b1a_home" --config "$b1a_cfg" 2>&1) || rc=$?
wf_assert_rc "T14c2 B1a shrink agy,codex -> codex install exit 0" 0 "$rc" "$out"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  assert_link_points_to "T14c3 B1a shared .agents/skills/${skill} remains ok" "${b1a_home}/.agents/skills/${skill}" "${REPO_ROOT}/${skill}/skill"
done

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$b1a_home" --config "$b1a_cfg" 2>&1) || rc=$?
wf_assert_rc "T14c4 B1a --status after shrink to codex exit 0" 0 "$rc" "$out"
wf_assert_contains "T14c5 B1a --status shows codex/teamwork-workflow ok" "$out" "codex/teamwork-workflow:[[:space:]]*ok"
wf_assert_contains "T14c6 B1a --status shows codex/git-branch-workflow ok" "$out" "codex/git-branch-workflow:[[:space:]]*ok"
wf_assert_contains "T14c7 B1a --status shows codex/bdd-acceptance ok" "$out" "codex/bdd-acceptance:[[:space:]]*ok"
wf_assert_not_contains "T14c8 B1a --status excludes removed agy" "$out" "agy/"
wf_assert_eq "T14c9 B1a legacy third-party file untouched" "keep-legacy-tp" "$(cat "${b1a_home}/.gemini/config/skills/third-party.txt")"
assert_link_points_to "T14c10 B1a pre-placed legacy symlink untouched when agy removed" "${b1a_home}/.gemini/config/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"

# (B1b) Shrink agy,codex -> agy retains shared .agents/skills links and drops codex from --status
b1b_dir="${WF_TEST_TMP}/b1b-shrink-to-agy"
b1b_home="${b1b_dir}/home"
b1b_cfg="${b1b_dir}/roles.conf"
mkdir -p "$b1b_home"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy,codex --home "$b1b_home" --config "$b1b_cfg" 2>&1) || rc=$?
wf_assert_rc "T14d1 B1b initial agy,codex install exit 0" 0 "$rc" "$out"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --backup --agents agy --home "$b1b_home" --config "$b1b_cfg" 2>&1) || rc=$?
wf_assert_rc "T14d2 B1b shrink agy,codex -> agy install exit 0" 0 "$rc" "$out"
for skill in teamwork-workflow git-branch-workflow bdd-acceptance; do
  assert_link_points_to "T14d3 B1b shared .agents/skills/${skill} remains ok" "${b1b_home}/.agents/skills/${skill}" "${REPO_ROOT}/${skill}/skill"
done

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$b1b_home" --config "$b1b_cfg" 2>&1) || rc=$?
wf_assert_rc "T14d4 B1b --status after shrink to agy exit 0" 0 "$rc" "$out"
wf_assert_contains "T14d5 B1b --status shows agy/teamwork-workflow ok" "$out" "agy/teamwork-workflow:[[:space:]]*ok"
wf_assert_contains "T14d6 B1b --status shows agy/git-branch-workflow ok" "$out" "agy/git-branch-workflow:[[:space:]]*ok"
wf_assert_contains "T14d7 B1b --status shows agy/bdd-acceptance ok" "$out" "agy/bdd-acceptance:[[:space:]]*ok"
wf_assert_not_contains "T14d8 B1b --status excludes removed codex" "$out" "codex/"

# Final real $HOME protection check (covers T1 through T14)
REAL_HOME_AFTER=$(_snapshot_real_home)
wf_assert_eq "T10c real HOME untouched" "$REAL_HOME_BEFORE" "$REAL_HOME_AFTER"

wf_test_summary 339
