# Handoff: exp-breaker-spin-hardstop-p4（M4 pre-audit.sh --run-dir 閉環記帳與 >=30 組軌跡動態重播實驗，Round 3）

結論：`exp-breaker-spin-hardstop-p4`（M4）已於 Round 3 解除 `review-p4-r2.md` 唯一阻塞 `[阻塞 1]`，補齊 `.gitattributes`／`core.attributesFile` 設為 `-diff`／`binary` 之純 UTF-8 檔案有效 diff 指紋雙重閉環（`--full-index` + `diff --git` 分段與 `text_hunk_paths`／`binary_diff_paths`），部分驗收（exit `3`，`結論：通過`）通過，送交第 3 輪獨立唯讀審查。

- **目前狀態**：分支 `feat/exp-breaker-spin-hardstop-p4-rundir-replay`（worktree `/Users/eason/playground/workflow-p4`），基準 SHA `05e038362bde4d2e4ab66a23b6587d55e71adad1`（`exp-breaker-spin-hardstop-base-v4`），紅燈 commit `05612ec704a1c9aaa1f175fd7457c457afb3f5cf`，受審頂端 SHA `8d9442757e1d1bc476e57a58522eddfc4cf773c5`（全部五筆階段 commit 皆具連續 `Refs: exp-breaker-spin-hardstop-plan-v1` 與 `Phase: exp-breaker-spin-hardstop-p4` trailer，且已推送 `origin`）。
- **已做的決定（Round 3 修正 R2 `[阻塞 1]`）**：
  - `teamwork-workflow/skill/scripts/pre-audit.sh`：產生 `$DIFF_RAW_FILE` 之三處 `git diff` 改用 `-U0 --full-index --no-color --no-ext-diff`；`run_dir_post_checks()` 依 `diff --git ` 區段解析 `cur_header`／`cur_structural`／`cur_idx`／`cur_bin`／`cur_text`／`cur_paths` 並維護 `binary_diff_paths` 與 `text_hunk_paths`。凡 `cur_is_bin` 為真（`Binary files ` 或 `GIT binary patch`）皆保留 `cur_header`、`cur_idx`、`cur_bin` 進入 `effective_lines`（單獨餵入 `diff_raw_path` 亦能由完整 `index` 雜湊區分版本）；`changed_path` 迴圈對一般檔案改以 `(rel in binary_diff_paths) or (rel not in text_hunk_paths) or NUL or UTF-8 decode error` 觸發 `BIN\t<rel>\t<mode>\t<sha256>`，同時保留一般文字 `@@` hunk 之純註解 `#`／`//` 與空白過濾。
  - `tests/test_exp_breaker_spin_hardstop_p4_bdd.py`：純新增（相對紅燈 commit `+434 / -0`、相對 `af6adb9` `+183 / -0`，零刪減既有斷言）`test_EBSH_S04_1` Sub-scenario D（`.gitattributes` `*.dat -diff` 純 UTF-8 檔案兩輪異動不誤判 `EMPTY` 且不觸發硬停派、第 3 輪相同內容觸發 `no_progress_rounds:`）與純註解對照 `fx_e`（維持 `diff_fingerprint == "EMPTY"`）。
- **已驗證／未驗證**：
  - `bash -n teamwork-workflow/skill/scripts/pre-audit.sh`、`/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh`、`bash workflow-qa/check-agent-neutrality.sh --ci`、`bash workflow-qa/doc-size-gate.sh --ci`：皆 exit `0`，新增行零 `<<`、零機械紅旗關鍵字、零代理品牌詞。
  - `PYTHONDONTWRITEBYTECODE=1 bash tests/scan-quiet.sh python3 -m unittest tests/test_exp_breaker_spin_hardstop_p4_bdd.py`：exit `0`（`Ran 4 tests`，含 `EBSH_S05_2` 五項品質與子系統套件）。
  - `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run --cases EBSH_S04_1 EBSH_S04_2 EBSH_S05_1 EBSH_S05_2 ... --report ../workflow-records/exp-breaker-spin-hardstop/acceptance-run-p4.md`：exit `3`（`結論：通過`，`HEAD：8d9442757e1d1bc476e57a58522eddfc4cf773c5`，`.scratch/exp-breaker-spin-hardstop/report.json` 存在，`git status --porcelain --untracked-files=all` 為空）。
  - 未驗證項目：squash 合併後於整合分支執行無 `--cases`／無 `--regression` 之完整 10/10 `ac_trace.py --run`、`tests/run-all.sh` 與 `invoke-auditor.sh --mode final` 將於 4.6 執行。
- **下一步**：執行 `invoke-reviewer.sh --round 3` 審查 `8d9442757e1d1bc476e57a58522eddfc4cf773c5`，通過後 squash 合併進 `feat/exp-breaker-spin-hardstop` 並執行 4.6 整合驗證與 Final Audit。
- **環境設定**：POSIX `/bin/bash`（相容 macOS Bash 3.2，零新增 heredoc）、Python 3.9+（全程 `PYTHONDONTWRITEBYTECODE=1`），零機密環境變數。
- **相關連結**：
  - 審查紀錄：`/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/review-p4-r1.md`、`/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/review-p4-r2.md`
  - 持久化實驗數據報告：`/Users/eason/playground/workflow-p4/.scratch/exp-breaker-spin-hardstop/report.json`
  - 核准與驗收證據：`/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md`、`red-p4.md`、`acceptance-run-p4.md`
