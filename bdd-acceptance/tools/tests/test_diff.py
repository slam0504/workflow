import unittest

from helpers import (FixtureProject, edit_record, hash_object, lines_with,
                     output_of, parse_diff_rows, parse_table_rows, result_of,
                     section, tree_digest)

CASES = [
    {"id": "INV_S01_1", "desc": "案例一之一", "expected": "預期一之一"},
    {"id": "INV_S01_2", "desc": "案例一之二", "expected": "預期一之二"},
    {"id": "INV_S01_3", "desc": "案例一之三", "expected": "預期一之三"},
]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", "tests/test_fixture.py"),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", "tests/test_fixture.py"),
    ("INV_S01_3", "test_fixture.InvTests::test_INV_S01_3_ok", "tests/test_fixture.py"),
]


def make(tc, cases=None, manifest=None, **kwargs):
    c = cases if cases is not None else CASES
    m = manifest if manifest is not None else [
        (item["id"], "test_fixture.InvTests::test_%s_ok" % item["id"], "tests/test_fixture.py")
        for item in c
    ]
    return FixtureProject(tc, c, m, record_format="table", **kwargs)


def _diff_by_item(rows):
    return {r["項目"]: r for r in rows}


def _summary_line(stdout):
    for ln in section(stdout, "本版差異").splitlines():
        if ln.startswith("- 摘要："):
            return ln.strip()
    return ""


def _h2_headings(stdout):
    return [ln.strip() for ln in stdout.splitlines() if ln.startswith("## ")]


