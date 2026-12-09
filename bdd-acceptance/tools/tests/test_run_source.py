import json
import platform
import re
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path

import helpers
from helpers import (AC_TRACE, FAKE_RUNNER, FixtureProject, git, hash_object,
                     lines_with, output_of, result_of, scenario_tests)

CASES = [{"id": "INV_S01_1"}, {"id": "INV_S01_2"}]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", "tests/test_fixture.py"),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", "tests/test_fixture.py"),
]

ISO_TIME = re.compile(r"\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?")


def make(tc, **kw):
    return FixtureProject(tc, CASES, MANIFEST, **kw)


def regression(fx, **scenario):
    scenario.setdefault("tests", scenario_tests(MANIFEST))
    return fx.ac("--run", "--regression", "--cmd", fx.cmd(**scenario))


class RunSourceTests(unittest.TestCase):
    def test_ACT_S03_1_run_dir_created_and_exposed(self):
        fx = make(self)
        echo = fx.tmp / "echo.jsonl"
        cmd = fx.cmd(tests=scenario_tests(MANIFEST), echo_env=str(echo))
        for _ in range(2):
            proc = fx.ac("--run", "--regression", "--cmd", cmd)
            self.assertEqual(proc.returncode, 0, output_of(proc))
        records = [json.loads(ln) for ln in echo.read_text(encoding="utf-8").splitlines()]
        self.assertEqual(len(records), 2)
        runs_root = (fx.root / ".scratch" / "ac-runs").resolve()
        for rec in records:
            # AC-ASSERT: ACT_S03_1 AC_RUN_DIR 與 {junit_dir} 替換後的目錄相同
            self.assertEqual(rec["AC_RUN_DIR"], rec["out"])
            # AC-ASSERT: ACT_S03_1 執行目錄位於 .scratch/ac-runs/ 之下
            self.assertEqual(Path(rec["out"]).resolve().parent, runs_root)
        # AC-ASSERT: ACT_S03_1 連續執行兩次得到不同目錄
        self.assertNotEqual(records[0]["out"], records[1]["out"])
        exclude = git(fx.root, "rev-parse", "--git-path", "info/exclude").stdout.strip()
        exclude_path = Path(exclude) if Path(exclude).is_absolute() else fx.root / exclude
        # AC-ASSERT: ACT_S03_1 .scratch/ 未被 ignore 時加進 .git/info/exclude
        self.assertIn(".scratch/", exclude_path.read_text(encoding="utf-8").splitlines())

    def test_ACT_S03_1_junit_dir_with_space_in_path(self):
        fx = make(self, dir_name="proj with space")
        proc = regression(fx)
        # AC-ASSERT: ACT_S03_1 repo 路徑含空白時 {junit_dir} 仍收到完整路徑，執行通過
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")

    def test_ACT_S03_2_no_junit_file(self):
        fx = make(self)
        proc = regression(fx, no_junit=True, exit_code=0)
        # AC-ASSERT: ACT_S03_2 測試指令沒有產生 JUnit 檔時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S03_3_corrupt_junit(self):
        fx = make(self)
        proc = regression(fx, corrupt=True, exit_code=0)
        # AC-ASSERT: ACT_S03_3 JUnit 檔無法解析時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S03_4_duplicate_in_one_file(self):
        fx = make(self)
        tests = scenario_tests(MANIFEST) + scenario_tests(MANIFEST[:1])
        proc = regression(fx, tests=tests)
        # AC-ASSERT: ACT_S03_4 同一測試識別出現兩次時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S03_4 報告在含完整測試識別的行標示重複
        self.assertTrue(lines_with(proc.stdout, MANIFEST[0][1], "重複"), proc.stdout)

    def test_ACT_S03_4_multiple_files_merged(self):
        fx = make(self)
        files = [scenario_tests(MANIFEST[:1]), scenario_tests(MANIFEST[1:])]
        proc = regression(fx, files=files)
        # AC-ASSERT: ACT_S03_4 多個 JUnit 檔的結果全部合併讀取
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")

    def test_ACT_S03_4_duplicate_across_files(self):
        fx = make(self)
        files = [scenario_tests(MANIFEST), scenario_tests(MANIFEST[:1])]
        proc = regression(fx, files=files)
        # AC-ASSERT: ACT_S03_4 跨檔重複的測試識別仍判定失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S03_4 跨檔重複的測試識別在含完整測試識別的行標示重複
        self.assertTrue(lines_with(proc.stdout, MANIFEST[0][1], "重複"), proc.stdout)

    def test_ACT_S03_5_one_second_early_accepted(self):
        fx = make(self)
        proc = regression(fx, mtime_offset=1)
        # AC-ASSERT: ACT_S03_5 早 1 秒的 JUnit 檔採用
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")

    def test_ACT_S03_5_three_seconds_early_rejected(self):
        fx = make(self)
        proc = regression(fx, mtime_offset=3)
        # AC-ASSERT: ACT_S03_5 早 3 秒的 JUnit 檔拒絕採用並判定失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")


