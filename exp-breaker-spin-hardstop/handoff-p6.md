# Handoff: exp-breaker-spin-hardstop-p6（M6 Final Audit R2 阻塞補正）

- **一句話結論**：`exp-breaker-spin-hardstop-p6` 已解除 `audit-final.md` Round 2 兩項阻塞並完成 POSIX shell 詞法加固，10/10 BDD 與無 `--cases` 完整 `ac_trace.py --run` 皆以 exit `0` 通過，已推送至遠端 SHA `e39e7c5a2d64f161801a33760bed68a217cd85ff` 待審。
- **關鍵事實（最多 5 行）**：
  1. `/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh`：升級 `substantive_text_lines(text, rel_path="")` 為詞法感知（Python 用 `tokenize.generate_tokens`；其餘語言依副檔名／shebang 分流並追蹤引號、反引號、區塊註解、`\x3c\x3c` heredoc、`${...}` 深度、token 起始 `#` 與 `hash` 模式單引號反斜線／`$'...'`），並新增 `is_git_binary_attr` 與 `fingerprint_untracked_regular` 統一正規化未追蹤檔案。
  2. `/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py`：純新增 Sub-scenario K（含 `.sh` 單引號反斜線 `x='\'`、`echo foo#1 ${v#a}` 案例）與 Sub-scenario L，`git diff --numstat` 相對 base 為 `+426/-0`（零刪除）。
  3. 靜態與紅線守門：`bash -n`、`shellcheck -S warning`、`check-agent-neutrality.sh --ci`、`doc-size-gate.sh --ci`、`git diff --check`、新增行無 `<<`／紅旗關鍵字掃描皆通過。
  4. 動態驗收：10/10 unittest（`Ran 10 tests in 139.208s`, `OK`）與無 `--cases` 完整 `ac_trace.py --run`（`結論：通過`, 10/10 通過）皆 exit `0`，工作目錄乾淨。
  5. 下一步首個動作：以 `e39e7c5a2d64f161801a33760bed68a217cd85ff` 送交獨立唯讀審查。

- **目前狀態**：待審查（分支：`feat/exp-breaker-spin-hardstop-p6-lexical-untracked-fp`，worktree：`/Users/eason/playground/workflow-p6`，最新 SHA：`e39e7c5a2d64f161801a33760bed68a217cd85ff`，前一版 SHA：`e13e989ab44e466e987f9b2bc23c9ca34484448c`）
- **基準起點**：`exp-breaker-spin-hardstop-base-v6`（`d623e0d91581996b418c25773d175aa40b9303b5`）
- **相關連結**：規劃書 `exp-breaker-spin-hardstop-plan-v1` ｜ Final Audit R2 `/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/audit-final.md` ｜ M6 切片 `/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/slice-m6.md`

## 1. 已做的決定
- **詞法感知字串／註解分離（解除 `[阻塞 1]` 並加固 POSIX shell）**：在 `pre-audit.sh` 的 `run_dir_post_checks()` 匯入 `io` 與 `tokenize`，以 `_detect_lang_family()` 將檔案分流為 `python`（`tokenize.generate_tokens` 僅剝離真實 `COMMENT` token 並於 `TokenError`/`IndentationError` 起始行起保守保留）、`none`（文件／資料格式保留全部非空白行）、`slash`（C/JS/TS/Go/Rust/Java 僅於字串與模板字面值外剝離 `//` 與 `/* ... */`，並避開 Rust `'a` lifetime）、`hash`（Shell/YAML/TOML 保留首行 `#!` 並於引號及 `\x3c\x3c` heredoc 外剝離 `#`，且普通單引號 `'...'`／`'''...'''` 內不將 `\` 當作跳脫、支援 bash `$'...'` 跳脫）與 `generic`（保留 `#!`、前置處理器指令、Rust 屬性與 `://` URL）；在 `hash` 與 `generic` 模式追蹤行內 `${...}` 括號深度 `param_brace_depth`，僅於 `param_brace_depth == 0` 且 `#` 位於行首或前字元屬於空白／shell 分隔運算子（`" "`, `"\t"`, `";"`, `"|"`, `"&"`, `"("`）時才視為註解；內嵌 Python 全程以 `\x3c\x3c` 代替字面小於符號以符合禁 heredoc 掃描。
- **未追蹤檔案統一正規化（解除 `[阻塞 2]`）**：新增 `_git_clean_env()`、`is_git_binary_attr()` 與 `fingerprint_untracked_regular()`；對未追蹤一般檔案先檢核 NUL 與 `git check-attr diff`（`unset`/`binary`）與 UTF-8 解碼，文字檔套用 `substantive_text_lines(u_text, rel)`，僅含純註解或空白且無執行權限位元時回傳 `None`（收斂為 `EMPTY`），有實質內容或具執行權限位元則產出對應指紋。

