# Handoff: exp-breaker-spin-hardstop-p6（M6 Round 2 審查阻塞修正）

- **一句話結論**：`exp-breaker-spin-hardstop-p6` Round 2 已修復 `review-p6-r1.md` 四項詞法阻塞並補齊端到端回歸測試，10/10 BDD 與無 `--cases` 完整 `ac_trace.py --run` 皆 exit `0` 通過，已推送至遠端 SHA `26532196d91e70786a67ec5343afff0bd1787a77` 待審。
- **關鍵事實（最多 5 行）**：
  1. `/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh`：依原型重構詞法掃描器，將 `.sh`/`.bash`/`.zsh`/`.ksh` 分流至 `_shell_substantive_lines`（引號外反斜線跳脫、堆疊式跨行 `${...}`／`$(...)`／`((...))`／反引號狀態、`_parse_shell_heredoc_op` 支援分號／參數／多 heredoc／行尾續行），將 `.yml`/`.yaml` 分流至 `_yaml_substantive_lines`（追蹤 `|`/`>` 區塊純量縮排與單引號 `''` 跳脫），並維持 `_python_substantive_lines` 與未追蹤常規檔正規化不變。
  2. `/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py`：在 `test_EBSH_S04_1` 純新增 `Sub-scenario M`（M1–M5），端到端呼叫 `pre-audit.sh --run-dir` 驗證四項反例之指紋、`routing-telemetry.jsonl` 與 `hard-stop.json` 停派／入口攔截；相對 `e39e7c5` 為 `+537/-0`、相對 `d623e0d` 為 `+963/-0`。
  3. 靜態與紅線檢查：`bash -n`、`/opt/homebrew/bin/shellcheck -S warning`、`check-agent-neutrality.sh --ci`、`doc-size-gate.sh --ci`、`git diff --check`、新增行無 `<<`／`xit(` 掃描皆 exit `0`，工作樹乾淨。
  4. 動態驗收：10/10 unittest（`Ran 10 tests in 167.139s`, `OK`）與無 `--cases` 完整 `ac_trace.py --run`（`結論：通過`, 10/10 通過）皆 exit `0`。
  5. 下一步首個動作：以 `26532196d91e70786a67ec5343afff0bd1787a77` 送交獨立唯讀審查 Round 2。

- **目前狀態**：待審查（分支：`feat/exp-breaker-spin-hardstop-p6-lexical-untracked-fp`，worktree：`/Users/eason/playground/workflow-p6`，最新受審 SHA：`26532196d91e70786a67ec5343afff0bd1787a77`，Round 1 受審 SHA：`e39e7c5a2d64f161801a33760bed68a217cd85ff`）
- **基準起點**：`exp-breaker-spin-hardstop-base-v6`（`d623e0d91581996b418c25773d175aa40b9303b5`）
- **相關連結**：規劃書 `exp-breaker-spin-hardstop-plan-v1` ｜ Round 1 審查 `/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/review-p6-r1.md` ｜ M6 切片 `/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/slice-m6.md`

