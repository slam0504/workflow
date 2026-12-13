# 核准紀錄：workflow Phase 0 L0 確定性閘門與 Phase trailer 補強 v1

- 版本：v1
- 規格路徑：docs/acceptance/workflow-l0-gates.md
- 規格 commit：c11c45dc2298c8b02417b790f127c281a5e5f34a
- 規格雜湊：bcbbca38bc2e07b3ee950cfcdc82f25269daa659
- 核准日期：2026-12-13
- 使用者原話：「核准 v1 規格（commit c11c45d）」
- 核准範圍：新增 17、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 17、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | WFL0_S01_1 | 階段紅燈 commit 含唯一連續 `Phase: demo-p1` trailer，以 `ac_trace.py --red ... --phase demo-p1` 留下紅燈後實作、squash 合併（附 `Phase:` 與 `Reviewed-SHA:`）並執行完整 `ac_trace.py --run` | `ai-harness` 試跑紀錄（`trial-notes.md`）與 `bdd-acceptance` 跨 squash 追溯 |
| 新增 | WFL0_S01_2 | 帶 `--phase demo-p1` 執行 `ac_trace.py --red` 但 `HEAD` 缺 `Phase:` trailer 或值為 `demo-p2`；以及不帶 `--phase` 對無 `Phase:` 之 `HEAD` 執行 `--red` | `ai-harness` 試跑紀錄（`trial-notes.md`）與 `ac_trace.py` 向後相容契約 |
| 新增 | WFL0_S01_3 | 檢核 `bdd-acceptance/skill/SKILL.md` 第 3／9 節載明多階段紅燈 commit 須附 `Phase:` trailer 與 `--phase` 用法，並執行 `workflow-qa/doc-size-gate.sh --ci` 與 `workflow-qa/check-agent-neutrality.sh --ci` | `bdd-acceptance/skill/SKILL.md` 與 `workflow-qa` 品質守門 |
| 新增 | WFL0_S02_1 | 以 `verify-trailers.sh` 驗證合規 squash 訊息檔（連續 `Refs`／`Phase`／`Reviewed-SHA`）、合法白名單免審訊息檔（`Skip-Review`＋`Skip-Reviewed-SHA`）、結尾為「審查結論：通過」且受審 SHA 相符之審查報告，以及帶正確 `Phase:` 之紅燈 commit | Spike-06 Phase 0（`WF-14`）與 `git-branch-workflow/skill/SKILL.md` |
| 新增 | WFL0_S02_2 | 輸入含空行截斷 trailer、同時混用 `Reviewed-SHA` 與 `Skip-Review`、`Skip-Review` 缺非空理由、重複矛盾 `Phase:`、審查報告結尾非「審查結論：通過」或受審 SHA 不符、紅燈 commit 缺 `Phase:`，以及缺少必要 CLI 參數 | Spike-06 Phase 0（`WF-14`）與 `git-branch-workflow/skill/SKILL.md` |
| 新增 | WFL0_S03_1 | `l0-state-gate.py route-plan` 解析 2 個線性里程碑、2 個無依賴平行里程碑、3 個線性里程碑與 5 個里程碑之合成 `milestones.md` | Spike-06 Phase 0（`WF-02`）與 `teamwork-workflow/skill/SKILL.md:33,82` |
| 新增 | WFL0_S03_2 | `l0-state-gate.py audit-route` 與 `invoke-auditor.sh --mode milestone --progress` 處理「共 3 個里程碑其中 2 個 `skipped-audit`（僅剩 1 個非 skip）」與「2 個以上非 skip」兩種 `progress.md` | Spike-06 Phase 0（`WF-04`）與 `teamwork-workflow/skill/SKILL.md:101-102` |
| 新增 | WFL0_S03_3 | `l0-state-gate.py escalation` 解析同一里程碑於 `round=1`（`fast`）、`round=2`（`fast` 與 `default`）及 `round=3`（`high`）之 `progress.md` | Spike-06 Phase 0（`WF-05`）與 `teamwork-workflow/skill/SKILL.md:35,122` |
| 新增 | WFL0_S04_1 | `l0-state-gate.py succession` 測試未達標狀態與四項單獨觸發條件（輕型完成 3 個／重型完成 2 個、累計派發 9 次、單一里程碑退回第 2 輪、`--context-pct 56`）並驗證 `--skeleton` 輸出 | Spike-06 Phase 0（`WF-06`）與 `teamwork-workflow/skill/SKILL.md:125-130` |
| 新增 | WFL0_S04_2 | `l0-state-gate.py confirm-gate` 與 `invoke-auditor.sh --confirm-round --enforce-3c-gate` 檢查四項資格（`round == 3`、`review-pack` 無硬阻塞、前輪審計無第一層硬阻塞、`--user-authorized` 且 `--confirm-scope` 有效） | Spike-06 Phase 0（`WF-10`）與 `teamwork-workflow/skill/scripts/invoke-auditor.sh` |
| 新增 | WFL0_S04_3 | 不帶 `--enforce-3c-gate` 執行 `invoke-auditor.sh --mode milestone --round 3 --confirm-round --confirm-scope "abc..def" --dry-run`，以及傳入 `--round 2`、`--round 0` 或 `--round abc` | Spike-06 Phase 0（`WF-10`）與既有 `teamwork-workflow/tests/test-entries.sh` 相容契約 |
| 新增 | WFL0_S05_1 | 工作樹僅修改與新增白名單文件檔（`.md`／`.png`），且 `audit-m1-skip.md` 完整列出所有變更與未追蹤路徑，帶 `--workdir`（及 `--base-ref`）執行 `check-artifacts.sh skip`；另測不帶 `--workdir` 的既有呼叫 | Spike-06 Phase 0（`WF-07`）與 `teamwork-workflow/skill/scripts/check-artifacts.sh` |
| 新增 | WFL0_S05_2 | 工作樹實際修改 `.py`／`.sh` 程式碼或存在未追蹤 `.sh` 卻漏報於 `audit-m1-skip.md`，或自報清單多出未實際異動之檔案 | Spike-06 Phase 0（`WF-07`）與 `teamwork-workflow/skill/scripts/check-artifacts.sh` |
| 新增 | WFL0_S06_1 | `l0-audit-gates.py verify-refs` 檢查合規審計報告（`[阻塞]` 附存在檔案與合法行號範圍、同條反引號符號出現於行號 ±5 視窗內，或附明確命令與 exit code 證據） | Spike-06 Phase 0（`WF-11`）與 `teamwork-workflow/skill/references/audit-checklist.md:27-30` |
| 新增 | WFL0_S06_2 | `verify-refs` 掃描含不存在路徑、`../` 越界路徑、行號大於檔案總行數、反引號符號不在行號視窗內、或 `[阻塞]` 同時缺檔案行號與命令證據之報告 | Spike-06 Phase 0（`WF-11`）與 `teamwork-workflow/skill/references/audit-checklist.md:27-30` |
| 新增 | WFL0_S06_3 | `l0-audit-gates.py audit-preflight` 檢核合規 `[ac:SRC_ID/REL_PATH]`、核准裁示與唯讀指令；並掃描未登記 `[ac:...]`、`SOURCE_HASH_MISMATCH`、`draft` 裁示作 C 類阻斷與寫回指令（`rag_draft`/`stage_draft`/`rebuild`/`reconcile`/`--write`/`git commit`） | Spike-06 Phase 0（`WF-13`）與 `teamwork-workflow/skill/references/audit-checklist.md:19-20` |
| 新增 | WFL0_S06_4 | 以 subprocess 端到端執行全部新增 L0 入口（`verify-trailers.sh`、`l0-state-gate.py`、`l0-audit-gates.py`、`check-artifacts.sh skip --workdir`、`ac_trace.py --red --phase`），檢核 `exit 0/1/2`、無 traceback 與目標合成 repo 執行前後 `git status` 與檔案雜湊零異動 | Spike-06 Phase 0 統一入口契約與 `tests/run-all.sh` |
| 區段新增 | 區段：開頭 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：索取清單 | 不影響案例指紋 | 初版規格建立 |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| WFL0_S01_1 | 4cbce6ff041d74b4ff004f5a382ef23fe82644cd70e3092a0fdaf93cbb2e428b | 有效 | v1 |
| WFL0_S01_2 | ec9728bbf8eb43438635db2ca4a81d7a8a302f8368c3d6154651a7982f8c7110 | 有效 | v1 |
| WFL0_S01_3 | 17b5c226a5219d9816a4566236709ff9aa4baadd924b3a17ac3eee03c3488258 | 有效 | v1 |
| WFL0_S02_1 | b177c2b534635d30cb60c14cddff15b9ed1b3c32c185af0d0458ceca95d81a75 | 有效 | v1 |
| WFL0_S02_2 | a2882c0a228cde52399c3bffa1b06570797c21150239e0fd8159cf81893f496b | 有效 | v1 |
| WFL0_S03_1 | 44b4dbaa6a11ef2ba0e594f599645e885f103e57928e962198c39c142c04f995 | 有效 | v1 |
| WFL0_S03_2 | ef7036bec117a7748138a56ce9c9790420cc7f7350bd9231bedc088c0b150055 | 有效 | v1 |
| WFL0_S03_3 | 434e980a556e7a1f1418d55b4104851b645981fa757e0664a5b4d97c8adabed3 | 有效 | v1 |
| WFL0_S04_1 | 3486dc1d4f01ea0cb08e4a794454e3c952af6c9f99c4c978940d230d8d90d86f | 有效 | v1 |
| WFL0_S04_2 | 2beb68cf01bd590b1f3336301360c4f980a27d034a8b724f36097218d7aa52ad | 有效 | v1 |
| WFL0_S04_3 | 1ab8713e58e7c9ea734f0d917650563a93e29ce163fceac649ac3c99c56694ca | 有效 | v1 |
| WFL0_S05_1 | fbe08700b9eca48cf90328a80cf61980fcd7b22d92d4aee752280b5e5ba80fbe | 有效 | v1 |
| WFL0_S05_2 | 9e856027d34d7923819ceb4ccd16be25dc0bf4f4d03ccf26fa68fba316128370 | 有效 | v1 |
| WFL0_S06_1 | d42483ee6c9399aa38b40de1f5110010c5fba1c612478c8366da67924db4b4bf | 有效 | v1 |
| WFL0_S06_2 | 4d4dde50cdff34665e53e34ebbd5ae45783576847789514828b08c100450c8b4 | 有效 | v1 |
| WFL0_S06_3 | 1049d86a13712cdce2f43af4b1e7ea0626afe484770ca65a4ecc703399ac43cd | 有效 | v1 |
| WFL0_S06_4 | fa4d58ab5dc4cb3acdeb555c1effaa8afe6648816a803f1664cde62ab14af78b | 有效 | v1 |
| 區段：開頭 | 310b5e26983142a4f7075c41cbf9e1b101784bd4f17dbfff88b6b7a725a18df2 | 有效 | v1 |
| 區段：案例展開檢查清單 | 0289fb9825edc0c5ac9a3fd0bb330f3972c00320418388b1523cbc29a841530f | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | 08d703314c0213e6ed881f4e041c9612ac8e16ceefea3f1a8309b5625e8c901a | 有效 | v1 |
