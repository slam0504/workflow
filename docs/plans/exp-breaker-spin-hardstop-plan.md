# 實作規劃書：反向止損閉環與空轉量化重播實驗（exp-breaker-spin-hardstop）

- 驗收規格：`docs/acceptance/exp-breaker-spin-hardstop.md`（ID 前綴：`EBSH`）
- 核准紀錄：`../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md`（待使用者核准後建立並通過 `ac_trace.py --verify-chain`）
- 測試清單：`docs/acceptance/exp-breaker-spin-hardstop.tests.md`
- 整合驗證指令（4.6／4.7）：
  1. `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --verify-chain ../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md`
  2. `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/exp-breaker-spin-hardstop.md --approval ../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md --manifest docs/acceptance/exp-breaker-spin-hardstop.tests.md --tests tests --red-evidence ../workflow-records/exp-breaker-spin-hardstop/red-p1.md ../workflow-records/exp-breaker-spin-hardstop/red-p2.md ../workflow-records/exp-breaker-spin-hardstop/red-p3.md ../workflow-records/exp-breaker-spin-hardstop/red-p4.md --cmd "python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_*_bdd.py' tests"`
  3. `PYTHONDONTWRITEBYTECODE=1 bash tests/run-all.sh`

## 階段切分表

| 階段 | 範圍 | 前置階段 | 共用檔案負責者 | 允許開始條件 | 完成條件（BDD 案例 ID） |
|---|---|---|---|---|---|
| `p1-domain-spin-telemetry` | `teamwork-workflow/skill/config/thresholds.json`、`teamwork-workflow/skill/scripts/l0-circuit-breaker.py`、`teamwork-workflow/skill/docs/l0-circuit-breaker-spec.md`、`teamwork-workflow/skill/scripts/l0-routing-telemetry.py`、`tests/test_exp_breaker_spin_hardstop_p1_bdd.py`、`docs/acceptance/exp-breaker-spin-hardstop.tests.md`（新增 p1 2 列） | 無 | `docs/acceptance/exp-breaker-spin-hardstop.tests.md`（p1 負責新增 `EBSH_S01_1..2` 列） | `exp-breaker-spin-hardstop-base-v1` 已建立且 `EBSH v1` 已核准 | `EBSH_S01_1`, `EBSH_S01_2` 皆於帶 `Phase: exp-breaker-spin-hardstop-p1` 之紅燈 commit 留紅燈（`red-p1.md`）後轉綠，並通過獨立審查與整合驗證 |
| `p2-hardstop-slice-guard` | `teamwork-workflow/skill/scripts/hard-stop.sh`（新增）、`teamwork-workflow/skill/scripts/slice-milestone.sh`、`tests/test_exp_breaker_spin_hardstop_p2_bdd.py`、`docs/acceptance/exp-breaker-spin-hardstop.tests.md`（追加 p2 2 列） | `p1-domain-spin-telemetry` | `docs/acceptance/exp-breaker-spin-hardstop.tests.md`（p2 負責追加 `EBSH_S02_1..2` 列） | `p1-domain-spin-telemetry` 已合併並通過 4.6，`exp-breaker-spin-hardstop-base-v2` 已建立 | `EBSH_S02_1`, `EBSH_S02_2` 皆於帶 `Phase: exp-breaker-spin-hardstop-p2` 之紅燈 commit 留紅燈（`red-p2.md`）後轉綠，並通過高風險獨立審查與整合驗證 |
| `p3-auditor-3c-default` | `teamwork-workflow/skill/scripts/invoke-auditor.sh`、`teamwork-workflow/skill/scripts/invoke-codex-auditor.sh`、`teamwork-workflow/tests/test-entries.sh`、`teamwork-workflow/tests/selftest.sh`、`tests/test_exp_breaker_spin_hardstop_p3_bdd.py`、`docs/acceptance/exp-breaker-spin-hardstop.tests.md`（追加 p3 2 列） | `p2-hardstop-slice-guard` | `docs/acceptance/exp-breaker-spin-hardstop.tests.md`（p3 負責追加 `EBSH_S03_1..2` 列） | `p2-hardstop-slice-guard` 已合併並通過 4.6，`exp-breaker-spin-hardstop-base-v3` 已建立 | `EBSH_S03_1`, `EBSH_S03_2` 皆於帶 `Phase: exp-breaker-spin-hardstop-p3` 之紅燈 commit 留紅燈（`red-p3.md`）後轉綠，向後相容 wrapper `invoke-codex-auditor.sh` 同步轉送 3C 閘門參數且既有 `WFL0` 與 `TWS2` 測試零修改全綠，通過高風險獨立審查與整合驗證 |
| `p4-preaudit-rundir-replay` | `teamwork-workflow/skill/scripts/pre-audit.sh`、`tests/fixtures/exp_breaker_spin/replay_corpus.json`（新增）、`tests/test_exp_breaker_spin_hardstop_p4_bdd.py`、`docs/acceptance/exp-breaker-spin-hardstop.tests.md`（追加 p4 4 列） | `p3-auditor-3c-default` | `docs/acceptance/exp-breaker-spin-hardstop.tests.md`（p4 負責追加 `EBSH_S04_1..2` 與 `EBSH_S05_1..2` 列） | `p3-auditor-3c-default` 已合併並通過 4.6，`exp-breaker-spin-hardstop-base-v4` 已建立 | `EBSH_S04_1`, `EBSH_S04_2`, `EBSH_S05_1` 於帶 `Phase: exp-breaker-spin-hardstop-p4` 之紅燈 commit 留紅燈（`red-p4.md`）後連同既有回歸 `EBSH_S05_2` 全數轉綠，10/10 必驗案例通過 `ac_trace.py --run`、`--verify-chain`、`tests/run-all.sh` 與跨倉紅線／門檻／遙測 E2E |
| `p5-final-audit-fix` | `teamwork-workflow/skill/scripts/pre-audit.sh`、`tests/fixtures/exp_breaker_spin/replay_corpus.json`、`tests/test_exp_breaker_spin_hardstop_p4_bdd.py` | `p4-preaudit-rundir-replay` | 沿用 `EBSH` 已核准規格（不改動 `.tests.md`） | `p4-preaudit-rundir-replay` 已合併且 `exp-breaker-spin-hardstop-base-v5` 已建立 | 解除 Final Audit 三項阻塞：文字 diff 指紋納入檔案標頭與基準 hunk 座標、每筆事件保存當輪 `allowed_files` 避免跨里程碑誤停、`replay_corpus.json` 擴充至 `>= 20` 組多輪負例與 `12` 組純空轉正例（零混入舊熔斷原因），`EBSH_S04_1` 與 `EBSH_S05_1` 純新增回歸斷言並通過 10/10 `ac_trace.py --run`、`tests/run-all.sh` 與 Final Audit R2 |

