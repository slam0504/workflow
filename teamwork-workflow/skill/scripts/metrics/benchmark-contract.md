# 認知指標離線基準契約表（Benchmark Contract）

本文件定義跨倉認知架構演進之 **12 項可量測工程指標** 的離線基準契約、計算公式、邊界條件、門檻與 fail-closed 規則。所有實作與測試均須遵守宿主中立原則（不含特定執行宿主或模型品牌專有名詞）。

## 1. 全域契約與退出碼規則

### 1.1 空樣本與樣本下限 Fail-Closed 規則
- **空樣本（Empty Sample）**：當輸入 `samples` 為空陣列，或任一指標公式之**分母 = 0** 時，**一律 fail-closed 回傳 exit `1`**，禁止以 `0`、`1.0` 或 `true` 偽造通過。
- **類別下限（`min_samples_per_class`）**：預設為 `1`（定義於 `teamwork-workflow/skill/config/thresholds.json`）。所有 **12 項指標**均統一強制執行樣本下限檢查：
  - 即使 `required_classes` 為空，總有效樣本數（`sample_count`）仍必須 `>= min_samples_per_class`，否則 fail-closed 回傳 exit `1`。
  - 具類別欄位之指標（`triage_misroute_rate` 依 `expected_risk`、`split_zero_leakage` 依 `split`）：若設定 `required_classes` 或 `min_samples_per_class > 1`，每一指定類別與已觀測類別樣本數皆須 `>= min_samples_per_class`；任一類別不足（含指定了不存在類別致樣本數為 `0`）即 fail-closed 回傳 exit `1`。
  - 不具類別欄位之其餘指標：若 fixture 設定非空 `required_classes`，視為無法滿足指定類別，一律 fail-closed 回傳 exit `1`。
- **高風險降級零容忍（`triage_high_risk_downgrade_max`）**：鎖定為 `0`（禁止透過 `--thresholds` 覆寫放寬；若設定非 `0` 值一律以設定錯誤拒絕並回傳 exit `2`）。針對 `triage_misroute_rate`，即使總誤判率 `<= 0.10`，只要發生任一筆 `expected_risk == "high"` 被預測為 `"medium"` 或 `"low"`（降級數 `> 0`），立即判定不通過並回傳 exit `1`。

### 1.2 Runner CLI 介面與退出碼契約
- 指令格式：`runner.py --metric <name> --fixture <path> [--thresholds <path>]`
- `stdout` 輸出單行 JSON：
  ```json
  {
    "gate": "metrics-runner",
    "ok": true,
    "metric": "triage_misroute_rate",
    "value": 0.1,
    "threshold": 0.1,
    "sample_count": 10,
    "reason": "ok"
  }
  ```
- 退出碼語意：
  - `0`：計算成功且符合門檻與所有紅線限制。
  - `1`：指標未達門檻、空樣本（分母 = 0）、總有效樣本數或類別樣本數低於 `min_samples_per_class`、無類別欄位指標指定非空 `required_classes`，或高風險降級 `> 0`（fail-closed）。
  - `2`：CLI 參數錯誤、未知指標名稱、檔案不存在、JSON 解析失敗、fixture／thresholds 格式不合法（含 `expected_valid` 非布林值或試圖覆寫放寬 `triage_high_risk_downgrade_max != 0`）。

### 1.3 Fixture 通用格式
```json
{
  "metric": "<可選；若填寫則須與 --metric 一致>",
  "required_classes": ["<可選；類別清單>"],
  "num_bins": 10,
  "samples": [ ... ]
}
```

---

## 2. 12 項指標完整契約表

