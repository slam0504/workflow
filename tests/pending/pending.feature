# 驗收規格：Pending RAG Approvals 四態非阻擋輸出（pre-audit-pending.sh）
# ID 前綴：PND

Feature: Non-blocking four-state Pending RAG Approvals surface

  @bdd-scenario:PND_S01
  Scenario: 成功查詢且待審草稿數大於零時輸出 Pending RAG Approvals: N 並回傳 exit 0
    Given 設定可用的 rag_queue.py 路徑且 list 回傳 exit 0、ok=true、pending_count=3
    When 執行 pre-audit-pending.sh（預設純文字與 --json 模式）
    Then 命令回傳 exit code 0
    And 純文字 stdout 僅輸出單行 "Pending RAG Approvals: 3"
    And --json 模式輸出單行 JSON，包含 gate="pending-surface"、ok=true、state="count"、pending_count=3、reason=null、line="Pending RAG Approvals: 3"

  @bdd-scenario:PND_S02
  Scenario: 僅於查詢成功且明確為空時才輸出 Pending RAG Approvals: 0
    Given 設定可用的 rag_queue.py 路徑且 list 回傳 exit 0、ok=true、pending_count=0
    When 執行 pre-audit-pending.sh（預設純文字與 --json 模式）
    Then 命令回傳 exit code 0
    And 純文字 stdout 僅輸出單行 "Pending RAG Approvals: 0"
    And --json 模式輸出 state="zero"、pending_count=0、reason=null、line="Pending RAG Approvals: 0"

  @bdd-scenario:PND_S03
  Scenario: 未設定路徑、腳本不存在或 STAGING_DIR_UNAVAILABLE 時輸出 unavailable 並不得顯示為 0
    Given 未設定 rag_queue 路徑／環境變數，或 --rag-queue 指向不存在檔案，或 rag_queue.py list 回報 STAGING_DIR_UNAVAILABLE
    When 執行 pre-audit-pending.sh
    Then 命令仍為非阻擋並回傳 exit code 0
    And 純文字 stdout 輸出 "Pending RAG Approvals: unavailable"，絕不顯示為 0
    And --json 模式輸出 state="unavailable"、pending_count=null、line="Pending RAG Approvals: unavailable"

  @bdd-scenario:PND_S04
  Scenario: 查詢失敗、畸形 JSON 或 pending_count 異常時輸出 unknown (<reason>) 並不得顯示為 0
    Given rag_queue.py list 回傳非 0 exit code（非 unavailable）、ok=false（即使帶有 pending_count=0）、空白輸出、畸形 JSON、缺少 pending_count、布林／浮點／字串或負數 pending_count
    When 執行 pre-audit-pending.sh
    Then 命令仍為非阻擋並回傳 exit code 0
    And 純文字 stdout 輸出 "Pending RAG Approvals: unknown (<reason>)"，絕不顯示為 0
    And --json 模式輸出 state="unknown"、pending_count=null、reason 為非空字串

  @bdd-scenario:PND_S05
  Scenario: 參數與環境變數優先序（--rag-queue > WORKFLOW_RAG_QUEUE_SCRIPT > WORKFLOW_RAG_HARNESS_ROOT）及參數透傳
    Given 設定 WORKFLOW_RAG_HARNESS_ROOT、WORKFLOW_RAG_QUEUE_SCRIPT 與 --rag-queue，並傳入 --staging-dir、--profile 與 --corpus-root
    When 執行 pre-audit-pending.sh
    Then --rag-queue 優先於環境變數，WORKFLOW_RAG_QUEUE_SCRIPT 優先於 WORKFLOW_RAG_HARNESS_ROOT/setup/rag-lib/rag_queue.py
    And 腳本嚴格以唯讀 list 子命令呼叫並正確透傳 --staging-dir、--profile 與 --corpus-root

  @bdd-scenario:PND_S06
  Scenario: 真實 rag_queue.py 與 ./.scratch/ staging 目錄整合測試（唯讀且不寫入 /tmp）
    Given 兄弟倉 rag-harness/setup/rag-lib/rag_queue.py 存在時（或設定 WORKFLOW_RAG_QUEUE_SCRIPT），於 ./.scratch/ 建立含 2 筆草稿、0 筆草稿與不存在目錄三種測試 staging 路徑
    When 執行 pre-audit-pending.sh 搭配真實 rag_queue.py（若未指定且兄弟倉不存在則跳過本整合案例）
    Then 依序輸出 "Pending RAG Approvals: 2"、"Pending RAG Approvals: 0" 與 "Pending RAG Approvals: unavailable"，全程回傳 exit code 0 且不產生 __pycache__ 或 /tmp 暫存

  @bdd-scenario:PND_S07
  Scenario: 外部查詢逾時時回傳 unknown (timeout) 且保持非阻擋 exit 0
    Given 設定 WORKFLOW_PENDING_TIMEOUT_SECONDS 且 rag_queue.py 執行時間超過該逾時上限
    When 執行 pre-audit-pending.sh（純文字與 --json 模式）
    Then 腳本中止逾時子行程並回傳 exit code 0
    And 純文字輸出 "Pending RAG Approvals: unknown (timeout)" 且 --json 輸出 state="unknown"、reason="timeout"

  @bdd-scenario:PND_S08
  Scenario: pre-audit.sh 非阻擋整合 Pending RAG Approvals 至 review-pack.md
    Given 執行 pre-audit.sh 產出 review-pack.md（分別於未設定佇列、模擬失敗、硬阻塞與真實待審 2 筆情境）
    When pre-audit.sh 呼叫同目錄 pre-audit-pending.sh
    Then review-pack.md 於 <<<審查包結束>>> 之前包含對應之 "Pending RAG Approvals: ..." 單行狀態，通過 check-artifacts.sh review-pack，且絕不改變 pre-audit.sh 既有硬阻塞判定與退出碼（0/1/2）
