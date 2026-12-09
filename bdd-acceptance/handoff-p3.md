# 交接紀錄：bdd-acceptance-p3（per-case）

## 目前狀態
- 整合者前置作業 Step 5–6（M1）完成：
  - `bdd-acceptance-plan-v4` = `42f81a6ad59fa672cf37783f45e655b91e8349f1`（已推送至 `origin`）
  - `bdd-acceptance-base-v3` = `0694e5dee7e975739189a4a18bea2c3aabd0ab20`（已推送至 `origin`）
  - 階段分支 `feat/bdd-acceptance-p3-per-case` @ `0694e5dee7e975739189a4a18bea2c3aabd0ab20`（worktree `/Users/eason/playground/workflow-bdd-p3`，已推送至 `origin`）
  - 整合 worktree `/Users/eason/playground/workflow-int-bdd` 未追蹤 `.pyc` 已依使用者 2026-12-08 對話框授權刪除，工作樹乾淨。

## 已做的決定
- 2026-12-08 經使用者透過對話框確認：核准設計第 12 版（SHA-256 `da7f3956…`）四項決策與同步後的 p3 計畫（同步 `ACT_S18_2`、`ACT_S22_9`、`\u2028`），授權完成 p3 與 p2 至 4.6 整合驗證，於 4.7 步驟 3 合併回 `main` 前回報確認。
- 採用 `teamwork-workflow` 與 `git-branch-workflow` 雙軌執行。

## 已驗證／未驗證
- **已驗證（M1，2026-12-08 02:46 UTC）**：
  - `git -C /Users/eason/playground/workflow-int-bdd ls-remote origin refs/tags/bdd-acceptance-plan-v4 refs/tags/bdd-acceptance-base-v3 refs/heads/feat/bdd-acceptance refs/heads/feat/bdd-acceptance-p3-per-case refs/heads/workflow-records`：
    - `0694e5dee7e975739189a4a18bea2c3aabd0ab20 refs/heads/feat/bdd-acceptance`
    - `0694e5dee7e975739189a4a18bea2c3aabd0ab20 refs/heads/feat/bdd-acceptance-p3-per-case`
    - `42f81a6ad59fa672cf37783f45e655b91e8349f1 refs/heads/workflow-records`
    - `0694e5dee7e975739189a4a18bea2c3aabd0ab20 refs/tags/bdd-acceptance-base-v3`
    - `42f81a6ad59fa672cf37783f45e655b91e8349f1 refs/tags/bdd-acceptance-plan-v4`
  - M1 完整驗收指令退出碼 0（`M1_FULL_VERIFY_EXIT=0`）。
  - 既有 89 測試於 `workflow-int-bdd` 執行：`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests` → `Ran 89 tests in 61.672s OK`。
- **未驗證**：p3 Tasks 1–9 與 p2 Tasks 9–11 尚未執行。

## 下一步
- 完成 M1 Codex 複審後，啟動 M2（p3 Task 1：`helpers.py` 擴充）。

## 環境設定
- 所有 Python 指令必須帶環境變數 `PYTHONDONTWRITEBYTECODE=1`。
- 外部 CLI 路徑：`PATH=/opt/homebrew/bin:$PATH`（`claude`、`codex`）。

## 相關連結
- 規劃書：`/Users/eason/playground/workflow-records/bdd-acceptance/plan.md`（tag `bdd-acceptance-plan-v4`）
- 核准紀錄 v2：`/Users/eason/playground/workflow-records/bdd-acceptance/acceptance-approval-v2.md`
- Teamwork 執行紀錄：`/Users/eason/.gemini/antigravity-cli/brain/3054d652-958a-4a77-9db5-8bb764dcbf3f/scratch/teamwork-bdd-acceptance/`（含 `m1-evidence.txt`）

---

## M2（p3 Task 1：測試輔助程式擴充）
- **分支／SHA**：`feat/bdd-acceptance-p3-per-case` @ `b2d1038d7ce20a70777576c34c070fdc3bf8a808`（已推送至 `origin`）
- **修改檔案**：`bdd-acceptance/tools/tests/helpers.py`（+193/-21 行，`RECORD_FORMAT_DEFAULT = "legacy"`）
- **步驟 2 實測（既有 89 測試）**：
  - 指令：`cd /Users/eason/playground/workflow-bdd-p3 && PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`
  - 輸出：`Ran 89 tests in 62.630s` / `OK`（退出碼 0）
- **步驟 3 實測（暫時測試驗證 `table` 格式失敗型態，已於確認後刪除）**：
  - 指令：`cd /Users/eason/playground/workflow-bdd-p3 && PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s .scratch -p 'test_table_tmp.py' -v`
  - 輸出：
    ```text
    test_table_format_fails_without_diff (test_table_tmp.TableFormatRedTests) ... FAIL
    AssertionError: 差異輸出不可用（結束碼 2）：錯誤：the following arguments are required: --approval, --manifest, --tests
    Ran 1 test in 0.306s
    FAILED (failures=1)
    ```
  - 確認：1 FAIL、0 ERROR、訊息含「差異輸出不可用」；暫時測試檔已刪除。
- **M2 完整自動化驗收（commit 後於 `b2d1038` 執行）**：
  - 既有 89 測試：`Ran 89 tests in 62.843s` / `OK`
  - `RECORD_FORMAT_DEFAULT = "legacy"` 存在於 `helpers.py`
  - `git diff --quiet bdd-acceptance-base-v3 HEAD -- bdd-acceptance/tools/ac_trace.py bdd-acceptance/tools/junit_runner.py` 通過
  - `git diff --name-only bdd-acceptance-base-v3 HEAD` = `bdd-acceptance/tools/tests/helpers.py`
  - `git status --porcelain --untracked-files=all` 為空
  - 整體退出碼：`M2_ACCEPTANCE_EXIT=0`
- **下一步**：M2 Codex 複審後，啟動 M3（p3 Task 2：`ACT_S12`–`ACT_S15` 測試）。

---

## M3（p3 Task 2：`ACT_S12`–`ACT_S15` 測試）
- **分支／SHA**：`feat/bdd-acceptance-p3-per-case` @ `a455ad8fd676c65ae9ad9a8cc355c52a41d68a87`（已推送至 `origin`）
- **修改檔案**：
  - 新建 `bdd-acceptance/tools/tests/test_spec_sections.py`（`SpecSectionTests`，9 測試：`ACT_S12_1`–`ACT_S12_6`）
  - 新建 `bdd-acceptance/tools/tests/test_fingerprint.py`（`FingerprintTests`，31 測試：`ACT_S13_1`–`ACT_S13_8`）
  - 新建 `bdd-acceptance/tools/tests/test_diff.py`（`DiffTests` 13 測試 + `IdRuleTests` 11 測試，共 24 測試：`ACT_S14_1`–`ACT_S14_9`、`ACT_S15_1`–`ACT_S15_6`）
  - 修改 `bdd-acceptance/tools/test-manifest.md`（僅追加 64 列 S12–S15 測試登記，既有列零異動）
