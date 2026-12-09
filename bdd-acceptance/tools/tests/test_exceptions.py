import unittest

from helpers import (FixtureProject, lines_with, output_of, result_of, run_full,
                     scenario_tests, section, stage_with_red)

SRC = "tests/test_fixture.py"
CASES = [{"id": "INV_S01_1"}, {"id": "INV_S01_2"}]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", SRC),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", SRC),
]
RISK = "尚未取得沙箱帳號，上線前人工確認"
EXCEPTION = ("INV_S01_2", "延後驗證", RISK)


def ready(tc, exceptions=(EXCEPTION,)):
    """案例 2 為核准例外：紅燈證據只留案例 1。"""
    fx = FixtureProject(tc, CASES, MANIFEST, exceptions=list(exceptions))
    red, _, _ = stage_with_red(fx, ["INV_S01_1"])
    return fx, red


def tests_with(case2_result=None):
    tests = scenario_tests(MANIFEST)
    if case2_result is None:
        return tests[:1]
    tests[1]["result"] = case2_result
    tests[1]["message"] = {"skipped": "AC-MISSING: 沙箱帳號", "failure": "實際失敗"}.get(case2_result, "")
    return tests


class ExceptionTests(unittest.TestCase):
    def test_ACT_S09_1_deferred_case_without_test_or_red(self):
        fx, red = ready(self)
        proc = run_full(fx, red, tests=tests_with(None))
        self.assertEqual(proc.returncode, 0, output_of(proc))
        # AC-ASSERT: ACT_S09_1 延後驗證例外的案例測試未執行、也沒有紅燈證據時不因此失敗
        self.assertEqual(result_of(proc), "結論：通過")
        exc = section(proc.stdout, "核准例外")
        # AC-ASSERT: ACT_S09_1 例外與剩餘風險列在報告的例外區
        self.assertTrue(lines_with(exc, "INV_S01_2", "延後驗證", RISK), exc)

    def test_ACT_S09_2_exception_case_test_fails(self):
        fx, red = ready(self)
        proc = run_full(fx, red, tests=tests_with("failure"))
        # AC-ASSERT: ACT_S09_2 例外案例的測試實際執行並且失敗時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S09_3_exception_revoked_in_new_version(self):
        fx, red = ready(self)
        v2 = fx.approve("v2", [])
        proc = run_full(fx, red, tests=tests_with("pass"), extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S09_3 新版核准紀錄撤銷例外後，該案例沒有紅燈證據時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_2", "紅燈證據"), proc.stdout)

    def test_ACT_S09_4_exception_case_skipped(self):
        fx, red = ready(self)
        proc = run_full(fx, red, tests=tests_with("skipped"))
        # AC-ASSERT: ACT_S09_4 例外案例被 skip 時不影響結束碼
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        # AC-ASSERT: ACT_S09_4 例外案例列在例外區
        self.assertTrue(lines_with(section(proc.stdout, "核准例外"), "INV_S01_2"), proc.stdout)


if __name__ == "__main__":
    unittest.main()
