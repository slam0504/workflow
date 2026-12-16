import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

import helpers
from helpers import JUNIT_RUNNER, SAMPLE_SUITE, run_cli, scratch_dir


class JunitRunnerTests(unittest.TestCase):
    def run_runner(self, pattern):
        out = scratch_dir(self) / "out"
        out.mkdir()
        proc = run_cli(self, JUNIT_RUNNER,
                       ["--out", out, "--pattern", pattern, SAMPLE_SUITE], cwd=helpers.TESTS_DIR)
        return proc, out

    def read_cases(self, out):
        files = sorted(out.glob("*.xml"))
        self.assertEqual(len(files), 1, "輸出目錄應剛好有一個 XML：%s" % files)
        root = ET.parse(files[0]).getroot()
        return {"%s::%s" % (c.get("classname"), c.get("name")): c for c in root.iter("testcase")}

    def test_expected_failure_is_not_pass_or_red_evidence(self):
        folder = scratch_dir(self)
        (folder / "test_expected.py").write_text(
            "import unittest\nclass Example(unittest.TestCase):\n"
            "    @unittest.expectedFailure\n    def test_expected(self): self.fail('broken')\n",
            encoding="utf-8")
        out = folder / "out"
        proc = run_cli(self, JUNIT_RUNNER, ["--out", out, folder], cwd=helpers.TESTS_DIR)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        case = self.read_cases(out)["test_expected.Example::test_expected"]
        self.assertIsNotNone(case.find("skipped"))
        self.assertIn("expected failure", case.find("skipped").get("message"))
        self.assertIn("1 skipped", proc.stdout)

    def test_zero_tests_cannot_pass(self):
        proc, out = self.run_runner("missing-*.py")
        self.assertEqual(self.read_cases(out), {})
        self.assertNotEqual(proc.returncode, 0)

    def test_ACT_S01_1_mixed_results_written_to_junit(self):
        proc, out = self.run_runner("sample_mixed.py")
        cases = self.read_cases(out)
        self.assertEqual(
            sorted(cases),
            sorted("sample_mixed.MixedTests::" + n
                   for n in ("test_pass", "test_fail", "test_error", "test_skip")))
        base = "sample_mixed.MixedTests::"
        # AC-ASSERT: ACT_S01_1 通過的測試沒有任何子元素
        self.assertEqual(len(list(cases[base + "test_pass"])), 0)
        # AC-ASSERT: ACT_S01_1 失敗為 failure，type 是例外類別名稱、message 是訊息第一行
        failure = cases[base + "test_fail"].find("failure")
        self.assertIsNotNone(failure)
        self.assertEqual(failure.get("type"), "AssertionError")
        self.assertEqual(failure.get("message"), "demo failure")
        # AC-ASSERT: ACT_S01_1 錯誤為 error，type 是例外類別名稱、message 是訊息第一行
        error = cases[base + "test_error"].find("error")
        self.assertIsNotNone(error)
        self.assertEqual(error.get("type"), "ValueError")
        self.assertEqual(error.get("message"), "demo error")
        self.assertIsNone(cases[base + "test_error"].find("failure"))
        # AC-ASSERT: ACT_S01_1 skip 為 skipped 且保留 skip 訊息
        skipped = cases[base + "test_skip"].find("skipped")
        self.assertIsNotNone(skipped)
        self.assertEqual(skipped.get("message"), "AC-MISSING: demo token")

    def test_ACT_S01_2_exit_code_nonzero_on_failure(self):
        proc, out = self.run_runner("sample_mixed.py")
        cases = self.read_cases(out)
        # 先證明非 0 來自測試失敗：XML 存在且有 failure 元素
        self.assertTrue(any(c.find("failure") is not None for c in cases.values()))
        # AC-ASSERT: ACT_S01_2 有 failure 或 error 時結束碼非 0
        self.assertNotEqual(proc.returncode, 0)

    def _check_exit_nonzero_only(self, pattern, present, absent):
        proc, out = self.run_runner(pattern)
        cases = self.read_cases(out)
        # 先證明非 0 來自指定的那一種結果：XML 有它、沒有另一種
        self.assertTrue(any(c.find(present) is not None for c in cases.values()),
                        "XML 應含 %s 元素" % present)
        self.assertFalse(any(c.find(absent) is not None for c in cases.values()),
                         "XML 不應含 %s 元素" % absent)
        return proc

    def test_ACT_S01_2_exit_code_nonzero_on_failure_only(self):
        proc = self._check_exit_nonzero_only("sample_fail_only.py", "failure", "error")
        # AC-ASSERT: ACT_S01_2 只有 failure（沒有 error）時結束碼非 0
        self.assertNotEqual(proc.returncode, 0)

    def test_ACT_S01_2_exit_code_nonzero_on_error_only(self):
        proc = self._check_exit_nonzero_only("sample_error_only.py", "error", "failure")
        # AC-ASSERT: ACT_S01_2 只有 error（沒有 failure）時結束碼非 0
        self.assertNotEqual(proc.returncode, 0)

    def test_ACT_S01_2_exit_code_zero_when_all_pass(self):
        proc, out = self.run_runner("sample_pass.py")
        cases = self.read_cases(out)
        self.assertEqual(len(cases), 2)
        # AC-ASSERT: ACT_S01_2 全部通過時結束碼為 0
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

    def test_ACT_S01_2_exit_code_zero_when_all_skipped(self):
        proc, out = self.run_runner("sample_skip.py")
        cases = self.read_cases(out)
        self.assertEqual(len(cases), 2)
        self.assertTrue(all(c.find("skipped") is not None for c in cases.values()))
        # AC-ASSERT: ACT_S01_2 全部 skip 時結束碼為 0
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)


if __name__ == "__main__":
    unittest.main()
