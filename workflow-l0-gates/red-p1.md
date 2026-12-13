# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_workflow_l0_gates_*_bdd.py' tests
- 開始：2026-12-13T16:13:15.417+08:00
- 結束：2026-12-13T16:13:16.145+08:00
- 測試指令結束碼：1
- HEAD：365db4b9ffb487ad5d8dd2820a1e0f59d72900dc
- 規格：docs/acceptance/workflow-l0-gates.md
- 規格雜湊：bcbbca38bc2e07b3ee950cfcdc82f25269daa659
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-l0-p1/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：e51f3325bf662f9a2199145ea9eca1ab5c89b46d
- ac_trace.py 所在 commit：365db4b9ffb487ad5d8dd2820a1e0f59d72900dc
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-l0-p1/.scratch/ac-runs/8f77170d

## 紅燈結果

- WFL0_S01_1｜test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_1_red_phase_trailer_and_cross_squash_trace_zero_exceptions｜failure｜AssertionError｜2 != 0 : --red --phase failed:
- WFL0_S01_2｜test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_2_red_phase_mismatch_blocks_and_omitted_phase_compat_warns｜failure｜AssertionError｜2 != 1 : expected exit 1 on missing Phase:
- WFL0_S01_3｜test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_3_bdd_skill_documents_phase_trailer_and_passes_qa_gates｜failure｜AssertionError｜'Phase:' not found in '## 3. 流程六步\n\n1. **撰寫驗收規格**：依 `../templates/acceptance-spec.md` 寫定 `docs/acceptance/<topic>.md`（專案已有慣例時沿用），含情境（Gherkin）、案例與預期結果、八項案例展開檢查清單、資料計畫、索取清單、人工例外申請。\n2. **commit 規格 → 產待核准差異 → 呈交並【停下來等使用者核准】→ 完成核准紀錄 → 逐版核對**：\n - 先 commit 規格（走 `git-branch-workflow` 時必須 commit 在整合分支 `feat/<topic>`）。\n - 核准前執行 `ac_trace.py --diff`（`v2` 起帶 `--prev <上一版核准紀錄>`）產出待核准的「本版差異」與「指紋表」（v5 規範：行為狀態為「既有」且被修改的案例會標為 `修改（既有，不要求紅燈）`）。\n - 連同差異清單（含每筆區段變動、「修改（既有，不要求紅燈）」標記）、各變動「來源」說明與「核准範圍」摘要呈交使用者，並**停下來等使用者核准**，不得自行代為核准或先展開測試與實作。\n - 依 `../templates/approval.md` 與使用者原話完成核准紀錄（貼入 `--diff` 產出的「本版差異」與「指紋表」，填入「核准日期」、逐字記錄含版本號與規格 commit 至少前 7 碼的「使用者原話」、補齊「來源」欄與同步「核准範圍」）。走 `git-branch-workflow` 時放紀錄分支 `<topic>/acceptance-approval-v<N>.md`，否則放 `docs/acceptance/approvals/<topic>-v<N>.md`。\n - 執行 `ac_trace.py --verify-chain` 從 `v1` 核對歷史鏈到最新版。\n3. **規劃（`writing-plans`）**：每個 task 標明要讓哪些案例 ID 由紅轉綠；**文件之間引用案例一律用案例 ID，不用行號**。\n4. **逐案例／逐批案例建立紅燈證據**：撰寫測試並登記至測試清單（`docs/acceptance/<topic>.tests.md`，依 `../templates/test-manifest.md`）→ commit → 執行 `ac_trace.py --red <案例 ID...>` 留下紅燈證據。\n5. **TDD 實作**：實作並 commit → 開發中可用 `ac_trace.py --run --cases <ID...>` 部分驗收（指定案例全過時結束碼為 `3`，非 `0`）。重複步驟 4–5 至全部案例完成。\n6. **完整驗收**：執行 `ac_trace.py --run`（**不帶 `--cases`、`--regression`**），加上 `ac_trace.py --verify-chain` 核對歷史鏈，留下綠燈報告。\n\n---\n\n' : Section 3 must document Phase: trailer
- WFL0_S02_1｜test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_1_verify_trailers_accepts_valid_squash_skip_report_and_red_commit｜failure｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p1/git-branch-workflow/skill/scripts/verify-trailers.sh
- WFL0_S02_2｜test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_2_verify_trailers_rejects_broken_trailers_mismatch_and_bad_args｜failure｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p1/git-branch-workflow/skill/scripts/verify-trailers.sh

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "當時執行", "head": "365db4b9ffb487ad5d8dd2820a1e0f59d72900dc", "spec_path": "docs/acceptance/workflow-l0-gates.md", "spec_hash": "bcbbca38bc2e07b3ee950cfcdc82f25269daa659", "approval_version": "v1", "cases": {"WFL0_S01_1": [{"test": "test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_1_red_phase_trailer_and_cross_squash_trace_zero_exceptions", "result": "failure", "type": "AssertionError", "message": "2 != 0 : --red --phase failed:"}], "WFL0_S01_2": [{"test": "test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_2_red_phase_mismatch_blocks_and_omitted_phase_compat_warns", "result": "failure", "type": "AssertionError", "message": "2 != 1 : expected exit 1 on missing Phase:"}], "WFL0_S01_3": [{"test": "test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_3_bdd_skill_documents_phase_trailer_and_passes_qa_gates", "result": "failure", "type": "AssertionError", "message": "'Phase:' not found in '## 3. 流程六步\\n\\n1. **撰寫驗收規格**：依 `../templates/acceptance-spec.md` 寫定 `docs/acceptance/<topic>.md`（專案已有慣例時沿用），含情境（Gherkin）、案例與預期結果、八項案例展開檢查清單、資料計畫、索取清單、人工例外申請。\\n2. **commit 規格 → 產待核准差異 → 呈交並【停下來等使用者核准】→ 完成核准紀錄 → 逐版核對**：\\n   - 先 commit 規格（走 `git-branch-workflow` 時必須 commit 在整合分支 `feat/<topic>`）。\\n   - 核准前執行 `ac_trace.py --diff`（`v2` 起帶 `--prev <上一版核准紀錄>`）產出待核准的「本版差異」與「指紋表」（v5 規範：行為狀態為「既有」且被修改的案例會標為 `修改（既有，不要求紅燈）`）。\\n   - 連同差異清單（含每筆區段變動、「修改（既有，不要求紅燈）」標記）、各變動「來源」說明與「核准範圍」摘要呈交使用者，並**停下來等使用者核准**，不得自行代為核准或先展開測試與實作。\\n   - 依 `../templates/approval.md` 與使用者原話完成核准紀錄（貼入 `--diff` 產出的「本版差異」與「指紋表」，填入「核准日期」、逐字記錄含版本號與規格 commit 至少前 7 碼的「使用者原話」、補齊「來源」欄與同步「核准範圍」）。走 `git-branch-workflow` 時放紀錄分支 `<topic>/acceptance-approval-v<N>.md`，否則放 `docs/acceptance/approvals/<topic>-v<N>.md`。\\n   - 執行 `ac_trace.py --verify-chain` 從 `v1` 核對歷史鏈到最新版。\\n3. **規劃（`writing-plans`）**：每個 task 標明要讓哪些案例 ID 由紅轉綠；**文件之間引用案例一律用案例 ID，不用行號**。\\n4. **逐案例／逐批案例建立紅燈證據**：撰寫測試並登記至測試清單（`docs/acceptance/<topic>.tests.md`，依 `../templates/test-manifest.md`）→ commit → 執行 `ac_trace.py --red <案例 ID...>` 留下紅燈證據。\\n5. **TDD 實作**：實作並 commit → 開發中可用 `ac_trace.py --run --cases <ID...>` 部分驗收（指定案例全過時結束碼為 `3`，非 `0`）。重複步驟 4–5 至全部案例完成。\\n6. **完整驗收**：執行 `ac_trace.py --run`（**不帶 `--cases`、`--regression`**），加上 `ac_trace.py --verify-chain` 核對歷史鏈，留下綠燈報告。\\n\\n---\\n\\n' : Section 3 must document Phase: trailer"}], "WFL0_S02_1": [{"test": "test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_1_verify_trailers_accepts_valid_squash_skip_report_and_red_commit", "result": "failure", "type": "AssertionError", "message": "False is not true : missing script: /Users/eason/playground/workflow-l0-p1/git-branch-workflow/skill/scripts/verify-trailers.sh"}], "WFL0_S02_2": [{"test": "test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_2_verify_trailers_rejects_broken_trailers_mismatch_and_bad_args", "result": "failure", "type": "AssertionError", "message": "False is not true : missing script: /Users/eason/playground/workflow-l0-p1/git-branch-workflow/skill/scripts/verify-trailers.sh"}]}, "tool": {"path": "/Users/eason/playground/workflow-l0-p1/bdd-acceptance/tools/ac_trace.py", "commit": "365db4b9ffb487ad5d8dd2820a1e0f59d72900dc", "hash": "e51f3325bf662f9a2199145ea9eca1ab5c89b46d", "outside_worktree": false}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