class DiffTests(unittest.TestCase):
    def _assert_usage_error_not_argparse(self, proc):
        out = output_of(proc)
        self.assertEqual(proc.returncode, 2, out)
        self.assertNotIn("Traceback", proc.stderr)
        self.assertNotIn("unrecognized arguments", out)
        self.assertNotIn("the following arguments are required", out)

    def test_ACT_S14_1_no_prev(self):
        fx = make(self)
        proc = fx.diff()
        self.assertEqual(proc.returncode, 0, output_of(proc))
        # AC-ASSERT: ACT_S14_1 沒有前一版時只輸出本版差異與指紋表兩節
        self.assertEqual(_h2_headings(proc.stdout), ["## 本版差異", "## 指紋表"])
        diff_rows = parse_diff_rows(proc.stdout)
        by_item = _diff_by_item(diff_rows)
        table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S14_1 全部案例列為新增，指紋表全部有效且核准於都是 v1
        for cid in ("INV_S01_1", "INV_S01_2", "INV_S01_3"):
            self.assertIn(cid, by_item, diff_rows)
            self.assertEqual(by_item[cid]["異動"], "新增")
            self.assertEqual(by_item[cid]["來源"], "")
        self.assertTrue(table, proc.stdout)
        for item, row in table.items():
            self.assertEqual(row["狀態"], "有效", item)
            self.assertEqual(row["核准於"], "v1", item)
        self.assertIn("新增 3、修改 0、移除 0、未變 0", _summary_line(proc.stdout))

    def test_ACT_S14_2_with_prev_all_change_types(self):
        fx = make(self)
        v1_table = parse_table_rows(fx.approval_path.read_text(encoding="utf-8"))
        fx.rewrite_spec("| INV_S01_2 | 案例一之二 |", "| INV_S01_2 | 案例一之二修訂 |")
        fx.rewrite_spec(
            "| INV_S01_3 | 案例一之三 | 預期一之三 | 正常 | 新增 | integration | fake |",
            "| INV_S01_4 | 案例一之四 | 預期一之四 | 正常 | 新增 | integration | fake |",
        )
        fx.commit("docs: 新增修改移除未變各一")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(_h2_headings(proc.stdout), ["## 本版差異", "## 指紋表"])
        diff_rows = parse_diff_rows(proc.stdout)
        by_item = _diff_by_item(diff_rows)
        table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S14_2 新增修改移除的異動欄正確，未變不出現在本版差異
        self.assertEqual(len(diff_rows), 3, diff_rows)
        self.assertEqual(by_item["INV_S01_4"]["異動"], "新增")
        self.assertEqual(by_item["INV_S01_2"]["異動"], "修改")
        self.assertEqual(by_item["INV_S01_3"]["異動"], "移除")
        self.assertNotIn("INV_S01_1", by_item)
        for row in diff_rows:
            self.assertEqual(row["來源"], "", row)
        # AC-ASSERT: ACT_S14_2 移除的案例在指紋表為作廢，未變沿用 v1，新增與修改為 v2
        self.assertEqual(table["INV_S01_3"]["狀態"], "作廢")
        self.assertEqual(table["INV_S01_3"]["核准於"], "v2")
        self.assertEqual(table["INV_S01_1"]["狀態"], "有效")
        self.assertEqual(table["INV_S01_1"]["核准於"], "v1")
        self.assertEqual(table["INV_S01_1"]["指紋"], v1_table["INV_S01_1"]["指紋"])
        self.assertEqual(table["INV_S01_2"]["狀態"], "有效")
        self.assertEqual(table["INV_S01_2"]["核准於"], "v2")
        self.assertEqual(table["INV_S01_4"]["狀態"], "有效")
        self.assertEqual(table["INV_S01_4"]["核准於"], "v2")
        # AC-ASSERT: ACT_S14_2 摘要行的新增修改移除未變數字正確
        summary = _summary_line(proc.stdout)
        self.assertIn("新增 1、修改 1、移除 1、未變 1", summary)
        self.assertIn("區段變動：無", summary)

    def test_ACT_S14_3_retired_persists_across_versions(self):
        fx = make(self, cases=CASES[:2])
        # v2: 移除 INV_S01_2
        fx.rewrite_spec("| INV_S01_2 | 案例一之二 | 預期一之二 | 正常 | 新增 | integration | fake |\n", "")
        fx.commit("docs: v2 移除 INV_S01_2")
        v2 = fx.approve("v2", [])
        # v3: 新增 INV_S01_3
        row1 = "| INV_S01_1 | 案例一之一 | 預期一之一 | 正常 | 新增 | integration | fake |"
        row3 = "| INV_S01_3 | 案例一之三 | 預期一之三 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row1, row1 + "\n" + row3)
        fx.commit("docs: v3 新增 INV_S01_3")
        proc3 = fx.diff(v2)
        self.assertEqual(proc3.returncode, 0, output_of(proc3))
        v3 = fx.approve("v3", [])
        # v4: 修改 INV_S01_1
        fx.rewrite_spec("| INV_S01_1 | 案例一之一 |", "| INV_S01_1 | 案例一之一 v4 |")
        fx.commit("docs: v4 修改 INV_S01_1")
        proc4 = fx.diff(v3)
        self.assertEqual(proc4.returncode, 0, output_of(proc4))
        table3 = parse_table_rows(proc3.stdout)
        table4 = parse_table_rows(proc4.stdout)
        # AC-ASSERT: ACT_S14_3 v2 作廢的案例在 v3 與 v4 的指紋表仍保留作廢列且核准於為 v2
        self.assertIn("INV_S01_2", table3)
        self.assertEqual(table3["INV_S01_2"]["狀態"], "作廢")
        self.assertEqual(table3["INV_S01_2"]["核准於"], "v2")
        self.assertNotIn("INV_S01_2", _diff_by_item(parse_diff_rows(proc3.stdout)))
        self.assertIn("INV_S01_2", table4)
        self.assertEqual(table4["INV_S01_2"]["狀態"], "作廢")
        self.assertEqual(table4["INV_S01_2"]["核准於"], "v2")
        self.assertNotIn("INV_S01_2", _diff_by_item(parse_diff_rows(proc4.stdout)))

    def test_ACT_S14_4_existing_case_modified(self):
        cases = [
            {"id": "INV_S01_1", "desc": "既有行為案例", "expected": "預期一", "status": "既有"},
            {"id": "INV_S01_2", "desc": "新增行為案例", "expected": "預期二", "status": "新增"},
        ]
        fx = make(self, cases=cases)
        fx.rewrite_spec("| 既有行為案例 |", "| 既有行為案例修訂 |")
        fx.commit("docs: 修改行為狀態為既有的案例")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        by_item = _diff_by_item(parse_diff_rows(proc.stdout))
        # AC-ASSERT: ACT_S14_4 行為狀態為既有的案例被修改時，異動欄為「修改（既有，不要求紅燈）」
        self.assertIn("INV_S01_1", by_item)
        self.assertEqual(by_item["INV_S01_1"]["異動"], "修改（既有，不要求紅燈）")
        self.assertNotIn("INV_S01_2", by_item)

    def test_ACT_S14_5_read_only(self):
        fx = make(self)
        fx.write(".scratch/existing.txt", "keep me\n")
        before = tree_digest(fx.root)
        self.assertIn(".scratch/existing.txt", before)
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        after = tree_digest(fx.root)
        # AC-ASSERT: ACT_S14_5 執行前後工作目錄每個檔案的路徑與內容雜湊都相同（含 .scratch/）
        self.assertEqual(after, before)

    def test_ACT_S14_6_spec_differs_from_prev(self):
        fx = make(self)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一未核准修改 |")
        fx.commit("docs: 修改規格但尚未更新核准紀錄")
        proc = fx.diff(fx.approval_path)
        # AC-ASSERT: ACT_S14_6 規格與前一版核准紀錄不符時仍正常輸出且結束碼為 0
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(_h2_headings(proc.stdout), ["## 本版差異", "## 指紋表"])
        self.assertEqual(_diff_by_item(parse_diff_rows(proc.stdout))["INV_S01_1"]["異動"], "修改")

    def test_ACT_S14_7_legacy_prev(self):
        fx = make(self, cases=CASES[:2])
        legacy_v1 = fx.approve(
            "v1", [], record_format="legacy", file_name="legacy-v1.md",
            user_quote="「同意初版規格」",
        )
        row2 = "| INV_S01_2 | 案例一之二 | 預期一之二 | 正常 | 新增 | integration | fake |"
        row3 = "| INV_S01_3 | 案例一之三 | 預期一之三 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row2, row2 + "\n" + row3)
        fx.commit("docs: 舊格式 v1 之後新增一筆案例")
        proc = fx.diff(legacy_v1)
        # AC-ASSERT: ACT_S14_7 前一版是舊格式核准紀錄（原話無版本字串）時正常輸出且結束碼為 0
        self.assertEqual(proc.returncode, 0, output_of(proc))
        by_item = _diff_by_item(parse_diff_rows(proc.stdout))
        table = parse_table_rows(proc.stdout)
        self.assertEqual(by_item["INV_S01_3"]["異動"], "新增")
        self.assertNotIn("INV_S01_1", by_item)
        self.assertNotIn("INV_S01_2", by_item)
        self.assertEqual(table["INV_S01_1"]["核准於"], "v1")
        self.assertEqual(table["INV_S01_2"]["核准於"], "v1")
        self.assertEqual(table["INV_S01_3"]["核准於"], "v2")

    def test_ACT_S14_7_legacy_prev_removed_case(self):
        fx = make(self, cases=CASES[:2])
        legacy_v1 = fx.approve(
            "v1", [], record_format="legacy", file_name="legacy-v1.md",
            user_quote="「同意初版規格」",
        )
        fx.rewrite_spec("| INV_S01_2 | 案例一之二 | 預期一之二 | 正常 | 新增 | integration | fake |\n", "")
        fx.commit("docs: 舊格式 v1 之後移除案例")
        proc = fx.diff(legacy_v1)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        by_item = _diff_by_item(parse_diff_rows(proc.stdout))
        table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S14_7 舊版有而本版規格沒有的案例列為移除並在指紋表為作廢
        self.assertEqual(by_item["INV_S01_2"]["異動"], "移除")
        self.assertEqual(table["INV_S01_2"]["狀態"], "作廢")
        self.assertEqual(table["INV_S01_2"]["核准於"], "v2")
        self.assertEqual(table["INV_S01_1"]["狀態"], "有效")
        self.assertEqual(table["INV_S01_1"]["核准於"], "v1")

    def test_ACT_S14_7_legacy_prev_special_chars_unchanged(self):
        fx = make(
            self,
            cases=CASES[:2],
            sections=[("特殊字元區段", "區段甲\r區段乙\u2028區段丙")],
            scenarios={"INV_S01": {"extra": "情境甲\r情境乙\u2028情境丙"}},
        )
        legacy_v1 = fx.approve(
            "v1", [], record_format="legacy", file_name="legacy-v1.md",
            user_quote="「同意初版規格」",
        )
        proc = fx.diff(legacy_v1)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        # AC-ASSERT: ACT_S14_7 含單獨 CR 與 U+2028 且自舊版核准後未變動時沒有任何異動
        summary = _summary_line(proc.stdout)
        self.assertIn("新增 0、修改 0、移除 0", summary)
        self.assertIn("區段變動：無", summary)
        self.assertEqual(parse_diff_rows(proc.stdout), [], proc.stdout)
        table = parse_table_rows(proc.stdout)
        for item, row in table.items():
            self.assertEqual(row["狀態"], "有效", item)
            self.assertEqual(row["核准於"], "v1", item)

    def test_ACT_S14_8_blob_missing(self):
        fx = make(self)
        legacy_v1 = fx.approve(
            "v1", [], record_format="legacy", file_name="legacy-v1.md",
            spec_hash="0" * 40, user_quote="「同意初版規格」",
        )
        proc = fx.diff(legacy_v1)
        # AC-ASSERT: ACT_S14_8 舊格式前一版的規格 blob 取不到時結束碼為 2
        self._assert_usage_error_not_argparse(proc)

    def test_ACT_S14_8_blob_unparsable(self):
        fx = make(self)
        orig_bytes = fx.spec_path.read_bytes()
        fx.rewrite_spec(
            "```gherkin\n"
            "Scenario: 情境 INV_S01\n"
            "  Given 前置條件\n"
            "  When 執行動作\n"
            "  Then 預期結果\n"
            "```",
            "（無 Gherkin 區塊，無法解析）",
        )
        bad_commit = fx.commit("test: 無法解析的舊規格")
        bad_blob = hash_object(fx.spec_path)
        legacy_v1 = fx.approve(
            "v1", [], record_format="legacy", file_name="legacy-v1.md",
            spec_commit=bad_commit, spec_hash=bad_blob, user_quote="「同意初版規格」",
        )
        fx.write_spec_bytes(orig_bytes)
        fx.commit("test: 還原合法規格")
        proc = fx.diff(legacy_v1)
        # AC-ASSERT: ACT_S14_8 舊格式前一版的規格 blob 無法依規則解析時結束碼為 2
        self._assert_usage_error_not_argparse(proc)

    def test_ACT_S14_8_hash_not_in_commit(self):
        fx = make(self)
        commit_a = fx.head()
        blob_a = hash_object(fx.spec_path)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一第二版 |")
        fx.commit("docs: 產生不同 blob")
        blob_b = hash_object(fx.spec_path)
        self.assertNotEqual(blob_a, blob_b)
        legacy_v1 = fx.approve(
            "v1", [], record_format="legacy", file_name="legacy-v1.md",
            spec_commit=commit_a, spec_hash=blob_b, user_quote="「同意初版規格」",
        )
        proc = fx.diff(legacy_v1)
        # AC-ASSERT: ACT_S14_8 舊格式前一版的規格雜湊不等於規格 commit 中規格路徑的 blob 時結束碼為 2
        self._assert_usage_error_not_argparse(proc)

    def test_ACT_S14_9_prev_has_prev_field_without_table(self):
        fx = make(self)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v2 |")
        fx.commit("docs: v2 規格")
        v2 = fx.approve("v2", [])
        text = v2.read_text(encoding="utf-8")
        idx = text.index("## 指紋表")
        edit_record(v2, text[idx:], "")
        updated = v2.read_text(encoding="utf-8")
        self.assertIn("- 前一版：", updated)
        self.assertNotIn("## 指紋表", updated)
        proc = fx.diff(v2)
        # AC-ASSERT: ACT_S14_9 前一版有「前一版」欄卻沒有「指紋表」一節時結束碼為 2
        self._assert_usage_error_not_argparse(proc)


