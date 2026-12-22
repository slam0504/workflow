#!/usr/bin/env bash
# Automated test suite for tests/helpers/pty-run.sh (macOS /bin/bash 3.2 compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
PTY_HELPER="${SCRIPT_DIR}/helpers/pty-run.sh"

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"
# shellcheck source=helpers/pty-run.sh
source "${PTY_HELPER}"

_cleanup_all() {
  pty_cleanup_home || true
}
trap _cleanup_all EXIT

# 1. Bash 3.2 syntax and forbidden constructs check
rc=0
/bin/bash -n "$PTY_HELPER" || rc=$?
wf_assert_rc "pty-run.sh passes bash -n syntax check" 0 "$rc"

rc=0
/bin/bash -n "${SCRIPT_DIR}/test-pty-helper.sh" || rc=$?
wf_assert_rc "test-pty-helper.sh passes bash -n syntax check" 0 "$rc"

bad_re='declare[[:space:]]+-''A|\bmap''file\b|\bread''array\b|\$\{[A-Za-z_][A-Za-z0-9_]*,,'
rc=0
if grep -nE "$bad_re" "$PTY_HELPER" "${SCRIPT_DIR}/test-pty-helper.sh" >/dev/null 2>&1; then
  rc=1
fi
wf_assert_rc "scripts contain no Bash 4+ forbidden constructs" 0 "$rc"

# 2. Isolated HOME placement under ./.scratch/<task-name>/ and safe cleanup
old_pwd="$PWD"
cd "$REPO_ROOT"
pty_init_home "test-pty-helper"
sandbox_dir="$PTY_SANDBOX_DIR"
iso_home="$HOME"

wf_assert_contains "isolated HOME is under ./.scratch/test-pty-helper/" "$iso_home" "/\.scratch/test-pty-helper/run\.[^/]+/home$"
rc=0
[ -d "$iso_home" ] || rc=1
wf_assert_rc "isolated HOME directory exists" 0 "$rc"