class IntegrityTests(unittest.TestCase):
    def test_ACT_S04_1_uncommitted_modification(self):
        fx = make(self)
        fx.write("tests/test_fixture.py", "# 未 commit 的修改\n")
        proc = regression(fx)
        # AC-ASSERT: ACT_S04_1 執行前有未 commit 的修改時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S04_1 報告含非正式證據
        self.assertIn("非正式證據", proc.stdout)

    def test_ACT_S04_1_untracked_file(self):
        fx = make(self)
        fx.write("notes-untracked.txt", "未追蹤\n")
        proc = regression(fx)
        # AC-ASSERT: ACT_S04_1 執行前有未追蹤檔時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S04_1 報告含非正式證據
        self.assertIn("非正式證據", proc.stdout)

    def test_ACT_S04_2_commit_created_during_run(self):
        fx = make(self)
        before = fx.head()
        proc = regression(fx, side_effect="commit")
        self.assertNotEqual(fx.head(), before, "fake_runner 應已建立新 commit")
        # AC-ASSERT: ACT_S04_2 測試指令執行中建立新 commit 時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S04_2 報告含非正式證據
        self.assertIn("非正式證據", proc.stdout)

    def test_ACT_S04_2_file_left_in_worktree(self):
        fx = make(self)
        proc = regression(fx, side_effect="untracked")
        self.assertTrue((fx.root / "untracked-by-test.txt").exists())
        # AC-ASSERT: ACT_S04_2 測試指令在工作目錄留下檔案時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S04_2 報告含非正式證據
        self.assertIn("非正式證據", proc.stdout)

    def test_ACT_S04_3_execution_info_in_report(self):
        fx = make(self)
        head = fx.head()
        spec_hash = hash_object(fx.root / "spec.md")
        spec_arg = "spec.md"
        # 先寫 v1 再寫 v2（檔名 approval-a.md），排除報告只印檔名時仍誤通過
        fx.approve("v1", [])
        fx.approval_path = fx.approve("v2", [], file_name="approval-a.md")
        self.assertNotIn("v2", fx.approval_path.name)
        # 預期的核准紀錄版本取自 fixture 實際寫入的核准紀錄檔的版本欄位
        version = [ln.split("：", 1)[1].strip()
                   for ln in fx.approval_path.read_text(encoding="utf-8").splitlines()
                   if ln.startswith("- 版本：")][0]
        self.assertEqual(version, "v2")
        before = datetime.now(timezone.utc)
        proc = fx.ac("--run", "--regression", "--spec", spec_arg,
                     "--cmd", fx.cmd(tests=scenario_tests(MANIFEST)))
        after = datetime.now(timezone.utc)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        out = proc.stdout
        start, end = (self._report_time(out, label) for label in ("開始", "結束"))
        slack = timedelta(seconds=2)  # 容許時鐘取整誤差
        # AC-ASSERT: ACT_S04_3 報告記錄指令（含測試指令的路徑）
        self.assertIn(str(FAKE_RUNNER), out)
        # AC-ASSERT: ACT_S04_3 開始、結束各自同一行有 ISO 8601 時間，開始不晚於結束，且都在本次呼叫前後的時間範圍內
        self.assertLessEqual(start, end)
        self.assertGreaterEqual(start, before - slack)
        self.assertLessEqual(end, after + slack)
        # AC-ASSERT: ACT_S04_3 報告記錄 HEAD SHA、規格雜湊
        self.assertIn(head, out)
        self.assertIn(spec_hash, out)
        # AC-ASSERT: ACT_S04_3 報告在同一行記錄規格路徑（本次實際輸入的值）
        self.assertTrue(lines_with(out, "規格", spec_arg), out)
        # AC-ASSERT: ACT_S04_3 報告在同一行記錄核准紀錄版本與核准紀錄的版本欄位值 v2（不同於檔名 approval-a.md）
        self.assertTrue(lines_with(out, "核准紀錄版本", version), out)
        # AC-ASSERT: ACT_S04_3 報告記錄 Python 版本與作業系統
        self.assertIn(platform.python_version(), out)
        self.assertIn(platform.system(), out)
        # AC-ASSERT: ACT_S04_3 報告記錄 ac_trace.py 的路徑與內容雜湊
        self.assertIn(str(AC_TRACE), out)
        self.assertIn(hash_object(AC_TRACE), out)
        # AC-ASSERT: ACT_S04_3 每一行含「受測工作目錄之外」的值（去除排版符號後）都精確等於「是」，且至少有一行（ac_trace.py 在 fixture repo 之外）
        values = [ln.split("受測工作目錄之外", 1)[1].strip(" \t:：|*`")
                  for ln in lines_with(out, "受測工作目錄之外")]
        self.assertTrue(values and all(v == "是" for v in values), values)

    @staticmethod
    def _report_time(out, label):
        """報告中同一行含 label 與 ISO 8601 時間的第一行，解析為帶時區的 datetime；找不到就讓測試失敗。"""
        for ln in lines_with(out, label):
            m = ISO_TIME.search(ln)
            if not m:
                continue
            raw = m.group(0).replace("Z", "+00:00")
            raw = re.sub(r"([+-]\d{2})(\d{2})$", r"\1:\2", raw)
            raw = re.sub(r"\.(\d+)", lambda f: "." + (f.group(1) + "000000")[:6], raw)
            t = datetime.fromisoformat(raw)
            return t.astimezone() if t.tzinfo is None else t  # 沒有時區時視為本機時間
        raise AssertionError("沒有同一行含「%s」與 ISO 8601 時間的行\n%s" % (label, out))


if __name__ == "__main__":
    unittest.main()