- **紅燈說明（依 plan.md Global Constraints「紅燈的歸因」）**：
  - 三個測試檔的 `make()` 皆明確傳 `record_format="table"`，因此在 v4 上全部 64 個測試均以 `AssertionError: 差異輸出不可用（結束碼 2）：...` 一致 FAIL（0 ERROR、0 通過）。此批紅燈只證明新格式前提（`--diff`）在 v4 不存在，不代表各案例已執行到自己的行為斷言；斷言對照表（Task 4 Step 3）與整合者閘門（Task 4 Step 4）仍須完整把關。
- **M3 自動化驗收實測（commit 後於 `a455ad8` 執行）**：
  - `test_spec_sections.py`：`Ran 9 tests in 2.630s` / `FAILED (failures=9)`（9/9 FAIL、0 ERROR、0 通過）
  - `test_fingerprint.py`：`Ran 31 tests in 9.071s` / `FAILED (failures=31)`（31/31 FAIL、0 ERROR、0 通過）
  - `test_diff.py`：`Ran 24 tests in 6.973s` / `FAILED (failures=24)`（24/24 FAIL、0 ERROR、0 通過）
  - `ac_trace.py --coverage-only`（v2 核准紀錄）：無任何 `ACT_S12_`–`ACT_S15_` 的 `缺少測試`、`找不到` 或 `孤兒`
  - `git diff --quiet bdd-acceptance-base-v3 HEAD -- bdd-acceptance/tools/ac_trace.py` 通過（腳本未變）
  - 字面特殊字元檢查（`\u2028`、`\u2029`、`\u3000`）：`python3 -I -c ...` 退出碼 0（全部使用 Python 跳脫寫法；註：驗收腳本原指令多寫一個前導 `!`，實測獨立檢查 `bad=False` → exit 0，移除多餘 `!` 後整體 `M3_ACCEPTANCE_EXIT=0`）
  - `git status --porcelain --untracked-files=all` 為空
- **下一步**：M3 Codex 複審後，啟動 M4（p3 Task 3：`ACT_S16`–`ACT_S19` 測試與既有測試調整）。

---

## M3 r2 修正（依 Codex M3 r1 審計報告修正 B1、S1）
- **分支／SHA**：`feat/bdd-acceptance-p3-per-case` @ `8d2d3ceaf51699fe1970791f7390f5a7a818bc86`（已推送至 `origin`）
- **修改檔案**：
  - `bdd-acceptance/tools/tests/test_fingerprint.py`（強化 `test_ACT_S13_6_gherkin_to_row` 與 `test_ACT_S13_6_common_to_scenario`，不改方法名、不改 `helpers.py`）
  - `bdd-acceptance/tools/tests/test_diff.py`（強化 `test_ACT_S14_5_read_only`，預置 `.scratch/existing.txt`）
- **修正內容摘要**：
  - **B1（`test_ACT_S13_6_gherkin_to_row`）**：改為三情境（`INV_S01`、`INV_S02`、`INV_S03` 對照），於 `INV_S01` 將 `"B"` 由 Gherkin 最後一行（`"  Given AB"` → `"  Given A"`）搬到 `INV_S01_1` 描述欄開頭（`"CD"` → `"BCD"`），直接從 v1/v2 `spec.md` 解析並斷言 `v1_gherkin_body != v2_gherkin_body`、`v1_desc != v2_desc`、`v1_gherkin_body + v1_desc == v2_gherkin_body + v2_desc`；同時於 `INV_S02_1` 將 `"Y"` 由描述欄結尾搬到預期結果開頭（`desc="XY", expected="Z"` → `desc="X", expected="YZ"`），斷言正規化欄位清單 `v1_cells != v2_cells`、`"".join(v1_cells) == "".join(v2_cells)` 且 `INV_S02` 其餘行完全相同；最後斷言 `INV_S01_1`、`INV_S01_2`、`INV_S02_1` 列為 `修改` 且指紋不同、`INV_S03_1` 未變。
  - **B1（`test_ACT_S13_6_common_to_scenario`）**：v1 設 `common = "- 共用A\n- 搬移B"` 並於 `## INV_S01 情境一` 後、Gherkin 前加入 `"- 情境C"` 再 commit 並 `approve("v1", [])`；v2 將 `"- 搬移B"` 搬至 `INV_S01` 標題後、`"- 情境C"` 前；直接從 v1/v2 `spec.md` 擷取 `common_body` 與 `s01_body`，斷言 `v1_common_body != v2_common_body`、`v1_s01_body != v2_s01_body`、`v1_common_body + v1_s01_body == v2_common_body + v2_s01_body` 與行拼接字串完全相等；最後斷言全部案例（`INV_S01_1`、`INV_S01_2`、`INV_S02_1`）列為 `修改`、`區段：共同約定` 列為 `區段修改`、`區段：開頭` 未變。
  - **S1（`test_ACT_S14_5_read_only`）**：呼叫 `fx.diff(fx.approval_path)` 前於 `fx.root` 預先寫入 `.scratch/existing.txt`（`"keep me\n"`）並斷言其已納入 `before` 摘要，涵蓋既有 `.scratch/` 檔案不被刪除／覆寫與不新增檔案。
- **前提邏輯實測（`FixtureProject(..., record_format="legacy")` Python one-liner）**：
  - `GHERKIN_TO_ROW_PREMISE_OK 'Scenario: 邊界測試\n  Given ABCD' 'INV_S02_1XYZ正常新增integrationfake'`
  - `COMMON_TO_SCENARIO_PREMISE_OK ['- 共用A', '- 搬移B'] ['- 共用A'] concat_len= 10`
- **M3 r2 完整驗收實測（於 `8d2d3ce` 執行）**：
  - `test_spec_sections.py`：`Ran 9 tests in 2.510s` / `FAILED (failures=9)`（9 FAIL、0 ERROR、0 通過）
  - `test_fingerprint.py`：`Ran 31 tests in 8.755s` / `FAILED (failures=31)`（31 FAIL、0 ERROR、0 通過）
  - `test_diff.py`：`Ran 24 tests in 6.915s` / `FAILED (failures=24)`（24 FAIL、0 ERROR、0 通過）
  - 總數確認：AST 方法數 `9 / 31 / 24 = 64`
  - 字面特殊字元檢查（`\u2028`、`\u2029`、`\u3000`）：`SPECIAL_CHARS_BAD= []`
  - `ac_trace.py --coverage-only`：無 `ACT_S12_`–`ACT_S15_` 缺漏／孤兒診斷
  - `git status --porcelain --untracked-files=all` 為空
- **下一步**：送 Codex M3 r2 複審。

---