rc=0
case "$iso_home" in
  /tmp/*|/private/tmp/*) rc=1 ;;
esac
wf_assert_rc "isolated HOME is not under /tmp" 0 "$rc"

# Refuse /tmp override
rc=0
(pty_init_home "bad-tmp" "/tmp") >/dev/null 2>&1 || rc=$?
wf_assert_rc_nonzero "pty_init_home rejects /tmp scratch base" "$rc"

# 3. pty_sha256 test (idempotency helper)
sample_file="${iso_home}/sample.txt"
printf 'hello pty\n' > "$sample_file"
hash1=$(pty_sha256 "$sample_file")
hash2=$(pty_sha256 "$sample_file")
wf_assert_eq "pty_sha256 is deterministic" "$hash1" "$hash2"
wf_assert_contains "pty_sha256 returns 64-char hex digest" "$hash1" "^[0-9a-f]{64}$"

# 4. PTY mode: [ -t 0 ] is true, /dev/tty works, and multi-line answers delivered accurately
rc=0
out=$(pty_run --timeout 10 --answers $'yes\n/custom/db.sqlite\nthird_val' -- /bin/bash -c '
  if [ -t 0 ]; then echo "TTY=1"; else echo "TTY=0"; fi
  printf "Q1: "
  IFS= read -r a1
  printf "Q2: "
  IFS= read -r a2
  printf "Q3: "
  IFS= read -r a3 </dev/tty
  printf "ANS=%s|%s|%s\n" "$a1" "$a2" "$a3"
') || rc=$?
wf_assert_rc "PTY multi-line interactive script exits 0" 0 "$rc"
wf_assert_contains "PTY sees [ -t 0 ] == true" "$out" "TTY=1"
wf_assert_contains "PTY reads all 3 lines including /dev/tty" "$out" "ANS=yes\|/custom/db\.sqlite\|third_val"

# 5. PTY mode with --expect prompt matching
rc=0
out=$(pty_run --timeout 10 --expect "First:" --expect "Second:" --answers $'alpha\nbeta' -- /bin/bash -c '
  printf "First: "
  IFS= read -r v1
  sleep 0.05
  printf "Second: "
  IFS= read -r v2
  printf "EXPECT_GOT=%s,%s\n" "$v1" "$v2"
') || rc=$?
wf_assert_rc "PTY --expect prompt matching exits 0" 0 "$rc"
wf_assert_contains "PTY --expect delivered expected answers" "$out" "EXPECT_GOT=alpha,beta"

# 6. PTY mode propagates non-zero exit code accurately
rc=0
out=$(pty_run --timeout 10 --answers "ok" -- /bin/bash -c '
  IFS= read -r v
  echo "GOT=$v"
  exit 42
') || rc=$?
wf_assert_rc "PTY propagates child exit code 42" 42 "$rc"
wf_assert_contains "PTY captured output before exit 42" "$out" "GOT=ok"

# 7. --no-tty mode: [ -t 0 ] is false, </dev/null does not block, exit code propagated
rc=0
out=$(pty_run --no-tty --timeout 5 -- /bin/bash -c '
  if [ -t 0 ]; then echo "TTY=1"; else echo "TTY=0"; fi
  if IFS= read -r line; then
    echo "READ=$line"
  else
    echo "EOF_NO_BLOCK"
  fi
  exit 7
') || rc=$?
wf_assert_rc "--no-tty propagates child exit code 7" 7 "$rc"
wf_assert_contains "--no-tty sees [ -t 0 ] == false" "$out" "TTY=0"
wf_assert_contains "--no-tty stdin EOF without blocking" "$out" "EOF_NO_BLOCK"

# 8. Timeout protection returns 124 in both PTY and --no-tty modes
rc=0
pty_run --timeout 1 -- /bin/bash -c 'sleep 10' >/dev/null 2>&1 || rc=$?
wf_assert_rc "PTY timeout returns 124" 124 "$rc"

rc=0
pty_run --no-tty --timeout 1 -- /bin/bash -c 'sleep 10' >/dev/null 2>&1 || rc=$?
wf_assert_rc "--no-tty timeout returns 124" 124 "$rc"

# 9. Verify PTY path actually invokes system `script` (and does not use pty.openpty)
rc=0
if grep -q 'pty\.openpty' "$PTY_HELPER"; then
  rc=1
fi
wf_assert_rc "pty-run.sh does not use Python pty.openpty" 0 "$rc"

real_script=$(command -v script)
shim_dir="${PTY_SANDBOX_DIR}/bin"
shim_log="${PTY_SANDBOX_DIR}/script-invoked.log"
mkdir -p "$shim_dir"
cat > "${shim_dir}/script" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "${shim_log}"
exec "${real_script}" "\$@"
EOF
chmod +x "${shim_dir}/script"

rc=0
shim_out=$(PATH="${shim_dir}:${PATH}" pty_run --timeout 10 --answers "via_script" -- /bin/bash -c '
  [ -t 0 ] && echo "SHIM_TTY=1"
  IFS= read -r v
  echo "SHIM_VAL=$v"
') || rc=$?
wf_assert_rc "PTY invocation via PATH script shim exits 0" 0 "$rc"
wf_assert_contains "PTY invocation via script shim sees TTY=1 and answer" "$shim_out" "SHIM_TTY=1"
wf_assert_contains "PTY invocation via script shim reads answer" "$shim_out" "SHIM_VAL=via_script"
shim_recorded=""
[ -f "$shim_log" ] && shim_recorded=$(cat "$shim_log")
wf_assert_contains "PTY mode invokes system script -q /dev/null" "$shim_recorded" "^-q /dev/null "

# 10. CLI invocation works directly (not just when sourced) and usage documents HOME prerequisite
usage_out=$("$PTY_HELPER" --help)
wf_assert_contains "CLI usage documents default HOME inheritance" "$usage_out" 'inherits the current \$HOME'
wf_assert_contains "CLI usage documents pty_init_home prerequisite" "$usage_out" 'pty_init_home'
wf_assert_contains "CLI usage documents --home prerequisite" "$usage_out" 'pass .*--home'

rc=0
cli_out=$("$PTY_HELPER" --home "$iso_home" --timeout 10 --answers "cli_ok" -- /bin/bash -c '
  [ -t 0 ] && echo "CLI_TTY=1"
  IFS= read -r x
  echo "CLI_VAL=$x"
') || rc=$?
wf_assert_rc "Direct CLI invocation of pty-run.sh exits 0" 0 "$rc"
wf_assert_contains "Direct CLI invocation sets TTY and passes input" "$cli_out" "CLI_TTY=1"
wf_assert_contains "Direct CLI invocation reads answer" "$cli_out" "CLI_VAL=cli_ok"

# 11. Cleanup removes isolated sandbox directory safely
pty_cleanup_home
rc=0
[ ! -e "$sandbox_dir" ] || rc=1
wf_assert_rc "pty_cleanup_home removes sandbox directory cleanly" 0 "$rc"

# Also clean parent empty test-pty-helper dir under .scratch if empty
rmdir "${REPO_ROOT}/.scratch/test-pty-helper" 2>/dev/null || true
rmdir "${REPO_ROOT}/.scratch" 2>/dev/null || true
cd "$old_pwd"

wf_test_summary 33
