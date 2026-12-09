import unittest

from helpers import FixtureProject, output_of, result_of

CASES = [
    {"id": "INV_S01_1"},
    {"id": "INV_S01_2"},
    {"id": "INV_S02_1"},
]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", "tests/test_fixture.py"),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", "tests/test_fixture.py"),
    ("INV_S02_1", "test_fixture.InvTests::test_INV_S02_1_ok", "tests/test_fixture.py"),
]


def make(tc, cases=None, manifest=None, **kwargs):
    return FixtureProject(
        tc,
        cases if cases is not None else CASES,
        manifest if manifest is not None else MANIFEST,
        record_format="table",
        **kwargs,
    )


class SpecSectionTests(unittest.TestCase):
    def test_ACT_S12_1_non_scenario_table_rows_ignored(self):
        demand_table = "\n".join([
            "| 案例 ID | 索取項目 | 格式 | 原因 | 提供方式 |",
            "|---|---|---|---|---|",
            "| INV_S01_1 | 既有案例引用 | JSON | 測試引用不重複 | ENV |",
            "| INV_S99_1 | 索取清單列 | JSON | 非情境區段不當案例 | ENV |",
        ])
        exception_table = "\n".join([
            "| 案例 ID | 無法自動化原因 | 已試手段 | 剩餘風險 |",
            "|---|---|---|---|",
            "| INV_S01_2 | 既有案例引用 | 無 | 不報重複 |",
            "| INV_S88_1 | 人工例外申請列 | 無 | 不要求測試 |",
        ])
        fx = make(self, sections=[("索取清單", demand_table), ("人工例外申請", exception_table)])
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S12_1 情境區段以外的案例 ID 表格列不被當成案例，--coverage-only 成功
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        # AC-ASSERT: ACT_S12_1 情境區段以外的列不報案例 ID 重複，也不要求這些列有測試
        self.assertNotIn("INV_S99_1", proc.stdout)
        self.assertNotIn("INV_S88_1", proc.stdout)
        self.assertNotIn("缺少測試", proc.stdout)
        self.assertNotIn("重複", output_of(proc))

    def test_ACT_S12_2_case_scenario_mismatch(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_2 |", "| INV_S02_9 |")
        fx.commit("test: 案例 ID 的情境編號與所在情境區段不符")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S12_2 案例 ID 的情境編號與所在情境區段不同時結束碼為 2 且無 Traceback
        self.assertEqual(proc.returncode, 2, output_of(proc))
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S12_3_scenario_missing_gherkin(self):
        fx = make(self)
        fx.rewrite_spec(
            "```gherkin\n"
            "Scenario: 情境 INV_S01\n"
            "  Given 前置條件\n"
            "  When 執行動作\n"
            "  Then 預期結果\n"
            "```",
            "（已移除 Gherkin 區塊）",
        )
        fx.commit("test: 情境區段缺少 Gherkin 區塊")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S12_3 情境區段內沒有 Gherkin 區塊時結束碼為 2 且無 Traceback
        self.assertEqual(proc.returncode, 2, output_of(proc))
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S12_4_duplicate_case_id(self):
        fx = make(self)
        row2 = "| INV_S01_2 | 案例 | 預期結果 | 正常 | 新增 | integration | fake |"
        dup_row = "| INV_S01_1 | 重複案例 | 預期結果 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row2, row2 + "\n" + dup_row)
        fx.commit("test: 同一案例 ID 出現兩次")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S12_4 同一案例 ID 出現兩次時結束碼為 2 且無 Traceback
        self.assertEqual(proc.returncode, 2, output_of(proc))
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S12_4_duplicate_scenario_id(self):
        fx = make(self)
        extra_scenario = (
            "\n## INV_S01 重複的情境\n\n"
            "```gherkin\n"
            "Scenario: 重複情境\n"
            "  Given 前置條件\n"
            "  When 執行動作\n"
            "  Then 預期結果\n"
            "```\n\n"
            "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |\n"
            "|---|---|---|---|---|---|---|\n"
            "| INV_S01_3 | 案例 | 預期結果 | 正常 | 新增 | integration | fake |\n"
        )
        raw = fx.spec_path.read_bytes().decode("utf-8")
        fx.write(fx.spec_rel, raw + extra_scenario)
        fx.commit("test: 同一情境 ID 出現兩次")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S12_4 同一情境 ID 出現兩次時結束碼為 2 且無 Traceback
        self.assertEqual(proc.returncode, 2, output_of(proc))
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S12_5_no_rows(self):
        fx = make(self)
        empty_scenario = (
            "\n## INV_S03 沒有案例的情境\n\n"
            "```gherkin\n"
            "Scenario: 空情境\n"
            "  Given 前置條件\n"
            "  When 執行動作\n"
            "  Then 預期結果\n"
            "```\n\n"
            "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |\n"
            "|---|---|---|---|---|---|---|\n"
        )
        raw = fx.spec_path.read_bytes().decode("utf-8")
        fx.write(fx.spec_rel, raw + empty_scenario)
        fx.commit("test: 情境區段一開始就沒有任何案例列")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S12_5 情境區段一開始就沒有任何案例列時結束碼為 2 且無 Traceback
        self.assertEqual(proc.returncode, 2, output_of(proc))
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S12_5_last_row_removed(self):
        fx = make(self)
        fx.rewrite_spec(
            "| INV_S02_1 | 案例 | 預期結果 | 正常 | 新增 | integration | fake |\n",
            "",
        )
        fx.commit("test: 移除情境區段的最後一列案例")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S12_5 情境區段移除最後一列案例後沒有案例列時結束碼為 2 且無 Traceback
        self.assertEqual(proc.returncode, 2, output_of(proc))
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S12_6_duplicate_section_name(self):
        fx = make(self, sections=[("索取清單", "無。")])
        fx.rewrite_spec(
            "## 索取清單\n\n無。",
            "## 索取清單\n\n無。\n\n## 索取清單\n\n重複區段。",
        )
        fx.commit("test: 非情境區段名稱重複")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S12_6 非情境區段名稱重複時結束碼為 2 且無 Traceback
        self.assertEqual(proc.returncode, 2, output_of(proc))
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S12_6_section_named_preamble(self):
        fx = make(self)
        fx.rewrite_spec(
            "## 共同約定",
            "## 開頭\n\n不合法的區段名稱。\n\n## 共同約定",
        )
        fx.commit("test: 非情境區段取名為開頭")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S12_6 有非情境區段取名為「開頭」時結束碼為 2 且無 Traceback
        self.assertEqual(proc.returncode, 2, output_of(proc))
        self.assertNotIn("Traceback", proc.stderr)


if __name__ == "__main__":
    unittest.main()
