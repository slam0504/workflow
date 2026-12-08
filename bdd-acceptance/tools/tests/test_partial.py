import os
import subprocess
import sys
import unittest

from helpers import (AC_TRACE, GIT_ENV, FixtureProject, git, lines_with,
                     output_of, quote_path, result_of, run_full,
                     scenario_tests, section, stage_with_red)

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


def _shell_env():
    merged = dict(os.environ)
    merged.update(GIT_ENV)
    return merged


def _build_cases_cmd(fx, case_ids, red, tests):
    parts = [
        quote_path(sys.executable),
        quote_path(AC_TRACE),
        "--run",
        "--cases",
        *[quote_path(cid) for cid in case_ids],
        "--spec",
        quote_path(fx.spec_rel),
        "--approval",
        quote_path(fx.approval_path),
        "--manifest",
        "manifest.md",
        "--tests",
        "tests",
        "--red-evidence",
        quote_path(red),
        "--cmd",
        quote_path(fx.cmd(tests=tests)),
    ]
    return " ".join(parts)


class PartialRunTests(unittest.TestCase):
    # ---- ACT_S21_1 ----
    def test_ACT_S21_1_selected_cases_pass(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        proc = run_full(fx, red, extra=["--cases", "INV_S01_1", "INV_S02_1"])
        # AC-ASSERT: ACT_S21_1 指定案例全部通過時結束碼 3、標題整行為部分驗收且報告列出指定案例 ID
        self.assertEqual(proc.returncode, 3, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        self.assertIn("# 部分驗收（僅指定案例，非完整驗收）", proc.stdout.splitlines())
        info_sec = section(proc.stdout, "結論與執行資訊")
        self.assertIn("INV_S01_1", info_sec)
        self.assertIn("INV_S02_1", info_sec)
        table = section(proc.stdout, "逐案例證據表")
        self.assertIn("INV_S01_1", table)
        self.assertIn("INV_S02_1", table)
        self.assertNotIn("INV_S01_2", table)

    # ---- ACT_S21_2 ----
    def test_ACT_S21_2_unselected_absent(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        proc = run_full(
            fx, red,
            extra=["--cases", "INV_S01_1"],
            tests=scenario_tests(MANIFEST[:1]),
        )
        # AC-ASSERT: ACT_S21_2 未指定案例測試不在結果中時不標未執行且結束碼為 3
        self.assertEqual(proc.returncode, 3, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        self.assertNotIn("未執行", proc.stdout)

    def test_ACT_S21_2_unselected_fails(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        tests = scenario_tests(MANIFEST)
        tests[1]["result"] = "failure"
        tests[1]["message"] = "未指定案例失敗"
        proc = run_full(fx, red, extra=["--cases", "INV_S01_1"], tests=tests)
        # AC-ASSERT: ACT_S21_2 未指定案例測試失敗致測試指令結束碼非 0 時結束碼為 1
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    # ---- ACT_S21_3 ----
    def test_ACT_S21_3_unknown_case_id(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        proc = run_full(fx, red, extra=["--cases", "INV_S99_9"])
        # AC-ASSERT: ACT_S21_3 指定不在規格中的案例 ID 時結束碼為 2 且無 Traceback
        self.assertEqual(proc.returncode, 2, output_of(proc))
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S21_3_with_regression(self):
        fx = make(self)
        proc = run_full(fx, regression=True, extra=["--cases", "INV_S01_1"])
        # AC-ASSERT: ACT_S21_3 --cases 與 --regression 併用時結束碼為 2 且無 Traceback
        self.assertEqual(proc.returncode, 2, output_of(proc))
        self.assertNotIn("Traceback", proc.stderr)

    # ---- ACT_S21_4 ----
    def test_ACT_S21_4_missing_red_evidence(self):
        fx = make(self, cases=CASES[:2])
        red, _, _ = stage_with_red(fx, ["INV_S01_2"])
        proc = run_full(fx, red, extra=["--cases", "INV_S01_1"])
        # AC-ASSERT: ACT_S21_4 指定案例缺紅燈證據時結束碼為 1
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "紅燈證據"), proc.stdout)

    def test_ACT_S21_4_selected_test_skipped(self):
        fx = make(self, cases=CASES[:2])
        red, _, _ = stage_with_red(fx)
        tests = scenario_tests(MANIFEST[:2])
        tests[0]["result"] = "skipped"
        tests[0]["message"] = "AC-MISSING: 缺測試資料"
        proc = run_full(fx, red, extra=["--cases", "INV_S01_1"], tests=tests)
        # AC-ASSERT: ACT_S21_4 指定案例測試被 skip 時結束碼為 1
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("INV_S01_1", section(proc.stdout, "未通過案例"))

    def test_ACT_S21_4_data_source_mismatch(self):
        cases = [
            {"id": "INV_S01_1", "data_plan": "sandbox"},
            {"id": "INV_S01_2", "data_plan": "fake"},
        ]
        fx = make(self, cases=cases)
        red, _, _ = stage_with_red(fx)
        ds = [{"case": "INV_S01_1", "test": MANIFEST[0][1], "mode": "fake", "detail": "與計畫不符"}]
        proc = run_full(
            fx, red,
            extra=["--cases", "INV_S01_1"],
            tests=scenario_tests(MANIFEST[:2]),
            data_sources=ds,
        )
        # AC-ASSERT: ACT_S21_4 指定案例資料來源與資料計畫不符時結束碼為 1
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "資料模式", "不符"), proc.stdout)

    def test_ACT_S21_4_selected_test_not_executed(self):
        fx = make(self, cases=CASES[:2])
        red, _, _ = stage_with_red(fx)
        proc = run_full(
            fx, red,
            extra=["--cases", "INV_S01_1"],
            tests=scenario_tests(MANIFEST[1:2]),
        )
        # AC-ASSERT: ACT_S21_4 指定案例登記的測試不在結果中時結束碼為 1
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, MANIFEST[0][1], "未執行"), proc.stdout)

    # ---- ACT_S21_5 ----
    def test_ACT_S21_5_shared_test_follows_selected_case(self):
        shared_id = "test_fixture.InvTests::test_INV_S01_shared_ok"
        manifest = [
            ("INV_S01_1", shared_id, SRC),
            ("INV_S01_2", shared_id, SRC),
        ]
        fx = make(self, cases=CASES[:2], manifest=manifest)
        # 只有指定案例 INV_S01_1 有紅燈證據，未指定案例 INV_S01_2 沒有紅燈證據
        red, _, _ = stage_with_red(fx, ["INV_S01_1"])
        pass_proc = run_full(
            fx, red,
            extra=["--cases", "INV_S01_1"],
            tests=scenario_tests(manifest[:1]),
        )
        # AC-ASSERT: ACT_S21_5 同一測試同時登記在指定與未指定案例時，依指定案例規則判定（通過得 3、skip 得 1）
        self.assertEqual(pass_proc.returncode, 3, output_of(pass_proc))
        self.assertEqual(result_of(pass_proc), "結論：通過")

        skip_tests = scenario_tests(manifest[:1], "skipped", "AC-MISSING: 缺資料")
        fail_proc = run_full(
            fx, red,
            extra=["--cases", "INV_S01_1"],
            tests=skip_tests,
        )
        self.assertEqual(fail_proc.returncode, 1, output_of(fail_proc))
        self.assertEqual(result_of(fail_proc), "結論：不通過")

    # ---- ACT_S21_6 ----
    def test_ACT_S21_6_selected_case_no_manifest_row(self):
        fx = make(self, cases=CASES[:2], manifest=MANIFEST[:1])
        red, _, _ = stage_with_red(fx, ["INV_S01_1"])
        proc = run_full(
            fx, red,
            extra=["--cases", "INV_S01_2"],
            tests=scenario_tests(MANIFEST[:1]),
        )
        # AC-ASSERT: ACT_S21_6 指定案例在測試清單無任何一列時結束碼為 1
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_2", "缺少測試"), proc.stdout)

    def test_ACT_S21_6_unregistered_test_in_results(self):
        fx = make(self, cases=CASES[:2])
        red, _, _ = stage_with_red(fx)
        extra_t = {
            "classname": "test_fixture.InvTests",
            "name": "test_INV_S01_1_unregistered",
            "result": "pass",
            "message": "",
        }
        proc = run_full(
            fx, red,
            extra=["--cases", "INV_S01_1"],
            tests=scenario_tests(MANIFEST[:2]) + [extra_t],
        )
        # AC-ASSERT: ACT_S21_6 結果有未登記測試時結束碼為 1
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "test_INV_S01_1_unregistered", "未登記"), proc.stdout)

    def test_ACT_S21_6_orphan_id_in_manifest(self):
        manifest = MANIFEST[:2] + [("INV_S09_9", "test_fixture.InvTests::test_INV_S09_9_ok", SRC)]
        fx = make(self, cases=CASES[:2], manifest=manifest)
        red, _, _ = stage_with_red(fx)
        proc = run_full(
            fx, red,
            extra=["--cases", "INV_S01_1"],
            tests=scenario_tests(MANIFEST[:2]),
        )
        # AC-ASSERT: ACT_S21_6 測試清單有孤兒 ID 時結束碼為 1
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S09_9", "孤兒 ID"), proc.stdout)

    def test_ACT_S21_6_missing_junit(self):
        fx = make(self, cases=CASES[:2])
        red, _, _ = stage_with_red(fx)
        proc = run_full(
            fx, red,
            extra=["--cases", "INV_S01_1"],
            no_junit=True,
            exit_code=0,
        )
        # AC-ASSERT: ACT_S21_6 JUnit 缺少時結束碼為 1
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S21_6_corrupt_junit(self):
        fx = make(self, cases=CASES[:2])
        red, _, _ = stage_with_red(fx)
        proc = run_full(
            fx, red,
            extra=["--cases", "INV_S01_1"],
            corrupt=True,
            exit_code=0,
        )
        # AC-ASSERT: ACT_S21_6 JUnit 損壞時結束碼為 1 且無 Traceback
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S21_6_worktree_dirty(self):
        fx = make(self, cases=CASES[:2])
        red, _, _ = stage_with_red(fx)
        fx.write("untracked-dirty.txt", "dirty\n")
        proc = run_full(
            fx, red,
            extra=["--cases", "INV_S01_1"],
            tests=scenario_tests(MANIFEST[:2]),
        )
        # AC-ASSERT: ACT_S21_6 受測內容與 commit 不一致時結束碼為 1 且標非正式證據
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("非正式證據", proc.stdout)

    # ---- ACT_S21_7 ----
    def test_ACT_S21_7_exception_skipped(self):
        risk = "沙箱帳號未就緒"
        fx = make(self, cases=CASES[:2], exceptions=[("INV_S01_1", "延後驗證", risk)])
        red, _, _ = stage_with_red(fx, ["INV_S01_2"])
        tests = scenario_tests(MANIFEST[:2])
        tests[0]["result"] = "skipped"
        tests[0]["message"] = "AC-MISSING: 沙箱帳號"
        proc = run_full(fx, red, extra=["--cases", "INV_S01_1"], tests=tests)
        # AC-ASSERT: ACT_S21_7 指定案例有核准例外且測試被 skip 時結束碼為 3
        self.assertEqual(proc.returncode, 3, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        self.assertTrue(lines_with(section(proc.stdout, "核准例外"), "INV_S01_1", risk), proc.stdout)

    def test_ACT_S21_7_exception_fails(self):
        risk = "沙箱帳號未就緒"
        fx = make(self, cases=CASES[:2], exceptions=[("INV_S01_1", "延後驗證", risk)])
        red, _, _ = stage_with_red(fx, ["INV_S01_2"])
        tests = scenario_tests(MANIFEST[:2])
        tests[0]["result"] = "failure"
        tests[0]["message"] = "實際失敗"
        proc = run_full(fx, red, extra=["--cases", "INV_S01_1"], tests=tests)
        # AC-ASSERT: ACT_S21_7 指定案例有例外但測試實際失敗時結束碼為 1
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    # ---- ACT_S21_8 ----
    def test_ACT_S21_8_and_chain_stops(self):
        fx = make(self, cases=CASES[:2])
        red, _, _ = stage_with_red(fx)
        marker = fx.tmp / "and-chain-marker.txt"
        follow_script = fx.tmp / "write_marker.py"
        follow_script.write_text(
            "from pathlib import Path\nPath(%r).write_text('ran', encoding='utf-8')\n" % str(marker),
            encoding="utf-8",
        )
        ac_cmd = _build_cases_cmd(fx, ["INV_S01_1"], red, scenario_tests(MANIFEST[:2]))
        follow_cmd = "%s %s" % (quote_path(sys.executable), quote_path(follow_script))
        proc = subprocess.run(
            ac_cmd + " && " + follow_cmd,
            shell=True, cwd=str(fx.root), env=_shell_env(),
            capture_output=True, text=True, encoding="utf-8",
        )
        if not AC_TRACE.exists():
            self.fail("被測腳本不存在：%s" % AC_TRACE)
        # AC-ASSERT: ACT_S21_8 指定案例通過（結束碼 3）時，&& 後續指令不會執行
        self.assertEqual(proc.returncode, 3, output_of(proc))
        self.assertFalse(marker.exists(), "結束碼 3 時後續指令不應執行")

    def test_ACT_S21_8_no_verify_commit(self):
        fx = make(self, cases=CASES[:2])
        red, _, _ = stage_with_red(fx)
        before_head = fx.head()
        ac_cmd = _build_cases_cmd(fx, ["INV_S01_1"], red, scenario_tests(MANIFEST[:2]))
        commit_cmd = 'git commit --allow-empty -q -m "chore(verify): 驗收"'
        proc = subprocess.run(
            ac_cmd + " && " + commit_cmd,
            shell=True, cwd=str(fx.root), env=_shell_env(),
            capture_output=True, text=True, encoding="utf-8",
        )
        if not AC_TRACE.exists():
            self.fail("被測腳本不存在：%s" % AC_TRACE)
        # AC-ASSERT: ACT_S21_8 指定案例通過接在建立 chore(verify) commit 指令前時不會建立該 commit
        self.assertEqual(proc.returncode, 3, output_of(proc))
        self.assertEqual(fx.head(), before_head)
        self.assertNotIn("chore(verify)", git(fx.root, "log", "-1", "--format=%s").stdout)


if __name__ == "__main__":
    unittest.main()
