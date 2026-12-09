#!/usr/bin/env bash
# 以 v0.5 草案 4.5–4.8 的指令（佔位符代入實值）模擬正常流程與異常情境。
# 用法：bash sim-v0.5.sh   （在暫存目錄建立 repo，結束後刪除）
set -u
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
pass=0; fail=0
ok()  { echo "  PASS: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }
q() { "$@" >/dev/null 2>&1; }

setup() {
  rm -rf "${W:?}"/*; cd "$W" || exit 1
  git init -q -b main --bare remote.git
  git clone -q remote.git int 2>/dev/null; cd int || exit 1
  git config user.email t@t; git config user.name t
  git switch -qc main; echo base > app.txt; git add app.txt; git commit -qm init; git push -q -u origin main
  git switch -qc feat/T; echo contract > contract.txt; git add contract.txt; git commit -qm contract
  git tag T-base-v1; git push -q -u origin feat/T T-base-v1
  git worktree add -q -b feat/T-p1-x ../wt-p1 T-base-v1
  ( cd ../wt-p1 || exit 1; echo p1 > p1.txt; git add p1.txt; git commit -qm "feat: p1" --trailer "Phase: T-p1"; git push -q -u origin feat/T-p1-x )
  git clone -q "$W/remote.git" "$W/mainwt" 2>/dev/null
  ( cd "$W/mainwt" || exit 1; git config user.email t@t; git config user.name t )
}

do45() {  # $1 = REVIEWED；回傳 4.5 步驟 2 串接的結果
  git fetch -q origin
  REVIEWED=$1; STAGE=origin/feat/T-p1-x
  test "$(git rev-parse "$STAGE")" = "$REVIEWED" \
    && test -z "$(git status --porcelain)" \
    && q git merge --squash "$REVIEWED" \
    && git commit -qm "feat(T-p1): p1" -m "合併前驗證：r1 通過" \
         --trailer "Phase: T-p1" --trailer "Reviewed-SHA: $REVIEWED"
}

do46() {  # 4.6 步驟 1–3（步驟 2 的測試以 $1 指令代替）
  VERIFY_SHA=$(git rev-parse HEAD)
  test -z "$(git status --porcelain)" || return 1
  eval "${1:-true}"
  test "$(git rev-parse HEAD)" = "$VERIFY_SHA" \
    && git diff --quiet HEAD \
    && git commit -q --only --allow-empty \
         -m "chore(verify): T-p1 整合驗證通過" -m "驗證結果：ok" \
         --trailer "Validated-SHA: $VERIFY_SHA" --trailer "Refs: PI-1" --trailer "Phase: T-p1" \
    && test "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse "$VERIFY_SHA^{tree}")" \
    && q git push origin feat/T
}

do48check() {
  git fetch -q origin
  P='^Phase: T-p1$'
  REVIEWED=$(git log -1 --all-match --grep="$P" --grep='^Reviewed-SHA:' \
    --format='%(trailers:key=Reviewed-SHA,valueonly)' origin/feat/T)
  test -n "$REVIEWED" \
    && test -n "$(git log -1 --all-match --grep="$P" --grep='^Validated-SHA:' --format=%H origin/feat/T)" \
    && test "$(git rev-parse origin/feat/T-p1-x)" = "$REVIEWED" \
    && test "$(git rev-parse feat/T-p1-x)" = "$REVIEWED"
}

do47step1() {
  git fetch -q origin
  MAIN_BASE=$(git rev-parse origin/main)
  test -z "$(git status --porcelain)" && q git merge --no-edit "$MAIN_BASE" || return 1
  VERIFY_SHA=$(git rev-parse HEAD)
  test -z "$(git status --porcelain)" || return 1
  test "$(git rev-parse HEAD)" = "$VERIFY_SHA" \
    && git diff --quiet HEAD \
    && git commit -q --only --allow-empty \
         -m "chore(verify): T 合併回 main 前整合驗證通過" -m "驗證結果：ok" \
         --trailer "Validated-SHA: $VERIFY_SHA" --trailer "Main-Base: $MAIN_BASE" --trailer "Refs: PI-1" \
    && test "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse "$VERIFY_SHA^{tree}")" \
    && q git push origin feat/T
}

do47step2() {  # 在 mainwt 執行
  git fetch -q origin
  FINAL=$(git rev-parse origin/feat/T)
  MAIN_BASE=$(git log -1 --format='%(trailers:key=Main-Base,valueonly)' "$FINAL")
  test -n "$MAIN_BASE" && test "$(git rev-parse origin/main)" = "$MAIN_BASE"
}

do47step3() {
  q git switch main \
    && test -z "$(git status --porcelain)" \
    && test "$(git rev-parse main)" = "$MAIN_BASE" \
    && test "$(git rev-parse origin/main)" = "$MAIN_BASE" \
    && q git merge --no-ff -m "Merge branch 'feat/T'" "$FINAL" \
    && q git push origin main
}

echo "S1 正常流程"
setup; H1=$(git rev-parse origin/feat/T-p1-x)
do45 "$H1" && ok "4.5 squash 完成" || bad "4.5 squash"
do46 && ok "4.6 驗證紀錄已推送" || bad "4.6"
test "$(git log -1 --format='%(trailers:key=Validated-SHA,valueonly)' HEAD)" = "$(git rev-parse HEAD~1)" && ok "Validated-SHA 指向 squash commit" || bad "Validated-SHA"
do48check && ok "4.8 核對通過" || bad "4.8 核對"
( cd "$W/mainwt" || exit 1; echo hotfix > hotfix.txt; git add hotfix.txt; git commit -qm hotfix; q git push origin main )
do47step1 && ok "4.7 步驟 1 併入 main 並驗證" || bad "4.7 步驟 1"
cd "$W/mainwt" || exit 1
do47step2 && ok "4.7 步驟 2 核對通過" || bad "4.7 步驟 2"
do47step3 && ok "4.7 步驟 3 合併並推送" || bad "4.7 步驟 3"
test "$(git rev-parse origin/main^2)" = "$FINAL" && ok "main 的合併來源是驗證紀錄 commit" || bad "合併來源"

echo "S2 審查後又推送 H2"
setup; H1=$(git rev-parse origin/feat/T-p1-x)
( cd ../wt-p1 || exit 1; echo h2 >> p1.txt; git commit -qam h2; q git push origin feat/T-p1-x )
B=$(git rev-parse HEAD)
do45 "$H1" && bad "4.5 不應合併" || { test "$(git rev-parse HEAD)" = "$B" && test -z "$(git status --porcelain)" && ok "4.5 擋下且整合分支未變"; }
echo "S2b squash H1 後才推送 H2，4.8 應擋下清理"
setup; H1=$(git rev-parse origin/feat/T-p1-x); do45 "$H1"; do46
( cd ../wt-p1 || exit 1; echo h2 >> p1.txt; git commit -qam h2; q git push origin feat/T-p1-x )
do48check && bad "4.8 不應通過" || ok "4.8 擋下清理"

echo "S3 squash 衝突"
setup
echo conflict-int > p1.txt; git add p1.txt; git commit -qm int-p1; q git push origin feat/T
H1=$(git rev-parse origin/feat/T-p1-x); B=$(git rev-parse HEAD)
do45 "$H1" && bad "應衝突" || true
q git merge --abort && bad "merge --abort 不應成功" || ok "merge --abort 無效（無 MERGE_HEAD）"
git reset --merge; test -z "$(git status --porcelain)" && test "$(git rev-parse HEAD)" = "$B" && ok "reset --merge 還原乾淨" || bad "reset --merge"

echo "S4 驗證期間有暫存變更"
setup; H1=$(git rev-parse origin/feat/T-p1-x); do45 "$H1"; B=$(git rev-parse HEAD)
do46 'echo stray > stray.txt; git add stray.txt' && bad "不應建立驗證 commit" || { test "$(git rev-parse HEAD)" = "$B" && ok "4.6 擋下，未建立驗證 commit"; }

echo "S5 本機 main 有額外 commit"
setup; H1=$(git rev-parse origin/feat/T-p1-x); do45 "$H1"; do46; do47step1
cd "$W/mainwt" || exit 1; echo local > local.txt; git add local.txt; git commit -qm D
do47step2 && ok "步驟 2 通過（遠端未變）" || bad "步驟 2"
B=$(git rev-parse main); do47step3 && bad "不應合併" || { test "$(git rev-parse main)" = "$B" && ok "步驟 3 擋下，main 未變"; }

echo "S6 驗證後遠端 main 更新"
setup; H1=$(git rev-parse origin/feat/T-p1-x); do45 "$H1"; do46; do47step1
cd "$W/mainwt" || exit 1; echo x > x.txt; git add x.txt; git commit -qm late; q git push origin main
do47step2 && bad "步驟 2 不應通過" || ok "步驟 2 擋下"

echo "S7 push 被拒絕後撤回"
setup; H1=$(git rev-parse origin/feat/T-p1-x); do45 "$H1"; do46; do47step1
cd "$W/mainwt" || exit 1; do47step2
( cd "$W" || exit 1; git clone -q remote.git other 2>/dev/null; cd other || exit 1; git config user.email t@t; git config user.name t; echo r > r.txt; git add r.txt; git commit -qm race; q git push origin main )
do47step3 && bad "push 不應成功" || true
git reset -q --hard ORIG_HEAD; test "$(git rev-parse main)" = "$MAIN_BASE" && ok "ORIG_HEAD 撤回本機合併" || bad "ORIG_HEAD"

echo; echo "結果：$pass 過 $fail 敗"
test "$fail" -eq 0
