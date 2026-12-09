import shutil
import unittest
from pathlib import Path

from helpers import (AC_TRACE, FAKE_RUNNER, FixtureProject, evidence_block, git,
                     hash_object, lines_with, output_of, result_of, scenario_tests)

SRC = "tests/test_fixture.py"
CASES = [{"id": "INV_S01_1"}, {"id": "INV_S01_2"}]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", SRC),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", SRC),
]
TWO_TESTS = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_a", SRC),
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_b", SRC),
]


def make(tc, cases=CASES, manifest=MANIFEST):
    return FixtureProject(tc, cases, manifest)


def red(fx, ids, tests, script=None, extra=()):
    args = ["--red", *ids, "--cmd", fx.cmd(tests=tests), *extra]
    if script is None:
        return fx.ac(*args)
    return fx.ac(*args, script=script)


def mixed(manifest, results):
    """依序給每個測試一種結果。"""
    tests = scenario_tests(manifest, "failure", "尚未實作")
    for t, r in zip(tests, results):
        t["result"] = r
        t["message"] = "" if r == "pass" else ("尚未實作" if r != "skipped" else "略過")
    return tests


class RedModeTests(unittest.TestCase):
    def test_ACT_S07_1_all_selected_fail(self):
        fx = make(self)
        # 先以預定路徑呼叫一次 CLI；之後才能把腳本複製進 repo（腳本位於 repo 內時執行型態為「當時執行」）
        pre = fx.ac("--coverage-only")
        self.assertEqual(pre.returncode, 0, output_of(pre))
        tool = fx.install_tool()
        tests = scenario_tests(MANIFEST[:1], "failure", "尚未實作：INV_S01_1")
        tests[0]["type"] = "AssertionError"
        proc = red(fx, ["INV_S01_1"], tests, script=tool)
        # AC-ASSERT: ACT_S07_1 選定案例的測試全部失敗時成功（測試指令結束碼為 1 不影響）
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        out = proc.stdout
        # AC-ASSERT: ACT_S07_1 報告標題為 # 紅燈證據（--red）
        self.assertIn("# 紅燈證據（--red）", out.splitlines())
        # AC-ASSERT: ACT_S07_1 報告記錄案例 ID、測試識別與失敗摘要
        self.assertTrue(lines_with(out, "INV_S01_1", MANIFEST[0][1], "尚未實作：INV_S01_1"), out)
        # AC-ASSERT: ACT_S07_1 報告記錄 HEAD、規格雜湊、核准紀錄版本與執行型態當時執行
        self.assertIn(fx.head(), out)
        self.assertIn(hash_object(fx.root / "spec.md"), out)
        self.assertIn("v1", out)
        self.assertIn("當時執行", out)
        # AC-ASSERT: ACT_S07_1 報告含可機器讀取的證據區塊
        ev = evidence_block(out)
        self.assertEqual(ev["mode"], "red")
        self.assertEqual(ev["run_type"], "當時執行")
        self.assertEqual(ev["head"], fx.head())
        self.assertEqual(ev["spec_hash"], hash_object(fx.root / "spec.md"))
        self.assertEqual(ev["approval_version"], "v1")
        entry = ev["cases"]["INV_S01_1"][0]
        self.assertEqual(entry["test"], MANIFEST[0][1])
        self.assertEqual(entry["result"], "failure")
        self.assertEqual(entry["type"], "AssertionError")
        self.assertEqual(entry["message"], "尚未實作：INV_S01_1")
        self.assertFalse(ev["tool"]["outside_worktree"])

    def test_ACT_S07_1_error_result_counts_as_red(self):
        fx = make(self)
        proc = red(fx, ["INV_S01_1"], scenario_tests(MANIFEST[:1], "error", "匯入階段的錯誤"))
        # AC-ASSERT: ACT_S07_1 JUnit 的 error 也算紅燈
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        self.assertEqual(evidence_block(proc.stdout)["cases"]["INV_S01_1"][0]["result"], "error")

    def test_ACT_S07_2_one_test_passes(self):
        fx = make(self, manifest=TWO_TESTS)
        proc = red(fx, ["INV_S01_1"], mixed(TWO_TESTS, ["failure", "pass"]))
        # AC-ASSERT: ACT_S07_2 選定案例有一個測試通過時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, TWO_TESTS[1][1], "通過"), proc.stdout)

    def test_ACT_S07_2_one_test_skipped(self):
        fx = make(self, manifest=TWO_TESTS)
        proc = red(fx, ["INV_S01_1"], mixed(TWO_TESTS, ["failure", "skipped"]))
        # AC-ASSERT: ACT_S07_2 選定案例有一個測試 skip 時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S07_2_one_test_not_executed(self):
        fx = make(self, manifest=TWO_TESTS)
        proc = red(fx, ["INV_S01_1"], mixed(TWO_TESTS[:1], ["failure"]))
        # AC-ASSERT: ACT_S07_2 選定案例有一個測試未執行時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, TWO_TESTS[1][1], "未執行"), proc.stdout)

    def test_ACT_S07_3_other_cases_without_tests(self):
        fx = make(self, manifest=MANIFEST[:1])
        proc = red(fx, ["INV_S01_1"], scenario_tests(MANIFEST[:1], "failure", "尚未實作"))
        # AC-ASSERT: ACT_S07_3 其他案例還沒有測試時不影響結果
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")

    def test_ACT_S07_4_selected_case_has_no_manifest_row(self):
        fx = make(self, manifest=MANIFEST[:1])
        proc = red(fx, ["INV_S01_2"], scenario_tests(MANIFEST[:1], "failure", "尚未實作"))
        # AC-ASSERT: ACT_S07_4 選定案例在測試清單中沒有任何一列時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_2", "缺少測試"), proc.stdout)

    def test_ACT_S07_5_replay_records_external_tools(self):
        fx = make(self)
        tests = scenario_tests(MANIFEST[:1], "failure", "尚未實作")
        # 第一次呼叫走預定路徑；腳本不存在時測試在這裡以「被測腳本不存在」失敗，不會走到複製
        first = red(fx, ["INV_S01_1"], tests)
        self.assertEqual(first.returncode, 0, output_of(first))
        ext = fx.tmp / "ext-tool"
        ext.mkdir()
        copied = ext / "ac_trace.py"
        shutil.copyfile(AC_TRACE, copied)
        git(ext, "init", "-q")
        git(ext, "add", "-A")
        git(ext, "-c", "commit.gpgsign=false", "commit", "-q", "-m", "chore: 外部工具")
        ext_head = git(ext, "rev-parse", "HEAD").stdout.strip()
        proc = red(fx, ["INV_S01_1"], tests, script=copied, extra=["--external-tool", str(FAKE_RUNNER)])
        self.assertEqual(proc.returncode, 0, output_of(proc))
        # AC-ASSERT: ACT_S07_5 報告執行型態為事後回放
        self.assertIn("事後回放", proc.stdout)
        ev = evidence_block(proc.stdout)
        self.assertEqual(ev["run_type"], "事後回放")
        # AC-ASSERT: ACT_S07_5 記錄 ac_trace.py 的路徑、所在 commit、內容雜湊與位於工作目錄之外
        self.assertEqual(Path(ev["tool"]["path"]).resolve(), copied.resolve())
        self.assertEqual(ev["tool"]["commit"], ext_head)
        self.assertEqual(ev["tool"]["hash"], hash_object(copied))
        self.assertIs(ev["tool"]["outside_worktree"], True)
        # AC-ASSERT: ACT_S07_5 記錄 --external-tool 的路徑、所在 commit、內容雜湊
        tool = ev["external_tools"][0]
        self.assertEqual(Path(tool["path"]).resolve(), FAKE_RUNNER.resolve())
        self.assertEqual(
            tool["commit"],
            git(FAKE_RUNNER.parent, "rev-parse", "HEAD").stdout.strip())
        self.assertEqual(tool["hash"], hash_object(FAKE_RUNNER))

    def test_ACT_S07_1_in_repo_run_type(self):
        fx = make(self)
        pre = fx.ac("--coverage-only")
        self.assertEqual(pre.returncode, 0, output_of(pre))
        tool = fx.install_tool()
        proc = red(fx, ["INV_S01_1"], scenario_tests(MANIFEST[:1], "failure", "尚未實作"), script=tool)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        ev = evidence_block(proc.stdout)
        # AC-ASSERT: ACT_S07_1 從 repo 內執行時執行型態為當時執行、tool.outside_worktree 為 false
        self.assertEqual(ev["run_type"], "當時執行")
        self.assertIs(ev["tool"]["outside_worktree"], False)


if __name__ == "__main__":
    unittest.main()
