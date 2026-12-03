cd /Users/eason/playground/workflow-int-trailer || exit 1
MSG="$(git rev-parse --git-dir)/wf-commit-msg.txt"
# 4.5
unset MERGED_SHA
git fetch origin
REVIEWED=9bd0ed467bcbaf57d7af4075f9ede95981f77bcc
STAGE=origin/feat/gbw-trailer-check-p1-skill
git log --reverse --oneline origin/feat/gbw-trailer-check.."$REVIEWED"
# skill 6.2 新增的訊息檔核對
test -n "$REVIEWED" \
  && T=$(git interpret-trailers --parse "$MSG") \
  && test "$(printf '%s\n' "$T" | grep '^Phase:')" = 'Phase: gbw-trailer-check-p1' \
  && test "$(printf '%s\n' "$T" | grep '^Reviewed-SHA:')" = "Reviewed-SHA: $REVIEWED" \
  && test "$(printf '%s\n' "$T" | grep '^Refs:')" = 'Refs: gbw-trailer-check-plan-v2' \
  || exit 1
echo "OK：訊息檔 trailer 核對通過"
test "$(git rev-parse "$STAGE")" = "$REVIEWED" \
  && test -z "$(git status --porcelain)" \
  && git merge --squash "$REVIEWED" \
  && git commit -q -F "$MSG" \
  && MERGED_SHA=$(git rev-parse HEAD)
echo "MERGED_SHA=$MERGED_SHA"
rm -f "$MSG"
# 4.6 步驟 1
unset VERIFY_SHA
test -n "${MERGED_SHA:-}" \
  && test "$(git rev-parse HEAD)" = "$MERGED_SHA" \
  && test -z "$(git status --porcelain)" \
  && VERIFY_SHA=$(git rev-parse HEAD) \
  && echo "OK：受測版本 $VERIFY_SHA"
# 4.6 步驟 2
test -n "${VERIFY_SHA:-}" \
  && bash git-branch-workflow/sim-v0.6.sh | tail -n 1 | grep -qx '結果：68 過 0 敗，共 68 項（預期 68 項）' \
  && bash /Users/eason/playground/workflow-records/gbw-trailer-check/trailer-check-test.sh "$PWD/git-branch-workflow/skill/SKILL.md" | tail -n 1 | grep -qx '結果：13 過 0 敗' \
  && test "$(git rev-parse HEAD)" = "$VERIFY_SHA" \
  && git diff --quiet HEAD \
  && git commit -q --only --allow-empty \
       -m "chore(verify): gbw-trailer-check-p1 整合驗證通過" \
       -m "驗證結果：sim-v0.6.sh 68 過 0 敗；trailer-check-test.sh 13 過 0 敗；未驗證：新 session 整合者是否照做。" \
       --trailer "Validated-SHA: $VERIFY_SHA" \
       --trailer "Refs: gbw-trailer-check-plan-v2" \
       --trailer "Phase: gbw-trailer-check-p1" \
       --trailer "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" \
  && test "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse "$VERIFY_SHA^{tree}")" \
  && git push -q origin feat/gbw-trailer-check
echo "exit=$?"
git log --oneline -3
echo "Reviewed-SHA trailer 讀回：$(git log -1 --format='%(trailers:key=Reviewed-SHA,valueonly)' HEAD~1)"
