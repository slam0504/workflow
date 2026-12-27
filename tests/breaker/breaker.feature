# 驗收規格：L0 實作微循環熔斷器（2A 僅建議不自動中止）
# ID 前綴：BRK

Feature: L0 implementation micro-loop circuit breaker (2A recommend-only)

  @bdd-scenario:BRK_S01
  Scenario: 連續失敗 3 次（預設門檻）觸發熔斷並寫入 .scratch/ 軌跡
    Given 使用預設門檻設定 teamwork-workflow/skill/config/thresholds.json（連續失敗門檻為 3）
    And 輸入序列連續發生 3 次失敗事件且路徑皆在允許範圍內
    When 執行 l0-circuit-breaker.py --input
    Then 命令回傳 exit code 1
    And stdout 輸出單行 JSON 且 ok=false、state="open"、should_trip=true、recommended_action="abort_replan"、executed_abort=false
    And 負向約束軌跡檔案寫入 .scratch/ 目錄內

  @bdd-scenario:BRK_S02
  Scenario: 成功事件重置連續失敗計數且不誤觸發
    Given 輸入序列依序發生 2 次失敗、1 次成功、再 2 次失敗
    When 執行 l0-circuit-breaker.py --input
    Then 命令回傳 exit code 0
    And stdout 輸出單行 JSON 且 ok=true、state="closed"、should_trip=false、recommended_action="continue"、executed_abort=false、consecutive_failures=2

  @bdd-scenario:BRK_S03
  Scenario: closed -> open -> half-open 狀態轉換與探測恢復／重開
    Given 熔斷器處於 open 狀態且冷卻期已過（cooldown_elapsed=true）
    When 探測事件結果為 success 且未越界
    Then 狀態恢復為 closed 且回傳 exit code 0
    When 探測事件結果為 failure
    Then 狀態重新轉移為 open、recommended_action 升級為 "escalate_mcts"、executed_abort=false 且回傳 exit code 1

  @bdd-scenario:BRK_S04
  Scenario: 透過 --thresholds 覆寫連續失敗門檻
    Given 連續失敗 3 次之輸入與將門檻覆寫為 5 之 thresholds JSON
    When 執行 l0-circuit-breaker.py --input 並帶入 --thresholds
    Then 命令未觸發並回傳 exit code 0（state="closed"、recommended_action="continue"）
    When 改以門檻覆寫為 2 之 thresholds JSON 執行 2 次失敗之輸入
    Then 命令觸發熔斷並回傳 exit code 1

  @bdd-scenario:BRK_S05
  Scenario: 範圍越界與路徑正規化防 .. 繞過觸發
    Given 允許範圍為 tests/breaker/**
    When changed_files 包含 tests/breaker/../../teamwork-workflow/skill/scripts/l0-state-gate.py 或 tests/breaker_evil/x.py 或 /etc/passwd 或 ..\secret.py
    Then 路徑正規化後偵測越界並觸發熔斷回傳 exit code 1
    And recommended_action 為 "escalate_mcts" 且 executed_abort=false
    When changed_files 為正規化後仍在範圍內之 ./tests/breaker/sub/../test_breaker.py
    Then 不誤殺並回傳 exit code 0

  @bdd-scenario:BRK_S06
  Scenario: --trace-out 指向 /tmp 或逃逸 .scratch/ 一律拒絕回傳 exit 2
    Given 任一合法輸入 JSON
    When --trace-out 指向 /tmp/evil.json、/private/tmp/evil.json、.scratch/../escape.json 或工作區外路徑
    Then 命令立即拒絕執行並回傳 exit code 2
    And 不會在 /tmp 或 .scratch/ 以外建立任何檔案

  @bdd-scenario:BRK_S07
  Scenario: 2A 僅建議不自動中止與離線基準誤殺率驗證
    Given 離線基準 fixture 包含至少 20 筆不應觸發序列與越界／連續失敗應觸發序列
    When 執行 l0-circuit-breaker.py --batch 並比對 metrics/runner.py
    Then 離線誤殺率 <= 0.05 且命令回傳 exit code 0
    And 所有輸入與批次輸出之 executed_abort 恆為 false
    And 空樣本批次一律 fail-closed 回傳 exit code 1
