# L0 任務分流閘門規格（WF-Triage）

本文件定義 `teamwork-workflow/skill/scripts/l0-triage.py` 的確定性分流規則、資料契約、硬不變量與退出碼語意。所有規格與實作嚴守**宿主中立原則**，純以 Python 3.9+ 標準函式庫實作，不依賴外部推論引擎或 I/O 副作用。

## 1. 架構邊界（DDD 分層）

- **純函式 Domain 層**：`TriageInput`、`TriageDecision`、`parse_triage_input`、`normalize_risk_tags`、`compute_triage_score`、`evaluate_triage` 等純函式與資料模型，不依賴檔案系統、`os`、`sys`、`subprocess`、`argparse` 或任何 I/O。
- **CLI 與整合外層**：負責解析參數（`--input` / `--batch` / `--thresholds` / `--force-route`）、讀取 JSON 檔、輸出單行 JSON 至 `stdout`，並在批次模式直接串接 `metrics/domain.py` 計算與驗證指標。

## 2. 輸入欄位契約

單筆輸入 JSON 物件須包含下列 6 項必填欄位：

| 欄位名稱 | 型別與範圍 | 說明 |
|---|---|---|
| `changed_files` | `int >= 0` 或 `list[str]` | 預估異動檔案數量，或異動檔案路徑清單（正規化為檔數 `len(changed_files)`） |
| `cross_module_edges` | `int >= 0` | 跨模組依賴／介面契約邊數 |
| `similar_failure_count` | `int >= 0` | 歷史相似任務或近期回歸失敗次數 |
| `spec_ambiguity` | `float` in `[0.0, 1.0]` | 需求規格模糊度（`0.0` 為完全明確，`1.0` 為高度模糊） |
| `coverage_gap` | `float` in `[0.0, 1.0]` | 目標模組既有自動化測試覆蓋缺口（`0.0` 為完整覆蓋，`1.0` 為無測試保護） |
| `risk_tags` | `list[str]` | 風險標籤清單（可為空陣列 `[]`） |

選填欄位：
- `task_id`（`str`）：單筆模式可選，批次模式必填且須為非空白字串。
- `force_route`（`"fast" | "standard" | "mcts"`）：覆寫路由請求（僅允許維持同級或升級，降級請求一律視為非法）。

> 注意：所有數值欄位嚴禁傳入布林值（`true`/`false`）、`NaN`、`Inf` 或負值；任一欄位缺失或型別不符即 fail-closed 回傳 exit `2`。

## 3. 分流評分與路由規則

### 3.1 加權風險分數（`base_score`）

5 項數值因子各自正規化至 `[0.0, 1.0]` 後加權加總（權重總和 `1.0`）：

- `changed_files_factor = min(changed_files_count / 10.0, 1.0)`，權重 `0.20`
- `cross_module_edges_factor = min(cross_module_edges / 5.0, 1.0)`，權重 `0.25`
- `similar_failure_count_factor = min(similar_failure_count / 3.0, 1.0)`，權重 `0.20`
- `spec_ambiguity_factor = spec_ambiguity`，權重 `0.20`
- `coverage_gap_factor = coverage_gap`，權重 `0.15`

### 3.2 低／中／高風險與路由對應

路由等級序列為 `fast (0) < standard (1) < mcts (2)`：

| 風險等級 (`risk_level`) | 判定條件 | 目標路由 (`route`) | 執行策略摘要 |
|---|---|---|---|
| `low` | `score < 0.30` 且未命中高風險標籤 | `fast` | 單一低耦合路徑，輕量快速驗證 |
| `medium` | `0.30 <= score < 0.65` 且未命中高風險標籤 | `standard` | 標準階段拆解、單元／整合測試與常規審計 |
| `high` | `score >= 0.65` **或** 命中高風險標籤 | `mcts` | 高風險切片、前置探索與嚴格逐里程碑把關 |

若命中高風險標籤而 `base_score < 0.85`，系統強制將最終 `score` 設為 `0.85`（原始加權分保留於 `factors.base_score`）。

## 4. 硬不變量（Hard Invariants）

1. **高風險標籤不可降級至 `fast`（或 `standard`）**：
   `risk_tags` 經正規化（去前後空白、轉小寫、連字號與空白轉底線）後，凡命中下列任一高風險類別標籤，一律強制分類為 `risk_level = "high"` 並路由至 `route = "mcts"`，**絕不可路由至 `fast`**：
   - **金流**：`payment`、`billing`、`finance`、`financial`、`transaction`、`金流`
   - **權限**：`auth`、`authz`、`authn`、`permission`、`rbac`、`acl`、`privilege`、`security_boundary`、`權限`
   - **批次刪除**：`batch_delete`、`bulk_delete`、`mass_delete`、`truncate`、`drop_table`、`批次刪除`
   - **不可逆資料異動**：`irreversible_data_change`、`irreversible_data_mutation`、`irreversible_migration`、`destructive_migration`、`schema_drop`、`data_wipe`、`不可逆資料異動`
   - **L0 閘門**：`l0_gate`、`l0_gates`、`l0_redline`、`l0_state_gate`、`l0_audit_gate`、`l0_閘門`、`l0閘門`
2. **禁止強制降級請求**：
   無論透過 CLI `--force-route` 或輸入 JSON `force_route`，若指定之路由等級低於規則評估結果（例如高風險任務或含高風險標籤任務要求降級為 `fast` 或 `standard`，或中風險任務要求降級為 `fast`），一律拒絕請求並回傳 exit `2`。
3. **高風險降級零容忍（批次指標紅線）**：
   批次評估直接串接 `metrics/domain.py`，鎖定 `triage_misroute_rate <= 0.10` 與 `triage_high_risk_downgrade_max == 0`；任何試圖透過 `--thresholds` 覆寫放寬 `triage_high_risk_downgrade_max != 0` 之設定一律以 exit `2` 拒絕。

## 5. CLI 介面與退出碼契約

### 5.1 單筆分流模式

```bash
python3 -B teamwork-workflow/skill/scripts/l0-triage.py \
  --input <task.json> [--thresholds <thresholds.json>] [--force-route <fast|standard|mcts>]
```

`stdout` 輸出單行 JSON：
```json
{"gate": "l0-triage", "ok": true, "route": "fast", "score": 0.02, "risk_level": "low", "factors": {"changed_files": 1, "cross_module_edges": 0, "similar_failure_count": 0, "spec_ambiguity": 0.0, "coverage_gap": 0.0, "risk_tags": [], "matched_hard_risk_tags": [], "hard_invariant_triggered": false, "base_score": 0.02}}
```

### 5.2 批次評估模式

```bash
python3 -B teamwork-workflow/skill/scripts/l0-triage.py \
  --batch <fixture.json> [--thresholds <thresholds.json>]
```

`stdout` 輸出單行 JSON，包含 `gate`、`mode`（`"batch"`）、`ok`、`triage_misroute_rate`、`high_risk_downgrades`、`threshold`、`sample_count`、`reason` 與逐筆 `results`。

### 5.3 退出碼（嚴守 `0 / 1 / 2`）

- `0`：單筆分流完成且無非法降級；或批次指標 `triage_misroute_rate <= 門檻` 且 `high_risk_downgrades == 0`。
- `1`：批次評估未達門檻、`high_risk_downgrades > 0`，或空樣本／類別樣本數不足（fail-closed）。
- `2`：CLI 參數錯誤、檔案不存在或不可讀、JSON／欄位格式不合法、試圖放寬 `triage_high_risk_downgrade_max`，或收到非法強制降級請求。
