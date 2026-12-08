# 整合者閘門 第 1 輪：bdd-acceptance-p3（Task 4 Step 4）

- 受核對：worktree `/Users/eason/playground/workflow-bdd-p3`（基底 `bfa28141cdbf4efa42e0098d7cb1aeb3c5ad2828` + M5 前半段未提交測試 `test_red_fingerprint.py`、`test_partial.py`、`test_verify_chain.py`）
- 對照基準：
  - 驗收規格：`/Users/eason/playground/workflow-bdd-p3/bdd-acceptance/tools/acceptance-spec.md`
  - 斷言對照表：`/Users/eason/playground/workflow-records/bdd-acceptance/assert-map-p3.md`
  - 測試清單：`/Users/eason/playground/workflow-bdd-p3/bdd-acceptance/tools/test-manifest.md`（267 筆資料列；含既有 89 列與 p3 新增 178 列）
- 閘門結論：**通過**（0 項 `[阻塞]`、1 項 `[建議]` 供 Task 6／8 實作參考）。

## 1. 覆蓋完整度核對（83 個案例）

- **既有修改案例（3 個）**：`ACT_S02_4`（原案例要求 + 7 項必填欄位補充檢查）、`ACT_S08_2`（無紅燈報告 + 紅燈報告重算指紋不符）、`ACT_S08_5`（可追溯且測試檔有差異 → 成功並輸出 `git diff --stat` 與完整 `Reviewed-SHA`）全數列入 `assert-map-p3.md`。
- **新增案例（80 個）**：`ACT_S12`（6）、`ACT_S13`（8）、`ACT_S14`（9）、`ACT_S15`（6）、`ACT_S16`（6）、`ACT_S17`（6）、`ACT_S18`（7）、`ACT_S19`（5）、`ACT_S20`（7）、`ACT_S21`（8）、`ACT_S22`（12），合計 80 個案例全數列入 `assert-map-p3.md`。
- **預期結果子項拆解**：全數 83 個案例的每個「預期結果」子項皆有對應測試方法與精確斷言行號，無任何「缺」或遺漏子項。

## 2. 行號與實質斷言核對（十個測試檔）

已逐檔讀取 `test_coverage.py`、`test_red_binding.py`、`test_spec_sections.py`、`test_fingerprint.py`、`test_diff.py`、`test_approval_format.py`、`test_spec_binding.py`、`test_red_fingerprint.py`、`test_partial.py`、`test_verify_chain.py` 與 `helpers.py`，核對 `assert-map-p3.md` 所列全部 `AC-ASSERT` 標記行、呼叫行與實質 `self.assert*` 行（含各輔助函式內之實際斷言行），皆與測試原始碼吻合，無空泛斷言或虛假對應。

重點新檔專項核對結果：
- **`test_red_fingerprint.py`（`ACT_S20_1`–`S20_7`，14 測試）**：涵蓋新增列與區段變動沿用舊紅燈報告、修改 Gherkin／標題／共同約定要求新紅燈、三種無效 blob 以 `rewrite_evidence` 驗證不退回目前規格、`ACT_S20_4` 祖先確認、兩份紅燈報告雙順序擇一、既有與改標新增對照、延後驗證通過／失敗。
- **`test_partial.py`（`ACT_S21_1`–`S21_8`，20 測試）**：涵蓋結束碼 `3` 與標題整行 `# 部分驗收（僅指定案例，非完整驗收）`、未指定案例缺席／失敗、未知 ID 與 `--regression` 併用結束碼 `2`、指定案例四類失敗與六類結構／執行錯誤、共用測試依指定案例判定、核准例外 skip（3）／失敗（1）、`shell=True`（無 `bash`）`&&` 阻斷後續指令與 `chore(verify)` commit。
- **`test_verify_chain.py`（`ACT_S22_1`–`S22_12`，24 測試）**：涵蓋標題 `# 逐版核對`、唯讀 `tree_digest`（含 `.scratch/existing.txt`）、作廢列與「核准於」竄改、來源欄與列順序容忍、較早版本修改與重產觸發 `前一版雜湊不符`、`ACT_S22_5` 先 coverage 後 verify-chain、鏈結版本異常與起點規則、舊格式／新格式原話、`ACT_S22_9` 結束碼 1 + `結論：不通過` + 版本號、`ACT_S22_10` 結束碼 2、`ACT_S22_11` 作廢情境重用、`ACT_S22_12` 阻斷 `chore(verify)` commit。

## 3. 發現項目

- **`[阻塞]`**：無。
- **`[建議]`（Task 6／8 實作介面提醒，`test_verify_chain.py:288-297`）**：`ACT_S22_7` 的 `test_ACT_S22_7_table_v1_approved_in_not_v1` 期望 `--verify-chain` 回傳結束碼 `1`（`結論：不通過`），而 `ACT_S16_3` 於一般模式期望「`核准於` 大於本紀錄版本」回傳結束碼 `2`。實作 Task 6／8 時，`parse_approval(..., role="chain")` 應將 `v1` 的 `核准於 != v1` 留給 `verify_chain` 產生鏈結失敗（結束碼 `1`），避免與 `ACT_S16_3` 衝突。

閘門結論：通過