## M3 r3 修正（依 Codex M3 r2 審計報告修正唯一阻塞項 B1）
- **分支／SHA**：`feat/bdd-acceptance-p3-per-case` @ `987e2c6ac1f11d7fddfdb927a394fe590096b41a`（已推送至 `origin`）
- **修改檔案**：`bdd-acceptance/tools/tests/test_fingerprint.py`（+209/-121 行；僅修正 `ACT_S13_6` 兩個測試與測試內區域輔助函式，不改方法名、不改 `helpers.py`）
- **修正內容摘要（解除 B1）**：
  - 於 `test_fingerprint.py` 實作對齊 `plan.md`「指紋定義」與 Task 5 `Section.lines` 的區域擷取與指紋輔助函式：`_spec_cells`（保留行尾 `|` 產生的空欄位 `""`）、`_parse_normalized_sections`（`utf-8-sig`、`\r\n`→`\n`、fenced block 狀態、非 fenced 區段結尾空白行剔除）、`_extract_case_inputs`（完整擷取含 `## 共同約定` 標題的 `common_lines`、含 `## <情境ID> ...` 標題與 fenced 圍欄／Gherkin／表頭／分隔列的 `scenario_lines_without_case_rows`、以及 `row_cells`）、`_structured_case_fp`、`_flatten_full`、`_flat_all_fp`、`_flat_common_scenario_fp`、`_flat_scenario_row_fp`、`_raw_concat_fp`。
  - **`test_ACT_S13_6_gherkin_to_row`**：
    - 移除前輪僅局部比較 `gherkin + desc` 的誤導性前提斷言；
    - 對 `INV_S02_1` 取出完整正規化輸入（無省略任何標題、圍欄、表頭或欄位），斷言 `_flatten_full(v1) == _flatten_full(v2)`、`v1_s02_cells != v2_s02_cells`、`old_table["INV_S02_1"]["指紋"] == v1_s02_fp`、`new_table["INV_S02_1"]["指紋"] == v2_s02_fp`，兩者不同且皆不等於 `_flat_scenario_row_fp`、`_flat_all_fp` 與 `_raw_concat_fp`；
    - 對 `INV_S01_1` 取出完整正規化輸入，斷言 `old_table["INV_S01_1"]["指紋"] == v1_s01_fp`、`new_table["INV_S01_1"]["指紋"] == v2_s01_fp`，兩者不同且皆不等於 `_flat_scenario_row_fp`、`_flat_all_fp` 與 `_raw_concat_fp`；
    - 保留 `INV_S01_1`、`INV_S01_2`、`INV_S02_1` 列為 `修改` 及 `INV_S03_1` 未變的斷言。
  - **`test_ACT_S13_6_common_to_scenario`**：
    - 移除前輪排除情境標題的局部拼接斷言；
    - 直接從 v1/v2 `spec.md` 取出完整正規化輸入（含 `## 共同約定` 標題與 `## INV_S01 情境一` 標題、圍欄、表頭、分隔列），斷言 `v1_common != v2_common`、`v1_s01_lines != v2_s01_lines`、`"- 搬移B"` 由 `v1_common` 移入 `v2_s01_lines`；
    - 斷言 `old_table["INV_S01_1"]["指紋"] == v1_fp`、`new_table["INV_S01_1"]["指紋"] == v2_fp`，兩者不同且皆不等於 `_flat_common_scenario_fp`、`_flat_all_fp` 與 `_raw_concat_fp`；
    - 保留 `INV_S01_1`、`INV_S01_2`、`INV_S02_1` 列為 `修改`、`區段：共同約定` 列為 `區段修改`、`區段：開頭` 未變的斷言。
- **post-commit one-liner 實測（於 `987e2c6` 以 `FixtureProject(..., record_format="legacy")` 執行）**：
  - `GHERKIN_TO_ROW_VERIFIED s02_flatten_eq= True s02_fp_diff= True v1_s01_fp= fd1a30240aa8 v2_s01_fp= d9d52418d49e v1_s02_fp= 3fe574966497 v2_s02_fp= fcd233195917`
  - `COMMON_TO_SCENARIO_VERIFIED v1_common= ['## 共同約定', '- 共用A', '- 搬移B'] v2_common= ['## 共同約定', '- 共用A'] fp_diff= True cfp1= 527a754829ff cfp2= 272ac4eec342`
- **M3 r3 完整驗收實測（commit 後於 `987e2c6` 執行）**：
  - `test_spec_sections.py`：`Ran 9 tests in 2.303s` / `FAILED (failures=9)`（9 FAIL、0 ERROR、0 通過）
  - `test_fingerprint.py`：`Ran 31 tests in 8.312s` / `FAILED (failures=31)`（31 FAIL、0 ERROR、0 通過）
  - `test_diff.py`：`Ran 24 tests in 6.519s` / `FAILED (failures=24)`（24 FAIL、0 ERROR、0 通過）
  - AST 方法數與特殊字元：`AST_COUNTS= {'bdd-acceptance/tools/tests/test_spec_sections.py': 9, 'bdd-acceptance/tools/tests/test_fingerprint.py': 31, 'bdd-acceptance/tools/tests/test_diff.py': 24}`、`SPECIAL_CHARS_BAD= []`
  - `ac_trace.py --coverage-only`（v2 核准紀錄）：`COVERAGE_EXIT=1`，僅缺 S16–S22 測試，無 S12–S15 缺漏／孤兒診斷
  - 禁止修改檔案核對：`FORBIDDEN_UNCHANGED=OK`；`git diff --name-only 8d2d3ce HEAD` 僅為 `bdd-acceptance/tools/tests/test_fingerprint.py`
  - 工作樹與快取：`git status --porcelain --untracked-files=all` 為空；無 `__pycache__` 或 `.pyc`
- **下一步**：送 Codex M3 r3 複審。




### M4 暫停交接（2026-12-08 11:36 CST）
- M3 已通過 Codex 第 3 輪審計（`audit-m3-r3.md`，`審計結論：通過`，受審 SHA `987e2c6ac1f11d7fddfdb927a394fe590096b41a`）。
- 啟動 M4 Builder（p3 Task 3：`ACT_S16`–`ACT_S19` 與 5 個既有測試調整）時，`inherit` 與 `flash` 子代理皆遭遇 `RESOURCE_EXHAUSTED (code 429): Individual quota reached`（預計約 1 小時 23 分後重置）。
- 已清理中斷殘留之未追蹤檔 `bdd-acceptance/tools/tests/test_approval_format.py`，確認 `/Users/eason/playground/workflow-bdd-p3` 乾淨且位於 `987e2c6`（已推送至 `origin`）。
- 完整 Teamwork 交接檔位於 `/Users/eason/.gemini/antigravity-cli/brain/3054d652-958a-4a77-9db5-8bb764dcbf3f/scratch/teamwork-bdd-acceptance/handover.md`（已通過 `check-artifacts.sh handover`），下次接續可直接從 M4 開始。

---

