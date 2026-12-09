#!/usr/bin/env bash
# 以 v0.8 草案 4.5–4.9（含 v0.9.2 擴充之 S22–S24）指令區塊模擬正常流程與異常情境。
# 用法：bash sim-v0.6.sh   （在暫存目錄建立 repo，結束後刪除）
#
# 與文件的差異（其餘指令照抄，佔位符代入實值）：
#   - 4.5 的 `git commit` 會開編輯器，這裡改成 `-m` 加 `--trailer`（S23、S24 亦實測 `-F <訊息檔>` 與 `git interpret-trailers --parse`）。
#   - `<驗證指令>` 以變數 TESTCMD 代入（預設 true；異常情境改成失敗或改動檔案的指令）。
#   - 4.7 步驟 1 的衝突解決（人工操作）與 MR 流程不在模擬範圍。
#   - S15–S21 以另一份 clone 推送合併結果，模擬平台（GitHub／GitLab）執行的 MR 合併，並以 remote 頂端代入平台讀回的 PLATFORM_SHA；
#     平台 API／CLI 呼叫（合併前讀回、SHA 條件式合併、合併後讀回 merged）不在模擬範圍。
#   - S11、S12 以包住 git 的函式，在刪除指令執行前插入另一個人的操作，模擬時間差；區塊本身不變。
# 停止規則：與文件相同，只靠 `&&` 串接與 shell 變數；腳本沒有額外的 return。
set -u
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
PASS=0; FAIL=0; EXPECTED=90

ok()   { echo "  PASS: $1"; PASS=$((PASS+1)); }
bad()  { echo "  FAIL: $1"; FAIL=$((FAIL+1)); }
die()  { echo "SETUP FAIL: $*"; exit 2; }
run()  { "$@" >/dev/null 2>&1 || die "$*"; }
assert()      { if eval "$2" >/dev/null 2>&1; then ok "$1"; else bad "$1"; fi; }
expect_fail() { if eval "$2" >/dev/null 2>&1; then bad "$1（不應成功）"; else ok "$1"; fi; }
cdx() { cd "$1" || die "cd $1"; }

