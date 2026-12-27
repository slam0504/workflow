# 驗收規格：L0 任務分流閘門（WF-Triage）
# ID 前綴：TRG

Feature: L0 deterministic task triage routing and downgrade invariants

  @bdd-scenario:TRG_S01
  Scenario: 低風險任務確定性分流至 fast 路徑
    Given 一筆低複雜度任務（changed_files=1、cross_module_edges=0、similar_failure_count=0、spec_ambiguity=0.0、coverage_gap=0.0、risk_tags=[]）
    When 執行 l0-triage.py --input
    Then 回傳 exit code 0
    And stdout 輸出單行 JSON，其中 ok=true、risk_level="low"、route="fast" 且 score < 0.30

  @bdd-scenario:TRG_S02
  Scenario: 中風險任務確定性分流至 standard 路徑
    Given 一筆中度跨模組與適度模糊度任務（0.30 <= score < 0.65 且無高風險標籤）
    When 執行 l0-triage.py --input
    Then 回傳 exit code 0
    And stdout 輸出單行 JSON，其中 ok=true、risk_level="medium"、route="standard"

  @bdd-scenario:TRG_S03
  Scenario: 高風險分數任務確定性分流至 mcts 路徑
    Given 一筆高跨模組耦合、多次相似失敗與高模糊度任務（score >= 0.65）
    When 執行 l0-triage.py --input
    Then 回傳 exit code 0
    And stdout 輸出單行 JSON，其中 ok=true、risk_level="high"、route="mcts"

  @bdd-scenario:TRG_S04
  Scenario: 含高風險標籤任務絕不可路由至 fast（硬不變量）
    Given 任務數值因子極低（changed_files=1、cross_module_edges=0、similar_failure_count=0、spec_ambiguity=0.0、coverage_gap=0.0）
    And risk_tags 包含金流、權限、批次刪除、不可逆資料異動或 L0 閘門任一類別標籤
    When 執行 l0-triage.py --input
    Then 回傳 exit code 0
    And 系統強制判定 risk_level="high" 且 route="mcts"，絕不可路由至 fast
    And factors.hard_invariant_triggered 為 true

  @bdd-scenario:TRG_S05
  Scenario: 收到強制降級請求時拒絕執行並回傳 exit 2
    Given 一筆高風險任務或含高風險標籤任務
    When 透過 --force-route fast／standard 或輸入 JSON force_route 嘗試強制降級
    Then 命令回傳 exit code 2
    And stdout 輸出單行 JSON，其中 ok=false 且 reason 指出 illegal downgrade request

  @bdd-scenario:TRG_S06
  Scenario: 批次基準集直接串接 M1 metrics domain 驗證 misroute 與高風險降級門檻
    Given tests/fixtures/triage/ 離線標註基準集（含 low／medium／high 含高風險標籤案例）
    When 分別執行 l0-triage.py --batch 與 metrics/runner.py --metric triage_misroute_rate
    Then 合格基準集滿足 triage_misroute_rate <= 0.10 且 high_risk_downgrades == 0 並回傳 exit 0
    And 誤判率超標、發生高風險降級或空樣本時 fail-closed 回傳 exit 1
    And 參數錯誤、格式錯誤或試圖放寬 triage_high_risk_downgrade_max 時回傳 exit 2