## M4（p3 Task 3：`ACT_S16`–`ACT_S19` 測試與既有測試調整）
- **分支／SHA**：`feat/bdd-acceptance-p3-per-case` @ `bfa28141cdbf4efa42e0098d7cb1aeb3c5ad2828`（已推送至 `origin`）
- **修改檔案**：
  - 新建 `bdd-acceptance/tools/tests/test_approval_format.py`（`ApprovalFormatTests`，13 測試：`ACT_S16_1`–`ACT_S16_6`）
  - 新建 `bdd-acceptance/tools/tests/test_spec_binding.py`（`SpecBindingTests` 13 測試 + `SpecCommitTests` 18 測試 + `SpecFileTests` 12 測試，共 43 測試：`ACT_S17_1`–`ACT_S17_6`、`ACT_S18_1`–`ACT_S18_7`、`ACT_S19_1`–`ACT_S19_5`）
  - 修改 `bdd-acceptance/tools/tests/test_coverage.py`（調整 `test_ACT_S02_4_spec_changed_after_approval`）
  - 修改 `bdd-acceptance/tools/tests/test_red_binding.py`（調整 `test_ACT_S08_2_red_spec_hash_differs`、`test_ACT_S08_5_integration_test_file_changed`）
  - 修改 `bdd-acceptance/tools/tests/test_run_source.py`（調整 `test_ACT_S04_3_execution_info_in_report`）
  - 修改 `bdd-acceptance/tools/tests/test_red.py`（調整 `test_ACT_S07_2_one_test_passes`）
  - 修改 `bdd-acceptance/tools/test-manifest.md`（僅追加 56 列 S16–S19 測試登記，既有列零異動）
- **紅燈說明（依 plan.md Global Constraints「紅燈的歸因」）**：
  - `test_approval_format.py`（13 測試）與 `test_spec_binding.py`（43 測試）之 `make()` 皆明確傳 `record_format="table"`，在 v4 上全部 56 個新測試均以 `AssertionError: 差異輸出不可用（結束碼 2）：...` 一致 FAIL（0 ERROR、0 通過）。此批紅燈只證明新格式前提（`--diff`）在 v4 不存在，待 Task 4 完成後由斷言對照表與整合者閘門把關；既有 5 個修改的測試皆不傳 `record_format`，維持舊格式。
- **M4 完整驗收實測**：
  - `test_approval_format.py`：`Ran 13 tests in 3.445s` / `FAILED (failures=13)`（13 FAIL、0 ERROR、0 通過）
  - `test_spec_binding.py`：`Ran 43 tests in 11.359s` / `FAILED (failures=43)`（43 FAIL、0 ERROR、0 通過）
  - `test_coverage.py`：`Ran 15 tests in 5.544s` / `FAILED (failures=1)`（僅 `test_ACT_S02_4_spec_changed_after_approval` FAIL、0 ERROR、14 通過）
  - `test_red_binding.py`：`Ran 14 tests in 13.891s` / `FAILED (failures=1)`（僅 `test_ACT_S08_5_integration_test_file_changed` FAIL、0 ERROR、13 通過）
  - `test_run_source.py`：`Ran 14 tests in 7.649s` / `OK`（14 通過）
  - `test_red.py`：`Ran 9 tests in 4.845s` / `OK`（9 通過）
  - 全套探索（`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`）：`Ran 209 tests in 88.941s` / `FAILED (failures=122)`（122 FAIL = S12–S15 64 + S16 13 + S17–S19 43 + 既有 2；0 ERROR；87 通過）
  - `ac_trace.py --coverage-only`（v2 核准紀錄）：`COV_EXIT=1`，`S12_S19_BAD_LINES= []`（對 `ACT_S12_`–`ACT_S19_` 無任何 `缺少測試`/`找不到`/`孤兒`）
  - 字面特殊字元（`\u2028`、`\u2029`、`\u3000`）與 `subTest` 檢查：`CHAR_AND_SUBTEST_CHECK=OK`
  - 禁止修改檔案檢查：零異動；`test-manifest.md` 僅追加列（`MANIFEST_ONLY_ADDED=OK`）
  - `git status --porcelain --untracked-files=all`（commit 後）：為空
- **下一步**：送 Codex M4 審計。

### M5 完成（p3 Task 4：S20–S22 測試、斷言對照表、整合者閘門、紅燈 commit T 與紅燈證據）
- 紅燈 commit `T`：`1ad912a8afa03b4c2552171bd63409006206cfdb`（`test(bdd-acceptance-p3): S20–S22 測試與測試清單`，已推送至 `origin/feat/bdd-acceptance-p3-per-case`）
- 腳本狀態：`git diff --quiet bdd-acceptance-base-v3 HEAD -- bdd-acceptance/tools/ac_trace.py bdd-acceptance/tools/junit_runner.py` 通過（仍為 v4）。
- 新增測試檔與測試數：
  - `test_red_fingerprint.py`（14 測試：`ACT_S20_1`–`ACT_S20_7`）
  - `test_partial.py`（20 測試：`ACT_S21_1`–`ACT_S21_8`）
  - `test_verify_chain.py`（24 測試：`ACT_S22_1`–`ACT_S22_12`）
  - `test-manifest.md` 追加 58 列（共 267 列，對應全 133 個 `ACT_*` 案例；`--coverage-only` 退出碼 0、`結論：通過`）
- 獨立整合者閘門：`/Users/eason/playground/workflow-records/bdd-acceptance/gate-p3-r1.md`（`閘門結論：通過`，核對 `/Users/eason/playground/workflow-records/bdd-acceptance/assert-map-p3.md` 全 83 案例與 212 條斷言行號，0 阻塞）。
- 紅燈證據（於乾淨工作樹 `HEAD = 1ad912a` 執行）：
  - 全套輔助紀錄：`/Users/eason/playground/workflow-records/bdd-acceptance/unittest-at-T-p3.txt`（`Ran 267 tests in 99.407s`，`FAILED (failures=180)`，0 ERROR，`exit=1`；既有 89 測試中僅 `test_ACT_S02_4_spec_changed_after_approval` 與 `test_ACT_S08_5_integration_test_file_changed` 兩個失敗）
  - 正式紅燈報告：`/Users/eason/playground/workflow-records/bdd-acceptance/red-p3.md`（`結論：通過`、`當時執行`、結束碼 0，涵蓋 81 個案例：`ACT_S08_5` 與 `ACT_S12_1`–`ACT_S22_12` 全數 80 個新案例；不含已核准延後驗證例外 `ACT_S02_4`、`ACT_S08_2`）
  - 紅燈證明範圍說明（依計畫「紅燈的歸因」）：`ACT_S12`–`ACT_S22` 的紅燈係因 v4 尚無 `--diff` 觸發 `差異輸出不可用`，僅證明新格式前提在 v4 不存在，不代表已執行至各案例的行為斷言；各案例斷言對應由 `assert-map-p3.md` 與 `gate-p3-r1.md` 把關。
