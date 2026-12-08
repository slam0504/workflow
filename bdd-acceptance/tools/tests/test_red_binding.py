import unittest

from helpers import (FixtureProject, add_test, git, lines_with, output_of,
                     result_of, rewrite_evidence, run_full, scenario_tests, stage_with_red)

SRC = "tests/test_fixture.py"
CASES = [{"id": "INV_S01_1"}, {"id": "INV_S01_2"}]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", SRC),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", SRC),
]


def make(tc):
    return FixtureProject(tc, CASES, MANIFEST)


def integration_run(fx, **squash):
    """階段分支：紅燈 → 實作 → 以階段頂端為 Reviewed-SHA squash 到整合分支。回傳 (紅燈報告, 階段頂端)。"""
    red, _, stage_head = stage_with_red(fx)
    reviewed = squash.pop("reviewed_sha", stage_head)
    fx.squash_into_integration(stage_head, reviewed, **squash)
    return red, stage_head


class RedBindingTests(unittest.TestCase):
    def test_ACT_S08_1_stage_ancestor_with_test_diff(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        src = (fx.root / SRC).read_text(encoding="utf-8")
        fx.write(SRC, src + "# 紅燈之後的調整\n")
        fx.commit("test: 紅燈之後調整測試檔")
        proc = run_full(fx, red)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        # AC-ASSERT: ACT_S08_1 紅燈 commit 是 HEAD 的祖先時成功
        self.assertEqual(result_of(proc), "結論：通過")
        # AC-ASSERT: ACT_S08_1 報告列出紅燈 commit 到 HEAD 之間測試檔的 git diff --stat
        self.assertTrue(lines_with(proc.stdout, SRC, "|"), proc.stdout)
        self.assertIn("1 file changed", proc.stdout)

    def test_ACT_S08_2_no_red_report(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        proc = run_full(fx)
        # AC-ASSERT: ACT_S08_2 新增案例沒有紅燈報告時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "紅燈證據"), proc.stdout)

        # 以下為 T 之後新增的開發中證據（原始 T 未涵蓋）：紅燈報告的模式或結果不是紅燈時，等同沒有有效紅燈證據
        def attempt(label, mutate):
            path = rewrite_evidence(red, fx.tmp / ("red-%s.md" % label), mutate)
            return run_full(fx, path)

        def set_results(value):
            def mutate(block):
                for entries in block["cases"].values():
                    for e in entries:
                        if value is None:
                            e.pop("result", None)
                        else:
                            e["result"] = value
            return mutate

        def set_mode(block):
            block["mode"] = "green"

        for label, mutate in [("pass", set_results("pass")), ("skipped", set_results("skipped")),
                              ("no-result", set_results(None)), ("bogus", set_results("bogus")),
                              ("mode-green", set_mode)]:
            bad = attempt(label, mutate)
            # AC-ASSERT: ACT_S08_2 證據區塊 mode 不是 red，或對應測試的 result 不是 failure／error（pass、skipped、缺值、未知值）時失敗
            self.assertEqual(bad.returncode, 1, "%s：%s" % (label, output_of(bad)))
            self.assertEqual(result_of(bad), "結論：不通過", label)
            self.assertTrue(lines_with(bad.stdout, "INV_S01_1", "紅燈證據"), "%s：%s" % (label, bad.stdout))
        # 合法的 error 仍可採用（failure 由其他 S08 測試涵蓋）
        ok = attempt("error", set_results("error"))
        # AC-ASSERT: ACT_S08_2 結果為 error 的紅燈證據仍可採用
        self.assertEqual(ok.returncode, 0, output_of(ok))
        self.assertEqual(result_of(ok), "結論：通過")

    def test_ACT_S08_2_red_spec_hash_differs(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        fx.rewrite_spec("| INV_S01_1 | 案例 | 預期結果 |", "| INV_S01_1 | 案例 | 重新核准的預期結果 |")
        fx.commit("docs: 修改規格並重新核准")
        v2 = fx.approve("v2", [])
        proc = run_full(fx, red, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S08_2 紅燈報告重算出的案例指紋與指紋表不同時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "紅燈證據"), proc.stdout)

    def test_ACT_S08_3_test_added_after_red(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        late = ("INV_S01_2", "test_fixture.LateTests::test_INV_S01_2_late")
        add_test(fx, late[0], *late[1].split("::"))
        fx.commit("test: 紅燈之後才新增測試")
        proc = run_full(fx, red, tests=scenario_tests(MANIFEST + [(late[0], late[1], SRC)]))
        # AC-ASSERT: ACT_S08_3 紅燈之後才加進測試清單的測試使驗收失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S08_3 該測試找不到紅燈紀錄（同一行含完整測試識別與「找不到紅燈紀錄」）
        self.assertTrue(lines_with(proc.stdout, late[1], "找不到紅燈紀錄"), proc.stdout)

    def test_ACT_S08_4_integration_traced_through_squash(self):
        fx = make(self)
        red, _ = integration_run(fx)
        proc = run_full(fx, red)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        # AC-ASSERT: ACT_S08_4 整合分支上 squash commit 的 Phase、Reviewed-SHA 可追溯到紅燈 commit，且測試檔相同時成功
        self.assertEqual(result_of(proc), "結論：通過")
        self.assertEqual(git(fx.root, "branch", "--show-current").stdout.strip(), "integration")

    def test_ACT_S08_5_integration_test_file_changed(self):
        fx = make(self)
        red, stage_head = integration_run(fx)
        src = (fx.root / SRC).read_text(encoding="utf-8")
        fx.write(SRC, src + "# squash 之後的修改\n")
        fx.commit("test: squash 之後修改測試檔", phase=None)
        proc = run_full(fx, red)
        # AC-ASSERT: ACT_S08_5 可追溯且測試檔在 Reviewed-SHA 與 HEAD 不同時仍成功
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        # AC-ASSERT: ACT_S08_5 報告列出 Reviewed-SHA 到 HEAD 之間測試檔的 git diff --stat 與 Reviewed-SHA 完整 SHA
        self.assertTrue(lines_with(proc.stdout, SRC, "|"), proc.stdout)
        self.assertIn("1 file changed", proc.stdout)
        self.assertIn(stage_head, proc.stdout)

    def _expect_untraceable(self, red, fx):
        proc = run_full(fx, red)
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertNotIn("Traceback", output_of(proc))
        return proc

    def test_ACT_S08_6_no_trailer(self):
        fx = make(self)
        red, _ = integration_run(fx, with_trailers=False)
        proc = self._expect_untraceable(red, fx)
        # AC-ASSERT: ACT_S08_6 整合分支的 commit 完全沒有 trailer 時失敗
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "紅燈證據"), proc.stdout)

    def test_ACT_S08_6_trailer_after_blank_line(self):
        fx = make(self)
        red, _ = integration_run(fx, trailer_gap=True)
        # AC-ASSERT: ACT_S08_6 Phase 被空行隔開、不在有效 trailer 段（Reviewed-SHA 仍可讀）時失敗
        self._expect_untraceable(red, fx)

    def test_ACT_S08_6_reviewed_sha_after_blank_line(self):
        fx = make(self)
        red, _ = integration_run(fx, reviewed_gap=True)
        # 測試前提：git 解析 squash commit 訊息的結果沒有 Reviewed-SHA、有 Phase
        body = fx.tmp / "squash-body.txt"
        body.write_text(git(fx.root, "log", "-1", "--format=%B").stdout, encoding="utf-8")
        parsed = git(fx.root, "interpret-trailers", "--parse", str(body)).stdout.splitlines()
        keys = [ln.split(":", 1)[0] for ln in parsed]
        if "Reviewed-SHA" in keys or "Phase" not in keys:
            self.fail("測試準備錯誤：前提不成立（要求沒有 Reviewed-SHA、有 Phase），git 解析結果：%r" % parsed)
        # AC-ASSERT: ACT_S08_6 Reviewed-SHA 被空行隔開、git 讀不到（最後一段 trailer 有 Phase）時失敗
        self._expect_untraceable(red, fx)

    def test_ACT_S08_6_phase_missing(self):
        fx = make(self)
        red, _ = integration_run(fx, phase=None)
        # AC-ASSERT: ACT_S08_6 有效 trailer 段沒有 Phase 時即使 Reviewed-SHA 可追溯也失敗
        self._expect_untraceable(red, fx)

    def test_ACT_S08_6_phase_mismatch(self):
        fx = make(self)
        red, _ = integration_run(fx, phase="demo-p2")
        # AC-ASSERT: ACT_S08_6 squash commit 的 Phase 與紅燈 commit 的 Phase 不符時失敗
        self._expect_untraceable(red, fx)

    def test_ACT_S08_6_reviewed_sha_object_missing(self):
        fx = make(self)
        red, stage_head = integration_run(fx)
        git(fx.root, "branch", "-D", "main")
        git(fx.root, "reflog", "expire", "--expire=now", "--all")
        git(fx.root, "gc", "-q", "--prune=now")
        gone = git(fx.root, "cat-file", "-e", stage_head, check=False)
        self.assertNotEqual(gone.returncode, 0, "階段 commit 應已不存在")
        proc = run_full(fx, red)
        # AC-ASSERT: ACT_S08_6 Reviewed-SHA 指向的 commit 已不存在時失敗，且沒有 traceback
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertNotIn("Traceback", output_of(proc))
        # AC-ASSERT: ACT_S08_6 報告說明找不到該 commit
        self.assertTrue(lines_with(proc.stdout, stage_head, "找不到"), proc.stdout)

    def test_ACT_S08_7_regression_skips_red_evidence(self):
        fx = make(self)
        proc = run_full(fx, regression=True)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        # AC-ASSERT: ACT_S08_7 沒給 --red-evidence 也能通過
        self.assertEqual(result_of(proc), "結論：通過")
        # AC-ASSERT: ACT_S08_7 報告標題為 # 回歸執行（未核對紅燈證據）
        self.assertIn("# 回歸執行（未核對紅燈證據）", proc.stdout.splitlines())

    def test_ACT_S08_7_regression_other_rules_apply(self):
        fx = make(self)
        tests = scenario_tests(MANIFEST)
        tests[1]["result"] = "failure"
        proc = run_full(fx, regression=True, tests=tests)
        # AC-ASSERT: ACT_S08_7 回歸執行的其餘規則照常：測試失敗仍判定失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")


if __name__ == "__main__":
    unittest.main()
