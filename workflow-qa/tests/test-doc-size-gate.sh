#!/bin/bash
# 自動化測試：workflow-qa/doc-size-gate.sh（純 bash 3.2 相容）
# 在 mktemp -d 隔離暫存 repo 內執行，不依賴外部工具或全域 git 設定。

set -u

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
GATE_SCRIPT=$(cd "${SCRIPT_DIR}/.." && pwd)/doc-size-gate.sh

if [ ! -x "$GATE_SCRIPT" ]; then
    printf 'ERROR: gate script is missing or not executable: %s\n' "$GATE_SCRIPT" >&2
    exit 1
fi

TMP_ROOT=$(mktemp -d)
cleanup() {
    rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

PASS_COUNT=0
FAIL_COUNT=0
EXPECTED=19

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

assert_rc_nonzero_contains() {
    local label="$1" rc="$2" out="$3" pattern="$4"
    if [ "$rc" -eq 0 ]; then
        fail "$label (expected non-zero exit, got 0; output: $out)"
        return
    fi
    if printf '%s\n' "$out" | grep -qiE "$pattern"; then
        pass "$label"
    else
        fail "$label (exit=$rc, missing pattern '$pattern' in output: $out)"
    fi
}

make_repo() {
    local dir="$1"
    mkdir -p "$dir"
    git -C "$dir" init -q
    git -C "$dir" config user.email "qa-test@example.com"
    git -C "$dir" config user.name "QA Test"
}

write_bytes() {
    local path="$1" count="$2"
    mkdir -p "$(dirname "$path")"
    dd if=/dev/zero bs=1 count="$count" 2>/dev/null | tr '\0' 'a' > "$path"
}

run_gate() {
    local out rc=0
    out=$("$GATE_SCRIPT" "$@" 2>&1) || rc=$?
    LAST_OUT="$out"
    LAST_RC="$rc"
}

LAST_OUT=""
LAST_RC=0

# --- 測試 1：正常大小通過（--staged 與 --ci，含中文檔名） ---
REPO1="${TMP_ROOT}/repo1"
make_repo "$REPO1"
mkdir -p "${REPO1}/workflow-qa" "${REPO1}/docs"
cat > "${REPO1}/workflow-qa/doc-size-limits.conf" <<'EOF'
# 測試上限
docs/guide.md=100
docs/中文規範.md=100
EOF
write_bytes "${REPO1}/docs/guide.md" 80
write_bytes "${REPO1}/docs/中文規範.md" 60
git -C "$REPO1" add workflow-qa/doc-size-limits.conf docs/guide.md docs/中文規範.md

run_gate --staged --repo "$REPO1"
assert_rc_zero "T1a normal size passes in --staged (including UTF-8 path)" "$LAST_RC" "$LAST_OUT"

git -C "$REPO1" commit -q -m "init"
run_gate --ci --repo "$REPO1"
assert_rc_zero "T1b normal size passes in --ci (including UTF-8 path)" "$LAST_RC" "$LAST_OUT"

# --- 測試 2：超出上限且變大失敗（--staged 與 --ci） ---
write_bytes "${REPO1}/docs/guide.md" 120
git -C "$REPO1" add docs/guide.md

run_gate --staged --repo "$REPO1"
assert_rc_nonzero_contains "T2a oversized growth fails in --staged" "$LAST_RC" "$LAST_OUT" "exceeds limit"

run_gate --ci --repo "$REPO1"
assert_rc_nonzero_contains "T2b oversized file fails in --ci" "$LAST_RC" "$LAST_OUT" "exceeds limit"

# --- 測試 3：已超限檔案縮小或持平通過（--staged），再變大失敗 ---
git -C "$REPO1" commit -q -m "oversize committed"

# 縮小（120 -> 110，仍 > 100）
write_bytes "${REPO1}/docs/guide.md" 110
git -C "$REPO1" add docs/guide.md
run_gate --staged --repo "$REPO1"
assert_rc_zero "T3a already-oversized file shrinking passes in --staged" "$LAST_RC" "$LAST_OUT"

# 持平（120 -> 120，仍 > 100）
write_bytes "${REPO1}/docs/guide.md" 120
git -C "$REPO1" add docs/guide.md
run_gate --staged --repo "$REPO1"
assert_rc_zero "T3b already-oversized file unchanged size passes in --staged" "$LAST_RC" "$LAST_OUT"

# 變大（120 -> 125）
write_bytes "${REPO1}/docs/guide.md" 125
git -C "$REPO1" add docs/guide.md
run_gate --staged --repo "$REPO1"
assert_rc_nonzero_contains "T3c already-oversized file growing fails in --staged" "$LAST_RC" "$LAST_OUT" "exceeds limit"

# CI 模式對超限檔案仍一律失敗
run_gate --ci --repo "$REPO1"
assert_rc_nonzero_contains "T3d already-oversized file still fails in --ci" "$LAST_RC" "$LAST_OUT" "exceeds limit"

# --- 測試 4：同 commit 調高 doc-size-limits.conf 不採計（仍以 HEAD 上限 100 攔截） ---
REPO4="${TMP_ROOT}/repo4"
make_repo "$REPO4"
mkdir -p "${REPO4}/workflow-qa" "${REPO4}/docs"
printf 'docs/spec.md=100\n' > "${REPO4}/workflow-qa/doc-size-limits.conf"
write_bytes "${REPO4}/docs/spec.md" 90
git -C "$REPO4" add workflow-qa/doc-size-limits.conf docs/spec.md
git -C "$REPO4" commit -q -m "base"

# 同一次 staging 同時調高上限到 500 並將 spec.md 加大到 150
printf 'docs/spec.md=500\n' > "${REPO4}/workflow-qa/doc-size-limits.conf"
write_bytes "${REPO4}/docs/spec.md" 150
git -C "$REPO4" add workflow-qa/doc-size-limits.conf docs/spec.md

run_gate --staged --repo "$REPO4"
assert_rc_nonzero_contains "T4 same-commit limit bump is ignored (uses HEAD limit 100)" "$LAST_RC" "$LAST_OUT" "HEAD:workflow-qa/doc-size-limits\.conf"

# --- 測試 5：--ci 模式 symlink 置換目標檔或設定檔失敗 ---
REPO5="${TMP_ROOT}/repo5"
make_repo "$REPO5"
mkdir -p "${REPO5}/workflow-qa" "${REPO5}/docs"
printf 'docs/spec.md=100\n' > "${REPO5}/workflow-qa/doc-size-limits.conf"
write_bytes "${REPO5}/docs/small.txt" 10
ln -s "small.txt" "${REPO5}/docs/spec.md"

run_gate --ci --repo "$REPO5"
assert_rc_nonzero_contains "T5a --ci rejects symlink target file" "$LAST_RC" "$LAST_OUT" "symlink"

# 目標檔換回正常檔，改測試設定檔本身為 symlink
rm -f "${REPO5}/docs/spec.md"
write_bytes "${REPO5}/docs/spec.md" 20
printf 'docs/spec.md=100\n' > "${REPO5}/workflow-qa/real.conf"
rm -f "${REPO5}/workflow-qa/doc-size-limits.conf"
ln -s "real.conf" "${REPO5}/workflow-qa/doc-size-limits.conf"

run_gate --ci --repo "$REPO5"
assert_rc_nonzero_contains "T5b --ci rejects symlink config file" "$LAST_RC" "$LAST_OUT" "symlink"

# 目標檔不存在時 --ci 也失敗
rm -f "${REPO5}/workflow-qa/doc-size-limits.conf"
mv "${REPO5}/workflow-qa/real.conf" "${REPO5}/workflow-qa/doc-size-limits.conf"
rm -f "${REPO5}/docs/spec.md"

run_gate --ci --repo "$REPO5"
assert_rc_nonzero_contains "T5c --ci rejects missing target file" "$LAST_RC" "$LAST_OUT" "does not exist"

# --- 測試 6：非法上限（>12 位數溢位、負數、非數字、0、格式錯誤、空白設定）失敗 ---
REPO6="${TMP_ROOT}/repo6"
make_repo "$REPO6"
mkdir -p "${REPO6}/workflow-qa" "${REPO6}/docs"
write_bytes "${REPO6}/docs/spec.md" 10

check_bad_limit() {
    local label="$1" content="$2" pattern="$3"
    printf '%s\n' "$content" > "${REPO6}/workflow-qa/doc-size-limits.conf"
    run_gate --ci --repo "$REPO6"
    if [ "$LAST_RC" -ne 2 ]; then
        fail "$label (expected exit 2, got $LAST_RC; output: $LAST_OUT)"
        return
    fi
    if printf '%s\n' "$LAST_OUT" | grep -qiE "$pattern"; then
        pass "$label"
    else
        fail "$label (exit=2, missing pattern '$pattern' in output: $LAST_OUT)"
    fi
}

check_bad_limit "T6a >12 digit overflow limit fails" "docs/spec.md=1234567890123" "12 digits|overflow"
check_bad_limit "T6b negative limit fails" "docs/spec.md=-100" "invalid limit"
check_bad_limit "T6c non-numeric limit fails" "docs/spec.md=16kb" "invalid limit"
check_bad_limit "T6d zero limit fails" "docs/spec.md=0" "greater than 0"
check_bad_limit "T6e malformed line without '=' fails" "docs/spec.md 100" "malformed"
check_bad_limit "T6f empty config fails" "# only comments" "no valid limit entries"

# --- 邊界補充：12 位上限最大值合法（999999999999）通過 ---
printf 'docs/spec.md=999999999999\n' > "${REPO6}/workflow-qa/doc-size-limits.conf"
run_gate --ci --repo "$REPO6"
assert_rc_zero "T7 max 12-digit limit (999999999999) passes" "$LAST_RC" "$LAST_OUT"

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