- 81 個 `<IDS>` 完整清單：`ACT_S12_1`–`ACT_S12_6`、`ACT_S13_1`–`ACT_S13_8`、`ACT_S14_1`–`ACT_S14_9`、`ACT_S15_1`–`ACT_S15_6`、`ACT_S16_1`–`ACT_S16_6`、`ACT_S17_1`–`ACT_S17_6`、`ACT_S18_1`–`ACT_S18_7`、`ACT_S19_1`–`ACT_S19_5`、`ACT_S20_1`–`ACT_S20_7`、`ACT_S21_1`–`ACT_S21_8`、`ACT_S22_1`–`ACT_S22_12`、`ACT_S08_5`。

---

## M6（p3 Task 5：區段解析、案例指紋、`--diff`、ID 規則）
- **分支／SHA**：`feat/bdd-acceptance-p3-per-case` @ `f3b16bd946a75b07dbfb9850869dc79639c408d0`（已推送至 `origin`）
  1. `aa2ced9956d2de705ae67476c09c47a6fb73ff2d`：`feat(bdd-acceptance-p3): 區段解析、案例指紋與差異輸出`（僅修改 `bdd-acceptance/tools/ac_trace.py`，+554/-32 行）
  2. `f3b16bd946a75b07dbfb9850869dc79639c408d0`：`fix(bdd-acceptance-p3): mark_red_commit 與 implement 支援同一 fixture 多次呼叫`（僅修改 `bdd-acceptance/tools/tests/helpers.py`，+2/-2 行）
- **實作摘要（`ac_trace.py`，保留既有 `table_cells` 不動）**：
  - 資料結構：`Section`、`TableRow`、`DiffResult`；`Spec` 新增 `sections`、`Case` 新增 `scenario`/`cells`、`Approval` 新增 `prev_version`/`prev_hash`/`table`/`diff_rows`/`legacy`。
  - 規格解析與正規化：`decode_spec`（`utf-8-sig`）、`spec_lines`（僅 CRLF→LF 與 `\n` 切行）、`spec_cells`（只去 `" \t"` 並保留行尾 `|` 空字串）、`read_spec_blob`（`git -C <repo> cat-file blob <sha>` 位元組輸出）、`parse_spec_text`、`parse_spec`（支援 fenced code block、四種區段分類、設計 6.1 封閉四項正規化與 S12 結構驗證）。
  - 指紋與差異：`common_for`、`fingerprints`（案例三段式結構化 SHA-256 與區段指紋）、`parse_approval(..., role=...)`（`--prev` 擋下有「前一版」卻無「指紋表」者，一般模式暫維持相容至 Task 6）、`table_from_legacy`、`id_rule_violations`（S15_1–S15_6）、`compute_diff`、`render_diff`；`build_parser`/`run` 新增唯讀 `--diff`／`--prev`（禁 `--report`）並調整 `--approval`/`--manifest`/`--tests` 為依模式必填。
- **測試基礎設施 2 行修正（`helpers.py`，供 Codex M6 及 4.4 第 4 項審查）**：
  - 緣由：實作 `--diff` 後，既有測試 `test_ACT_S20_5_selects_matching_fingerprint_report`（`test_red_fingerprint.py:223, 227`）首次執行至第二次 `stage_with_red(fx)`；因 `helpers.mark_red_commit`（L450）與 `implement`（L456）寫入固定字串 `"紅燈基準\n"`／`"實作\n"`，同一 fixture 第二次呼叫時工作樹無變更而使 `git commit` 退出碼 1（ERROR）。
  - 修正：經主控／整合者核准於 commit `f3b16bd` 僅調整 L450 與 L456，改為附加 `fx.head()[:12]`（`"紅燈基準 %s\n" % fx.head()[:12]` 與 `"實作 %s\n" % fx.head()[:12]`）；未更動任何測試檔、測試名稱、`test-manifest.md` 或斷言。
- **M6 完整自動化驗收實測（於 `f3b16bd` 執行）**：
  - `test_fingerprint.py`：`Ran 31 tests in 12.938s` / `OK`
  - `test_diff.py`：`Ran 24 tests in 12.179s` / `OK`
  - `test_spec_sections.py`：`Ran 9 tests in 3.756s` / `OK`
  - AST 片段 D 禁用檢查（`splitlines(`、`text=True`、`git_out(`、`.strip()`）：`AST_FRAGMENT_D=OK`（退出碼 0）
  - 真實規格 `--diff --spec bdd-acceptance/tools/acceptance-spec.md --prev $R/acceptance-approval-v1.md`：
    - 摘要行：`- 摘要：新增 80、修改 3、移除 0、未變 50；區段變動：開頭、案例展開檢查清單`
    - `修改` 僅 `ACT_S02_4`、`ACT_S08_2`、`ACT_S08_5`；`新增` 僅 `ACT_S12`–`ACT_S22`（80 筆）；`區段修改` 僅 `區段：開頭`、`區段：案例展開檢查清單`；無 `移除`／`區段移除`（`REAL_SPEC_DIFF=OK`）
  - 全套探索（`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`）：`Ran 267 tests in 171.343s` / `FAILED (failures=99)`（0 ERROR；既有 89 測試中僅 `test_ACT_S02_4_spec_changed_after_approval` 與 `test_ACT_S08_5_integration_test_file_changed` 失敗）
  - 工作樹狀態：`git status --porcelain --untracked-files=all` 為空，`M6_ACCEPTANCE_EXIT=0`
- **下一步**：送 Codex M6 審計後，啟動 M7（p3 Task 6：新格式核准紀錄與所有模式的核對）。

---

## M7（p3 Task 6：新格式核准紀錄與所有模式的核對）
- **分支／SHA**：`feat/bdd-acceptance-p3-per-case` @ `2bf5dc56e5342b0c528e34d8f17eb705610cc870`（已推送至 `origin`）
- **修改檔案**：
  1. `bdd-acceptance/tools/ac_trace.py`（+153/-19 行，保留 `table_cells` 不動，AST 片段 D 通過）
  2. `bdd-acceptance/tools/tests/helpers.py`（`git diff HEAD~1 HEAD --numstat` 精確為 `1+1`：僅將 `RECORD_FORMAT_DEFAULT = "legacy"` 改為 `"table"`）
