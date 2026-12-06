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


def make(tc):
    return FixtureProject(tc, CASES, MANIFEST)


def line_of(fx, needle):
    """原始檔中第一個含 needle 的行號（從 1 起算）。"""
    for n, ln in enumerate((fx.root / SRC).read_text(encoding="utf-8").splitlines(), 1):
        if needle in ln:
            return n
    raise AssertionError("找不到 %s" % needle)


class ReportTests(unittest.TestCase):
    def test_ACT_S10_1_evidence_table_with_ac_assert(self):
        fx = make(self)
        red, red_sha, _ = stage_with_red(fx)
        proc = run_full(fx, red)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        table = section(proc.stdout, "逐案例證據表")
        for case_id in ("INV_S01_1", "INV_S01_2"):
            rows = lines_with(table, case_id, SRC)
            self.assertTrue(rows, "證據表沒有 %s 的列：\n%s" % (case_id, table))
            row = rows[0]
            n = line_of(fx, "AC-ASSERT: %s" % case_id)
            # AC-ASSERT: ACT_S10_1 證據表列出測試原始檔與 AC-ASSERT 所在的行號（<原始檔>:<行號>）
            self.assertIn("%s:%d" % (SRC, n), row)
            # AC-ASSERT: ACT_S10_1 證據表列出 AC-ASSERT 所在行的內容
            self.assertIn("AC-ASSERT: %s 範例斷言" % case_id, row)
            # AC-ASSERT: ACT_S10_1 證據表列出紅燈報告路徑與紅燈 commit
            self.assertIn(str(red), row)
            self.assertIn(red_sha, row)

    def test_ACT_S10_2_no_ac_assert_marker(self):
        fx = make(self)
        src = (fx.root / SRC).read_text(encoding="utf-8")
        fx.write(SRC, src.replace("# AC-ASSERT: INV_S01_1 範例斷言", "# 一般註解"))
        fx.commit("test: 案例 1 的測試拿掉 AC-ASSERT 標記")
        red, _, _ = stage_with_red(fx)
        proc = run_full(fx, red)
        # AC-ASSERT: ACT_S10_2 沒有 AC-ASSERT 註解的案例不因此失敗
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        table = section(proc.stdout, "逐案例證據表")
        # AC-ASSERT: ACT_S10_2 該案例標缺少關鍵斷言標記，有標記的案例不標
        self.assertTrue(lines_with(table, "INV_S01_1", "缺少關鍵斷言標記"), table)
        self.assertFalse(lines_with(table, "INV_S01_2", "缺少關鍵斷言標記"))

    def test_ACT_S10_3_report_file_equals_stdout(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        out_file = fx.tmp / "acceptance-report.md"
        proc = run_full(fx, red, extra=["--report", str(out_file)])
        self.assertEqual(proc.returncode, 0, output_of(proc))
        written = out_file.read_bytes().decode("utf-8").replace("\r\n", "\n")
        # AC-ASSERT: ACT_S10_3 指定 --report 時報告寫入該路徑且內容與 stdout 相同
        self.assertEqual(written.rstrip(), proc.stdout.replace("\r\n", "\n").rstrip())
        # AC-ASSERT: ACT_S10_3 報告結尾固定一行說明腳本能保證與不能保證的範圍
        self.assertEqual(written.rstrip().splitlines()[-1], helpers.REPORT_FOOTER)

    def test_ACT_S10_3_non_utf8_console(self):
        fx = make(self)
        proc = fx.ac("--run", "--regression", "--cmd", fx.cmd(tests=scenario_tests(MANIFEST)),
                     env={"PYTHONIOENCODING": "ascii"})
        # AC-ASSERT: ACT_S10_3 主控台編碼不是 UTF-8 時結束碼仍為 0，stdout 以 UTF-8 解碼含標題
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertIn("# 回歸執行（未核對紅燈證據）", proc.stdout)
        self.assertNotIn("UnicodeEncodeError", proc.stderr)


if __name__ == "__main__":
    unittest.main()
