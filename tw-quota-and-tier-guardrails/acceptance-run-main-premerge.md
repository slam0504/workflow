# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 4 個（規格共 4 個案例，核准例外 0 個）：通過 4 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern test_tw_quota_and_tier_guardrails_bdd.py tests
- 開始：2026-12-31T02:06:03.434+08:00
- 結束：2026-12-31T02:06:08.832+08:00
- 測試指令結束碼：0
- HEAD：30b81b69d927759d38cd5647d1b16e34f65b28cd
- 規格：docs/acceptance/tw-quota-and-tier-guardrails.md
- 規格雜湊：56a18b62467b4b4bb492ad3310b53918ff7ece93
- 核准紀錄版本：v1
- Python 版本：3.15.2
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：30b81b69d927759d38cd5647d1b16e34f65b28cd
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow/.scratch/ac-runs/473d9c5e

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit a394610c289074a065f66c01d7b6560e754853c4 不是 HEAD 的祖先；經 squash commit 023e2b8fb482d2214137e96d172547cf09582287（Phase tw-quota-and-tier-guardrails-p1、Reviewed-SHA ec119ac80af96a37f9806bc6d622c56500739dc4）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同

### 以 fake 通過

- TWQG_S01_1｜通過｜預期：`runtime-adapters.md` 載明原生 subagent 派工（Explorer／Orchestrator／Builder）非 `default` 等級必顯式傳入對應模型參數、不得留預設 `inherit`（含 AGY `Model: "flash"`／`"flash_lite"`／`"pro"`）；`SKILL.md` 載明派工必顯式依 tier 指定模型、禁讓 `fast` 繼承主 session 模型，且不違反中立性檢查｜關鍵斷言：tests/test_tw_quota_and_tier_guardrails_bdd.py:101 # AC-ASSERT: TWQG_S01_1 runtime-adapters.md requires explicit model parameter for non-default native subagent dispatch and forbids inherit｜紅燈證據：../workflow-records/tw-quota-and-tier-guardrails/red-p1.md｜紅燈 commit a394610c289074a065f66c01d7b6560e754853c4｜規格雜湊 56a18b62467b4b4bb492ad3310b53918ff7ece93｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_quota_and_tier_guardrails_bdd.TwQuotaAndTierGuardrailsBddTests::test_TWQG_S01_1_explicit_subagent_model_no_default_inherit｜AssertionError｜Regex didn't match: '非\\s*`?default`?\\s*等級[^\\n]*(?:顯式|明確)[^\\n]*模型參數' not found in '# Runtime Adapters（跨 AI Agent 轉接與角色配置說明）\n\n本文件說明 Teamwork 如何透過 repo 根目錄的 …
    - 測試 test_tw_quota_and_tier_guardrails_bdd.TwQuotaAndTierGuardrailsBddTests::test_TWQG_S01_1_explicit_subagent_model_no_default_inherit｜tests/test_tw_quota_and_tier_guardrails_bdd.py:91｜通過｜資料模式：fake
- TWQG_S02_1｜通過｜預期：`teamwork-workflow/skill/SKILL.md` 與 `teamwork-spec.md` 均明定低風險里程碑審計可帶 `--tier fast`，Plan Audit／高風險里程碑／Final Audit 維持 `default`／`high`；且 `teamwork-workflow/skill/SKILL.md` 與 `git-branch-workflow/skill/SKILL.md` 均明定併用時同一里程碑或修補維持單軌獨立唯讀把關、不重複疊審且不省略審查｜關鍵斷言：tests/test_tw_quota_and_tier_guardrails_bdd.py:151 # AC-ASSERT: TWQG_S02_1 teamwork docs specify --tier fast for low-risk milestone audit and default/high for Plan/high-risk/Final audit｜紅燈證據：../workflow-records/tw-quota-and-tier-guardrails/red-p1.md｜紅燈 commit a394610c289074a065f66c01d7b6560e754853c4｜規格雜湊 56a18b62467b4b4bb492ad3310b53918ff7ece93｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_quota_and_tier_guardrails_bdd.TwQuotaAndTierGuardrailsBddTests::test_TWQG_S02_1_auditor_risk_tier_and_single_track_guardrail｜AssertionError｜Regex didn't match: '低風險里程碑[^\\n]*--tier fast' not found in '---\nname: teamwork-workflow\ndescription: >-\n Agent-agnostic multi-agent autonomous teamwork work…
    - 測試 test_tw_quota_and_tier_guardrails_bdd.TwQuotaAndTierGuardrailsBddTests::test_TWQG_S02_1_auditor_risk_tier_and_single_track_guardrail｜tests/test_tw_quota_and_tier_guardrails_bdd.py:136｜通過｜資料模式：fake
- TWQG_S03_1｜通過｜預期：兩檔於里程碑通過更新 `progress.md` 處均明定同步核對 Self-Succession 門檻，達標即依規範產出 `handover.md` 換實例或請使用者開新對話，不得硬撐完剩餘里程碑｜關鍵斷言：tests/test_tw_quota_and_tier_guardrails_bdd.py:199 # AC-ASSERT: TWQG_S03_1 milestone pass updating progress.md enforces Self-Succession threshold check and handover without pushing through｜紅燈證據：../workflow-records/tw-quota-and-tier-guardrails/red-p1.md｜紅燈 commit a394610c289074a065f66c01d7b6560e754853c4｜規格雜湊 56a18b62467b4b4bb492ad3310b53918ff7ece93｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_quota_and_tier_guardrails_bdd.TwQuotaAndTierGuardrailsBddTests::test_TWQG_S03_1_self_succession_checkpoint_on_milestone_pass｜AssertionError｜Regex didn't match: '審計結論：通過[^\\n]*更新\\s*`?progress\\.md`?[^\\n]*Self-Succession\\s*門檻' not found in '---\nname: teamwork-workflow\ndescription: >-\n Agent-agno…
    - 測試 test_tw_quota_and_tier_guardrails_bdd.TwQuotaAndTierGuardrailsBddTests::test_TWQG_S03_1_self_succession_checkpoint_on_milestone_pass｜tests/test_tw_quota_and_tier_guardrails_bdd.py:185｜通過｜資料模式：fake
- TWQG_S04_1｜通過｜預期：`workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci` 與 `teamwork-workflow/tests/selftest.sh` 全數以 exit `0` 通過｜關鍵斷言：tests/test_tw_quota_and_tier_guardrails_bdd.py:242 # AC-ASSERT: TWQG_S04_1 QA gate and selftest exit 0｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_tw_quota_and_tier_guardrails_bdd.TwQuotaAndTierGuardrailsBddTests::test_TWQG_S04_1_quality_gates_and_selftest_pass｜tests/test_tw_quota_and_tier_guardrails_bdd.py:211｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