- **實作摘要**：
  - `parse_approval(path: Path, role: str = "current")`：舊格式只在 `"prev"`／`"chain"` 接受，`"current"` 拋 `UsageError`（含 `需要新格式`）；任何角色有「前一版」欄卻無「指紋表」一節皆拋 `UsageError`；新格式驗證 `版本`（`^v[1-9][0-9]*$`）、`規格 commit`（`^[0-9a-fA-F]{40}$`）、`v2+` 必填 `前一版` 與 40 碼十六進位 `前一版雜湊`、`## 指紋表` 無重複項目／`狀態` 必為 `有效` 或 `作廢`／`核准於` 符合 `^v[1-9][0-9]*$`；依 `gate-p3-r1.md` 提醒，`role == "chain"` 時不於解析期因 `核准於 > 版本` 拋 `UsageError`，保留給 M9 `verify_chain` 產出結束碼 1（`ACT_S22_7`）。
  - `spec_repo(spec_path: Path) -> Path` 與 `Context` 新增 `spec_repo`、`fingerprints` 欄位。
  - `approval_findings(ctx)`：核對使用者原話（版本號邊界正則 + 規格 commit 前 7 碼不分大小寫）、規格與指紋表（案例與非情境區段之未核准／修改／移除／作廢重用）、規格 commit 存在性（`git -C spec_repo cat-file -e <commit>^{commit}`）、祖先關係（`git -C ctx.root merge-base --is-ancestor <commit> HEAD`）、從規格 commit 經 `rev-parse` + `read_spec_blob` + `parse_spec_text` + `fingerprints` 重算比對 `有效` 項目；接進 `--coverage-only`、`--red`、`--run`、`--run --regression`。
  - 移除 `coverage_findings` 與 `run` 中兩處 `spec-hash-mismatch`／`規格雜湊不符` 判定（執行資訊「規格雜湊」一行保留）。
- **既有測試於 `RECORD_FORMAT_DEFAULT = "table"` 下之確認**：
  - 未修改任何測試檔：`test_ACT_S04_3_execution_info_in_report`、`test_ACT_S05_9_spec_modified_after_approval`、`test_ACT_S09_3_exception_revoked_in_new_version`、`test_ACT_S02_1_crlf_inputs_parse_same` 與 `test_ACT_S02_4_*` 全數通過。
- **M7 完整自動化驗收實測（commit 後於 `2bf5dc5` 執行）**：
  - `helpers.py`：`RECORD_FORMAT_DEFAULT = "table"` 且 `git diff HEAD~1 HEAD --numstat` = `1+1`
  - `test_approval_format.py`：13/13 `OK`
  - `test_coverage.py`：15/15 `OK`
  - 全套探索（`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`）：`Ran 267 tests in 186.297s` / `FAILED (failures=64)`（**203 通過、64 FAIL、0 ERROR**）
    - 剩餘 64 筆失敗皆屬預期尚未實作之項目：`ACT_S21_*`（18）、`ACT_S20_*`（8）、`ACT_S22_*`（23）、`ACT_S19_*`（11）、`ACT_S08_5`（1）、`ACT_S17_5_cases`（1）、`ACT_S18_2_not_ancestor_cases`（1）、以及 **`test_ACT_S18_4_synced_by_merge`（1）**。
    - `test_ACT_S18_4_synced_by_merge` 說明：該測試於 `v2` 核准（新增非情境區段 `## 索取清單`）後沿用 `v1` 紅燈報告執行 `--run`，目前因 `bind_red_evidence` 仍比對整份 `spec_hash`（須待 **M8 / p3 Task 7** 改為 `fingerprint_at_blob` 以案例指紋比對），故於 M7 屬預期失敗（主控已同步更新 `milestones.md` M7 排除清單納入 `ACT_S18_4`）。原預留至 M8 之 `ACT_S18_7` 已提前通過。
  - `! grep -q 'spec-hash-mismatch'`、`! grep -q '規格雜湊不符'`、AST 片段 D 檢查全數通過
  - 工作樹狀態：`git status --porcelain --untracked-files=all` 為空，`M7_ACCEPTANCE_EXIT=0`
- **下一步**：送 Codex M7 審計後，啟動 M8（p3 Task 7：規格檔三項檢查、`fingerprint_at_blob` 與 `bind_red_evidence` 指紋綁定、`_trace_red` 跨階段差異、`ACT_S19_4` mutation）。

---

## M8（p3 Task 7：規格檔三項檢查、紅燈證據指紋綁定、跨階段測試檔差異、`ACT_S19_4` mutation）
- **分支／SHA**：`feat/bdd-acceptance-p3-per-case` @ `aba57c35604f3ae7e3f729609ee842490d806d64`（已推送至 `origin`）
  1. Commit 1：`a472f62a820f6a40bc1a4e8e582f5c8e01c4ed81` — `fix(bdd-acceptance-p3): test_red_fingerprint 產生 v2 紅燈前更新 approval_path`（僅修改 `bdd-acceptance/tools/tests/test_red_fingerprint.py`，+5/-0 行）
  2. Commit 2：`aba57c35604f3ae7e3f729609ee842490d806d64` — `feat(bdd-acceptance-p3): 規格檔檢查與以指紋綁定紅燈證據`（僅修改 `bdd-acceptance/tools/ac_trace.py`，+125/-21 行；`git diff --name-only HEAD~1 HEAD` = `bdd-acceptance/tools/ac_trace.py`）
- **實作摘要（`ac_trace.py`，保留 `table_cells` 不動）**：
  - `spec_file_findings(spec_path, spec_hash, s_repo, raw_spec)` 與 `render_spec_file_rejected`：於規格檔所屬 git repo（`spec_repo(spec_path)`，支援跨 worktree 與子目錄路徑）各自獨立執行三項檢查（`ls-files --error-unmatch`、`diff --quiet HEAD`、`cat-file -e`）；任一不符時不執行 `execute`、stdout 輸出該模式標題＋`結論：不通過`＋`## 發現`（含 `spec_file_findings` 與 `approval_findings`）、無證據區塊與測試結果、不寫入 `--report`（不建立檔案或上層目錄，已存在檔案維持不變）、回傳結束碼 `1`。其他檔案有未 commit 修改時 `ACT_S04_1` 行為不變。
  - `fingerprint_at_blob(repo, blob, case_id)`：經 `read_spec_blob`、`parse_spec_text`、`fingerprints` 計算並快取 `(str(repo), blob)` 解析結果；blob 為空、取不到、無法解碼／解析或不含 `case_id` 時回傳 `None`，絕不改用目前規格；通過 AST Fragment D（不含 `splitlines(`、`text=True`、`git_out(`、`.strip()`）。
  - `bind_red_evidence`：改以 `fingerprint_at_blob(s_repo, d.get("spec_hash") or "", cid) == ctx.fingerprints.get(cid)` 比對案例指紋；多份紅燈報告時僅採用指紋相符者並於證據表印出採用路徑；`ACT_S18_4_synced_by_merge` 與 `ACT_S20_1`–`ACT_S20_7` 全數通過。
  - `_trace_red`：跨階段追溯後改呼叫 `git diff --stat rs HEAD -- *sources`，將 stat 輸出（含 `<測試檔路徑> |` 與完整 40 碼 `Reviewed-SHA`）寫入 `notes` 並回傳 `"fail": None`。