## 共用契約（base-v1）

1. 腳本語言與相容性：所有 `.sh` 遵守 Bash 3.2 相容、禁止 heredoc／herestring（`<<`）、通過 `bash -n`、`shellcheck -S warning` 與 `tests/scan-quiet.sh`；所有 `.py` 純 Python 3.9+ 標準函式庫零第三方依賴；所有檔案 UTF-8 無 BOM、LF 換行。
2. 品質與中立性守門：所有檔案必須通過 `workflow-qa/doc-size-gate.sh --ci` 與 `workflow-qa/check-agent-neutrality.sh --ci`（禁止出現代理或模型品牌專有名詞）。
3. 2A 與跨倉不變量：`l0-circuit-breaker.py` 與 `l0-routing-telemetry.py` 之 `executed_abort` 恆為 `false`；`VALID_BREAKER_REASON_CODES` 維持精確 13 碼；`thresholds.json["metrics"]` 維持既有 12 鍵不變；不動現存 `stash@{0}`。
4. 紅燈 commit `Phase:` trailer 與資料隔離：各階段紅燈前測試 commit 必須於最後連續 trailer 段附上 `Phase: exp-breaker-spin-hardstop-p<N>`；所有測試均於 `./.scratch/` 或測試自建隔離目錄使用 `fake` 合成資料並呼叫 `record_data_source`，嚴禁寫入 `/tmp` 或 `.private/`。
