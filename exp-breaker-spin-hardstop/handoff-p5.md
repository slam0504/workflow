# Handoff: exp-breaker-spin-hardstop-p5（M5 Round 3）

- **一句話結論**：`exp-breaker-spin-hardstop-p5` Round 3 已解除 `review-p5-r2.md` 的純新增鄰接註解指紋偏移阻塞，10/10 BDD 與完整 `ac_trace.py --run` 全過，已推送頂端 SHA `84359cefcd65e2f71bd66f11df454be82df7dcf0` 待審。
- **關鍵事實（最多 5 行）**：
  1. `teamwork-workflow/skill/scripts/pre-audit.sh`：三處 `$DIFF_RAW_FILE` diff 補齊 `--no-renames`；`run_dir_post_checks()` 傳入 `"$RESOLVED_BASE"`（`sys.argv[1:18]`），改以 `substantive_text_lines`、`hash_line_seq`、`fingerprint_text_pair` 與 `read_git_base_reg_blob` 對 UTF-8 一般文字檔計算濾除空白與 `#`/`//` 註解行後的實質行序列投影，徹底移除受 `-U0` 限制的 hunk 文字解析。
  2. `tests/test_exp_breaker_spin_hardstop_p4_bdd.py`：純新增 Sub-scenario J（相對 base `567/0`、相對 R2 `91/0`，零刪除），重現「基準 `x = 1\n# trailing comment\n` → 第 1 輪純新增 `v = 2` → 第 2 輪刪除 `# trailing comment`」反例，確認指紋完全相等並觸發 `no_progress_rounds:` 硬停派。
  3. 靜態與品質守門：`bash -n`、`/opt/homebrew/bin/shellcheck -S warning`、`check-agent-neutrality.sh --ci`、`doc-size-gate.sh --ci`、`git diff --check` 皆 exit `0`。
  4. 動態驗收：10/10 unittest（`Ran 10 tests in 120.489s`, `OK`）與無 `--cases` 之 `ac_trace.py --run`（`結論：通過`, 10/10）皆 exit `0`，`git status --porcelain --untracked-files=all` 為空。
  5. 下一步首個動作：以 `84359cefcd65e2f71bd66f11df454be82df7dcf0` 送交 Round 3 獨立唯讀審查。

- **目前狀態**：待審查（分支：`feat/exp-breaker-spin-hardstop-p5-final-audit-fix`，worktree：`/Users/eason/playground/workflow-p5`，最新 SHA：`84359cefcd65e2f71bd66f11df454be82df7dcf0`，R2 SHA：`0009eb1407c4db82c60b3ebefdf0eac9f8ae0466`，R1 SHA：`e9881614a97ca27bc845c396cc583d6f4c36c43f`）
- **基準起點**：`exp-breaker-spin-hardstop-base-v5`（`e073d15ae76abfac917d54758f1ee8352b0f3b7a`）
- **相關連結**：規劃書 `exp-breaker-spin-hardstop-plan-v1` ｜ R2 審查 `/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/review-p5-r2.md` ｜ R1 審查 `/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/review-p5-r1.md`

## 1. Round 3 修正內容
- **解除 R2 `[阻塞]`（純新增程式碼受鄰接註解刪改改變 `-U0` 錨點）**：
  - 於 `/Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/pre-audit.sh` 產生 `$DIFF_RAW_FILE` 的三處 `git diff` 加上 `--no-renames`，與 `$CHANGED_FILE` 對齊。
  - `run_dir_post_checks()` 傳入第 17 個參數 `"$RESOLVED_BASE"`；`diff_raw_path` 解析只保留結構性標頭（`f"{cur_header}\t{sl}"`）與 Git 判定為 binary 的區段（更新 `binary_diff_paths` 並輸出 `cur_header`、`cur_idx`、`cur_bin`），忽略 hunk 內容避免受 `--- a/`、`+++ b/` 干擾或 `-U0` 上下文遺失影響。
  - `changed_path` 迴圈對 UTF-8 一般文字檔透過 `read_git_base_reg_blob` 讀取基準 blob，並以 `fingerprint_text_pair` 比對 `substantive_text_lines` 雜湊序列（`TEXT` / `TEXT_NEW`）。純註解或空白異動回傳 `None`（維持 `EMPTY`）；純新增、替換、跨檔或同檔不同位置修改皆不依賴 `-U0` 座標且具區辨力。
- **補齊 R2 反例回歸測試（零刪改既有測試）**：
  - 於 `/Users/eason/playground/workflow-p5/tests/test_exp_breaker_spin_hardstop_p4_bdd.py` `finally:` 前純新增 Sub-scenario J，驗證第 1 輪純新增 `v = 2` 與第 2 輪刪除 `# trailing comment` 產生相等的 `diff_fingerprint`、落盤 `hard-stop.json` 且 `reason_codes` 含 `no_progress_rounds:`、`routing-telemetry.jsonl` `should_trip` 為 `True`。

## 2. 已驗證／未驗證
- **已驗證（皆對應最終提交 `84359cefcd65e2f71bd66f11df454be82df7dcf0` 同版程式碼）**：
  - `bash -n teamwork-workflow/skill/scripts/pre-audit.sh` & `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh` → exit `0`
  - `bash workflow-qa/check-agent-neutrality.sh --ci` & `bash workflow-qa/doc-size-gate.sh --ci` → exit `0`
  - `git diff --numstat e073d15ae76abfac917d54758f1ee8352b0f3b7a HEAD -- tests/test_exp_breaker_spin_hardstop_p4_bdd.py` → `567 0`；對 `0009eb1407c4db82c60b3ebefdf0eac9f8ae0466` → `91 0`
  - `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_exp_breaker_spin_hardstop_*_bdd.py'` → exit `0`（`Ran 10 tests in 120.489s`, `OK`）
  - `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/exp-breaker-spin-hardstop.md --approval ../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md --manifest docs/acceptance/exp-breaker-spin-hardstop.tests.md --tests tests --red-evidence ../workflow-records/exp-breaker-spin-hardstop/red-p1.md ../workflow-records/exp-breaker-spin-hardstop/red-p2.md ../workflow-records/exp-breaker-spin-hardstop/red-p3.md ../workflow-records/exp-breaker-spin-hardstop/red-p4.md --cmd "python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_*_bdd.py' tests"` → exit `0`（`結論：通過`, 10/10 通過，`HEAD: 84359cefcd65e2f71bd66f11df454be82df7dcf0`）
  - `git status --porcelain --untracked-files=all` → 空（exit `0`）
- **未驗證**：
  - `tests/run-all.sh`、`ai-agent-loop` 跨倉三項套件及 Final Audit 重跑 → 依工作流於 squash 合併回整合分支後執行。

## 3. 下一步
1. 整合者對 `84359cefcd65e2f71bd66f11df454be82df7dcf0` 呼叫獨立唯讀審查（Round 3）。
2. 審查通過後依 4.5／4.6 squash 合併並執行整合驗證與 Final Audit。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- POSIX `/bin/bash`（零新增 `<<`）、Python 3.9.6（`PYTHONDONTWRITEBYTECODE=1`）、`/opt/homebrew/bin/shellcheck`，無外部機密設定。
- 重現性環境說明：`tests/telemetry/test_summarize.py` 會開啟系統暫存目錄描述符（`O_DIRECTORY`）；若於限制 `/private/var/folders` 目錄存取之受限沙盒內執行 `pre-audit.sh` 會回報 `path_access_error`，須於具本機暫存目錄存取權限的一般宿主 shell 執行方可重現 `OK` 結果。