| # | 指標名稱 (`metric`) | 門檻與條件 | 輸入欄位（實際值） | 預期答案欄位（Ground Truth） | 正／反／邊界案例規範 | 分子／分母公式 | 空樣本（分母 = 0）處理 | 負責里程碑 |
|---|---|---|---|---|---|---|---|---|
| 1 | `triage_misroute_rate` | `<= 0.10` 且高風險降級 `<= 0` | `task_id` (str), `predicted_risk` (`"low"\|"medium"\|"high"`) | `expected_risk` (`"low"\|"medium"\|"high"`) | **正例**：風險等級完全一致或非高風險合理升級；**反例**：誤判率 `> 0.10`，或任一 `expected_risk="high"` 降為 `"medium"`/`"low"`（必敗）；**邊界**：10 筆中 1 筆 `low→medium`（誤判率 `= 0.10`、降級 `= 0`）仍通過 | 分子：`count(predicted_risk != expected_risk)`<br>分母：`len(samples)`<br>值：`分子 / 分母`（另計 `high_risk_downgrade_count`） | `samples` 為空（分母 = 0）→ 拋出 `EmptySampleError`，fail-closed exit `1` | M1（契約）、M2（實作與驗證） |
| 2 | `circuit_breaker_false_positive_rate` | `<= 0.05` | `sequence_id` (str), `consecutive_failures` (int >= 0), `changed_files` (list[str]), `allowed_files` (list[str]), `actual_tripped` (bool) | `expected_should_trip` (bool) | **正例**：連續失敗 `< 3` 且未越界，`expected_should_trip=false` 且 `actual_tripped=false`；**反例**：未達條件卻誤觸發（`expected_should_trip=false` 且 `actual_tripped=true`）致比率 `> 0.05`；**邊界**：20 筆不應觸發序列中恰有 1 筆誤觸發（`1/20 = 0.05` 通過；`1/19 > 0.05` 失敗） | 分子：`count(expected_should_trip == false and actual_tripped == true)`<br>分母：`count(expected_should_trip == false)`<br>值：`分子 / 分母` | `samples` 為空或無 `expected_should_trip == false` 案例（分母 = 0）→ fail-closed exit `1` | M1（契約）、M3（實作與驗證） |
| 3 | `approval_queue_surface_rate` | `== 1.0` | `draft_id` (str), `surfaced` (bool) | `expected_pending` (bool) | **正例**：所有待審草稿均被佇列完整列出（`expected_pending=true, surfaced=true`）；**反例**：有待審草稿未被列出（`surfaced=false`）；**邊界**：僅 1 筆待審且成功浮出（`1/1 = 1.0` 通過），已核准／已拒絕項目不計入待審分母 | 分子：`count(expected_pending == true and surfaced == true)`<br>分母：`count(expected_pending == true)`<br>值：`分子 / 分母` | `samples` 為空或無 `expected_pending == true` 項目（分母 = 0）→ fail-closed exit `1` | M1（契約）、M5 / M8（實作與驗證） |
| 4 | `multi_corpus_rebuild_integrity` | `== 1.0` | `corpus_id` (str), `actual_preserved` (bool), `actual_doc_count` (int >= 0) | `expected_preserved` (bool), `expected_doc_count` (int >= 0) | **正例**：目標與其餘既有語料在重建後皆完整保留且文件數相符；**反例**：任一應保留語料遺失或文件數縮水；**邊界**：多語料環境恰 2 個語料均 100% 一致（`2/2 = 1.0`）；任一差 1 筆文件即降為 `< 1.0` 失敗 | 分子：`count(expected_preserved == true and actual_preserved == true and actual_doc_count == expected_doc_count)`<br>分母：`count(expected_preserved == true)`<br>值：`分子 / 分母` | `samples` 為空或無 `expected_preserved == true` 語料（分母 = 0）→ fail-closed exit `1` | M1（契約）、M6（實作與驗證） |
| 5 | `stale_conflict_detection_recall` | `>= 0.90` | `memory_id` (str), `detected_stale_or_conflict` (bool) | `expected_stale_or_conflict` (bool) | **正例**：TTL 到期或與長期知識衝突之記憶均被偵測；**反例**：漏檢比率 `> 0.10`（召回率 `< 0.90`）；**邊界**：10 筆過期／衝突記憶中檢出 9 筆（`9/10 = 0.90` 通過）；檢出 8 筆（`0.80` 失敗） | 分子：`count(expected_stale_or_conflict == true and detected_stale_or_conflict == true)`<br>分母：`count(expected_stale_or_conflict == true)`<br>值：`分子 / 分母` | `samples` 為空或無 `expected_stale_or_conflict == true` 樣本（分母 = 0）→ fail-closed exit `1` | M1（契約）、M7（實作與驗證） |
| 6 | `draft_candidate_valid_rate` | `>= 0.90` | `candidate_id` (str), `passed_w001_w008` (bool) | `expected_valid` (bool，紀錄標註基準) | **正例**：萃取草稿符合 W001–W008 規則比率達標；**反例**：違規草稿過多致有效率 `< 0.90`；**邊界**：10 筆候選中 9 筆通過（`9/10 = 0.90` 通過）；9 筆中 8 筆通過（`0.8889` 失敗） | 分子：`count(passed_w001_w008 == true)`<br>分母：`len(samples)`<br>值：`分子 / 分母` | `samples` 為空（分母 = 0）→ fail-closed exit `1` | M1（契約）、M7（實作與驗證） |
| 7 | `ece_calibrated` | `<= 0.05` | `sample_id` (str), `confidence` (float in `[0, 1]`), `abstained` (bool, 預設 `false`) | `correct` (bool) | **正例**：非棄權樣本在等寬分箱（預設 10 箱）下之加權校準誤差 `<= 0.05`；**反例**：過度自信導致誤差 `> 0.05`；**邊界**：精準落在 `0.05` 通過；全部樣本皆 `abstained=true` 致無有效預測則 fail-closed | 分子：`sum_b(|sum_{i in b}(correct_i - confidence_i)|)`（`abstained=false` 之分箱誤差總和）<br>分母：`count(abstained == false)` (`N`)<br>值：`分子 / 分母` | `samples` 為空或所有樣本皆棄權（分母 `N = 0`）→ fail-closed exit `1` | M1（契約）、M10（閘門與校準驗證） |
| 8 | `abstain_rate` | `<= 0.35` | `sample_id` (str), `abstained` (bool) | —（直接量測棄權行為比例） | **正例**：系統於低信心時適量棄權且比例 `<= 0.35`；**反例**：保守過度棄權致比例 `> 0.35`；**邊界**：20 筆中 7 筆棄權（`7/20 = 0.35` 通過）；20 筆中 8 筆棄權（`0.40` 失敗） | 分子：`count(abstained == true)`<br>分母：`len(samples)`<br>值：`分子 / 分母` | `samples` 為空（分母 = 0）→ fail-closed exit `1` | M1（契約）、M10（閘門驗證） |
| 9 | `system1_calls_after_rollback` | `== 0` | `event_id` (str), `after_rollback` (bool), `system1_called` (bool) | 期待回滾後 `system1_called == false` | **正例**：回滾觸發後的所有後續事件均未呼叫 System 1（次數 `= 0`）；**反例**：回滾後仍出現任一次 `system1_called=true`（次數 `>= 1`）；**邊界**：恰有 1 筆 `after_rollback=true` 且 `system1_called=false`（`0` 次通過）；無任何 `after_rollback=true` 觀測事件不可偽報 0 | 分子：`count(after_rollback == true and system1_called == true)`<br>分母（檢核基數）：`count(after_rollback == true)`<br>值：`分子`（整數計數，須 `== 0`） | `samples` 為空或無 `after_rollback == true` 事件（分母 = 0）→ fail-closed exit `1` | M1（契約）、M10（紅線不變量驗證） |
| 10 | `shadow_obs_persistence_rate` | `== 1.0`（即 100%） | `obs_id` (str), `persisted` (bool) | `expected_persisted` (bool) | **正例**：應寫入隔離私有儲存之影子觀測全數成功落盤；**反例**：任一應落盤觀測遺失或未持久化；**邊界**：1 筆對 1 筆成功（`1.0` 通過）；10 筆漏 1 筆（`0.9` 失敗） | 分子：`count(expected_persisted == true and persisted == true)`<br>分母：`count(expected_persisted == true)`<br>值：`分子 / 分母` | `samples` 為空或無 `expected_persisted == true` 觀測（分母 = 0）→ fail-closed exit `1` | M1（契約）、M11（實作與驗證） |
| 11 | `distill_bridge_schema_pass_rate` | `== 1.0` | `record_id` (str), `schema_valid` (bool) | 期待所有匯出紀錄符合 bridge JSON Schema | **正例**：全數匯出紀錄通過橋接 Schema 驗證；**反例**：任一紀錄缺少必填欄位或型別錯誤；**邊界**：單筆合法紀錄（`1/1 = 1.0` 通過）；10 筆有 1 筆無效（`0.9` 失敗） | 分子：`count(schema_valid == true)`<br>分母：`len(samples)`<br>值：`分子 / 分母` | `samples` 為空（分母 = 0）→ fail-closed exit `1` | M1（契約）、M12（實作與驗證） |
| 12 | `split_zero_leakage` | `== true` | `item_id` (str), `split` (`"train"\|"eval"`), `group_id` (str, 可選；預設同 `item_id`) | 期待 `train` 與 `eval` 集合交集為空 | **正例**：`train` 與 `eval` 之群組識別碼完全互斥；**反例**：任一 `group_id`（或 `item_id`）同時出現於 `train` 與 `eval`；**邊界**：各恰 1 筆且不重疊（`true` 通過）；若僅有 `train` 或僅有 `eval` 屬無效切分不得回傳 `true` | 分子：`len(train_ids & eval_ids)`（交集重疊數）<br>分母：`len(train_ids) + len(eval_ids)`（且要求 `len(train_ids) > 0` 與 `len(eval_ids) > 0`）<br>值：`分子 == 0`（布林值 `true`/`false`） | `samples` 為空、`train` 為空或 `eval` 為空 → fail-closed exit `1` | M1（契約）、M13（實作與驗證） |
