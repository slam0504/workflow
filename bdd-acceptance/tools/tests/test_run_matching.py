import unittest

import helpers
from helpers import (FixtureProject, lines_with, output_of, result_of, run_full,
                     scenario_tests, section, stage_with_red)

SRC = "tests/test_fixture.py"
CASES = [{"id": "INV_S01_1"}, {"id": "INV_S01_2"}]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", SRC),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", SRC),
]


def make(tc, cases=CASES, manifest=MANIFEST, **kw):
    return FixtureProject(tc, cases, manifest, **kw)


def ready(tc, cases=CASES, manifest=MANIFEST):
    """建立 fixture 並完成紅燈流程，回傳 (fx, 紅燈報告路徑)。"""
    fx = make(tc, cases, manifest)
    red, _, _ = stage_with_red(fx)
    return fx, red


def results(fx, **by_id):
    """全部通過的結果；by_id 以測試識別為鍵覆寫結果與訊息，例如 {id: ("skipped", "訊息")}。"""
    tests = scenario_tests(fx.manifest)
    for t in tests:
        key = "%s::%s" % (t["classname"], t["name"])
        if key in by_id:
            t["result"], t["message"] = by_id[key]
    return tests


def extra_test(name, result="pass", classname="test_fixture.InvTests"):
    return {"classname": classname, "name": name, "result": result, "message": ""}