## 1. 已做的決定
- **Shell 專用狀態堆疊掃描（解除阻塞 1、2、3）**：於 `pre-audit.sh` 的 `run_dir_post_checks()` 導入 `_parse_shell_heredoc_op` 與 `_shell_substantive_lines`，以顯式 `stack` 追蹤 `cmd`、`cmdsub`、`backtick`、`arith`、`param`、`sq`、`ansic`、`dq` 狀態。引號外反斜線先於 `#` 處理並更新 `at_tok_start`，使 `a\ #one` 與 `\#one` 保留為有效差異，同時防止 `echo \"`／`echo \'` 開啟字串造成純註解漏停；`param` 狀態跨行維持並放行內層 `$(...)` 註解剝離，修正 `${v:-\n#one}` 誤刪；`_parse_shell_heredoc_op` 放行 `;`／參數／行尾 `\` 續行與多組 `pending_heredocs` 佇列，同時於 `arith` 排除 `$(( 1 << 2 ))`。內嵌 Python 維持以 `\x3c\x3c` 代替字面小於符號。
- **YAML 專用區塊純量掃描（解除阻塞 4）**：新增 `_yaml_has_unquoted_mapping_colon`、`_yaml_effective_block_indent`、`_yaml_detect_block_header` 與 `_yaml_substantive_lines`，依 `|`/`>`/`+-`/`1-9` 標題與序列 `-`／映射 `:` 有效縮排追蹤多行區塊字串及 `''` 單引號跳脫；區塊內 `#zero`／`#one` 完整保留，區塊外與標題尾端 `# comment` 修改正確收斂為 `EMPTY`。
- **其餘語言與介面維持**：更新 `_detect_lang_family`（新增 `yaml`、`toml`、`go`、`shell` 分流）、`_has_closing_delim_on_line(..., raw=False)`、`_RUST_RAW_STR_RE` 與 `_scan_substantive_lines`；保留 `_python_substantive_lines`、`substantive_text_lines`、`hash_line_seq`、`fingerprint_text_pair`、`_git_clean_env`、`is_git_binary_attr`、`fingerprint_untracked_regular` 既有介面與行為。
- **零刪減端到端回歸測試（`v5-4`）**：於 `tests/test_exp_breaker_spin_hardstop_p4_bdd.py` 純新增 `Sub-scenario M`（M1–M5），涵蓋 `src/run.sh`（`a\ #zero`/`#one`/`#two`、`${v:-\n#zero}`/`#one`/`#two`、`cat <<EOF; :`）、未追蹤 `src/untracked.sh`（`echo \"`＋純註解 3 輪停派與 exit `1` 攔截）及 `src/cfg.yaml`（YAML 區塊字串保留 vs 標題外註解收斂 `EMPTY` 並 3 輪停派）。

## 2. 已驗證／未驗證
- **已驗證（皆對應最終提交 `26532196d91e70786a67ec5343afff0bd1787a77`）**：
  - `bash -n teamwork-workflow/skill/scripts/pre-audit.sh` → exit `0`
  - `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh` → exit `0`
  - `bash workflow-qa/check-agent-neutrality.sh --ci` & `bash workflow-qa/doc-size-gate.sh --ci` → exit `0`
  - 新增行無 `<<`／`xit(` 檢查與 `git diff --check d623e0d91581996b418c25773d175aa40b9303b5` → exit `0`
  - `git diff --numstat e39e7c5a2d64f161801a33760bed68a217cd85ff -- tests/test_exp_breaker_spin_hardstop_p4_bdd.py` → `537	0`；相對 `d623e0d91581996b418c25773d175aa40b9303b5` → `963	0`（零刪除）
  - `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_exp_breaker_spin_hardstop_*_bdd.py' -v` → exit `0`（`Ran 10 tests in 167.139s`, `OK`）
  - `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/exp-breaker-spin-hardstop.md --approval ../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md --manifest docs/acceptance/exp-breaker-spin-hardstop.tests.md --tests tests --red-evidence ../workflow-records/exp-breaker-spin-hardstop/red-p1.md ../workflow-records/exp-breaker-spin-hardstop/red-p2.md ../workflow-records/exp-breaker-spin-hardstop/red-p3.md ../workflow-records/exp-breaker-spin-hardstop/red-p4.md --cmd "python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_*_bdd.py' tests"` → exit `0`（`結論：通過`, 10/10 通過）
  - `git status --porcelain --untracked-files=all` → 空（exit `0`）
- **未驗證**：
  - `tests/run-all.sh`、`ai-agent-loop` 跨倉套件與 Final Audit R3 → 依工作流於 Round 2 審查通過並 squash 合併回 `feat/exp-breaker-spin-hardstop` 後執行。

## 3. 下一步
1. 整合者先 commit 並推送 `workflow-records` 分支的交接紀錄，再以 `26532196d91e70786a67ec5343afff0bd1787a77` 送交獨立唯讀審查 Round 2。
2. 審查通過後依草案 4.5／4.6 squash 合併至 `feat/exp-breaker-spin-hardstop`，執行整合驗證與 Final Audit R3。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- POSIX `/bin/bash`、Python 3.9.6（執行受測腳本與 `ac_trace.py` 須設 `PYTHONDONTWRITEBYTECODE=1`）、`/opt/homebrew/bin/shellcheck`；無外部機密或 Token 需求。
- 重現性環境說明：因隔離測試需於工作區建立 `.scratch/` 暫存目錄並於部分子套件開啟目錄描述符，受限沙盒會回報 `Operation not permitted`，須於具該目錄寫入權限之環境執行完整動態驗收。
