# Handoff: exp-breaker-spin-hardstop-p6（M6 Round 3 審查阻塞修正）

- **一句話結論**：`exp-breaker-spin-hardstop-p6` Round 3 已解除 `review-p6-r2.md` 兩項詞法阻塞並補齊 `Sub-scenario N` 端到端回歸測試，10/10 BDD 與無 `--cases` 完整 `ac_trace.py --run` 皆 exit `0` 通過，已推送至遠端 SHA `4fe81f9475926f6f69452bd51b7b92e3c3b14b99` 待審。
- **關鍵事實（最多 5 行）**：
  1. `/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh`：同步原型實作 `_extract_shell_backtick`（雙階段 POSIX 反斜線解跳脫＋遞迴呼叫 `_shell_substantive_lines`）、`_yaml_substantive_lines`（`at_node_start`／`flow_depth`／`flow_in_plain`／`plain_min_cont_indent` 區分 plain scalar 與節點起點引號字串）、`_yaml_has_unquoted_mapping_colon`、`_detect_lang_family`（`.rs` 獨立分流 `"rust"`）、`_RUST_CHAR_RE` 與 `_scan_substantive_lines`。
  2. `/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py`：在 `test_EBSH_S04_1` 純新增 `Sub-scenario N`（N1a–N1c、N2a–N2c），以真實寫檔呼叫 `pre-audit.sh --run-dir` 驗證反引號內單雙引號保留 vs 純註解停派，以及追蹤／未追蹤 YAML plain scalar 撇號純註解停派 vs flow 引號字串放行；相對 `2653219` 為 `+572/-0`、相對 `d623e0d` 為 `+1535/-0`。
  3. 靜態與紅線檢查：`bash -n`、`/opt/homebrew/bin/shellcheck -S warning`、`check-agent-neutrality.sh --ci`、`doc-size-gate.sh --ci`、`git diff --check` 與新增行無 `<<`／`xit(` 掃描皆 exit `0`，工作目錄乾淨。
  4. 動態驗收：10/10 unittest（`Ran 10 tests in 191.541s`, `OK`）與無 `--cases` 完整 `ac_trace.py --run`（`結論：通過`, 10/10 通過，HEAD `4fe81f9475926f6f69452bd51b7b92e3c3b14b99`）皆 exit `0`。
  5. 下一步首個動作：整合者 commit 並推送 `workflow-records` 後，以 `4fe81f9475926f6f69452bd51b7b92e3c3b14b99` 送交獨立唯讀審查 Round 3。

- **目前狀態**：待審查（分支：`feat/exp-breaker-spin-hardstop-p6-lexical-untracked-fp`，worktree：`/Users/eason/playground/workflow-p6`，最新受審 SHA：`4fe81f9475926f6f69452bd51b7b92e3c3b14b99`，Round 2 受審 SHA：`26532196d91e70786a67ec5343afff0bd1787a77`，Round 1 受審 SHA：`e39e7c5a2d64f161801a33760bed68a217cd85ff`）
- **基準起點**：`exp-breaker-spin-hardstop-base-v6`（`d623e0d91581996b418c25773d175aa40b9303b5`）
- **相關連結**：規劃書 `exp-breaker-spin-hardstop-plan-v1` ｜ Round 2 審查 `/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/review-p6-r2.md` ｜ M6 切片 `/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/slice-m6.md`

