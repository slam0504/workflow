#!/usr/bin/env bash
# 自動化測試：workflow-qa/check-agent-neutrality.sh（純 bash 3.2 相容）
# 在 mktemp -d 隔離 fixture 目錄內執行，不依賴真實 repo 文件狀態。

set -u

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
CHECK_SCRIPT=$(cd "${SCRIPT_DIR}/.." && pwd)/check-agent-neutrality.sh

if [ ! -x "$CHECK_SCRIPT" ]; then
    printf 'ERROR: check script is missing or not executable: %s\n' "$CHECK_SCRIPT" >&2
    exit 1
fi

TMP_BASE="${WORKFLOW_TEST_TMP:-$PWD}"
TMP_ROOT=$(mktemp -d "${TMP_BASE}/.tmp-agent-neutrality.XXXXXX") || {
    printf 'ERROR: failed to create temp dir\n' >&2
    exit 1
}
cleanup() {
    [ -n "${TMP_ROOT:-}" ] && rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

PASS_COUNT=0
FAIL_COUNT=0
EXPECTED=29

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf '[PASS] %s\n' "$1"
}

fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf '[FAIL] %s\n' "$1" >&2
}

assert_rc_zero() {
    local label="$1" rc="$2" out="$3"
    if [ "$rc" -eq 0 ]; then
        pass "$label"
    else
        fail "$label (expected exit 0, got $rc; output: $out)"
    fi
}

assert_rc_exact_contains() {
    local label="$1" expected_rc="$2" rc="$3" out="$4" pattern="$5"
    if [ "$rc" -ne "$expected_rc" ]; then
        fail "$label (expected exit $expected_rc, got $rc; output: $out)"
        return
    fi
    if printf '%s\n' "$out" | grep -qiE "$pattern"; then
        pass "$label"
    else
        fail "$label (exit=$rc, missing pattern '$pattern' in output: $out)"
    fi
}

run_check() {
    local out rc=0
    out=$("$CHECK_SCRIPT" "$@" 2>&1) || rc=$?
    LAST_OUT="$out"
    LAST_RC="$rc"
}

init_fixture() {
    local dir="$1"
    mkdir -p "${dir}/workflow-qa" "${dir}/teamwork-workflow/skill/references" "${dir}/git-branch-workflow/skill"
    : > "${dir}/workflow-qa/neutrality-allowlist.conf"
}

LAST_OUT=""
LAST_RC=0

# --- T1: 乾淨文件通過（exit 0） ---
FIX1="${TMP_ROOT}/fix1"
init_fixture "$FIX1"
cat > "${FIX1}/workflow-qa/neutrality-targets.conf" <<'EOF'
# comment
teamwork-workflow/skill/SKILL.md
git-branch-workflow/skill/SKILL.md
EOF
cat > "${FIX1}/teamwork-workflow/skill/SKILL.md" <<'EOF'
# Neutral Planner Role
Use the planner role at high reasoning tier and auditor role in read-only mode.
EOF
cat > "${FIX1}/git-branch-workflow/skill/SKILL.md" <<'EOF'
# Neutral Reviewer Role
Invoke independent reviewer session via adapter.
EOF

run_check --root "$FIX1"
assert_rc_zero "T1 clean neutral docs pass (exit 0)" "$LAST_RC" "$LAST_OUT"

# --- T2: 詞邊界不誤判常見合法詞 ---
FIX2="${TMP_ROOT}/fix2"
init_fixture "$FIX2"
printf 'teamwork-workflow/skill/SKILL.md\n' > "${FIX2}/workflow-qa/neutrality-targets.conf"
cat > "${FIX2}/teamwork-workflow/skill/SKILL.md" <<'EOF'
This professional project tracks progress with a prompt profile and provides
subprocess isolation without flashy behavior, including pro_tier and 1pro.
EOF

run_check --root "$FIX2"
assert_rc_zero "T2 word boundary avoids false positives (professional/progress/project/prompt/profile/subprocess/flashy)" "$LAST_RC" "$LAST_OUT"

# --- T3: 逐一命中全部 11 個禁用詞，回報檔名與行號並 exit 1 ---
FIX3="${TMP_ROOT}/fix3"
init_fixture "$FIX3"
printf 'teamwork-workflow/skill/SKILL.md\n' > "${FIX3}/workflow-qa/neutrality-targets.conf"

check_banned_word() {
    local label="$1" word="$2"
    cat > "${FIX3}/teamwork-workflow/skill/SKILL.md" <<EOF
Line 1 clean
Line 2 mentions ${word} here.
Line 3 clean
EOF
    run_check --root "$FIX3"
    assert_rc_exact_contains "$label" 1 "$LAST_RC" "$LAST_OUT" "teamwork-workflow/skill/SKILL\.md:2:"
}