- **紅燈後測試準備漏洞修正說明（`test_red_fingerprint.py` 5 行，經主控依 `plan.md:389` 核准，供 4.4 額外要求第 4 項審查）**：
  - 緣由：`ACT_S20_1_row_added`、`ACT_S20_3_case_not_in_blob`、`ACT_S20_5_selects_matching_fingerprint_report` 於 `v2 = fx.approve("v2", [])` 後呼叫 `red_evidence(fx, ...)`／`stage_with_red(fx, ...)` 時未更新 `fx.approval_path = v2`（且前兩者呼叫 `add_test` 後未將新增列同步至記憶體內的 `fx.manifest`），致使 `--red` 仍以 `v1` 核准紀錄核對 `v2` 規格或漏跑新增測試；在 M5 紅燈階段因停在 `make(self)` 之 `差異輸出不可用` 而未暴露。
  - 修正：於 `test_red_fingerprint.py` L40、L42、L180、L182、L229 補上 3 行 `fx.approval_path = v2` 與 2 行 `fx.manifest = list(fx.manifest) + [...]`（採方案 A，未修改 `helpers.py`、測試名稱、`test-manifest.md` 或任何斷言）。
- **`ACT_S19_4` 自動化 Mutation 驗證（Task 7 Step 4）**：
  - 輸出檔：`/Users/eason/playground/workflow-records/bdd-acceptance/mutation-s19-4-p3.txt`（未於 `workflow-records` commit，待整合者提交）。
  - 暫時停用第三項檢查（`git cat-file -e`）實測：`Ran 2 tests in 1.651s` / `FAILED (failures=2)`、`0 ERROR`、`exit=1`（`_object_missing` 缺「沒有對應的物件」、`_object_missing_only` 出現 `AssertionError: 0 != 1`）。
  - 還原暫時修改並於 `aba57c3` 重跑 `-k test_ACT_S19_4`：`Ran 2 tests in 1.463s` / `OK`（2/2 通過）。
- **M8 完整自動化驗收實測（commit 後於 `aba57c3` 執行，皆帶 `PYTHONDONTWRITEBYTECODE=1`）**：
  - `test_red_fingerprint.py`：`Ran 14 tests in 18.942s` / `OK`
  - `test_red_binding.py`：`Ran 14 tests in 17.947s` / `OK`
  - `test_exceptions.py`：`Ran 4 tests in 4.844s` / `OK`
  - `test_spec_binding.py -k test_ACT_S19_4`：`Ran 2 tests in 1.463s` / `OK`
  - `mutation-s19-4-p3.txt` 檢查：`MUTATION_FILE_OK=2_FAIL_0_ERROR_EXIT_1`
  - `git diff --name-only HEAD~1 HEAD` = `bdd-acceptance/tools/ac_trace.py`（`HEAD_DIFF_ONLY_AC_TRACE=OK`）
  - AST 片段 D（含 `fingerprint_at_blob`）：`AST_FRAGMENT_D=OK`（退出碼 0）
  - 全套探索（`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`）：`Ran 267 tests in 187.662s` / `FAILED (failures=44)`（**223 通過、44 FAIL、0 ERROR**）；剩餘 44 筆 FAIL 皆為 M9 `--cases`/`--verify-chain` 測試（`ACT_S21_*` 18、`ACT_S22_*` 23、`ACT_S17_5_cases` 1、`ACT_S18_2_not_ancestor_cases` 1、`ACT_S19_1_cases` 1），`M8_FULL_SUITE_ACCEPTED=0`。
  - 工作樹狀態：`/Users/eason/playground/workflow-bdd-p3` `git status --porcelain --untracked-files=all` 為空。
- **下一步**：送 Codex M8 審計後，啟動 M9（p3 Task 8：`--run --cases` 與 `--verify-chain`）。

---

## M9（p3 Task 8：`--run --cases` 與 `--verify-chain`，全套 267 測試綠燈）
- **分支／SHA**：`feat/bdd-acceptance-p3-per-case` @ `c1c7e706843e99825e4b834e42315853a01d35fb`（已推送至 `origin`）
  1. Commit 1：`18ee79955d2505788f0cf4c888d7dfbf57ff39f8` — `fix(bdd-acceptance-p3): ACT_S22_5 移除案例時同步更新 fixture manifest`（僅修改 `bdd-acceptance/tools/tests/test_verify_chain.py`，+3/-0 行）
  2. Commit 2：`c1c7e706843e99825e4b834e42315853a01d35fb` — `feat(bdd-acceptance-p3): 只驗指定案例與逐版核對`（僅修改 `bdd-acceptance/tools/ac_trace.py`，+301/-42 行）
- **M8 紀錄狀態備註**：M8 之 `/Users/eason/playground/workflow-records/bdd-acceptance/mutation-s19-4-p3.txt` 已由整合者提交於 `workflow-records` commit `88b9c8f`。
- **實作摘要（`ac_trace.py`，保留 `table_cells` 不動）**：
  - 清理 M8 審計建議項：移除 `ac_trace.py:427-446` 重複定義之 `_BLOB_FP_CACHE` 與 `fingerprint_at_blob`，僅保留單一份定義。
  - `--run --cases ID [ID ...]`：`build_parser` 新增 `--cases`，`run` 擋下與 `--regression` 併用或非 `--run` 模式及不在規格中之 ID（皆拋 `UsageError` → 結束碼 `2`）；`case_views`、`judge_run`、`bind_red_evidence` 只判定指定的 `case_ids`（未指定案例測試不在結果中不標 `未執行`，共用測試依指定案例規則判定，選定案例缺紅燈／缺清單列／skip／資料模式不符仍失敗，未登記測試／孤兒 ID／JUnit 缺失損壞／測試指令非 0 結束碼／核准例外實際失敗仍結束碼 `1`，規格檔檢查不符仍不執行 `--cmd`、不寫 `--report`、結束碼 `1`）；報告模式 `"partial"` 標題為 `# 部分驗收（僅指定案例，非完整驗收）`，`## 結論與執行資訊` 列出指定案例 ID、`## 逐案例證據表` 僅列指定案例；全部通過回傳結束碼 `3`。
  - `--verify-chain RECORD [RECORD ...]`：新增 `verify_chain`、`render_chain_report`、`_compare_chain_tables`、`_compare_chain_diff`、`_diff_row_map`；嚴格唯讀（不建立任何檔案或目錄，不接受 `--report`、`--spec` 等無關參數），以目前工作目錄所在 git repo（`git rev-parse --show-toplevel`）依序核對 `v1`..`vN`：缺檔回傳結束碼 `1` 並標註該版本號，有「前一版」卻缺「指紋表」維持結束碼 `2`（`UsageError`），核對版本號逐版遞增、`prev_version`、`prev_hash`（`git hash-object`）、使用者原話（舊格式 `v1` 允許不含版本字串，新格式必含版本號與 commit 前 7 碼）、`spec_commit` 與 `spec_commit:<spec_path>` 存在性、舊格式 `v1` blob 雜湊與可解析性、新格式 `v1` 與後續版本經 `compute_diff` 重算之 `violations`（ID 規則）、`## 指紋表` 與 `## 本版差異`（以項目為鍵，忽略「來源」欄與列順序）；輸出標題 `# 逐版核對`、`結論：` 與每版一行。