## 1. 已做的決定
- **Shell 反引號雙階段解跳脫與遞迴詞法解析（解除 R2 阻塞 1）**：移除舊版平鋪式 `backtick` 分支，新增 `_extract_shell_backtick(lines, start_line_idx, start_col, in_dquote)` 依外層是否位於雙引號內區分 `special_esc`（`("\\", "$", "`", "\"")` vs `("\\", "$", "`")`）執行 POSIX 解跳脫並處理行尾續行，再以 `_depth + 1`（上限 8 層）遞迴交由 `_shell_substantive_lines` 解析內層單引號、雙引號、參數展開與註解。多行反引號若跨行仍以換行分段寫回輸出緩衝區並保留多行字串行結構。
- **YAML plain scalar 與節點起點引號區分（解除 R2 阻塞 2）**：改寫 `_yaml_substantive_lines` 與 `_yaml_has_unquoted_mapping_colon`，追蹤 `at_node_start`、`flow_depth`、`flow_in_plain` 與 `plain_min_cont_indent`。只有位於節點起點（行首、`---`、`- `、`? `、`: `、flow 容器 `[`/`{`/`,`/JSON `:`、tag `!` 或 anchor `&` 之後）的 `'`／`"` 才會開啟跨行引號字串；plain scalar 內的撇號（如 `don't`、跨行 `hello\n  'world`）與嵌入雙引號保持 `in_plain_scalar`，確保行尾或次行 `# comment` 正常剝離收斂，而 flow 容器與 tagged scalar 內的引號字串仍保留 `#` 差異。
- **Rust 獨立詞法分流**：於 `_detect_lang_family` 將 `.rs` 分流至 `"rust"`，新增 `_RUST_CHAR_RE` 識別 `'x'`／`b'x'` 字元字面值，避免 `'a` 生命週期註記干擾雙引號字串內的撇號判斷。
- **零刪減端到端回歸測試（`v5-4`）**：於 `tests/test_exp_breaker_spin_hardstop_p4_bdd.py` 純新增 `Sub-scenario N`（N1a–N1c、N2a–N2c），以隔離 Git repo 呼叫真實 `pre-audit.sh --run-dir` 驗證指紋、`routing-telemetry.jsonl`、`hard-stop.json`（含 `no_progress_rounds:`）與第 3 輪入口 exit `1` 攔截，既有程式碼零刪改（`+572/-0`）。

## 2. 已驗證／未驗證
- **已驗證（皆對應最終提交 `4fe81f9475926f6f69452bd51b7b92e3c3b14b99`）**：
  - `bash -n teamwork-workflow/skill/scripts/pre-audit.sh` → exit `0`
  - `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh` → exit `0`
  - `bash workflow-qa/check-agent-neutrality.sh --ci`（12 targets checked, 1 exempted）& `bash workflow-qa/doc-size-gate.sh --ci` → exit `0`
  - `git diff --check d623e0d91581996b418c25773d175aa40b9303b5` 與新增行無 `<<`／`xit(` 掃描 → exit `0`（`NO_FORBIDDEN_PATTERNS`）
  - `git diff --numstat 26532196d91e70786a67ec5343afff0bd1787a77 -- tests/test_exp_breaker_spin_hardstop_p4_bdd.py` → `572	0`；相對 `d623e0d91581996b418c25773d175aa40b9303b5` → `1535	0`
  - `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_exp_breaker_spin_hardstop_*_bdd.py' -v` → exit `0`（`Ran 10 tests in 191.541s`, `OK`）
  - `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/exp-breaker-spin-hardstop.md --approval ../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md --manifest docs/acceptance/exp-breaker-spin-hardstop.tests.md --tests tests --red-evidence ../workflow-records/exp-breaker-spin-hardstop/red-p1.md ../workflow-records/exp-breaker-spin-hardstop/red-p2.md ../workflow-records/exp-breaker-spin-hardstop/red-p3.md ../workflow-records/exp-breaker-spin-hardstop/red-p4.md --cmd "python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_*_bdd.py' tests"` → exit `0`（`結論：通過`, 10/10 通過）
  - `git status --porcelain --untracked-files=all` → 空（exit `0`）
- **未驗證**：
  - `tests/run-all.sh`、`ai-agent-loop` 跨倉套件與 Final Audit R3 → 依工作流於 Round 3 審查通過並 squash 合併回 `feat/exp-breaker-spin-hardstop` 後執行。

## 3. 下一步
1. 整合者先在 `workflow-records` commit 並推送本交接紀錄，再以 `4fe81f9475926f6f69452bd51b7b92e3c3b14b99` 送交獨立唯讀審查 Round 3。
2. 審查通過後依草案 4.5／4.6 squash 合併至 `feat/exp-breaker-spin-hardstop`，執行整合驗證與 Final Audit R3。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- POSIX `/bin/bash`、Python 3.9.6（執行受測腳本與 `ac_trace.py` 須設 `PYTHONDONTWRITEBYTECODE=1`）、`/opt/homebrew/bin/shellcheck`；無外部機密或 Token 需求。
- 隔離測試與 `ac_trace.py --run` 需於工作區建立 `.scratch/` 暫存目錄，受限沙盒會觸發 `Operation not permitted`，需於允許寫入該 worktree `.scratch/` 之環境執行完整動態驗收。