check_banned_word "T3a detects Claude" "Claude"
check_banned_word "T3b detects Codex" "Codex"
check_banned_word "T3c detects AGY" "AGY"
check_banned_word "T3d detects Antigravity" "Antigravity"
check_banned_word "T3e detects opus" "opus"
check_banned_word "T3f detects sonnet" "sonnet"
check_banned_word "T3g detects haiku" "haiku"
check_banned_word "T3h detects flash" "flash"
check_banned_word "T3i detects flash_lite" "flash_lite"
check_banned_word "T3j detects gemini" "gemini"
check_banned_word "T3k detects pro" "pro"

# 額外檢查大小寫不敏感與標點邊界
cat > "${FIX3}/teamwork-workflow/skill/SKILL.md" <<'EOF'
Line 1 clean
Line 2 uses (PRO) and claude-code.
EOF
run_check --root "$FIX3"
assert_rc_exact_contains "T3l detects case-insensitive punctuation-bounded token" 1 "$LAST_RC" "$LAST_OUT" "teamwork-workflow/skill/SKILL\.md:2:"

# Pi 具體模型字串於中立檔出現會被攔截
cat > "${FIX3}/teamwork-workflow/skill/SKILL.md" <<'EOF'
Line 1 clean
Line 2 sets --model anthropic/claude-opus-4-5 here.
EOF
run_check --root "$FIX3"
assert_rc_exact_contains "T3m detects pi concrete model string in neutral doc" 1 "$LAST_RC" "$LAST_OUT" "teamwork-workflow/skill/SKILL\.md:2:"

# --- T4: file: 白名單整檔放行 ---
FIX4="${TMP_ROOT}/fix4"
init_fixture "$FIX4"
cat > "${FIX4}/workflow-qa/neutrality-targets.conf" <<'EOF'
teamwork-workflow/skill/SKILL.md
teamwork-workflow/skill/references/runtime-adapters.md
EOF
printf 'file:teamwork-workflow/skill/references/runtime-adapters.md\n' > "${FIX4}/workflow-qa/neutrality-allowlist.conf"
printf 'Clean neutral content.\n' > "${FIX4}/teamwork-workflow/skill/SKILL.md"
printf 'Adapter maps Claude opus, Codex, and AGY gemini flash.\n' > "${FIX4}/teamwork-workflow/skill/references/runtime-adapters.md"

run_check --root "$FIX4"
assert_rc_zero "T4 file: allowlist exempts entire file" "$LAST_RC" "$LAST_OUT"

# --- T5: marker:/block: 白名單區間行為與未閉合/濫用檢查 ---
FIX5="${TMP_ROOT}/fix5"
init_fixture "$FIX5"
printf 'README.md\n' > "${FIX5}/workflow-qa/neutrality-targets.conf"
printf 'marker:README.md\n' > "${FIX5}/workflow-qa/neutrality-allowlist.conf"

# T5a: 僅區間內含禁用詞，區間外乾淨 -> 通過
cat > "${FIX5}/README.md" <<'EOF'
# Neutral Overview
Use planner and auditor roles.
<!-- neutrality-allow:start -->
Installer configures Claude, Codex, and AGY with opus/pro/flash.
<!-- neutrality-allow:end -->
End of guide.
EOF
run_check --root "$FIX5"
assert_rc_zero "T5a marker: allows banned words inside marker block" "$LAST_RC" "$LAST_OUT"

# T5b: 區間外命中仍攔截
cat > "${FIX5}/README.md" <<'EOF'
# Overview mentions Claude outside block
<!-- neutrality-allow:start -->
Allowed Codex here.
<!-- neutrality-allow:end -->
EOF
run_check --root "$FIX5"
assert_rc_exact_contains "T5b marker: still catches banned words outside marker block" 1 "$LAST_RC" "$LAST_OUT" "README\.md:1:"

# T5c: 未閉合標記報錯 exit 1
cat > "${FIX5}/README.md" <<'EOF'
# Overview
<!-- neutrality-allow:start -->
Allowed Codex here, but forgot to close!
EOF
run_check --root "$FIX5"
assert_rc_exact_contains "T5c marker: unclosed start marker fails" 1 "$LAST_RC" "$LAST_OUT" "unclosed|neutrality-allow"

# T5d: 多餘的 end 標記報錯 exit 1
cat > "${FIX5}/README.md" <<'EOF'
# Overview
<!-- neutrality-allow:end -->
EOF
run_check --root "$FIX5"
assert_rc_exact_contains "T5d marker: unmatched end marker fails" 1 "$LAST_RC" "$LAST_OUT" "unexpected|neutrality-allow"

# T5e: 未列入 allowlist 的檔案自行寫 marker 無效
printf '' > "${FIX5}/workflow-qa/neutrality-allowlist.conf"
cat > "${FIX5}/README.md" <<'EOF'
<!-- neutrality-allow:start -->
Sneaky Claude bypass attempt.
<!-- neutrality-allow:end -->
EOF
run_check --root "$FIX5"
assert_rc_exact_contains "T5e unlisted file cannot bypass with marker comments" 1 "$LAST_RC" "$LAST_OUT" "README\.md:2:"