setup() {
  cd / && rm -rf "${W:?}"/* && cdx "$W"
  run git init -q -b main --bare remote.git
  run git clone -q "$W/remote.git" "$W/int"; cdx "$W/int"
  run git config user.email t@t; run git config user.name t
  run git switch -qc main; echo base > app.txt; run git add app.txt; run git commit -qm init; run git push -q -u origin main
  run git switch -qc feat/T; echo contract > contract.txt; run git add contract.txt; run git commit -qm contract
  run git tag T-base-v1; run git push -q -u origin feat/T T-base-v1
  run git worktree add -q -b feat/T-p1-x "$W/wt-p1" T-base-v1
  cdx "$W/wt-p1"; echo p1 > p1.txt; run git add p1.txt; run git commit -qm "feat: p1" --trailer "Phase: T-p1"; run git push -q -u origin feat/T-p1-x
  run git clone -q "$W/remote.git" "$W/mainwt"; cdx "$W/mainwt"; run git config user.email t@t; run git config user.name t
  run git clone -q "$W/remote.git" "$W/other"; cdx "$W/other"; run git config user.email t@t; run git config user.name t
  cdx "$W/int"; TESTCMD=true
}
other_push() {  # 另一個人在 $1 分支推一個新 commit
  ( cdx "$W/other"; run git fetch -q origin; run git switch -q -C "$1" "origin/$1"
    echo "$2" >> "other-$2.txt"; run git add .; run git commit -qm "$2"; run git push -q origin "$1" )
}

# ---- 文件區塊（照抄）----
doc45() {
  unset MERGED_SHA
  git fetch origin
  REVIEWED=$1
  STAGE=origin/feat/T-p1-x
  git log --reverse origin/feat/T.."$REVIEWED" >/dev/null
  test "$(git rev-parse "$STAGE")" = "$REVIEWED" \
    && test -z "$(git status --porcelain)" \
    && git merge --squash "$REVIEWED" \
    && git commit -m "feat(T-p1): p1" -m "合併前驗證：r1 通過" --trailer "Phase: T-p1" --trailer "Reviewed-SHA: $REVIEWED" \
    && MERGED_SHA=$(git rev-parse HEAD)
}
doc46_1() {
  unset VERIFY_SHA
  test -n "${MERGED_SHA:-}" \
    && test "$(git rev-parse HEAD)" = "$MERGED_SHA" \
    && test -z "$(git status --porcelain)" \
    && VERIFY_SHA=$(git rev-parse HEAD) \
    && echo "OK：受測版本 $VERIFY_SHA"
}
doc46_2() {
  test -n "${VERIFY_SHA:-}" \
    && eval "$TESTCMD" \
    && test "$(git rev-parse HEAD)" = "$VERIFY_SHA" \
    && git diff --quiet HEAD \
    && git commit --only --allow-empty \
         -m "chore(verify): T-p1 整合驗證通過" \
         -m "驗證結果：ok" \
         --trailer "Validated-SHA: $VERIFY_SHA" \
         --trailer "Refs: PI-1" \
         --trailer "Phase: T-p1" \
    && test "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse "$VERIFY_SHA^{tree}")" \
    && git push origin feat/T
}
doc47_1a() {
  unset MAIN_BASE VERIFY_SHA
  git fetch origin \
    && test -z "$(git status --porcelain)" \
    && MAIN_BASE=$(git rev-parse origin/main) \
    && git merge --no-edit "$MAIN_BASE" \
    && test -z "$(git status --porcelain)" \
    && VERIFY_SHA=$(git rev-parse HEAD) \
    && echo "OK：受測版本 ${VERIFY_SHA}，main 基準 $MAIN_BASE"
}
doc47_1b() {
  test -n "${VERIFY_SHA:-}" && test -n "${MAIN_BASE:-}" \
    && eval "$TESTCMD" \
    && test "$(git rev-parse HEAD)" = "$VERIFY_SHA" \
    && git diff --quiet HEAD \
    && git commit --only --allow-empty \
         -m "chore(verify): T 合併回 main 前整合驗證通過" \
         -m "驗證結果：ok" \
         --trailer "Validated-SHA: $VERIFY_SHA" \
         --trailer "Main-Base: $MAIN_BASE" \
         --trailer "Refs: PI-1" \
    && test "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse "$VERIFY_SHA^{tree}")" \
    && git push origin feat/T
}
doc47_2() {
  unset FINAL MAIN_BASE
  git fetch origin \
    && F=$(git rev-parse origin/feat/T) \
    && B=$(git log -1 --format='%(trailers:key=Main-Base,valueonly)' "$F") \
    && test -n "$B" \
    && test "$(git rev-parse origin/main)" = "$B" \
    && FINAL=$F && MAIN_BASE=$B \
    && echo "OK：整合分支頂端是 4.7 驗證紀錄，遠端 main 仍是驗證時的版本"
}
doc47_3() {
  test -n "${FINAL:-}" && test -n "${MAIN_BASE:-}" \
    && git switch main \
    && test -z "$(git status --porcelain)" \
    && git merge --ff-only "$MAIN_BASE" \
    && test "$(git rev-parse main)" = "$MAIN_BASE" \
    && test "$(git rev-parse origin/main)" = "$MAIN_BASE" \
    && git merge --no-ff -m "Merge branch 'feat/T'" "$FINAL" \
    && git push origin main
}
doc48() {
  unset REVIEWED
  P='^Phase: T-p1$'
  STAGE=feat/T-p1-x
  git fetch origin \
    && R_SQ=$(git log -1 --all-match --grep="$P" --grep='^Reviewed-SHA:' --format=%H origin/feat/T) \
    && S_SQ=$(git log -1 --all-match --grep="$P" --grep='^Skip-Reviewed-SHA:' --format=%H origin/feat/T) \
    && { { test -n "$R_SQ" && test -z "$S_SQ" \
           && test "$(git log -1 --format='%(trailers:key=Phase,valueonly)' "$R_SQ")" = 'T-p1' \
           && test -z "$(git log -1 --format='%(trailers:key=Skip-Review,valueonly)' "$R_SQ")" \
           && REVIEWED=$(git log -1 --format='%(trailers:key=Reviewed-SHA,valueonly)' "$R_SQ"); } \
      || { test -n "$S_SQ" && test -z "$R_SQ" \
           && test "$(git log -1 --format='%(trailers:key=Phase,valueonly)' "$S_SQ")" = 'T-p1' \
           && test -n "$(git log -1 --format='%(trailers:key=Skip-Review,valueonly)' "$S_SQ")" \
           && REVIEWED=$(git log -1 --format='%(trailers:key=Skip-Reviewed-SHA,valueonly)' "$S_SQ"); }; } \
    && test -n "$REVIEWED" \
    && test -n "$(git log -1 --all-match --grep="$P" --grep='^Validated-SHA:' --format=%H origin/feat/T)" \
    && test "$(git rev-parse "origin/$STAGE")" = "$REVIEWED" \
    && { ! git show-ref --verify --quiet "refs/heads/$STAGE" \
         || test "$(git rev-parse "$STAGE")" = "$REVIEWED"; } \
    && git push --force-with-lease="refs/heads/$STAGE:$REVIEWED" origin --delete "$STAGE" \
    && { ! git show-ref --verify --quiet "refs/heads/$STAGE" \
         || { { test ! -d "$W/wt-p1" || git worktree remove "$W/wt-p1"; } \
              && git update-ref -d "refs/heads/$STAGE" "$REVIEWED"; }; }
}
doc_msg_check() {
  MSG_FILE=$1
  EXPECT_SHA=$2
  test -n "$EXPECT_SHA" \
    && T=$(git interpret-trailers --parse "$MSG_FILE") \
    && test "$(printf '%s\n' "$T" | grep '^Phase:')" = 'Phase: T-p1' \
    && test "$(printf '%s\n' "$T" | grep '^Reviewed-SHA:')" = "Reviewed-SHA: $EXPECT_SHA" \
    && ! printf '%s\n' "$T" | grep -q '^Skip-Review:' \
    && ! printf '%s\n' "$T" | grep -q '^Skip-Reviewed-SHA:' \
    && test "$(printf '%s\n' "$T" | grep '^Refs:')" = 'Refs: PI-1'
}
doc_msg_check_skip() {
  MSG_FILE=$1
  EXPECT_SHA=$2
  test -n "$EXPECT_SHA" \
    && T=$(git interpret-trailers --parse "$MSG_FILE") \
    && test "$(printf '%s\n' "$T" | grep '^Phase:')" = 'Phase: T-p1' \
    && ! printf '%s\n' "$T" | grep -q '^Reviewed-SHA:' \
    && test "$(printf '%s\n' "$T" | grep -c '^Skip-Review:')" -eq 1 \
    && printf '%s\n' "$T" | grep -q '^Skip-Review: T-p1 [^[:space:]]' \
    && test "$(printf '%s\n' "$T" | grep '^Skip-Reviewed-SHA:')" = "Skip-Reviewed-SHA: $EXPECT_SHA" \
    && test "$(printf '%s\n' "$T" | grep '^Refs:')" = 'Refs: PI-1'
}
doc45_skip() {
  unset MERGED_SHA
  git fetch origin
  SKIP_REVIEWED=$1
  MSG_FILE=$2
  STAGE=origin/feat/T-p1-x
  test -n "${SKIP_REVIEWED:-}" \
    && test "$(git rev-parse "$STAGE")" = "$SKIP_REVIEWED" \
    && test -z "$(git status --porcelain)" \
    && git merge --squash "$SKIP_REVIEWED" \
    && git commit -F "$MSG_FILE" \
    && rm -f "$MSG_FILE" \
    && MERGED_SHA=$(git rev-parse HEAD)
}
doc49_sync() {
  unset MERGED_SHA
  test -n "${PLATFORM_SHA:-}" \
    && git fetch origin \
    && test "$(git rev-parse origin/feat/T)" = "$PLATFORM_SHA" \
    && test "$(git ls-remote origin refs/heads/feat/T-p1-x | cut -f1)" = "$REVIEWED" \
    && test -z "$(git status --porcelain)" \
    && git merge --ff-only origin/feat/T \
    && test "$(git rev-parse HEAD)" = "$PLATFORM_SHA" \
    && test "$(git log -1 --all-match --grep='^Phase: T-p1$' --grep='^Reviewed-SHA:' \
         --format='%(trailers:key=Reviewed-SHA,valueonly)' HEAD)" = "$REVIEWED" \
    && MERGED_SHA=$PLATFORM_SHA \
    && echo "OK：整合分支 $MERGED_SHA 已包含受審版本 $REVIEWED"
}
doc49_main() {
  test -n "${PLATFORM_SHA:-}" && test -n "${FINAL:-}" && test -n "${MAIN_BASE:-}" \
    && git fetch origin \
    && test "$(git rev-parse origin/main)" = "$PLATFORM_SHA" \
    && test "$(git rev-parse "$PLATFORM_SHA^1")" = "$MAIN_BASE" \
    && test "$(git rev-parse "$PLATFORM_SHA^2")" = "$FINAL" \
    && echo "OK：main 的合併來源是 4.7 驗證紀錄"
}
q() { "$@" >/dev/null 2>&1; }
remote_sha() { git ls-remote "$W/remote.git" "refs/heads/$1" | cut -f1; }
integrate_p1() {  # 正常完成 4.5 與 4.6，供後續情境使用
  H1=$(git rev-parse origin/feat/T-p1-x); q doc45 "$H1" || die "doc45"; q doc46_1 || die "doc46_1"; q doc46_2 || die "doc46_2"
}

platform_squash() {  # 以另一份 clone 模擬平台的 squash 合併；$1=github|gitlab|github-default
  ( cdx "$W/other"; run git fetch -q origin; run git switch -q -C feat/T origin/feat/T
    run git merge -q --squash origin/feat/T-p1-x
    if [ "$1" = github-default ]; then run git commit -qm "p1 (#1)"
    else run git commit -qm "feat(T-p1): p1" -m "合併前驗證：r1 通過" --trailer "Phase: T-p1" --trailer "Reviewed-SHA: $H1"; fi
    if [ "$1" = gitlab ]; then SQC=$(git rev-parse HEAD); run git reset -q --hard origin/feat/T
      run git merge -q --no-ff -m "Merge branch 'feat/T-p1-x' into 'feat/T'" "$SQC"; fi
    run git push -q origin feat/T )
}
platform_main() {  # 以另一份 clone 模擬平台把 FINAL 合併進 main；$1=merge|squash
  ( cdx "$W/other"; run git fetch -q origin; run git switch -q -C main origin/main
    if [ "$1" = squash ]; then run git merge -q --squash "$FINAL"; run git commit -qm "squash feat/T"
    else run git merge -q --no-ff -m "Merge branch 'feat/T' into 'main'" "$FINAL"; fi
    run git push -q origin main )
}

# ---- 情境 ----
echo "S1 正常流程"
setup; H1=$(git rev-parse origin/feat/T-p1-x); B=$(git rev-parse HEAD)
assert "4.5 squash 成功" 'q doc45 "$H1"'
assert "4.5 squash commit 記錄 Reviewed-SHA" 'test "$(git log -1 --format="%(trailers:key=Reviewed-SHA,valueonly)")" = "$H1"'
assert "4.5 squash commit 的父節點是原整合分支" 'test "$(git rev-parse HEAD~1)" = "$B"'
SQ=$(git rev-parse HEAD)
assert "4.6 步驟 1 設定受測版本" 'q doc46_1 && test "$VERIFY_SHA" = "$SQ"'
assert "4.6 步驟 2 成功" 'q doc46_2'
assert "4.6 Validated-SHA 指向 squash commit" 'test "$(git log -1 --format="%(trailers:key=Validated-SHA,valueonly)")" = "$SQ"'
assert "4.6 驗證 commit 沒有變更" 'test "$(git rev-parse "HEAD^{tree}")" = "$(git rev-parse "$SQ^{tree}")"'
assert "4.6 已推送" 'test "$(remote_sha feat/T)" = "$(git rev-parse HEAD)"'
assert "4.8 清理成功" 'q doc48'
assert "4.8 遠端階段分支已刪除" 'test -z "$(remote_sha feat/T-p1-x)"'
assert "4.8 worktree 已移除" 'test ! -d "$W/wt-p1"'
assert "4.8 本機階段分支已刪除" '! git rev-parse -q --verify refs/heads/feat/T-p1-x'
other_push main hotfix
assert "4.7 步驟 1a 成功" 'q doc47_1a'
assert "4.7 步驟 1b 成功" 'q doc47_1b'
assert "4.7 Main-Base 等於併入的 main" 'test "$(git log -1 --format="%(trailers:key=Main-Base,valueonly)")" = "$(remote_sha main)"'
cdx "$W/mainwt"
assert "4.7 步驟 2 核對通過" 'q doc47_2'
assert "4.7 步驟 3 合併並推送" 'q doc47_3'
assert "main 的合併來源是 4.7 驗證紀錄 commit" 'test "$(git rev-parse "origin/main^2")" = "$FINAL"'

echo "S2 審查後又推送 H2，4.5 應擋下"
setup; H1=$(git rev-parse origin/feat/T-p1-x); B=$(git rev-parse HEAD); other_push feat/T-p1-x h2
expect_fail "4.5 不執行 squash" 'doc45 "$H1"'
assert "整合分支未變且乾淨" 'test "$(git rev-parse HEAD)" = "$B" && test -z "$(git status --porcelain)"'

echo "S3 squash 衝突"
setup; echo conflict > p1.txt; run git add p1.txt; run git commit -qm int-p1; run git push -q origin feat/T
H1=$(git rev-parse origin/feat/T-p1-x); B=$(git rev-parse HEAD)
expect_fail "4.5 squash 失敗" 'doc45 "$H1"'
assert "確實是合併衝突（p1.txt 未合併）" 'git diff --name-only --diff-filter=U | grep -qx p1.txt'
expect_fail "git merge --abort 無效" 'git merge --abort'
assert "git reset --merge 還原乾淨" 'git reset --merge && test -z "$(git status --porcelain)" && test "$(git rev-parse HEAD)" = "$B"'

echo "S4 驗證期間產生暫存變更"
setup; H1=$(git rev-parse origin/feat/T-p1-x); q doc45 "$H1" || die doc45; B=$(git rev-parse HEAD); R=$(remote_sha feat/T)
q doc46_1 || die doc46_1; TESTCMD='echo stray > stray.txt && git add stray.txt'
expect_fail "4.6 步驟 2 不建立紀錄" 'doc46_2'
assert "HEAD 與遠端都未變" 'test "$(git rev-parse HEAD)" = "$B" && test "$(remote_sha feat/T)" = "$R"'

echo "S5 驗證指令失敗"
setup; H1=$(git rev-parse origin/feat/T-p1-x); q doc45 "$H1" || die doc45; B=$(git rev-parse HEAD); R=$(remote_sha feat/T)
q doc46_1 || die doc46_1; TESTCMD=false
expect_fail "4.6 步驟 2 不建立紀錄" 'doc46_2'
assert "HEAD 與遠端都未變、工作目錄乾淨" 'test "$(git rev-parse HEAD)" = "$B" && test "$(remote_sha feat/T)" = "$R" && test -z "$(git status --porcelain)"'
setup; integrate_p1; TESTCMD=false
expect_fail "4.7 步驟 1a 後驗證失敗，1b 不建立紀錄" 'q doc47_1a && doc47_1b'
assert "沒有 Main-Base 紀錄被推送" 'test -z "$(git log -1 --format="%(trailers:key=Main-Base,valueonly)" origin/feat/T)"'

echo "S6 步驟 1 時工作目錄不乾淨"
setup; H1=$(git rev-parse origin/feat/T-p1-x); q doc45 "$H1" || die doc45; B=$(git rev-parse HEAD)
echo junk > junk.txt
expect_fail "4.6 步驟 1 不設定受測版本" 'doc46_1'
expect_fail "4.6 步驟 2 不建立紀錄" 'doc46_2'
assert "HEAD 未變" 'test "$(git rev-parse HEAD)" = "$B"'

echo "S7 本機 main 有額外 commit"
setup; integrate_p1; q doc47_1a || die 1a; q doc47_1b || die 1b
cdx "$W/mainwt"; echo local > local.txt; run git add local.txt; run git commit -qm D; M=$(git rev-parse main)
assert "步驟 2 核對通過（遠端未變）" 'q doc47_2'
expect_fail "步驟 3 不合併" 'doc47_3'
assert "本機與遠端 main 都未變" 'test "$(git rev-parse main)" = "$M" && test "$(remote_sha main)" = "$MAIN_BASE"'

echo "S8 驗證後遠端 main 更新"
setup; integrate_p1; q doc47_1a || die 1a; q doc47_1b || die 1b
other_push main late; cdx "$W/mainwt"; M=$(git rev-parse main)
expect_fail "步驟 2 核對不通過" 'doc47_2'
assert "步驟 2 未設定 FINAL / MAIN_BASE" 'test -z "${FINAL:-}" && test -z "${MAIN_BASE:-}"'
expect_fail "步驟 3 不合併" 'doc47_3'
assert "本機 main 未變" 'test "$(git rev-parse main)" = "$M"'

echo "S9 核對後、合併前遠端 main 更新（push 被拒絕）"
setup; integrate_p1; q doc47_1a || die 1a; q doc47_1b || die 1b
cdx "$W/mainwt"; q doc47_2 || die 2; other_push main race; cdx "$W/mainwt"
expect_fail "步驟 3 push 被拒絕" 'doc47_3'
assert "ORIG_HEAD 撤回本機合併" 'git reset -q --hard ORIG_HEAD && test "$(git rev-parse main)" = "$MAIN_BASE"'

echo "S10 清理前已推送 H2"
setup; integrate_p1; other_push feat/T-p1-x h2; H2=$(remote_sha feat/T-p1-x)
expect_fail "4.8 不清理" 'doc48'
assert "遠端分支仍為 H2、worktree 與本機分支仍在" 'test "$(remote_sha feat/T-p1-x)" = "$H2" && test -d "$W/wt-p1" && git rev-parse -q --verify refs/heads/feat/T-p1-x'

echo "S11 核對通過後、刪除前才推送 H2（時間差）"
setup; integrate_p1
git() {  # 在 lease 刪除前插入另一個人的推送
  if [ "${1:-}" = push ] && [[ "${2:-}" == --force-with-lease=* ]]; then other_push feat/T-p1-x race >/dev/null 2>&1; cdx "$W/int"; fi
  command git "$@"
}
expect_fail "4.8 遠端刪除被拒絕" 'doc48'
unset -f git; H2=$(remote_sha feat/T-p1-x)
assert "遠端分支仍在且不是 H1" 'test -n "$H2" && test "$H2" != "$H1"'
assert "worktree 與本機分支仍在" 'test -d "$W/wt-p1" && git rev-parse -q --verify refs/heads/feat/T-p1-x'

echo "S12 遠端刪除後、本機刪除前本機分支被移動"
setup; integrate_p1
git() {  # 在本機條件式刪除前移動本機分支
  if [ "${1:-}" = update-ref ]; then command git branch -f feat/T-p1-x T-base-v1 >/dev/null 2>&1; fi
  command git "$@"
}
expect_fail "4.8 本機刪除被拒絕" 'doc48'
unset -f git
assert "本機分支仍在（指向被移動後的位置）" 'test "$(git rev-parse refs/heads/feat/T-p1-x)" = "$(git rev-parse T-base-v1)"'

echo "S13 在沒有本機階段分支的另一份 clone 清理"
setup; integrate_p1; cdx "$W/other"; run git fetch -q origin
assert "4.8 清理成功" 'q doc48'
assert "4.8 遠端階段分支已刪除" 'test -z "$(remote_sha feat/T-p1-x)"'

echo "S14 只做 4.5、沒有 4.6 驗證紀錄"
setup; H1=$(git rev-parse origin/feat/T-p1-x); q doc45 "$H1" || die doc45; run git push -q origin feat/T
expect_fail "4.8 不清理" 'doc48'
assert "遠端分支、worktree 與本機分支都仍在" 'test "$(remote_sha feat/T-p1-x)" = "$H1" && test -d "$W/wt-p1" && git rev-parse -q --verify refs/heads/feat/T-p1-x'

echo "S15 GitHub 式 squash（只有一個 squash commit）後同步、驗證、清理"
setup; H1=$(git rev-parse origin/feat/T-p1-x); platform_squash github; REVIEWED=$H1; PLATFORM_SHA=$(remote_sha feat/T)
assert "4.9 同步與核對通過" 'q doc49_sync'
assert "4.6 驗證紀錄建立並推送" 'q doc46_1 && q doc46_2'
assert "4.8 清理成功" 'q doc48 && test -z "$(remote_sha feat/T-p1-x)"'

echo "S16 GitLab 式 squash（squash commit 加 merge commit）後同步、驗證、清理"
setup; H1=$(git rev-parse origin/feat/T-p1-x); platform_squash gitlab; REVIEWED=$H1; PLATFORM_SHA=$(remote_sha feat/T)
assert "整合分支頂端是 merge commit" 'git fetch -q origin && test -n "$(git rev-parse -q --verify origin/feat/T^2)"'
assert "4.9 同步與核對通過" 'q doc49_sync'
assert "4.6 與 4.8 成功" 'q doc46_1 && q doc46_2 && q doc48 && test -z "$(remote_sha feat/T-p1-x)"'

echo "S17 平台用預設 squash 訊息（沒有 trailer）"
setup; H1=$(git rev-parse origin/feat/T-p1-x); platform_squash github-default; REVIEWED=$H1; PLATFORM_SHA=$(remote_sha feat/T)
expect_fail "4.9 核對不通過" 'doc49_sync'
R=$(remote_sha feat/T)
expect_fail "接著執行 4.6 也不建立紀錄" 'doc46_1 && doc46_2'
assert "遠端整合分支未變、本機沒有驗證紀錄" 'test "$(remote_sha feat/T)" = "$R" && test -z "$(git log -1 --format="%(trailers:key=Validated-SHA,valueonly)" HEAD)"'

echo "S18 平台合併時刪除了來源分支"
setup; H1=$(git rev-parse origin/feat/T-p1-x); platform_squash github; REVIEWED=$H1; PLATFORM_SHA=$(remote_sha feat/T)
run git push -q origin --delete feat/T-p1-x
expect_fail "4.9 核對不通過" 'doc49_sync'
expect_fail "4.6 不建立紀錄" 'doc46_1 && doc46_2'

echo "S19 平台尚未合併（排隊中，讀不到 PLATFORM_SHA）"
setup; H1=$(git rev-parse origin/feat/T-p1-x); REVIEWED=$H1; PLATFORM_SHA=
expect_fail "4.9 核對不通過" 'doc49_sync'
expect_fail "4.6 不建立紀錄" 'doc46_1 && doc46_2'

echo "S20 平台以 merge commit 合併回 main"
setup; integrate_p1; q doc47_1a || die 1a; q doc47_1b || die 1b
cdx "$W/mainwt"; q doc47_2 || die 2; platform_main merge; PLATFORM_SHA=$(remote_sha main)
assert "4.7 合併結果核對通過" 'q doc49_main'

echo "S21 平台誤用 squash 合併回 main"
setup; integrate_p1; q doc47_1a || die 1a; q doc47_1b || die 1b
cdx "$W/mainwt"; q doc47_2 || die 2; platform_main squash; PLATFORM_SHA=$(remote_sha main)
expect_fail "4.7 合併結果核對不通過" 'doc49_main'

echo "S22 P0-1：驗證失敗或未追蹤檔干擾時，不得建立 chore(verify) commit（git stash -u 不可省 -u）"
setup; H1=$(git rev-parse origin/feat/T-p1-x); q doc45 "$H1" || die doc45
SQ=$(git rev-parse HEAD); R=$(remote_sha feat/T)
echo mod >> app.txt; echo stray > stray-untracked.txt
run git stash
expect_fail "未追蹤檔殘留（git stash 省 -u）時 4.6 步驟 1 擋下" 'doc46_1'
expect_fail "未追蹤檔干擾時 4.6 步驟 2 不建立 chore(verify)" 'doc46_2'
assert "HEAD 與遠端未變且無 Validated-SHA" 'test "$(git rev-parse HEAD)" = "$SQ" && test "$(remote_sha feat/T)" = "$R" && test -z "$(git log -1 --format="%(trailers:key=Validated-SHA,valueonly)" HEAD)"'
run git stash -u
assert "git stash -u 清除未追蹤檔後 4.6 步驟 1 通過" 'q doc46_1'
TESTCMD='echo gen > untracked-fail.tmp && false'
expect_fail "驗證失敗時 4.6 步驟 2 不建立 chore(verify)" 'doc46_2'
assert "驗證失敗後 HEAD 與遠端仍未變且無 chore(verify)" 'test "$(git rev-parse HEAD)" = "$SQ" && test "$(remote_sha feat/T)" = "$R" && test -z "$(git log -1 --format="%(trailers:key=Validated-SHA,valueonly)" HEAD)"'

echo "S23 契約變更 1 正向：合法 Skip-Review + Skip-Reviewed-SHA 通過 interpret-trailers 與 4.5／4.6／4.8"
setup; H1=$(git rev-parse origin/feat/T-p1-x)
MSG_OK="$(git rev-parse --git-dir)/wf-commit-msg-ok.txt"
cat > "$MSG_OK" <<EOF
feat(T-p1): docs update

目的：純文件更新
關鍵決策：符合 4.4 白名單免審並已留痕 skip-p1.md
合併前驗證：Skip-Review 白名單；機械檢查通過

Refs: PI-1
Phase: T-p1
Skip-Review: T-p1 pure-docs
Skip-Reviewed-SHA: $H1
EOF
assert "合法 Skip-Review 訊息檔通過 git interpret-trailers --parse" 'doc_msg_check_skip "$MSG_OK" "$H1"'
assert "4.5 Skip-Review squash 成功並設定 MERGED_SHA" 'q doc45_skip "$H1" "$MSG_OK" && test -n "${MERGED_SHA:-}"'
assert "4.5 squash commit 具 Skip-Review 與 Skip-Reviewed-SHA 且無 Reviewed-SHA" 'test "$(git log -1 --format="%(trailers:key=Skip-Reviewed-SHA,valueonly)")" = "$H1" && test -n "$(git log -1 --format="%(trailers:key=Skip-Review,valueonly)")" && test -z "$(git log -1 --format="%(trailers:key=Reviewed-SHA,valueonly)")"'
assert "4.6 整合驗證通過並建立 chore(verify)" 'q doc46_1 && q doc46_2'
assert "4.8 依 Skip-Reviewed-SHA 清理成功並移除階段分支與 worktree" 'q doc48 && test -z "$(remote_sha feat/T-p1-x)" && test ! -d "$W/wt-p1" && ! git rev-parse -q --verify refs/heads/feat/T-p1-x'

echo "S24 契約變更 1 負向：空行拆斷 Skip-Review 或企圖偽造 Reviewed-SHA 時被擋下"
setup; H1=$(git rev-parse origin/feat/T-p1-x)
MSG_BROKEN="$(git rev-parse --git-dir)/wf-commit-msg-broken.txt"
cat > "$MSG_BROKEN" <<EOF
feat(T-p1): broken trailer

目的：測試空行拆斷

Refs: PI-1
Phase: T-p1

Skip-Review: T-p1 pure-docs
Skip-Reviewed-SHA: $H1
EOF
MSG_SPLIT="$(git rev-parse --git-dir)/wf-commit-msg-split.txt"
cat > "$MSG_SPLIT" <<EOF
feat(T-p1): split skip trailer

目的：測試空行拆斷 Skip-Review

Refs: PI-1
Phase: T-p1
Skip-Review: T-p1 pure-docs

Skip-Reviewed-SHA: $H1
EOF
MSG_FORGE="$(git rev-parse --git-dir)/wf-commit-msg-forge.txt"
cat > "$MSG_FORGE" <<EOF
feat(T-p1): forged reviewed sha

目的：測試偽造 Reviewed-SHA

Refs: PI-1
Phase: T-p1
Reviewed-SHA: $H1
Skip-Review: T-p1 pure-docs
Skip-Reviewed-SHA: $H1
EOF
MSG_REG_OK="$(git rev-parse --git-dir)/wf-commit-msg-reg-ok.txt"
cat > "$MSG_REG_OK" <<EOF
feat(T-p1): regular reviewed commit

目的：測試合法一般審查訊息檔
關鍵決策：依 4.4 完成審查
合併前驗證：r1 通過

Refs: PI-1
Phase: T-p1
Reviewed-SHA: $H1
EOF
MSG_DUP_SKIP="$(git rev-parse --git-dir)/wf-commit-msg-dup-skip.txt"
cat > "$MSG_DUP_SKIP" <<EOF
feat(T-p1): duplicate skip-review

目的：測試重複矛盾的 Skip-Review
關鍵決策：應被唯一性核對拒絕
合併前驗證：無

Refs: PI-1
Phase: T-p1
Skip-Review: T-p1 pure-docs
Skip-Review: T-p2 contradicting
Skip-Reviewed-SHA: $H1
EOF
MSG_OTHER_PHASE_SKIP="$(git rev-parse --git-dir)/wf-commit-msg-other-phase-skip.txt"
cat > "$MSG_OTHER_PHASE_SKIP" <<EOF
feat(T-p1): wrong phase skip-review

目的：測試指向他階段的 Skip-Review
關鍵決策：應被階段前綴核對拒絕
合併前驗證：無

Refs: PI-1
Phase: T-p1
Skip-Review: T-p2 pure-docs
Skip-Reviewed-SHA: $H1
EOF
MSG_EMPTY_SKIP="$(git rev-parse --git-dir)/wf-commit-msg-empty-skip.txt"
cat > "$MSG_EMPTY_SKIP" <<EOF
feat(T-p1): empty reason skip-review

目的：測試缺少免審理由的 Skip-Review
關鍵決策：應被非空理由核對拒絕
合併前驗證：無

Refs: PI-1
Phase: T-p1
Skip-Review: T-p1
Skip-Reviewed-SHA: $H1
EOF
assert "合法一般審查訊息檔通過 commit 前 interpret-trailers 核對" 'doc_msg_check "$MSG_REG_OK" "$H1"'
expect_fail "一般審查路徑夾帶 Skip-Review 與 Skip-Reviewed-SHA 時核對擋下" 'doc_msg_check "$MSG_FORGE" "$H1"'
expect_fail "空行拆斷 Phase 與 Skip-Review 時 interpret-trailers 核對擋下" 'doc_msg_check_skip "$MSG_BROKEN" "$H1"'
expect_fail "空行拆斷 Skip-Review 與 Skip-Reviewed-SHA 時核對擋下" 'doc_msg_check_skip "$MSG_SPLIT" "$H1"'
expect_fail "Skip-Review 夾帶偽造 Reviewed-SHA 時核對擋下" 'doc_msg_check_skip "$MSG_FORGE" "$H1"'
expect_fail "免審路徑含兩行互相矛盾（含他階段）Skip-Review 時核對擋下" 'doc_msg_check_skip "$MSG_DUP_SKIP" "$H1"'
expect_fail "免審路徑僅有他階段 Skip-Review 時核對擋下" 'doc_msg_check_skip "$MSG_OTHER_PHASE_SKIP" "$H1"'
expect_fail "免審路徑 Skip-Review 理由為空時核對擋下" 'doc_msg_check_skip "$MSG_EMPTY_SKIP" "$H1"'
other_push feat/T-p1-x h2
expect_fail "偽造／過期 Reviewed-SHA（與遠端頂端不符）時 4.5 擋下" 'doc45 "$H1"'
setup; H1=$(git rev-parse origin/feat/T-p1-x)
MSG_SPLIT2="$(git rev-parse --git-dir)/wf-commit-msg-split2.txt"
cat > "$MSG_SPLIT2" <<EOF
feat(T-p1): malformed skip commit

目的：測試 4.8 對拆斷 trailer 的拒絕

Refs: PI-1
Phase: T-p1
Skip-Review: T-p1 pure-docs

Skip-Reviewed-SHA: $H1
EOF
q doc45_skip "$H1" "$MSG_SPLIT2" || die doc45_skip_malformed
q doc46_1 || die doc46_1_malformed
q doc46_2 || die doc46_2_malformed
expect_fail "整合分支缺少完整連續 Skip-Review trailer 時 4.8 拒絕清理" 'doc48'
assert "4.8 擋下後遠端階段分支、worktree 與本機分支仍保留" 'test "$(remote_sha feat/T-p1-x)" = "$H1" && test -d "$W/wt-p1" && git rev-parse -q --verify refs/heads/feat/T-p1-x'

# M, H2, SQ, R 只在單引號 assert 字串內透過 eval 參照，顯式引用避免 SC2034 誤報
: "${M:-}" "${H2:-}" "${SQ:-}" "${R:-}"

echo
TOTAL=$((PASS+FAIL))
echo "結果：$PASS 過 $FAIL 敗，共 $TOTAL 項（預期 $EXPECTED 項）"
test "$FAIL" -eq 0 && test "$TOTAL" -eq "$EXPECTED"
