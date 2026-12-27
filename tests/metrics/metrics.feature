# 驗收規格：離線認知指標計算與門檻閘門
# ID 前綴：MET

Feature: Offline cognitive metrics runner and threshold gates

  @bdd-scenario:MET_S01
  Scenario: 正常計算指標且符合門檻時回傳 exit 0
    Given 離線 fixture 包含有效的 triage 與 circuit breaker 樣本
    And 使用預設門檻設定檔 teamwork-workflow/skill/config/thresholds.json
    When 執行 metrics runner 計算 triage_misroute_rate 與 circuit_breaker_false_positive_rate
    Then 命令回傳 exit code 0
    And stdout 輸出單一 JSON 且包含 gate="metrics-runner"、ok=true、metric、value、threshold、sample_count 與 reason

  @bdd-scenario:MET_S02
  Scenario: 指標超過門檻上限或低於下限時回傳 exit 1
    Given 離線 fixture 之 triage 誤判率大於 0.10 或 circuit breaker 誤殺率大於 0.05
    When 執行 metrics runner 檢查該指標
    Then 命令回傳 exit code 1
    And stdout JSON 中 ok 為 false 且 reason 說明門檻超標原因

  @bdd-scenario:MET_S03
  Scenario: 空樣本或分母為零時一律 fail-closed 回傳 exit 1
    Given 離線 fixture 為空樣本（samples 為空陣列）或目標分母為零
    When 執行 metrics runner 計算任一指標
    Then 命令回傳 exit code 1
    And 不得回報偽 100% 或偽通過，ok 必須為 false 且 reason 指出空樣本 fail-closed

  @bdd-scenario:MET_S04
  Scenario: 使用 --thresholds 參數可覆寫預設門檻
    Given 一份誤判率為 0.10 的 triage 邊界 fixture（預設門檻 0.10 下可通過）
    And 一份自訂 thresholds JSON 將 triage_misroute_rate 上限收緊為 0.05
    When 執行 metrics runner 並帶入 --thresholds 指向自訂設定檔
    Then 命令改為判定不通過並回傳 exit code 1
    And stdout JSON 中 threshold 顯示覆寫後的數值 0.05

  @bdd-scenario:MET_S05
  Scenario: 高風險任務發生降級大於零時即使誤判率達標仍必敗回傳 exit 1
    Given 離線 fixture 共 20 筆任務且誤判率僅 0.05（低於門檻 0.10）
    And 其中 1 筆 expected_risk 為 "high" 的任務被預測為 "medium"
    When 執行 metrics runner 計算 triage_misroute_rate
    Then 命令回傳 exit code 1
    And stdout JSON 中 ok 為 false 且 reason 指出 high_risk_downgrade 違反零容忍限制

  @bdd-scenario:MET_S06
  Scenario: 參數或 JSON 格式錯誤時回傳 exit 2
    Given 未知指標名稱、缺少檔案或損毀的 JSON fixture
    When 執行 metrics runner
    Then 命令回傳 exit code 2
    And stdout 輸出單一 JSON 且 ok 為 false
