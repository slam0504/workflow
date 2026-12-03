cd /Users/eason/playground/workflow-int-trailer || exit 1
unset MAIN_BASE VERIFY_SHA
git fetch origin \
  && test -z "$(git status --porcelain)" \
  && MAIN_BASE=$(git rev-parse origin/main) \
  && git merge --no-edit "$MAIN_BASE" \
  && test -z "$(git status --porcelain)" \
  && VERIFY_SHA=$(git rev-parse HEAD) \
  && echo "OK：受測版本 $VERIFY_SHA，main 基準 $MAIN_BASE"
test -n "${VERIFY_SHA:-}" && test -n "${MAIN_BASE:-}" \
  && bash git-branch-workflow/sim-v0.6.sh | tail -n 1 | grep -qx '結果：68 過 0 敗，共 68 項（預期 68 項）' \
  && bash /Users/eason/playground/workflow-records/gbw-trailer-check/trailer-check-test.sh "$PWD/git-branch-workflow/skill/SKILL.md" | tail -n 1 | grep -qx '結果：13 過 0 敗' \
  && test "$(git rev-parse HEAD)" = "$VERIFY_SHA" \
  && git diff --quiet HEAD \
  && git commit -q --only --allow-empty \
       -m "chore(verify): gbw-trailer-check 合併回 main 前整合驗證通過" \
       -m "驗證結果：sim-v0.6.sh 68 過 0 敗；trailer-check-test.sh 13 過 0 敗；未驗證：新 session 整合者是否照做。" \
       --trailer "Validated-SHA: $VERIFY_SHA" \
       --trailer "Main-Base: $MAIN_BASE" \
       --trailer "Refs: gbw-trailer-check-plan-v2" \
       --trailer "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" \
  && test "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse "$VERIFY_SHA^{tree}")" \
  && git push -q origin feat/gbw-trailer-check
echo "exit=$?"
git log --oneline -4