# T5f: block: 別名同 marker: 有效
printf 'block:README.md\n' > "${FIX5}/workflow-qa/neutrality-allowlist.conf"
cat > "${FIX5}/README.md" <<'EOF'
Neutral text.
<!-- neutrality-allow:start -->
Claude and Codex allowed under block:.
<!-- neutrality-allow:end -->
EOF
run_check --root "$FIX5"
assert_rc_zero "T5f block: alias works identically to marker:" "$LAST_RC" "$LAST_OUT"

# --- T6: --only <scope> 過濾與無匹配 scope 回傳非 0 ---
FIX6="${TMP_ROOT}/fix6"
init_fixture "$FIX6"
cat > "${FIX6}/workflow-qa/neutrality-targets.conf" <<'EOF'
teamwork-workflow/skill/SKILL.md
git-branch-workflow/skill/SKILL.md
EOF
printf 'Neutral teamwork doc.\n' > "${FIX6}/teamwork-workflow/skill/SKILL.md"
printf 'Contains Codex in git-branch-workflow.\n' > "${FIX6}/git-branch-workflow/skill/SKILL.md"

run_check --root "$FIX6" --only teamwork-workflow
assert_rc_zero "T6a --only scopes check to matching prefix" "$LAST_RC" "$LAST_OUT"

run_check --root "$FIX6" --only git-branch-workflow
assert_rc_exact_contains "T6b --only catches hit inside selected scope" 1 "$LAST_RC" "$LAST_OUT" "git-branch-workflow/skill/SKILL\.md:1:"

run_check --root "$FIX6" --only nonexistent-scope
assert_rc_exact_contains "T6c --only with no matching targets exits 2" 2 "$LAST_RC" "$LAST_OUT" "no targets matched"

# --- T7: --ci 拒絕 symlink 設定檔與 symlink 目標檔 ---
FIX7="${TMP_ROOT}/fix7"
init_fixture "$FIX7"
printf 'teamwork-workflow/skill/SKILL.md\n' > "${FIX7}/workflow-qa/neutrality-targets.conf"
printf 'Clean file.\n' > "${FIX7}/teamwork-workflow/skill/real.md"
ln -s "real.md" "${FIX7}/teamwork-workflow/skill/SKILL.md"

run_check --ci --root "$FIX7"
assert_rc_exact_contains "T7a --ci rejects symlink target file" 1 "$LAST_RC" "$LAST_OUT" "symlink"

# 目標檔改回正常檔案，改測 neutrality-targets.conf 為 symlink
rm -f "${FIX7}/teamwork-workflow/skill/SKILL.md"
printf 'Clean file.\n' > "${FIX7}/teamwork-workflow/skill/SKILL.md"
mv "${FIX7}/workflow-qa/neutrality-targets.conf" "${FIX7}/workflow-qa/real-targets.conf"
ln -s "real-targets.conf" "${FIX7}/workflow-qa/neutrality-targets.conf"

run_check --ci --root "$FIX7"
assert_rc_exact_contains "T7b --ci rejects symlink targets config" 1 "$LAST_RC" "$LAST_OUT" "symlink"

# 還原 targets.conf，改測 neutrality-allowlist.conf 為 symlink
rm -f "${FIX7}/workflow-qa/neutrality-targets.conf"
mv "${FIX7}/workflow-qa/real-targets.conf" "${FIX7}/workflow-qa/neutrality-targets.conf"
mv "${FIX7}/workflow-qa/neutrality-allowlist.conf" "${FIX7}/workflow-qa/real-allow.conf"
ln -s "real-allow.conf" "${FIX7}/workflow-qa/neutrality-allowlist.conf"

run_check --ci --root "$FIX7"
assert_rc_exact_contains "T7c --ci rejects symlink allowlist config" 1 "$LAST_RC" "$LAST_OUT" "symlink"

# 還原 allowlist.conf 並驗證 --ci 乾淨通過
rm -f "${FIX7}/workflow-qa/neutrality-allowlist.conf"
mv "${FIX7}/workflow-qa/real-allow.conf" "${FIX7}/workflow-qa/neutrality-allowlist.conf"
run_check --ci --root "$FIX7"
assert_rc_zero "T7d --ci passes on clean non-symlink fixture" "$LAST_RC" "$LAST_OUT"

printf '========================================\n'
printf 'Summary: PASS=%d FAIL=%d EXPECTED=%d\n' "$PASS_COUNT" "$FAIL_COUNT" "$EXPECTED"

if [ "$FAIL_COUNT" -ne 0 ]; then
    exit 1
fi
if [ "$PASS_COUNT" -ne "$EXPECTED" ]; then
    printf 'ERROR: test count mismatch (PASS=%d != EXPECTED=%d)\n' "$PASS_COUNT" "$EXPECTED" >&2
    exit 1
fi
exit 0
