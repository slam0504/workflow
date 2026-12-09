import unittest

from helpers import (FixtureProject, add_test, evidence_block, git,
                     hash_object, lines_with, output_of, red_evidence,
                     result_of, rewrite_evidence, run_full, scenario_tests,
                     section, stage_with_red)

SRC = "tests/test_fixture.py"
CASES = [
    {"id": "INV_S01_1", "desc": "案例一之一", "expected": "預期一之一"},
    {"id": "INV_S01_2", "desc": "案例一之二", "expected": "預期一之二"},
    {"id": "INV_S02_1", "desc": "案例二之一", "expected": "預期二之一"},
]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", SRC),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", SRC),
    ("INV_S02_1", "test_fixture.InvTests::test_INV_S02_1_ok", SRC),
]


def make(tc, cases=None, manifest=None, **kwargs):
    c = cases if cases is not None else CASES
    m = manifest if manifest is not None else [
        (item["id"], "test_fixture.InvTests::test_%s_ok" % item["id"], SRC)
        for item in c
    ]
    return FixtureProject(tc, c, m, record_format="table", **kwargs)


class RedFingerprintTests(unittest.TestCase):
    # ---- ACT_S20_1 ----
    def test_ACT_S20_1_row_added(self):
        fx = make(self)
        red_v1, _, _ = stage_with_red(fx)
        old_hash = evidence_block(red_v1.read_text(encoding="utf-8"))["spec_hash"]
        row2 = "| INV_S01_2 | 案例一之二 | 預期一之二 | 正常 | 新增 | integration | fake |"
        row3 = "| INV_S01_3 | 案例一之三 | 預期一之三 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row2, row2 + "\n" + row3)
        add_test(fx, "INV_S01_3", "test_fixture.InvTests", "test_INV_S01_3_ok")
        fx.manifest = list(fx.manifest) + [("INV_S01_3", "test_fixture.InvTests::test_INV_S01_3_ok", SRC)]
        fx.commit("docs: 新增案例 INV_S01_3")
        v2 = fx.approve("v2", [])
        fx.approval_path = v2
        self.assertNotEqual(old_hash, hash_object(fx.spec_path))
        red_v2 = red_evidence(fx, ["INV_S01_3"])
        fx.write("impl/s01_3.txt", "實作 INV_S01_3\n")
        fx.commit("feat: 實作 INV_S01_3")
        all_manifest = MANIFEST + [("INV_S01_3", "test_fixture.InvTests::test_INV_S01_3_ok", SRC)]
        proc = run_full(
            fx, [red_v1, red_v2],
            extra=["--approval", str(v2)],
            tests=scenario_tests(all_manifest),
        )
        # AC-ASSERT: ACT_S20_1 規格新增一列並重核後，未變案例沿用舊紅燈報告且證據表寫出各案例採用的紅燈報告路徑
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        table = section(proc.stdout, "逐案例證據表")
        for cid in ("INV_S01_1", "INV_S01_2", "INV_S02_1"):
            self.assertTrue(lines_with(table, cid, str(red_v1)), table)
            self.assertFalse(lines_with(table, cid, str(red_v2)), table)
        self.assertTrue(lines_with(table, "INV_S01_3", str(red_v2)), table)

    def test_ACT_S20_1_section_changed(self):
        fx = make(self, sections=[("索取清單", "- 初始項目")])
        red_v1, _, _ = stage_with_red(fx)
        old_hash = evidence_block(red_v1.read_text(encoding="utf-8"))["spec_hash"]
        fx.rewrite_spec("- 初始項目", "- 修改後的非情境項目")
        fx.commit("docs: 修改非情境區段")
        v2 = fx.approve("v2", [])
        self.assertNotEqual(old_hash, hash_object(fx.spec_path))
        proc = run_full(fx, red_v1, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S20_1 非情境區段變動並重核後，既有案例沿用舊紅燈報告且證據表寫出採用的紅燈報告路徑
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        table = section(proc.stdout, "逐案例證據表")
        for cid in ("INV_S01_1", "INV_S01_2", "INV_S02_1"):
            self.assertTrue(lines_with(table, cid, str(red_v1)), table)

    # ---- ACT_S20_2 ----
    def test_ACT_S20_2_gherkin(self):
        fx = make(self, scenarios={
            "INV_S01": {"gherkin": ["Scenario: S01", "  Given 原條件", "  When 執行", "  Then 結果"]},
            "INV_S02": {"gherkin": ["Scenario: S02", "  Given S02 條件", "  When 執行", "  Then 結果"]},
        })
        red_v1, _, _ = stage_with_red(fx)
        fx.rewrite_spec("  Given 原條件", "  Given 修改後條件")
        fx.commit("docs: 修改 S01 Gherkin")
        v2 = fx.approve("v2", [])
        proc = run_full(fx, red_v1, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S20_2 所屬情境 Gherkin 修改重核且只有舊紅燈報告時失敗，受影響案例皆標缺少紅燈證據
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        failed = section(proc.stdout, "未通過案例")
        self.assertTrue(lines_with(failed, "INV_S01_1", "紅燈證據"), failed)
        self.assertTrue(lines_with(failed, "INV_S01_2", "紅燈證據"), failed)
        self.assertFalse(lines_with(failed, "INV_S02_1", "紅燈證據"), failed)

    def test_ACT_S20_2_title(self):
        fx = make(self)
        red_v1, _, _ = stage_with_red(fx)
        fx.rewrite_spec("## INV_S01 情境 INV_S01", "## INV_S01 修改後標題")
        fx.commit("docs: 修改 S01 標題")
        v2 = fx.approve("v2", [])
        proc = run_full(fx, red_v1, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S20_2 所屬情境標題修改重核且只有舊紅燈報告時失敗，受影響案例皆標缺少紅燈證據
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        failed = section(proc.stdout, "未通過案例")
        self.assertTrue(lines_with(failed, "INV_S01_1", "紅燈證據"), failed)
        self.assertTrue(lines_with(failed, "INV_S01_2", "紅燈證據"), failed)
        self.assertFalse(lines_with(failed, "INV_S02_1", "紅燈證據"), failed)

    def test_ACT_S20_2_common(self):
        fx = make(self)
        red_v1, _, _ = stage_with_red(fx)
        fx.rewrite_spec("- fixture 共同約定", "- fixture 修改後的共同約定")
        fx.commit("docs: 修改共同約定")
        v2 = fx.approve("v2", [])
        proc = run_full(fx, red_v1, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S20_2 共同約定修改重核且只有舊紅燈報告時失敗，全部案例皆標缺少紅燈證據
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        failed = section(proc.stdout, "未通過案例")
        for cid in ("INV_S01_1", "INV_S01_2", "INV_S02_1"):
            self.assertTrue(lines_with(failed, cid, "紅燈證據"), failed)

    # ---- ACT_S20_3 ----
    def test_ACT_S20_3_blob_missing(self):
        fx = make(self, cases=CASES[:2])
        red, _, _ = stage_with_red(fx)
        missing_sha = "0" * 40
        self.assertNotEqual(git(fx.root, "cat-file", "-e", missing_sha, check=False).returncode, 0)
        bad_red = rewrite_evidence(
            red, fx.tmp / "red-blob-missing.md",
            lambda b: b.__setitem__("spec_hash", missing_sha),
        )
        proc = run_full(fx, bad_red)
        # AC-ASSERT: ACT_S20_3 紅燈報告 spec_hash 對應 blob 取不到時不改用目前規格，驗收失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertNotIn("Traceback", proc.stderr)
        failed = section(proc.stdout, "未通過案例")
        self.assertTrue(lines_with(failed, "INV_S01_1", "紅燈證據"), failed)

    def test_ACT_S20_3_blob_unparsable(self):
        fx = make(self, cases=CASES[:2])
        red, _, _ = stage_with_red(fx)
        plain = fx.tmp / "not-a-spec.txt"
        plain.write_text("這是一段非規格的純文字，沒有 ID 前綴也沒有情境\n", encoding="utf-8")
        plain_sha = git(fx.root, "hash-object", "-w", str(plain)).stdout.strip()
        self.assertEqual(git(fx.root, "cat-file", "-e", plain_sha, check=False).returncode, 0)
        bad_red = rewrite_evidence(
            red, fx.tmp / "red-blob-unparsable.md",
            lambda b: b.__setitem__("spec_hash", plain_sha),
        )
        proc = run_full(fx, bad_red)
        # AC-ASSERT: ACT_S20_3 紅燈報告 spec_hash 指向無法解析的純文字 blob 時不改用目前規格，驗收失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertNotIn("Traceback", proc.stderr)
        failed = section(proc.stdout, "未通過案例")
        self.assertTrue(lines_with(failed, "INV_S01_1", "紅燈證據"), failed)

    def test_ACT_S20_3_case_not_in_blob(self):
        fx = make(self, cases=[CASES[0]])
        old_spec_blob = hash_object(fx.spec_path)
        new_scenario = (
            "\n## INV_S02 情境 INV_S02\n\n"
            "```gherkin\n"
            "Scenario: 情境 INV_S02\n"
            "  Given 前置條件\n"
            "  When 執行動作\n"
            "  Then 預期結果\n"
            "```\n\n"
            "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |\n"
            "|---|---|---|---|---|---|---|\n"
            "| INV_S02_1 | 案例二之一 | 預期二之一 | 正常 | 新增 | integration | fake |\n"
        )
        fx.write(fx.spec_rel, fx.spec_path.read_bytes().decode("utf-8") + new_scenario)
        add_test(fx, "INV_S02_1", "test_fixture.InvTests", "test_INV_S02_1_ok")
        fx.manifest = list(fx.manifest) + [("INV_S02_1", "test_fixture.InvTests::test_INV_S02_1_ok", SRC)]
        fx.commit("docs: 新增 INV_S02_1")
        v2 = fx.approve("v2", [])
        fx.approval_path = v2
        red_v2 = red_evidence(fx, ["INV_S01_1", "INV_S02_1"])
        fx.write("impl/s02_1.txt", "實作\n")
        fx.commit("feat: 實作")
        bad_red = rewrite_evidence(
            red_v2, fx.tmp / "red-case-missing-in-blob.md",
            lambda b: b.__setitem__("spec_hash", old_spec_blob),
        )
        both_manifest = [MANIFEST[0], MANIFEST[2]]
        proc = run_full(
            fx, bad_red,
            extra=["--approval", str(v2)],
            tests=scenario_tests(both_manifest),
        )
        # AC-ASSERT: ACT_S20_3 紅燈報告 spec_hash 指向不含該案例的舊規格 blob 時不改用目前規格，該案例失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        failed = section(proc.stdout, "未通過案例")
        self.assertTrue(lines_with(failed, "INV_S02_1", "紅燈證據"), failed)
        self.assertFalse(lines_with(failed, "INV_S01_1", "紅燈證據"), failed)

    # ---- ACT_S20_4 ----
    def test_ACT_S20_4_rewritten_spec_hash_adopted_when_ancestor(self):
        fx = make(self, cases=CASES[:2])
        red_v1, _, _ = stage_with_red(fx)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一修改 |")
        fx.commit("docs: 修改案例一之一並重核")
        v2 = fx.approve("v2", [])
        cur_spec_hash = hash_object(fx.spec_path)
        tampered = rewrite_evidence(
            red_v1, fx.tmp / "red-tampered-hash.md",
            lambda b: b.__setitem__("spec_hash", cur_spec_hash),
        )
        proc = run_full(fx, tampered, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S20_4 案例修改重核後將舊紅燈報告 spec_hash 改為目前規格雜湊，紅燈 commit 為祖先時被採用
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        table = section(proc.stdout, "逐案例證據表")
        self.assertTrue(lines_with(table, "INV_S01_1", str(tampered)), table)

    # ---- ACT_S20_5 ----
    def test_ACT_S20_5_selects_matching_fingerprint_report(self):
        fx = make(self, cases=CASES[:2])
        red_old, _, _ = stage_with_red(fx)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一修改 |")
        fx.commit("docs: 修改案例一之一並重核")
        v2 = fx.approve("v2", [])
        fx.approval_path = v2
        red_new, _, _ = stage_with_red(fx, ["INV_S01_1"])
        for order_name, reds in (("old-first", [red_old, red_new]), ("new-first", [red_new, red_old])):
            proc = run_full(fx, reds, extra=["--approval", str(v2)])
            # AC-ASSERT: ACT_S20_5 同測試有修改前後兩份紅燈報告時採用指紋相符者，證據表寫出該路徑
            self.assertEqual(proc.returncode, 0, "%s：%s" % (order_name, output_of(proc)))
            self.assertEqual(result_of(proc), "結論：通過", order_name)
            table = section(proc.stdout, "逐案例證據表")
            self.assertTrue(lines_with(table, "INV_S01_1", str(red_new)), table)
            self.assertFalse(lines_with(table, "INV_S01_1", str(red_old)), table)

    # ---- ACT_S20_6 ----
    def test_ACT_S20_6_existing_modified(self):
        cases = [
            {"id": "INV_S01_1", "desc": "既有案例", "expected": "原預期", "status": "既有"},
            {"id": "INV_S01_2", "desc": "新增案例", "expected": "預期二", "status": "新增"},
        ]
        fx = make(self, cases=cases)
        red_v1, _, _ = stage_with_red(fx)
        self.assertNotIn("INV_S01_1", evidence_block(red_v1.read_text(encoding="utf-8"))["cases"])
        fx.rewrite_spec("| 原預期 |", "| 修改後預期 |")
        fx.commit("docs: 修改行為狀態為既有的案例")
        v2 = fx.approve("v2", [])
        proc = run_full(fx, red_v1, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S20_6 行為狀態為「既有」的案例修改重核後不因缺紅燈證據而失敗
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        table = section(proc.stdout, "逐案例證據表")
        self.assertTrue(lines_with(table, "INV_S01_1", "既有"), table)

    def test_ACT_S20_6_relabelled_new(self):
        cases = [
            {"id": "INV_S01_1", "desc": "既有案例", "expected": "原預期", "status": "既有"},
            {"id": "INV_S01_2", "desc": "新增案例", "expected": "預期二", "status": "新增"},
        ]
        fx = make(self, cases=cases)
        red_v1, _, _ = stage_with_red(fx)
        fx.rewrite_spec("| 原預期 | 正常 | 既有 |", "| 原預期 | 正常 | 新增 |")
        fx.commit("docs: 同案例改標為新增")
        v2 = fx.approve("v2", [])
        proc = run_full(fx, red_v1, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S20_6 同案例改標為「新增」而沒有新紅燈證據時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        failed = section(proc.stdout, "未通過案例")
        self.assertTrue(lines_with(failed, "INV_S01_1", "紅燈證據"), failed)

    # ---- ACT_S20_7 ----
    def test_ACT_S20_7_deferred_passes(self):
        risk = "規格修訂尚未補留紅燈，待補測"
        fx = make(self, cases=CASES[:2])
        red_v1, _, _ = stage_with_red(fx)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一修訂 |")
        fx.commit("docs: 修改案例並改列延後驗證")
        v2 = fx.approve("v2", [("INV_S01_1", "延後驗證", risk)])
        proc = run_full(fx, red_v1, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S20_7 修改案例列延後驗證且測試通過時不因缺紅燈失敗，例外與剩餘風險出現在 ## 核准例外
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        exc = section(proc.stdout, "核准例外")
        self.assertTrue(lines_with(exc, "INV_S01_1", "延後驗證", risk), exc)

    def test_ACT_S20_7_deferred_test_fails(self):
        risk = "規格修訂尚未補留紅燈，待補測"
        fx = make(self, cases=CASES[:2])
        red_v1, _, _ = stage_with_red(fx)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一修訂 |")
        fx.commit("docs: 修改案例並改列延後驗證")
        v2 = fx.approve("v2", [("INV_S01_1", "延後驗證", risk)])
        tests = scenario_tests(MANIFEST[:2])
        tests[0]["result"] = "failure"
        tests[0]["message"] = "測試實際失敗"
        proc = run_full(fx, red_v1, extra=["--approval", str(v2)], tests=tests)
        # AC-ASSERT: ACT_S20_7 修改案例列延後驗證但測試實際失敗時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        failed = section(proc.stdout, "未通過案例")
        self.assertTrue(lines_with(failed, "INV_S01_1"), failed)


if __name__ == "__main__":
    unittest.main()