class IdRuleTests(unittest.TestCase):
    def _assert_id_rule_rejected(self, proc, bad_id, marker=None):
        out = output_of(proc)
        self.assertEqual(proc.returncode, 1, out)
        lines = proc.stdout.splitlines()
        self.assertTrue(lines, out)
        self.assertEqual(lines[0].strip(), "結論：不通過", out)
        self.assertEqual(result_of(proc), "結論：不通過", out)
        self.assertNotIn("## 本版差異", proc.stdout)
        self.assertNotIn("## 指紋表", proc.stdout)
        if marker is not None:
            self.assertTrue(lines_with(proc.stdout, bad_id, marker), out)
        else:
            self.assertIn(bad_id, proc.stdout, out)

    def test_ACT_S15_1_retired_scenario_reused(self):
        cases = [{"id": "INV_S01_1"}, {"id": "INV_S02_1"}]
        fx = make(self, cases=cases)
        # v2: 移除整個 INV_S01 情境，使 INV_S01 全部案例作廢
        raw = fx.spec_path.read_bytes().decode("utf-8")
        s1_start = raw.index("## INV_S01 ")
        s2_start = raw.index("## INV_S02 ")
        fx.write(fx.spec_rel, raw[:s1_start] + raw[s2_start:])
        fx.commit("docs: v2 移除整個 INV_S01 情境")
        v2 = fx.approve("v2", [])
        # v3 草案: 重用已作廢情境 ID INV_S01，底下用沒用過的流水號 INV_S01_2
        reused = (
            "\n## INV_S01 重用已作廢情境\n\n"
            "```gherkin\n"
            "Scenario: 重用情境\n"
            "  Given 前置條件\n"
            "  When 執行動作\n"
            "  Then 預期結果\n"
            "```\n\n"
            "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |\n"
            "|---|---|---|---|---|---|---|\n"
            "| INV_S01_2 | 沒用過的流水號 | 預期結果 | 正常 | 新增 | integration | fake |\n"
        )
        fx.write(fx.spec_rel, fx.spec_path.read_bytes().decode("utf-8") + reused)
        fx.commit("docs: 重用已作廢情境 ID")
        proc = fx.diff(v2)
        # AC-ASSERT: ACT_S15_1 已作廢情境 ID 再次出現時結束碼 1、第一行結論不通過、不輸出兩節並標已作廢的情境 ID 被重新使用
        self._assert_id_rule_rejected(proc, "INV_S01", "已作廢的情境 ID 被重新使用")

    def test_ACT_S15_1_scenario_still_active(self):
        fx = make(self, cases=CASES[:2])
        fx.rewrite_spec(
            "| INV_S01_2 | 案例一之二 | 預期一之二 | 正常 | 新增 | integration | fake |",
            "| INV_S01_3 | 案例一之三 | 預期一之三 | 正常 | 新增 | integration | fake |",
        )
        fx.commit("docs: 同一版移除一個案例並新增另一個（情境仍有有效列）")
        proc = fx.diff(fx.approval_path)
        # AC-ASSERT: ACT_S15_1 情境在前一版仍有有效列時，同一版移除一例並新增另一例結束碼為 0
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(_h2_headings(proc.stdout), ["## 本版差異", "## 指紋表"])
        table = parse_table_rows(proc.stdout)
        self.assertEqual(table["INV_S01_2"]["狀態"], "作廢")
        self.assertEqual(table["INV_S01_3"]["狀態"], "有效")

    def test_ACT_S15_2_number_not_greater(self):
        # 情況一：使用小於最大用過號碼（含作廢號碼）的空號
        cases = [{"id": "INV_S01_1"}, {"id": "INV_S01_3"}]
        fx = make(self, cases=cases)
        fx.rewrite_spec("| INV_S01_3 | 案例 | 預期結果 | 正常 | 新增 | integration | fake |\n", "")
        fx.commit("docs: v2 移除 INV_S01_3 使其作廢")
        v2 = fx.approve("v2", [])
        row1 = "| INV_S01_1 | 案例 | 預期結果 | 正常 | 新增 | integration | fake |"
        row2 = "| INV_S01_2 | 填補空號 | 預期結果 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row1, row1 + "\n" + row2)
        fx.commit("docs: 新增小於作廢最大號碼的空號 INV_S01_2")
        proc_retired_max = fx.diff(v2)
        # AC-ASSERT: ACT_S15_2 新增案例流水號小於前一版作廢的最大流水號（空號）時結束碼 1 並指出該 ID
        self._assert_id_rule_rejected(proc_retired_max, "INV_S01_2")

        # 情況二：使用小於有效最大號碼的空號
        fx2 = make(self, cases=[{"id": "INV_S01_1"}, {"id": "INV_S01_4"}])
        fx2.rewrite_spec(row1, row1 + "\n" + row2)
        fx2.commit("docs: 新增小於有效最大號碼的空號 INV_S01_2")
        proc_active_max = fx2.diff(fx2.approval_path)
        # AC-ASSERT: ACT_S15_2 新增案例流水號小於前一版有效最大流水號時結束碼 1 並指出該 ID
        self._assert_id_rule_rejected(proc_active_max, "INV_S01_2")

    def test_ACT_S15_2_gap_allowed(self):
        fx = make(self, cases=CASES[:2])
        row2 = "| INV_S01_2 | 案例一之二 | 預期一之二 | 正常 | 新增 | integration | fake |"
        row4 = "| INV_S01_4 | 最大加二 | 預期四 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row2, row2 + "\n" + row4)
        fx.commit("docs: 新增案例使用最大號碼加二")
        proc = fx.diff(fx.approval_path)
        # AC-ASSERT: ACT_S15_2 新增案例使用最大號碼加二時結束碼為 0
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(_diff_by_item(parse_diff_rows(proc.stdout))["INV_S01_4"]["異動"], "新增")

    def test_ACT_S15_2_two_new_rows(self):
        fx = make(self, cases=CASES[:1])
        row1 = "| INV_S01_1 | 案例一之一 | 預期一之一 | 正常 | 新增 | integration | fake |"
        row2 = "| INV_S01_2 | 新增第一筆 | 預期二 | 正常 | 新增 | integration | fake |"
        row4 = "| INV_S01_4 | 新增第二筆 | 預期四 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row1, "\n".join([row1, row2, row4]))
        fx.commit("docs: 同一版新增兩筆案例")
        proc = fx.diff(fx.approval_path)
        # AC-ASSERT: ACT_S15_2 同一版新增兩筆大於前一版最大號碼的案例時結束碼為 0
        self.assertEqual(proc.returncode, 0, output_of(proc))
        by_item = _diff_by_item(parse_diff_rows(proc.stdout))
        self.assertEqual(by_item["INV_S01_2"]["異動"], "新增")
        self.assertEqual(by_item["INV_S01_4"]["異動"], "新增")

    def test_ACT_S15_3_scenario_number_not_greater(self):
        fx = make(self, cases=[{"id": "INV_S01_1"}, {"id": "INV_S03_1"}])
        gap_scenario = (
            "\n## INV_S02 填補情境空號\n\n"
            "```gherkin\n"
            "Scenario: 空號情境\n"
            "  Given 前置條件\n"
            "  When 執行動作\n"
            "  Then 預期結果\n"
            "```\n\n"
            "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |\n"
            "|---|---|---|---|---|---|---|\n"
            "| INV_S02_1 | 空號情境案例 | 預期結果 | 正常 | 新增 | integration | fake |\n"
        )
        fx.write(fx.spec_rel, fx.spec_path.read_bytes().decode("utf-8") + gap_scenario)
        fx.commit("docs: 新增情境號碼小於前一版最大情境號碼")
        proc = fx.diff(fx.approval_path)
        # AC-ASSERT: ACT_S15_3 新增情境號碼小於或等於前一版最大情境號碼時結束碼 1 並指出該情境 ID
        self._assert_id_rule_rejected(proc, "INV_S02")

    def test_ACT_S15_3_new_scenario_starts_at_one(self):
        fx = make(self, cases=CASES[:2])
        new_scenario = (
            "\n## INV_S02 新情境\n\n"
            "```gherkin\n"
            "Scenario: 新情境\n"
            "  Given 前置條件\n"
            "  When 執行動作\n"
            "  Then 預期結果\n"
            "```\n\n"
            "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |\n"
            "|---|---|---|---|---|---|---|\n"
            "| INV_S02_1 | 新情境第一筆 | 預期結果 | 正常 | 新增 | integration | fake |\n"
        )
        fx.write(fx.spec_rel, fx.spec_path.read_bytes().decode("utf-8") + new_scenario)
        fx.commit("docs: 新情境底下的案例流水號從 1 開始")
        proc = fx.diff(fx.approval_path)
        # AC-ASSERT: ACT_S15_3 新情境底下的案例流水號從 1 開始時結束碼為 0
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(_diff_by_item(parse_diff_rows(proc.stdout))["INV_S02_1"]["異動"], "新增")

    def test_ACT_S15_4_first_version_no_id_rules(self):
        cases = [{"id": "INV_S03_5"}, {"id": "INV_S03_2"}, {"id": "INV_S01_3"}]
        fx = make(self, cases=cases)
        proc = fx.diff()
        # AC-ASSERT: ACT_S15_4 第一版沒有前一版時不套用號碼規則，正常輸出且結束碼為 0
        self.assertEqual(proc.returncode, 0, output_of(proc))
        table = parse_table_rows(proc.stdout)
        for cid in ("INV_S03_5", "INV_S03_2", "INV_S01_3"):
            self.assertIn(cid, table)
            self.assertEqual(table[cid]["核准於"], "v1")

    def test_ACT_S15_5_legacy_case_number(self):
        fx = make(self, cases=[{"id": "INV_S01_1"}, {"id": "INV_S01_3"}])
        legacy_v1 = fx.approve(
            "v1", [], record_format="legacy", file_name="legacy-v1.md",
            user_quote="「同意初版規格」",
        )
        row1 = "| INV_S01_1 | 案例 | 預期結果 | 正常 | 新增 | integration | fake |"
        row2 = "| INV_S01_2 | 違反號碼規則 | 預期結果 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row1, row1 + "\n" + row2)
        fx.commit("docs: 以舊格式 v1 為前一版新增違規案例流水號")
        proc = fx.diff(legacy_v1)
        # AC-ASSERT: ACT_S15_5 以舊格式 v1 為前一版時，新增案例流水號違反規則結束碼為 1
        self._assert_id_rule_rejected(proc, "INV_S01_2")

    def test_ACT_S15_5_legacy_scenario_number(self):
        fx = make(self, cases=[{"id": "INV_S01_1"}, {"id": "INV_S03_1"}])
        legacy_v1 = fx.approve(
            "v1", [], record_format="legacy", file_name="legacy-v1.md",
            user_quote="「同意初版規格」",
        )
        gap_scenario = (
            "\n## INV_S02 違反情境號碼規則\n\n"
            "```gherkin\n"
            "Scenario: 空號情境\n"
            "  Given 前置條件\n"
            "  When 執行動作\n"
            "  Then 預期結果\n"
            "```\n\n"
            "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |\n"
            "|---|---|---|---|---|---|---|\n"
            "| INV_S02_1 | 空號情境案例 | 預期結果 | 正常 | 新增 | integration | fake |\n"
        )
        fx.write(fx.spec_rel, fx.spec_path.read_bytes().decode("utf-8") + gap_scenario)
        fx.commit("docs: 以舊格式 v1 為前一版新增違規情境號碼")
        proc = fx.diff(legacy_v1)
        # AC-ASSERT: ACT_S15_5 以舊格式 v1 為前一版時，新增情境號碼違反規則結束碼為 1
        self._assert_id_rule_rejected(proc, "INV_S02")

    def test_ACT_S15_6_retired_case_id_reused(self):
        fx = make(self, cases=CASES[:2])
        row1 = "| INV_S01_1 | 案例一之一 | 預期一之一 | 正常 | 新增 | integration | fake |"
        row2 = "| INV_S01_2 | 案例一之二 | 預期一之二 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row2 + "\n", "")
        fx.commit("docs: v2 移除 INV_S01_2")
        v2 = fx.approve("v2", [])
        fx.rewrite_spec(row1, row1 + "\n" + row2)
        fx.commit("docs: 重用已作廢案例 ID INV_S01_2")
        proc = fx.diff(v2)
        # AC-ASSERT: ACT_S15_6 前一版指紋表中已作廢的案例 ID 再次出現在規格時結束碼 1 並標已作廢的 ID 被重新使用
        self._assert_id_rule_rejected(proc, "INV_S01_2", "已作廢的 ID 被重新使用")


if __name__ == "__main__":
    unittest.main()