class MatchingTests(unittest.TestCase):
    def test_ACT_S05_1_full_pass_report_sections(self):
        fx, red = ready(self)
        proc = run_full(fx, red)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        # AC-ASSERT: ACT_S05_1 全部通過且紅燈證據有效時成功
        self.assertEqual(result_of(proc), "結論：通過")
        # AC-ASSERT: ACT_S05_1 報告標題為 # 完整驗收（--run）
        self.assertIn("# 完整驗收（--run）", proc.stdout.splitlines())
        heads = ["## 結論與執行資訊", "## 未通過案例", "## 核准例外", "## 逐案例證據表"]
        positions = [proc.stdout.find(h) for h in heads] + [proc.stdout.find(helpers.REPORT_FOOTER)]
        # AC-ASSERT: ACT_S05_1 五個段落（含結尾說明）都存在，並依序出現
        self.assertNotIn(-1, positions, "缺少段落或結尾說明：%s" % positions)
        self.assertEqual(positions, sorted(positions))

    def test_ACT_S05_2_all_skipped(self):
        fx, red = ready(self)
        proc = run_full(fx, red, tests=scenario_tests(MANIFEST, "skipped", "AC-MISSING: 缺資料"))
        # AC-ASSERT: ACT_S05_2 全部案例都被 skip 時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S05_3_test_not_in_results(self):
        fx, red = ready(self)
        proc = run_full(fx, red, tests=scenario_tests(MANIFEST[:1]))
        # AC-ASSERT: ACT_S05_3 必驗案例的測試沒有出現在結果中時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S05_3 缺少的測試標未執行
        self.assertTrue(lines_with(proc.stdout, MANIFEST[1][1], "未執行"), proc.stdout)
        self.assertFalse(lines_with(proc.stdout, MANIFEST[0][1], "未執行"))

    def test_ACT_S05_4_one_of_two_tests_missing(self):
        manifest = [
            ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_a", SRC),
            ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_b", SRC),
            ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", SRC),
        ]
        fx, red = ready(self, manifest=manifest)
        proc = run_full(fx, red, tests=scenario_tests([manifest[0], manifest[2]]))
        # AC-ASSERT: ACT_S05_4 同一案例兩個測試只有 A 出現在結果時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S05_4 B 標未執行，A 不標
        self.assertTrue(lines_with(proc.stdout, manifest[1][1], "未執行"), proc.stdout)
        self.assertFalse(lines_with(proc.stdout, manifest[0][1], "未執行"))

    def test_ACT_S05_5_unregistered_test(self):
        fx, red = ready(self)
        name = "test_INV_S01_1_not_registered"
        proc = run_full(fx, red, tests=results(fx) + [extra_test(name)])
        # AC-ASSERT: ACT_S05_5 名稱含案例 ID 但未登記的測試使驗收失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S05_5 該測試標未登記
        self.assertTrue(lines_with(proc.stdout, name, "未登記"), proc.stdout)

    def test_ACT_S05_6_x_prefix_not_matched(self):
        fx, red = ready(self, cases=[{"id": "INV_S03_1"}, {"id": "INV_S03_12"}], manifest=[
            ("INV_S03_1", "test_fixture.InvTests::test_INV_S03_1_ok", SRC),
            ("INV_S03_12", "test_fixture.InvTests::test_INV_S03_12_ok", SRC)])
        name = "test_XINV_S03_1_other"
        proc = run_full(fx, red, tests=results(fx) + [extra_test(name)])
        self.assertEqual(proc.returncode, 0, output_of(proc))
        # AC-ASSERT: ACT_S05_6 XINV_S03_1 不配對 INV_S03_1，所以不算未登記
        self.assertFalse(lines_with(proc.stdout, name, "未登記"), proc.stdout)
        self.assertEqual(result_of(proc), "結論：通過")

    def test_ACT_S05_6_id_does_not_match_longer_id(self):
        # 規格只有 INV_S03_1（沒有 INV_S03_12）；結果只有一個未登記的 test_INV_S03_12_x。
        # 正確：INV_S03_12 不是任何規格案例的 ID，且 INV_S03_1 後面接數字不算配對，所以該測試不標未登記，
        #       INV_S03_1 的測試沒有出現在結果中而標未執行。
        # 擋下的錯誤實作：只做前綴比對（startswith／無邊界的 in），把 test_INV_S03_12_x 歸給 INV_S03_1，
        #       會把它標成未登記，下面的「不標未登記」斷言就失敗。
        manifest = [("INV_S03_1", "test_fixture.InvTests::test_INV_S03_1_ok", SRC)]
        fx, red = ready(self, cases=[{"id": "INV_S03_1"}], manifest=manifest)
        name = "test_INV_S03_12_x"
        proc = run_full(fx, red, tests=[extra_test(name)])
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertTrue(lines_with(proc.stdout, manifest[0][1], "未執行"), proc.stdout)
        # AC-ASSERT: ACT_S05_6 INV_S03_1 不配對 INV_S03_12 開頭的測試：該測試不標未登記
        self.assertFalse(lines_with(proc.stdout, name, "未登記"), proc.stdout)

    def _unregistered_matches(self, name):
        fx, red = ready(self)
        proc = run_full(fx, red, tests=results(fx) + [extra_test(name)])
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertTrue(lines_with(proc.stdout, name, "未登記"), proc.stdout)

    def test_ACT_S05_6_lowercase_test_prefix_matches(self):
        # AC-ASSERT: ACT_S05_6 名稱為「testINV_S01_1」（小寫 test 前綴）的未登記測試被配對到案例並標未登記
        self._unregistered_matches("testINV_S01_1")

    def test_ACT_S05_6_capital_test_prefix_matches(self):
        # AC-ASSERT: ACT_S05_6 名稱為「TestINV_S01_1」（大寫 Test 前綴）的未登記測試被配對到案例並標未登記
        self._unregistered_matches("TestINV_S01_1")

    def test_ACT_S05_6_id_followed_by_words_matches(self):
        # AC-ASSERT: ACT_S05_6 名稱為「INV_S01_1RejectsOverdue」（ID 後接文字）的未登記測試被配對到案例並標未登記
        self._unregistered_matches("INV_S01_1RejectsOverdue")

    def test_ACT_S05_7_command_exit_code_nonzero(self):
        fx, red = ready(self)
        proc = run_full(fx, red, exit_code=1)
        # AC-ASSERT: ACT_S05_7 測試全部通過但測試指令結束碼非 0 時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S05_8_skip_reasons(self):
        fx, red = ready(self)
        tests = results(fx, **{
            MANIFEST[0][1]: ("skipped", "AC-MISSING: 沙箱帳號"),
            MANIFEST[1][1]: ("skipped", "")})
        proc = run_full(fx, red, tests=tests)
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        failed = section(proc.stdout, "未通過案例")
        self.assertTrue(failed.strip(), "找不到「## 未通過案例」段落內容\n" + proc.stdout)
        # AC-ASSERT: ACT_S05_8 兩種 skip 的案例都出現在未通過案例段落
        self.assertIn("INV_S01_1", failed)
        self.assertIn("INV_S01_2", failed)
        # AC-ASSERT: ACT_S05_8 AC-MISSING 的 skip 在報告列出缺少的內容，且不標原因未說明
        with_reason = lines_with(proc.stdout, MANIFEST[0][1], "沙箱帳號")
        self.assertTrue(with_reason, proc.stdout)
        self.assertFalse(lines_with(proc.stdout, MANIFEST[0][1], "原因未說明"))
        # AC-ASSERT: ACT_S05_8 沒寫原因的 skip 標原因未說明
        self.assertTrue(lines_with(proc.stdout, MANIFEST[1][1], "原因未說明"), proc.stdout)

    def test_ACT_S05_9_spec_modified_after_approval(self):
        fx, red = ready(self)
        fx.write("spec.md", (fx.root / "spec.md").read_text(encoding="utf-8") + "\n核准後的修改\n")
        fx.commit("docs: 核准後修改規格")
        proc = run_full(fx, red)
        # AC-ASSERT: ACT_S05_9 規格在核准後被修改時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S05_10_orphan_id_in_manifest(self):
        manifest = MANIFEST + [("INV_S09_9", "test_fixture.InvTests::test_INV_S09_9_ok", SRC)]
        fx, red = ready(self, manifest=manifest)
        proc = run_full(fx, red)
        # AC-ASSERT: ACT_S05_10 測試清單有孤兒 ID 時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S05_10 孤兒 ID 標孤兒 ID
        self.assertTrue(lines_with(proc.stdout, "INV_S09_9", "孤兒 ID"), proc.stdout)


