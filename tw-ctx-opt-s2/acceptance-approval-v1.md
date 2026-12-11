# 核准紀錄：tw-ctx-opt-s2 v1

- 版本：v1
- 規格路徑：docs/acceptance/tw-ctx-opt-s2.md
- 規格 commit：12a9166f565d8fc8fb8d91198b5f943797e84fdb
- 規格雜湊：bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4
- 核准日期：2026-12-11
- 使用者原話：「核准 v1 規格（commit 12a9166）：docs/acceptance/tw-ctx-opt-s2.md 的全部情境與案例（無例外）」
- 核准範圍：新增 11、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 11、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | TWS2_S01_1 | `slice-milestone.sh --constraints` 僅抽出命中里程碑允許路徑與全域 `*` 之約束 | Stage 2 P1-5 單點約束快取分析與使用者指示 |
| 新增 | TWS2_S01_2 | `pre-audit.sh --constraints` 依變更／未追蹤檔過濾約束並附入合法審查包 | Stage 2 P1-5 前置閘門約束過濾分析 |
| 新增 | TWS2_S01_3 | `--constraints` 指向不存在檔案時安全失敗 | Stage 2 P1-5 錯誤處理規範 |
| 新增 | TWS2_S02_1 | `wf-dispatch.sh` 依 RAG／AC 狀態對 Claude／Codex 套用或略過 MCP 隔離旗標 | Stage 2 P1-6 外部 CLI 冷啟動 MCP 隔離分析 |
| 新增 | TWS2_S02_2 | `agents.d/codex.sh` 支援 `WORKFLOW_CODEX_TIER_*` 環境變數映射且受護欄保護 | Stage 2 P1-6 Codex Tier 映射與護欄分析 |
| 新增 | TWS2_S02_3 | `invoke-auditor.sh --confirm-round`（3C）預設降階 `fast` 並允許顯式覆寫 | Stage 2 P1-6 確認輪 3C 降階調度分析 |
| 新增 | TWS2_S03_1 | 正確產生 `handover`、`review-pack`、`skip`、`constraints` 四類骨架 | Stage 2 P1-7 交接檔骨架生成器分析 |
| 新增 | TWS2_S03_2 | 保護已存在檔案（須 `--force` 才覆寫）並拒絕無效類型或缺參數 | Stage 2 P1-7 骨架防誤覆與錯誤處理規範 |
| 新增 | TWS2_S04_1 | 新增 `references/memory-rag.md`、核心文件連結同步且納入中立性目標清單 | Stage 2 P1-7 Progressive Disclosure 與 SSOT 分析 |
| 新增 | TWS2_S04_2 | `workflow-qa/doc-size-limits.conf` 納管全數 5 份 `teamwork-workflow/skill/references/*.md` 並通過門禁 | Stage 2 P1-7 參考文件大小門禁擴展分析 |
| 新增 | TWS2_S04_3 | 專案既有品質門禁與核心調度／Teamwork 測試維持綠燈 | 專案既有品質門禁契約 |
| 區段新增 | 區段：開頭 | 不影響案例指紋 | 初版建置 |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋 | 初版建置 |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋 | 初版建置 |
| 區段新增 | 區段：索取清單 | 不影響案例指紋 | 初版建置 |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| TWS2_S01_1 | 1ea79782b5c0010d1164f951b6e6133efc20e4e9b906da709f683362ffb077a0 | 有效 | v1 |
| TWS2_S01_2 | 334e5e782544de4415e3ed4629b78371f3a35af30d5f4bbe90429eda55ad0e65 | 有效 | v1 |
| TWS2_S01_3 | e58eaa5a51d2e7aaee1d8cfa5095aa006d37af327f6077d6cbc2fb909dd1d07d | 有效 | v1 |
| TWS2_S02_1 | 54ae4cc6ca0237d01a7e2d5e02e9475cadd0e84d87d9734a2dd489d197087657 | 有效 | v1 |
| TWS2_S02_2 | 0b8b6feb739c88d0cedbe401bbe1cdbf265f556e511c933989a6f8986dd38735 | 有效 | v1 |
| TWS2_S02_3 | 255322c7be225f95a3c8a35ded648ca0a0a846839bba6b8be2ddf30f1fbd75ce | 有效 | v1 |
| TWS2_S03_1 | 8b84d0ae7fc24da4789c05603c32357888b5460d5c6befcb334243455ff3470e | 有效 | v1 |
| TWS2_S03_2 | ef0177e59e97a09da3ae9e8e08a9183c04fec43f3cf985cf04e2c77026408aa6 | 有效 | v1 |
| TWS2_S04_1 | 7327087804195a9e39af8375bb67e9a9c6c0347494f5bba3dc85003d572ed2b6 | 有效 | v1 |
| TWS2_S04_2 | 7d4bef151784eaac997953b2d1a9883923a778a62d542fd87952cec8bc5dc3d4 | 有效 | v1 |
| TWS2_S04_3 | 7f1a69d6d9fc8f17246e1df65d862281e50bb31ea32696853a3e9bcfc47e0f58 | 有效 | v1 |
| 區段：開頭 | a7a3ce2e2f76ac67e7dcb1def1d4c0f2a1abff5cb001905c14375dcec42463a3 | 有效 | v1 |
| 區段：案例展開檢查清單 | 17633c64f28e4d828b7e467003af169648ff9483a158c4fcde10ffab0066e5a2 | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | 08d703314c0213e6ed881f4e041c9612ac8e16ceefea3f1a8309b5625e8c901a | 有效 | v1 |
