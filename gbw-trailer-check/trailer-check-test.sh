#!/usr/bin/env bash
# 從 SKILL.md 抽出 trailer 核對區塊，對多種訊息檔執行，確認該擋的會擋、該過的會過。
# 用法：bash trailer-check-test.sh <SKILL.md 路徑>
SKILL=${1:?需要 SKILL.md 路徑}
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=$(mktemp -d "$HERE/.work.XXXXXX") || exit 1
trap 'rm -rf "$WORK"' EXIT

# 抽出含 git interpret-trailers --parse 的 bash 區塊（去掉前置縮排）
awk '
  /^[[:space:]]*```bash[[:space:]]*$/ { inb=1; buf=""; next }
  inb && /^[[:space:]]*```[[:space:]]*$/ { if (buf ~ /interpret-trailers --parse/) { printf "%s", buf; n++ } inb=0; next }
  inb { sub(/^[[:space:]]+/, ""); buf = buf $0 "\n" }
  END { if (n != 1) exit 3 }
' "$SKILL" > "$WORK/block.raw" || { echo "找不到核對區塊，或不只一個"; exit 1; }

sed -e 's|<訊息檔>|$MSG|g' -e 's|<topic>-p<N>|t-p1|g' -e 's|<票號>|t-plan-v1|g' "$WORK/block.raw" > "$WORK/block.sh"
if grep -Eq '<[^>]+>' "$WORK/block.sh"; then echo "區塊仍有未替換的佔位符："; cat "$WORK/block.sh"; exit 1; fi

R=1111111111111111111111111111111111111111
CO='Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>'
HEAD_='feat(t-p1): 範例

目的：x
合併前驗證：無
'
mk() { printf '%s' "$2" > "$WORK/$1.txt"; }
mk good        "$HEAD_
Refs: t-plan-v1
Phase: t-p1
Reviewed-SHA: $R
Review: workflow-records:t/review-p1-r1.md
$CO
"
mk blank-co    "$HEAD_
Refs: t-plan-v1
Phase: t-p1
Reviewed-SHA: $R
Review: workflow-records:t/review-p1-r1.md

$CO
"
mk wrong-sha   "$HEAD_
Refs: t-plan-v1
Phase: t-p1
Reviewed-SHA: 2222222222222222222222222222222222222222
$CO
"
mk no-phase    "$HEAD_
Refs: t-plan-v1
Reviewed-SHA: $R
$CO
"
mk phase-p10   "$HEAD_
Refs: t-plan-v1
Phase: t-p10
Reviewed-SHA: $R
$CO
"
mk no-co       "$HEAD_
Refs: t-plan-v1
Phase: t-p1
Reviewed-SHA: $R
"
for k in Phase Reviewed-SHA Refs; do
  case $k in Phase) v=t-p9;; Reviewed-SHA) v=2222222222222222222222222222222222222222;; Refs) v=other;; esac
  awk -v k="$k" -v v="$v" '{ print } index($0, k": ")==1 { print k": "v }' "$WORK/good.txt" > "$WORK/dup-$k.txt"
done
# 實際出事的訊息：值換成 fixture 自己的 Reviewed-SHA、Phase、Refs，確認只因空行而擋下
F="$HERE/fixtures/f7c4e11.txt"
FR=$(sed -n 's/^Reviewed-SHA: //p' "$F"); FP=$(sed -n 's/^Phase: //p' "$F"); FF=$(sed -n 's/^Refs: //p' "$F")
sed -e "s|t-p1|$FP|g" -e "s|t-plan-v1|$FF|g" "$WORK/block.sh" > "$WORK/block-f7.sh"
# 對照組：同一份 fixture 拿掉 Co-Authored-By 前的空行應該通過
awk 'NR>1 && prev=="" && /^Co-Authored-By:/ { lines[n-1]=$0; next } { lines[n++]=$0; prev=$0 } END { for(i=0;i<n;i++) print lines[i] }' "$F" > "$WORK/f7-fixed.txt"

pass=0; fail=0
run() { # 名稱 區塊 訊息檔 REVIEWED 預期(0=通過 1=擋下)
  MSG="$3" REVIEWED="$4" bash -c "MSG=\"\$MSG\"; REVIEWED=\"\$REVIEWED\"; $(cat "$2")" >/dev/null 2>&1; rc=$?
  got=$([ $rc -eq 0 ] && echo 0 || echo 1)
  if [ "$got" = "$5" ]; then pass=$((pass+1)); echo "過  $1（rc=$rc）"; else fail=$((fail+1)); echo "敗  $1（rc=$rc，預期 $([ "$5" = 0 ] && echo 通過 || echo 擋下)）"; fi
}
run 正確訊息                    "$WORK/block.sh"    "$WORK/good.txt"      "$R" 0
run Co-Authored-By前多空行      "$WORK/block.sh"    "$WORK/blank-co.txt"  "$R" 1
run Reviewed-SHA值不同          "$WORK/block.sh"    "$WORK/wrong-sha.txt" "$R" 1
run 缺Phase                     "$WORK/block.sh"    "$WORK/no-phase.txt"  "$R" 1
run Phase為p10                  "$WORK/block.sh"    "$WORK/phase-p10.txt" "$R" 1
run 無Co-Authored-By            "$WORK/block.sh"    "$WORK/no-co.txt"     "$R" 0
run f7c4e11實際訊息             "$WORK/block-f7.sh" "$F"                  "$FR" 1
run f7c4e11拿掉空行             "$WORK/block-f7.sh" "$WORK/f7-fixed.txt"  "$FR" 0
run 訊息檔不存在                "$WORK/block.sh"    "$WORK/nope.txt"      "$R" 1
run Phase重複矛盾值              "$WORK/block.sh"    "$WORK/dup-Phase.txt"        "$R" 1
run Reviewed-SHA重複矛盾值       "$WORK/block.sh"    "$WORK/dup-Reviewed-SHA.txt" "$R" 1
run Refs重複矛盾值               "$WORK/block.sh"    "$WORK/dup-Refs.txt"         "$R" 1
run REVIEWED為空                 "$WORK/block.sh"    "$WORK/good.txt"             ""   1
echo "結果：$pass 過 $fail 敗"
[ "$fail" = 0 ]