SB_CASES = [{"id": "INV_S01_1", "data_plan": "fake"}, {"id": "INV_S01_2", "data_plan": "sandbox"}]


def declare(case_id, mode, manifest=MANIFEST):
    test_id = [r[1] for r in manifest if r[0] == case_id][0]
    return {"case": case_id, "test": test_id, "mode": mode, "detail": "fixture 宣告"}


class DataSourceTests(unittest.TestCase):
    def test_shared_test_requires_own_declaration_per_case(self):
        tid = "test_fixture.InvTests::test_INV_S01_shared_ok"
        manifest = [(case["id"], tid, SRC) for case in CASES]
        cases = [dict(case, data_plan="real") for case in CASES]
        fx = make(self, cases=cases, manifest=manifest)
        for ids, missing in [(("OTHER",), 2), (("INV_S01_1",), 1),
                             (("INV_S01_1", "INV_S01_2"), 0)]:
            with self.subTest(ids=ids):
                ds = [dict(case=cid, test=tid, mode="real", detail="fixture") for cid in ids]
                proc = run_full(fx, regression=True, tests=scenario_tests(manifest[:1]), data_sources=ds)
                self.assertEqual(proc.returncode, int(bool(missing)), output_of(proc))
                for i, case in enumerate(cases):
                    self.assertEqual(bool(lines_with(proc.stdout, case["id"], "來源未確認")),
                                     i >= 2 - missing, proc.stdout)

    def test_ACT_S06_1_declarations_match_plan(self):
        fx, red = ready(self, cases=SB_CASES)
        proc = run_full(fx, red, data_sources=[declare("INV_S01_1", "fake"), declare("INV_S01_2", "sandbox")])
        self.assertEqual(proc.returncode, 0, output_of(proc))
        # AC-ASSERT: ACT_S06_1 宣告與資料計畫相符時成功
        self.assertEqual(result_of(proc), "結論：通過")
        table = section(proc.stdout, "逐案例證據表")
        fake_at = table.find("以 fake 通過")
        real_at = table.find("以 sandbox／real 通過")
        # AC-ASSERT: ACT_S06_1 證據表依序分成「以 fake 通過」與「以 sandbox／real 通過」兩區
        self.assertTrue(0 <= fake_at < real_at, table)
        fake_part, real_part = table[fake_at:real_at], table[real_at:]
        # AC-ASSERT: ACT_S06_1 fake 案例在 fake 區、sandbox 案例在 sandbox／real 區
        self.assertIn("INV_S01_1", fake_part)
        self.assertNotIn("INV_S01_2", fake_part)
        self.assertIn("INV_S01_2", real_part)
        self.assertNotIn("INV_S01_1", real_part)

    def test_ACT_S06_2_declared_mode_differs_from_plan(self):
        fx, red = ready(self, cases=SB_CASES)
        proc = run_full(fx, red, data_sources=[declare("INV_S01_1", "real"), declare("INV_S01_2", "sandbox")])
        # AC-ASSERT: ACT_S06_2 宣告的模式與資料計畫不符時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S06_2 報告在含案例 ID 的行指出資料模式不符
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "資料模式", "不符"), proc.stdout)

    def test_ACT_S06_3_sandbox_plan_without_declaration(self):
        fx, red = ready(self, cases=SB_CASES)
        proc = run_full(fx, red, data_sources=[declare("INV_S01_1", "fake")])
        # AC-ASSERT: ACT_S06_3 資料計畫為 sandbox 而沒有宣告時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S06_3 沒有宣告的案例標來源未確認
        self.assertTrue(lines_with(proc.stdout, "INV_S01_2", "來源未確認"), proc.stdout)

    def test_ACT_S06_3_sandbox_plan_declared_fake(self):
        fx, red = ready(self, cases=SB_CASES)
        proc = run_full(fx, red, data_sources=[declare("INV_S01_1", "fake"), declare("INV_S01_2", "fake")])
        # AC-ASSERT: ACT_S06_3 資料計畫為 sandbox 而宣告為 fake 時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S06_4_fake_plan_without_declaration(self):
        fx, red = ready(self, cases=SB_CASES)
        proc = run_full(fx, red, data_sources=[declare("INV_S01_2", "sandbox")])
        # AC-ASSERT: ACT_S06_4 資料計畫為 fake 而沒有宣告時不因此失敗
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        # AC-ASSERT: ACT_S06_4 沒有宣告的 fake 案例標來源未確認，已宣告的不標
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "來源未確認"), proc.stdout)
        self.assertFalse(lines_with(proc.stdout, "INV_S01_2", "來源未確認"))


if __name__ == "__main__":
    unittest.main()
