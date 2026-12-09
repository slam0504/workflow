ci-fix-p1 第 1 輪審查通過；未發現草案 4.4 定義的阻塞問題。完整測試與遠端 CI 的限制如下。

- 基準 SHA：`9d40e0a2e7d35abe8ec0375e55eca7e999883def`
- 受審 SHA：`657d70b63d0c40f130a7cc6087e65f8a5c08db34`
- 已讀規劃書、交接紀錄、草案第 3 節、共同規則、4.4、5.1，以及五個變更檔案與相關呼叫端。
- 本機 HEAD、遠端追蹤分支均指向受審 SHA；基準為其祖先。審查前後工作樹乾淨，未修改檔案或執行 Git 寫入。

**審查結論與問題清單**

無阻塞問題。

變更僅涵蓋規劃允許的五個檔案。`sim-v0.5.sh` 補上刪除路徑防護及 `cd` 失敗處理；`sim-v0.6.sh:26、87、540–546` 補上路徑防護、變數邊界及明確引用，既有斷言與預期 90 項計數未變。

`check-artifacts.sh:5` 強制使用 `LC_ALL=C`，所有原有 `[：:]` 均改為完整冒號交替比對。新增測試位於 `selftest.sh:272–290、723–730`，README 計數同步為 150。Commit 的 `Refs` 與 `Phase` trailer 符合規劃。

一項非阻塞建議：

- `[建議]` `selftest.sh:727–730` 在沒有 UTF-8 locale 時會改用 `C`，但仍顯示「passes under UTF-8 locale」。建議明確顯示未執行 UTF-8 驗證，避免誤讀。本機確有 `en_US.UTF-8`，不影響本次判定。

**本次驗證結果**

- 10 支追蹤 Shell 腳本在 `C`、`en_US.UTF-8` 下執行 `/bin/bash -n`，全部通過。
- `git diff --check` 通過。
- `doc-size-gate.sh --ci` 在兩種 locale 下均通過。
- Bash 3.2.57 下實測 `${VERIFY_SHA}，main` 字串，正常輸出。
- 將原始 awk 程式與測試 fixture 讀入記憶體，以系統 awk 比較基準及受審版本：
  - 全形逗號案例：基準在 `C` 下錯誤接受；受審版本回傳 1。
  - 有效 `skip-ok.md`：基準在 UTF-8 下錯誤拒絕；受審版本回傳 0。
  - 有效 milestone：受審版本在兩種外部 locale 下均回傳 0。

上述 awk 檢查直接使用實際程式與 fixture，未建立檔案；屬局部驗證，不等同完整腳本測試。

**未驗證項目**

- 未重跑 selftest、兩版 simulation、doc-size-gate 測試套件及完整 quiet-error 掃描：這些測試會建立暫存檔或測試用 Git repository，受本次唯讀審查限制。
- 本機沒有 ShellCheck，未確認 `shellcheck -S warning` 結果。
- 未取得受審 SHA 的 GitHub Actions Ubuntu／macOS 執行結果，仍須依規劃完成遠端終驗。
- 交接記載的 150／90／17／19 項通過，本次僅確認其記載，未獨立重現完整結果。

**試跑觀察**

Git 讀取命令出現 macOS `xcrun_db` 暫存快取寫入遭拒訊息，但相關命令仍成功回傳 SHA、diff 與狀態。一次 Python here-document 同樣被唯讀限制擋下，改以不建立暫存檔的 `python3 -B -c` 完成局部驗證。未提升權限；環境準備時間未量測。

審查結論：通過

