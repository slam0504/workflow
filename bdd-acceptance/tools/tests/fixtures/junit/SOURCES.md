# JUnit 樣本來源（ACT_S11）

每個樣本都含三筆測試：名稱含 `INV_S01_1`（通過）、`INV_S01_2`（失敗）、`INV_S01_3`（skip）。

| 樣本 | 來源 | 驗證狀態 |
|---|---|---|
| `pytest.xml` | 實際產生：pytest 9.2.0（Python 3.15.2），指令 `pytest --junitxml=pytest.xml`，測試為 `tests/test_inv.py::TestInvoice` | 已驗證為實際輸出；僅把本機絕對路徑換成 `/work/py`、`hostname` 換成 `host` |
| `jest.xml` | 實際產生：jest 30.5.2 + jest-junit 17.0.0（Node，預設設定），指令 `JEST_JUNIT_OUTPUT_DIR=.. JEST_JUNIT_OUTPUT_NAME=jest.xml jest --reporters=jest-junit` | 已驗證為實際輸出；僅把本機絕對路徑換成 `/work/js`。注意：jest-junit 預設的 `classname` 與 `name` 相同，都是「describe 標題 + 測試標題」，失敗元素沒有 `message` 屬性 |
| `go.xml` | 實際產生：gotestsum（`gotest.tools/gotestsum@latest`，Go 1.27.4），指令 `gotestsum --junitfile go.xml ./...`，module 為 `example.com/inv` | 已驗證為實際輸出（未改動）。注意：`classname` 是 package 路徑、testcase 順序不等於原始碼順序、skip 訊息是整段輸出 |
| `phpunit.xml` | **手寫**：本機沒有 `php`，依 PHPUnit 產生 JUnit XML 的原始碼自行編寫，依據與逐項對照見下一節 | **未驗證**：未以真實 PHPUnit 產生，與真實輸出的差異未知；下一節只是對照原始碼，不是真實輸出驗證 |

產生用的專案放在 `.scratch/junit-samples/`（不 commit）。

## PHPUnit 樣本依據與逐項對照

- 依據：PHPUnit 原始碼 tag `13.5.1`（commit tag object `de2852b043076f37458357310f943578f74f68d0`，2026-12-06 以 GitHub API 取得）中產生 JUnit XML 的類別 `src/Logging/JUnit/JunitXmlLogger.php`：https://github.com/sebastianbergmann/phpunit/blob/13.5.1/src/Logging/JUnit/JunitXmlLogger.php
- 限制：嘗試讀取 `https://docs.phpunit.de/en/13.0/logging.html` 與 `.../en/12.0/logging.html` 都回 404，沒有取得官方文件頁面，所以不引用文件頁面；PHPUnit 也沒有在上述原始碼中提供 JUnit XSD，未找到 schema 可對照。只對照了 13.5.1 一個版本，其他版本（例如 10、11、12）未對照。
- 逐項對照（樣本與 `JunitXmlLogger.php` 13.5.1）：

| 項目 | 原始碼的行為 | 樣本 | 結果 |
|---|---|---|---|
| 根元素 | `createDocument()` 建立 `testsuites`，沒有設定屬性 | `<testsuites>` 無屬性 | 相符 |
| testsuite 屬性 | `testSuiteStarted()` 設 `name`；僅 test class 的 suite 加 `file`；`testSuiteFinished()` 設 `tests`、`assertions`、`errors`、`failures`、`skipped`、`time`（`%F`，六位小數） | 外層 `Invoice Suite` 無 `file`；內層 `Tests\InvoiceTest` 有 `file`；皆有六個統計屬性，`time` 六位小數 | 相符 |
| 巢狀 testsuite | 第一層 suite 附加在根元素，其後 suite 附加在上一層 suite；統計向上一層累計 | 兩層巢狀，外層統計等於內層 | 相符 |
| testcase 屬性 | `createTestCase()` 設 `name`、`file`；test method 另設 `line`、`class`（完整類別名稱，含反斜線）、`classname`（反斜線換成 `.`）；`handleFinish()` 設 `assertions`、`time` | 皆有，`class` 為 `Tests\InvoiceTest`、`classname` 為 `Tests.InvoiceTest` | 相符（屬性順序不同，XML 屬性順序無語意） |
| failure | `handleFault($event, 'failure')`：元素 `failure`，屬性只有 `type`（例外類別全名），沒有 `message` 屬性；內文為 `<類別>::<方法>` 換行後接例外描述與 stack trace | `<failure type="PHPUnit\Framework\ExpectationFailedException">`，內文以 `Tests\InvoiceTest::testINV_S01_2_fail` 開頭，後接描述與路徑行 | 相符（內文為手寫的代表內容） |
| error | 同 failure，元素名為 `error` | 樣本沒有 error 元素 | 樣本未涵蓋（ACT_S11 只要求通過、失敗、skip 各一筆） |
| skipped | `handleIncompleteOrSkipped()`：建立 `skipped` 空元素，沒有屬性與內文（標示 incomplete 也用同一元素） | `<skipped/>` | 相符 |
| 統計 | failure、error、skipped 分別累加 `failures`、`errors`、`skipped` | `failures="1" skipped="1" errors="0"` | 相符 |
| 時間累計 | `handleFinish()` 把 testcase 的時間累加到所屬 suite，子 suite 結束時再累加到父 suite | 三筆 testcase：0.004100 + 0.003900 + 0.000500 = 0.008500；內層與外層 suite 的 `time` 都應為 0.008500 | 第 2 輪審查發現原樣本兩層 suite 都是 0.012345，與累計方式不符，已修正為 0.008500（見下方結論） |

- 結論：第 2 輪審查發現原樣本兩層 testsuite 的 `time`（0.012345）與 13.5.1 的時間累計方式不符，已將兩層 `time` 修正為 0.008500（以 xml.etree 與 `decimal.Decimal` 精確核對：各 suite 的時間等於其子 testcase 與子 suite 時間的和，統計屬性與 testcase 一致），其餘項目與原始碼相符。仍是手寫樣本，真實 PHPUnit 輸出（含資料提供者、`system-out`、PHPT、incomplete、risky 等情況）未驗證。