- **紅燈後測試準備漏洞修正說明（`test_verify_chain.py` 3 行，經主控／整合者依 `plan.md:389` 核准，供 4.4 額外要求第 4 項審查）**：
  - 緣由：`test_ACT_S22_5_tampered_retired_row_after_verify`（`test_verify_chain.py:193`）自 `spec.md` 移除 `INV_S01_2` 並 commit 為 `v2` 規格後，未比照 `test_spec_binding.py:46-48` 同步自 fixture `manifest.md` 移除 `INV_S01_2` 該列，導致後續 `fx.ac("--coverage-only", "--approval", v2)` 依既有 `ACT_S02_3` 判定 `INV_S01_2：孤兒 ID` 而以結束碼 1 失敗（在 M5 紅燈階段因停在 `make(self)` 之 `差異輸出不可用` 而未暴露）。
  - 修正：於 `test_verify_chain.py:196-198` 補上 3 行從 fixture `manifest.md` 移除 `INV_S01_2` 該列；未更動任何測試名稱、`test-manifest.md` 或斷言。
- **M9 完整自動化驗收實測（commit 並推送至 `origin` 後於 `c1c7e70` 執行，皆帶 `PYTHONDONTWRITEBYTECODE=1`）**：
  - 全套探索（`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`）：`Ran 267 tests in 206.374s` / `OK`（**267/267 全部通過、0 FAIL、0 ERROR**）
  - `test_partial.py`：`Ran 20 tests in 22.030s` / `OK`
  - `test_verify_chain.py`：`Ran 24 tests in 17.165s` / `OK`
  - AST Fragment D（含 `fingerprint_at_blob`）：`AST_FRAGMENT_D=OK`
  - 變更範圍檢查（`git diff --name-only bdd-acceptance-base-v3 HEAD` 僅限 `ac_trace.py`、`test-manifest.md`、`tests/`）：`DIFF_SCOPE=OK`
  - `junit_runner.py` 與 `acceptance-spec.md` 未變更：`FORBIDDEN_UNCHANGED=OK`
  - 工作樹狀態：`/Users/eason/playground/workflow-bdd-p3` `git status --porcelain --untracked-files=all` 為空，`M9_ACCEPTANCE_EXIT=0`
- **下一步**：送 Codex M9 審計；通過後進入 M10（p3 Task 9 整合者：補齊 `acceptance-approval-v2.md`、逐版核對、完整驗收與 4.4–4.6）。

### M10 前半段（p3 Task 9 Steps 1–4，準備送審 4.4）
- 補齊 `acceptance-approval-v2.md`（提交於紀錄分支 `da0784d`）：
  - 以 `ac_trace.py --diff --spec bdd-acceptance/tools/acceptance-spec.md --prev $R/acceptance-approval-v1.md` 產出「本版差異」與「指紋表」，與核准之 `git diff 99fec75 0694e5d` 完全吻合（`新增 80、修改 3、移除 0、未變 50；區段變動：開頭、案例展開檢查清單`；修改僅 `ACT_S02_4`、`ACT_S08_2`、`ACT_S08_5`；無移除），填妥「來源」欄並同步「核准範圍」，版本／規格 commit／原話未改；`acceptance-approval-v1.md` 無任何新 commit。
- 驗證指令 5（逐版核對）：`git -C $REC ls-files --error-unmatch`、`git -C $REC diff --quiet HEAD` 與 `ac_trace.py --verify-chain v1 v2` 全部通過（結束碼 `0`，`結論：通過`）。
- 驗證指令 1（unittest）：267/267 `OK`（見 `m9-evidence.txt`）。
- 驗證指令 2（自我完整驗收）：`$R/acceptance-run-p3.md` 結束碼 `0`、`結論：通過`、`EV_ROWS=133`（50 個未變案例沿用 `red-p1-replay.md` 並經 `Phase bdd-acceptance-p1` / `Reviewed-SHA ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a` 追溯、81 個案例採用 `red-p3.md`、`ACT_S02_4` 8 測試與 `ACT_S08_2` 2 測試列於 `## 核准例外` 且全數通過）。
- 驗證指令 3（`sim-v0.6.sh`）：`結果：68 過 0 敗，共 68 項（預期 68 項）`。
- 送審版本：基準 SHA `0694e5dee7e975739189a4a18bea2c3aabd0ab20`（`origin/feat/bdd-acceptance`），受審 SHA `c1c7e706843e99825e4b834e42315853a01d35fb`（`origin/feat/bdd-acceptance-p3-per-case`）。

### M10 完成（p3 4.4 審查通過、4.5 squash 合併與 4.6 整合驗證）
- Codex 4.4 審查紀錄：`/Users/eason/playground/workflow-records/bdd-acceptance/review-p3-r1.md`（`審查結論：通過`，受審 SHA `c1c7e706843e99825e4b834e42315853a01d35fb`，12 項額外要求全數通過；紀錄分支 `51edf0b`）。
- 4.5 squash 合併進 `feat/bdd-acceptance`：`MERGED_SHA = 24fd6749cc495b21892d11db7b7b32df3b78bfdd`（`feat(bdd-acceptance-p3)`，trailer 經 `git interpret-trailers --parse` 核對通過）。
- 4.6 整合驗證通過並建立 `chore(verify)` commit：`a07278bf298b912bfb10aea3c8834cd311e37b2f`（`Validated-SHA: 24fd6749cc495b21892d11db7b7b32df3b78bfdd`，已推送至 `origin/feat/bdd-acceptance`）：
  - 驗證 1（unittest）：`Ran 267 tests in 198.933s` / `OK`（見 `m10-int-unittest.txt`）
  - 驗證 2（`--run` 全 133 案例）：`/Users/eason/playground/workflow-records/bdd-acceptance/acceptance-run-int-p3.md`（`結論：通過`、133 案例 = 50 沿用 `red-p1-replay.md` + 81 採 `red-p3.md` + 2 例外全通過）
  - 驗證 3（`sim-v0.6.sh`）：`結果：68 過 0 敗，共 68 項`
  - 驗證 5（`--verify-chain v1 v2`）：`結論：通過`
- p3 整合完成，可進入 M11（p2 worktree 同步 `origin/feat/bdd-acceptance`）。

### M14 結案備註（2026-12-09）
- `feat/bdd-acceptance` @ `46fb013c2db346d336b693406246d2abf2e6401d`（含 p1、p3 與 p2 整合）已通過最終 5 項完整驗證（`$R/acceptance-run-final.md`）與 Codex Final Success Audit（`$R/final-audit.md`，「審計結論：通過」，0 阻塞）。
- 備註（回應 `final-audit.md` 建議）：`workflow-bdd-p3` worktree 與 `feat/bdd-acceptance-p3-per-case` 分支於本輪（Gen 7）接手前即已移除；原紅燈 commit（`1ad912a`）與受審 commit（`c1c7e70`）仍可於本地物件庫讀取，`ac_trace.py --run` 與 `--verify-chain` 追溯全數通過。
- 止於 4.7 步驟 3 之前，等待使用者確認併入 `main` 方案。