## 2. 已驗證／未驗證
- **已驗證（皆對應最終提交 `e39e7c5a2d64f161801a33760bed68a217cd85ff`）**：
  - `bash -n teamwork-workflow/skill/scripts/pre-audit.sh` & `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh` → exit `0`
  - `bash workflow-qa/check-agent-neutrality.sh --ci` & `bash workflow-qa/doc-size-gate.sh --ci` & `git diff --check` → exit `0`
  - `git diff --numstat d623e0d91581996b418c25773d175aa40b9303b5 -- tests/test_exp_breaker_spin_hardstop_p4_bdd.py` → `426	0`（零刪除）
  - 自 `pre-audit.sh` 抽取 `substantive_text_lines` 驗證 `'PROMPT = """\n# Mode: initial|review|approve\n"""\n'`（單／雙參數）、`echo foo#1` vs `echo foo#2`、`echo $#`、`echo ${#var}`、`echo ${var#v1}` vs `echo ${var#v2}`、`x=16#ff`、`u=http://a#b`、`x='\'` 接續 `# c1`/`# c2` 及 `$'a\'b' # c1` → 全數通過
  - `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_exp_breaker_spin_hardstop_*_bdd.py' -v` → exit `0`（`Ran 10 tests in 139.208s`, `OK`）
  - `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/exp-breaker-spin-hardstop.md --approval ../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md --manifest docs/acceptance/exp-breaker-spin-hardstop.tests.md --tests tests --red-evidence ../workflow-records/exp-breaker-spin-hardstop/red-p1.md ../workflow-records/exp-breaker-spin-hardstop/red-p2.md ../workflow-records/exp-breaker-spin-hardstop/red-p3.md ../workflow-records/exp-breaker-spin-hardstop/red-p4.md --cmd "python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_*_bdd.py' tests"` → exit `0`（`結論：通過`, 10/10 通過）
  - `git status --porcelain --untracked-files=all` → 空（exit `0`）
- **未驗證**：
  - `tests/run-all.sh`、`ai-agent-loop` 跨倉測試與 Final Audit R3 重跑 → 依工作流於審查通過並 squash 合併回 `feat/exp-breaker-spin-hardstop` 後執行。

## 3. 下一步
1. 整合者先 commit 並推送 `workflow-records` 分支的交接紀錄，再對 `e39e7c5a2d64f161801a33760bed68a217cd85ff` 呼叫獨立唯讀審查。
2. 審查通過後依草案 4.5／4.6 squash 合併至 `feat/exp-breaker-spin-hardstop`，執行整合驗證與 Final Audit R3。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- POSIX `/bin/bash`、Python 3.9.6（執行受測腳本與 `ac_trace.py` 須設 `PYTHONDONTWRITEBYTECODE=1`）、`/opt/homebrew/bin/shellcheck`；無外部機密或 Token 需求。
- 重現性環境說明：`tests/telemetry/test_summarize.py` 會開啟系統暫存目錄描述符（`O_DIRECTORY`）；若於限制 `/private/var/folders` 目錄存取之受限沙盒內執行，`pre-audit.sh` 測試或遙測子套件會回報 `path_access_error`，須於具本機暫存目錄存取權限的一般宿主 shell 執行方可重現 `OK` 結果。
