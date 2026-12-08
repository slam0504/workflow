import hashlib
import unittest
from pathlib import Path

from helpers import (AC_TRACE, FixtureProject, add_test, edit_record,
                     evidence_block, git, hash_object, lines_with,
                     mark_red_commit, implement, output_of, red_evidence,
                     result_of, run_cli, run_full, scenario_tests,
                     stage_with_red)

SRC = "tests/test_fixture.py"
CASES = [{"id": "INV_S01_1"}, {"id": "INV_S01_2"}]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", SRC),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", SRC),
]


def make(tc, cases=None, manifest=None, **kwargs):
    return FixtureProject(
        tc,
        cases if cases is not None else CASES,
        manifest if manifest is not None else MANIFEST,
        record_format="table",
        **kwargs,
    )


class SpecBindingTests(unittest.TestCase):
    def test_ACT_S17_1_unapproved_case_in_spec(self):
        fx = make(self)
        row2 = "| INV_S01_2 | 案例 | 預期結果 | 正常 | 新增 | integration | fake |"
        row3 = "| INV_S01_3 | 尚未核准的新案例 | 預期結果 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row2, row2 + "\n" + row3)
        add_test(fx, "INV_S01_3", "test_fixture.InvTests", "test_INV_S01_3_ok")
        fx.commit("docs: 新增尚未核准的案例")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S17_1 規格中有案例不在指紋表時失敗並標尚未核准的案例
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_3", "尚未核准的案例"), proc.stdout)

    def test_ACT_S17_2_approved_case_removed_from_spec(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_2 | 案例 | 預期結果 | 正常 | 新增 | integration | fake |\n", "")
        manifest_text = (fx.root / "manifest.md").read_text(encoding="utf-8")
        fx.write("manifest.md", manifest_text.replace(
            "| INV_S01_2 | test_fixture.InvTests::test_INV_S01_2_ok | tests/test_fixture.py |\n", ""))
        fx.commit("docs: 移除已核准案例且未重新核准")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S17_2 指紋表中有效的案例從規格消失時失敗並標已核准的案例被移除，尚未重新核准
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(
            lines_with(proc.stdout, "INV_S01_2", "已核准的案例被移除，尚未重新核准"),
            proc.stdout,
        )

    def test_ACT_S17_3_retired_id_reused(self):
        # 情況一：v2 作廢 INV_S01_2 後，規格又重新使用 INV_S01_2
        fx = make(self)
        row1 = "| INV_S01_1 | 案例 | 預期結果 | 正常 | 新增 | integration | fake |"
        row2 = "| INV_S01_2 | 案例 | 預期結果 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row2 + "\n", "")
        fx.commit("docs: v2 移除 INV_S01_2")
        v2 = fx.approve("v2", [])
        fx.rewrite_spec(row1, row1 + "\n" + row2)
        fx.commit("docs: 重新使用已作廢的案例 ID INV_S01_2")
        proc1 = fx.ac("--coverage-only", "--approval", v2)
        # AC-ASSERT: ACT_S17_3 指紋表標為作廢的 ID 出現在規格時失敗並標已作廢的 ID 被重新使用
        self.assertEqual(proc1.returncode, 1, output_of(proc1))
        self.assertEqual(result_of(proc1), "結論：不通過")
        self.assertTrue(lines_with(proc1.stdout, "INV_S01_2", "已作廢的 ID 被重新使用"), proc1.stdout)

        # 情況二：把規格中仍存在的案例在指紋表中標成作廢
        fx2 = make(self)
        lines = fx2.approval_path.read_text(encoding="utf-8").splitlines()
        target = next(ln for ln in lines if ln.startswith("| INV_S01_2 |"))
        edit_record(fx2.approval_path, target, target.replace("| 有效 |", "| 作廢 |", 1))
        proc2 = fx2.ac("--coverage-only")
        # AC-ASSERT: ACT_S17_3 把規格中仍存在的案例在指紋表標成作廢時同樣失敗並標已作廢的 ID 被重新使用
        self.assertEqual(proc2.returncode, 1, output_of(proc2))
        self.assertEqual(result_of(proc2), "結論：不通過")
        self.assertTrue(lines_with(proc2.stdout, "INV_S01_2", "已作廢的 ID 被重新使用"), proc2.stdout)

    def test_ACT_S17_4_section_modified(self):
        fx = make(self, sections=[("索取清單", "- 初始項目")])
        fx.rewrite_spec("- 初始項目", "- 核准後修改的項目")
        fx.commit("docs: 核准後修改非情境區段")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S17_4 共同約定以外的區段核准後被修改時失敗並標核准後被修改
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "區段：索取清單", "核准後被修改"), proc.stdout)

    def test_ACT_S17_4_section_added(self):
        fx = make(self)
        fx.rewrite_spec(
            "## 共同約定\n\n- fixture 共同約定",
            "## 共同約定\n\n- fixture 共同約定\n\n## 新增區段\n\n- 尚未核准內容",
        )
        fx.commit("docs: 新增尚未核准的非情境區段")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S17_4 共同約定以外的區段核准後多出時失敗並標尚未核准的區段
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "區段：新增區段", "尚未核准的區段"), proc.stdout)

    def test_ACT_S17_4_section_removed(self):
        fx = make(self, sections=[("索取清單", "- 初始項目")])
        fx.rewrite_spec("\n## 索取清單\n\n- 初始項目\n", "\n")
        fx.commit("docs: 移除已核准的非情境區段")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S17_4 共同約定以外的區段核准後缺少時失敗並標已核准的區段被移除
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "區段：索取清單", "已核准的區段被移除"), proc.stdout)

    def _modify_s01_1_and_commit(self, fx):
        fx.rewrite_spec("| INV_S01_1 | 案例 | 預期結果 |", "| INV_S01_1 | 案例 | 核准後變動 |")
        fx.commit("docs: 核准後修改 INV_S01_1")

    def test_ACT_S17_5_coverage_fails_on_mismatch(self):
        fx = make(self)
        self._modify_s01_1_and_commit(fx)
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S17_5 規格與指紋表不符時 ID 對照模式失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "核准後被修改"), proc.stdout)

    def test_ACT_S17_5_red_fails_on_mismatch(self):
        fx = make(self)
        self._modify_s01_1_and_commit(fx)
        proc = fx.ac("--red", "INV_S01_1", "--cmd", fx.cmd(tests=scenario_tests(MANIFEST[:1], "failure", "尚未實作")))
        # AC-ASSERT: ACT_S17_5 規格與指紋表不符時紅燈模式失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "核准後被修改"), proc.stdout)

    def test_ACT_S17_5_run_fails_on_mismatch(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        self._modify_s01_1_and_commit(fx)
        proc = run_full(fx, red)
        # AC-ASSERT: ACT_S17_5 規格與指紋表不符時完整驗收失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "核准後被修改"), proc.stdout)

    def test_ACT_S17_5_regression_fails_on_mismatch(self):
        fx = make(self)
        self._modify_s01_1_and_commit(fx)
        proc = run_full(fx, regression=True)
        # AC-ASSERT: ACT_S17_5 規格與指紋表不符時回歸執行失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "核准後被修改"), proc.stdout)

    def test_ACT_S17_5_cases_fails_on_mismatch(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        self._modify_s01_1_and_commit(fx)
        proc = run_full(fx, red, extra=["--cases", "INV_S01_2"])
        # AC-ASSERT: ACT_S17_5 規格與指紋表不符時只驗指定案例失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "核准後被修改"), proc.stdout)

    def test_ACT_S17_6_format_only_change(self):
        fx = make(self)
        raw = fx.spec_path.read_bytes()
        fx.write_spec_bytes(raw.replace(b"\n", b"\r\n"))
        fx.commit("docs: 規格換行改為 CRLF")
        proc_crlf = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S17_6 已 commit 的規格只改換行形式時不視為修改，--coverage-only 成功
        self.assertEqual(proc_crlf.returncode, 0, output_of(proc_crlf))
        self.assertEqual(result_of(proc_crlf), "結論：通過")

        fx.rewrite_spec("| INV_S01_1 | 案例 | 預期結果 |", "|  INV_S01_1\t |  案例  | 預期結果\t |")
        fx.commit("docs: 規格只改表格欄位前後空白")
        proc_pad = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S17_6 已 commit 的規格只改表格欄位前後空白時不視為修改，--coverage-only 成功
        self.assertEqual(proc_pad.returncode, 0, output_of(proc_pad))
        self.assertEqual(result_of(proc_pad), "結論：通過")

    def test_ACT_S17_6_crlf_record_parses_same(self):
        fx = make(self)
        raw = fx.approval_path.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
        fx.approval_path.write_bytes(raw)
        self.assertIn(b"\r\n", fx.approval_path.read_bytes())
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S17_6 核准紀錄以 CRLF 儲存時解析結果與 LF 相同，--coverage-only 成功
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")


class SpecCommitTests(unittest.TestCase):
    def _setup_non_ancestor(self):
        fx = make(self)
        git(fx.root, "checkout", "-q", "-b", "other-branch")
        fx.write("branch-note.txt", "on other branch\n")
        branch_sha = fx.commit("docs: 旁支 commit")
        approval = fx.approve("v1", [], file_name="approval-branch.md", spec_commit=branch_sha)
        git(fx.root, "checkout", "-q", "main")
        self.assertNotEqual(
            git(fx.root, "merge-base", "--is-ancestor", branch_sha, "HEAD", check=False).returncode,
            0,
        )
        return fx, approval

    def test_ACT_S18_1_table_differs_from_spec_commit(self):
        fx = make(self)
        old_sha = fx.head()
        fx.rewrite_spec("| INV_S01_1 | 案例 |", "| INV_S01_1 | 修改後案例 |")
        fx.commit("docs: 修改規格")
        bad_approval = fx.approve("v1", [], file_name="approval-mismatch.md", spec_commit=old_sha)
        proc = fx.ac("--coverage-only", "--approval", bad_approval)
        # AC-ASSERT: ACT_S18_1 指紋表與目前規格吻合但與規格 commit 內容不符時失敗並標與規格 commit 的內容不符
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("與規格 commit 的內容不符", proc.stdout)

    def test_ACT_S18_2_missing_commit(self):
        fx = make(self)
        missing_sha = "0" * 40
        bad_approval = fx.approve("v1", [], file_name="approval-missing-commit.md", spec_commit=missing_sha)
        proc = fx.ac("--coverage-only", "--approval", bad_approval)
        # AC-ASSERT: ACT_S18_2 規格 commit 取不到時失敗並標找不到規格 commit
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("找不到規格 commit", proc.stdout)

    def test_ACT_S18_2_not_ancestor_coverage(self):
        fx, approval = self._setup_non_ancestor()
        proc = fx.ac("--coverage-only", "--approval", approval)
        # AC-ASSERT: ACT_S18_2 規格 commit 不是 HEAD 的祖先時 ID 對照失敗並標不是 HEAD 的祖先
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("不是 HEAD 的祖先", proc.stdout)

    def test_ACT_S18_2_not_ancestor_red(self):
        fx, approval = self._setup_non_ancestor()
        proc = fx.ac(
            "--red", "INV_S01_1", "--approval", approval,
            "--cmd", fx.cmd(tests=scenario_tests(MANIFEST[:1], "failure", "尚未實作")),
        )
        # AC-ASSERT: ACT_S18_2 規格 commit 不是 HEAD 的祖先時紅燈模式失敗並標不是 HEAD 的祖先
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("不是 HEAD 的祖先", proc.stdout)

    def test_ACT_S18_2_not_ancestor_run(self):
        fx, approval = self._setup_non_ancestor()
        red, _, _ = stage_with_red(fx)
        proc = run_full(fx, red, extra=["--approval", str(approval)])
        # AC-ASSERT: ACT_S18_2 規格 commit 不是 HEAD 的祖先時完整驗收失敗並標不是 HEAD 的祖先
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("不是 HEAD 的祖先", proc.stdout)

    def test_ACT_S18_2_not_ancestor_regression(self):
        fx, approval = self._setup_non_ancestor()
        proc = run_full(fx, regression=True, extra=["--approval", str(approval)])
        # AC-ASSERT: ACT_S18_2 規格 commit 不是 HEAD 的祖先時回歸執行失敗並標不是 HEAD 的祖先
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("不是 HEAD 的祖先", proc.stdout)

    def test_ACT_S18_2_not_ancestor_cases(self):
        fx, approval = self._setup_non_ancestor()
        red, _, _ = stage_with_red(fx)
        proc = run_full(fx, red, extra=["--cases", "INV_S01_1", "--approval", str(approval)])
        # AC-ASSERT: ACT_S18_2 規格 commit 不是 HEAD 的祖先時只驗指定案例失敗並標不是 HEAD 的祖先
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("不是 HEAD 的祖先", proc.stdout)

    def test_ACT_S18_3_rewritten_spec_table_and_missing_commit_regression(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_1 | 案例 |", "| INV_S01_1 | 擅自改寫 |")
        fx.commit("docs: 改寫規格")
        missing_sha = "f" * 40
        forged = fx.approve("v2", [], spec_commit=missing_sha)
        proc = run_full(fx, regression=True, extra=["--approval", str(forged)])
        # AC-ASSERT: ACT_S18_3 規格、指紋表與規格 commit 一起改寫為不存在 SHA 後回歸執行仍失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("找不到規格 commit", proc.stdout)

    def _setup_integration_divergence(self):
        fx = make(self)
        git(fx.root, "checkout", "-q", "-b", "stage", fx.init_sha)
        red, _, _ = stage_with_red(fx)
        git(fx.root, "checkout", "-q", "main")
        fx.rewrite_spec(
            "## 共同約定\n\n- fixture 共同約定",
            "## 索取清單\n\n- 整合分支新增修訂\n\n## 共同約定\n\n- fixture 共同約定",
        )
        v2_sha = fx.commit("docs: 整合分支新增規格修訂")
        v2 = fx.approve("v2", [])
        git(fx.root, "checkout", "-q", "stage")
        return fx, red, v2, v2_sha

    def test_ACT_S18_4_not_synced(self):
        fx, red, v2, _ = self._setup_integration_divergence()
        proc = run_full(fx, red, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S18_4 整合分支新增規格修訂而階段分支尚未同步時完整驗收失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("不是 HEAD 的祖先", proc.stdout)

    def test_ACT_S18_4_synced_by_merge(self):
        fx, red, v2, _ = self._setup_integration_divergence()
        git(fx.root, "merge", "-q", "--no-edit", "main")
        proc = run_full(fx, red, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S18_4 階段分支以 git merge 同步整合分支規格修訂後完整驗收成功
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")

    def test_ACT_S18_4_cherry_pick(self):
        fx, red, v2, v2_sha = self._setup_integration_divergence()
        git(fx.root, "cherry-pick", v2_sha)
        proc = run_full(fx, red, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S18_4 以 cherry-pick 帶入規格內容時規格 commit 仍不是 HEAD 的祖先，完整驗收失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("不是 HEAD 的祖先", proc.stdout)

    def test_ACT_S18_5_stage_branch(self):
        fx = make(self)
        git(fx.root, "checkout", "-q", "-b", "stage", fx.init_sha)
        red, _, _ = stage_with_red(fx)
        proc = run_full(fx, red)
        # AC-ASSERT: ACT_S18_5 由含規格 commit 的 base 分出的階段分支通過祖先與規格檔檢查
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")

    def test_ACT_S18_5_after_squash(self):
        fx = make(self)
        red, _, stage_head = stage_with_red(fx)
        fx.squash_into_integration(stage_head, stage_head)
        proc = run_full(fx, red)
        # AC-ASSERT: ACT_S18_5 模擬 squash 之後的整合分支通過祖先與規格檔檢查
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")

    def test_ACT_S18_5_after_no_ff_merge(self):
        fx = make(self)
        git(fx.root, "checkout", "-q", "-b", "stage", fx.init_sha)
        red, _, _ = stage_with_red(fx)
        git(fx.root, "checkout", "-q", "main")
        git(fx.root, "merge", "-q", "--no-ff", "--no-edit", "stage")
        proc = run_full(fx, red)
        # AC-ASSERT: ACT_S18_5 以 --no-ff 合併回主線之後通過祖先與規格檔檢查
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")

    def test_ACT_S18_5_spec_in_subdirectory(self):
        fx = make(self, spec_rel="docs/sub/acceptance-spec.md")
        red, _, _ = stage_with_red(fx)
        proc = run_full(fx, red)
        # AC-ASSERT: ACT_S18_5 規格檔位於子目錄時以相對路徑呼叫通過祖先與規格檔檢查
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        self.assertTrue(lines_with(proc.stdout, "規格", "docs/sub/acceptance-spec.md"), proc.stdout)

    def test_ACT_S18_6_replay_red(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_1 | 案例 |", "| INV_S01_1 | 案例 v2 |")
        fx.commit("docs: 規格 v2")
        v2 = fx.approve("v2", [])
        git(fx.root, "checkout", "-q", "-b", "replay-before-v2", fx.init_sha)
        fx.write("replay-note.txt", "早於規格 commit 的回放\n")
        fx.commit("test: 早於規格 commit 的回放 commit")
        proc = fx.ac(
            "--red", "INV_S01_1", "--approval", v2,
            "--cmd", fx.cmd(tests=scenario_tests(MANIFEST[:1], "failure", "尚未實作")),
        )
        # AC-ASSERT: ACT_S18_6 在早於規格 commit 的 commit 上另建回放 commit 執行 --red 時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("不是 HEAD 的祖先", proc.stdout)

    def test_ACT_S18_6_replay_run(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_1 | 案例 |", "| INV_S01_1 | 案例 v2 |")
        fx.commit("docs: 規格 v2")
        v2 = fx.approve("v2", [])
        fx.approval_path = v2
        red, _, _ = stage_with_red(fx)
        git(fx.root, "checkout", "-q", "-b", "replay-before-v2", fx.init_sha)
        fx.write("replay-note.txt", "早於規格 commit 的回放\n")
        fx.commit("test: 早於規格 commit 的回放 commit")
        proc = run_full(fx, red, extra=["--approval", str(v2)])
        # AC-ASSERT: ACT_S18_6 在早於規格 commit 的 commit 上另建回放 commit 執行完整驗收時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("不是 HEAD 的祖先", proc.stdout)

    def test_ACT_S18_7_bootstrap_replay_at_historical_commit(self):
        fx = make(self)
        hist_sha = mark_red_commit(fx)
        implement(fx)
        replay_dir = fx.tmp / "replay-checkout"
        git(fx.tmp, "clone", "-q", str(fx.root), str(replay_dir))
        git(replay_dir, "checkout", "-q", hist_sha)
        replay_red = fx.tmp / "replay-red.md"
        red_cmd = fx.cmd(tests=scenario_tests(MANIFEST, "failure", "尚未實作"))
        proc_red = run_cli(
            self, AC_TRACE,
            [
                "--red", "INV_S01_1", "INV_S01_2",
                "--spec", fx.spec_rel,
                "--approval", str(fx.approval_path),
                "--manifest", "manifest.md",
                "--tests", "tests",
                "--cmd", red_cmd,
                "--report", str(replay_red),
            ],
            cwd=replay_dir,
        )
        # AC-ASSERT: ACT_S18_7 在另一目錄檢出晚於規格 commit 的歷史 commit 以外部腳本執行 --red 成功
        self.assertEqual(proc_red.returncode, 0, output_of(proc_red))
        self.assertEqual(result_of(proc_red), "結論：通過")
        ev = evidence_block(proc_red.stdout)
        self.assertEqual(ev["run_type"], "事後回放")
        self.assertEqual(ev["head"], hist_sha)
        proc_run = run_full(fx, replay_red)
        # AC-ASSERT: ACT_S18_7 啟動回放產生的紅燈報告被之後的完整驗收採用
        self.assertEqual(proc_run.returncode, 0, output_of(proc_run))
        self.assertEqual(result_of(proc_run), "結論：通過")
        self.assertIn(str(replay_red), proc_run.stdout)


class SpecFileTests(unittest.TestCase):
    def _assert_spec_file_rejected(self, proc, spec_arg, marker, echo_path, report_path=None):
        out = output_of(proc)
        self.assertEqual(proc.returncode, 1, out)
        self.assertEqual(result_of(proc), "結論：不通過", out)
        self.assertTrue(lines_with(proc.stdout, "非正式證據", spec_arg, marker), out)
        self.assertFalse(echo_path.exists(), "規格檔檢查不符時不應執行測試指令")
        self.assertNotIn("ac-trace-evidence", proc.stdout)
        self.assertNotIn("## 證據區塊", proc.stdout)
        if report_path is not None:
            self.assertFalse(report_path.exists(), "規格檔檢查不符時不應建立報告檔")
            self.assertFalse(report_path.parent.exists(), "規格檔檢查不符時不應建立報告上層目錄")

    def _dirty_spec(self, fx):
        fx.rewrite_spec("| INV_S01_1 | 案例 |", "| INV_S01_1 | 未 commit 的修改 |")

    def test_ACT_S19_1_red(self):
        fx = make(self)
        self._dirty_spec(fx)
        echo = fx.tmp / "echo-s19-1-red.jsonl"
        report_path = fx.tmp / "nonexistent-red" / "sub" / "report.md"
        proc = fx.ac(
            "--red", "INV_S01_1",
            "--cmd", fx.cmd(tests=scenario_tests(MANIFEST[:1], "failure", "尚未實作"), echo_env=str(echo)),
            "--report", str(report_path),
        )
        # AC-ASSERT: ACT_S19_1 規格檔有未 commit 修改時 --red 結束碼 1、標非正式證據與與 HEAD 不同、不執行指令、不附證據區塊、不建報告路徑
        self._assert_spec_file_rejected(proc, fx.spec_rel, "與 HEAD 不同", echo, report_path)
        self.assertFalse(report_path.parent.parent.exists())

    def test_ACT_S19_1_run(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        self._dirty_spec(fx)
        echo = fx.tmp / "echo-s19-1-run.jsonl"
        report_path = fx.tmp / "nonexistent-run" / "sub" / "report.md"
        proc = run_full(
            fx, red, extra=["--report", str(report_path)],
            echo_env=str(echo),
        )
        # AC-ASSERT: ACT_S19_1 規格檔有未 commit 修改時 --run 結束碼 1、標非正式證據與與 HEAD 不同、不執行指令、不附證據區塊、不建報告路徑
        self._assert_spec_file_rejected(proc, fx.spec_rel, "與 HEAD 不同", echo, report_path)
        self.assertFalse(report_path.parent.parent.exists())

    def test_ACT_S19_1_regression(self):
        fx = make(self)
        self._dirty_spec(fx)
        echo = fx.tmp / "echo-s19-1-reg.jsonl"
        report_path = fx.tmp / "nonexistent-reg" / "sub" / "report.md"
        proc = run_full(
            fx, regression=True, extra=["--report", str(report_path)],
            echo_env=str(echo),
        )
        # AC-ASSERT: ACT_S19_1 規格檔有未 commit 修改時回歸執行結束碼 1、標非正式證據與與 HEAD 不同、不執行指令、不附證據區塊、不建報告路徑
        self._assert_spec_file_rejected(proc, fx.spec_rel, "與 HEAD 不同", echo, report_path)
        self.assertFalse(report_path.parent.parent.exists())

    def test_ACT_S19_1_cases(self):
        fx = make(self)
        red, _, _ = stage_with_red(fx)
        self._dirty_spec(fx)
        echo = fx.tmp / "echo-s19-1-cases.jsonl"
        report_path = fx.tmp / "nonexistent-cases" / "sub" / "report.md"
        proc = run_full(
            fx, red, extra=["--cases", "INV_S01_1", "--report", str(report_path)],
            echo_env=str(echo),
        )
        # AC-ASSERT: ACT_S19_1 規格檔有未 commit 修改時只驗指定案例結束碼 1、標非正式證據與與 HEAD 不同、不執行指令、不附證據區塊、不建報告路徑
        self._assert_spec_file_rejected(proc, fx.spec_rel, "與 HEAD 不同", echo, report_path)
        self.assertFalse(report_path.parent.parent.exists())

    def test_ACT_S19_1_whitespace_only_change(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_1 | 案例 | 預期結果 |", "| INV_S01_1 |  案例  | 預期結果 |")
        echo = fx.tmp / "echo-s19-1-ws.jsonl"
        report_path = fx.tmp / "nonexistent-ws" / "sub" / "report.md"
        proc = run_full(
            fx, regression=True, extra=["--report", str(report_path)],
            echo_env=str(echo),
        )
        # AC-ASSERT: ACT_S19_1 規格檔只有不改指紋的欄位空白未 commit 修改時仍結束碼 1、標非正式證據與與 HEAD 不同、不執行指令
        self._assert_spec_file_rejected(proc, fx.spec_rel, "與 HEAD 不同", echo, report_path)
        self.assertFalse(report_path.parent.parent.exists())

    def test_ACT_S19_1_existing_report_untouched(self):
        fx = make(self)
        self._dirty_spec(fx)
        echo = fx.tmp / "echo-s19-1-existing.jsonl"
        existing = fx.tmp / "existing-report.md"
        existing.write_text("# 既有的有效報告\n內容不可被覆寫\n", encoding="utf-8")
        before_sha = hashlib.sha256(existing.read_bytes()).hexdigest()
        proc = run_full(
            fx, regression=True, extra=["--report", str(existing)],
            echo_env=str(echo),
        )
        # AC-ASSERT: ACT_S19_1 規格檔有未 commit 修改且 --report 指向已存在檔案時內容保持不變
        self._assert_spec_file_rejected(proc, fx.spec_rel, "與 HEAD 不同", echo)
        self.assertEqual(hashlib.sha256(existing.read_bytes()).hexdigest(), before_sha)

    def test_ACT_S19_2_spec_in_other_worktree_uncommitted(self):
        fx = make(self)
        wt = fx.tmp / "wt-dirty"
        git(fx.root, "worktree", "add", "-q", "-b", "wt-dirty-branch", str(wt), fx.head())
        wt_spec = wt / fx.spec_rel
        text = wt_spec.read_bytes().decode("utf-8")
        wt_spec.write_bytes(text.replace("| INV_S01_1 | 案例 |", "| INV_S01_1 | 另一 worktree 未提交修改 |", 1).encode("utf-8"))
        echo = fx.tmp / "echo-s19-2.jsonl"
        report_path = fx.tmp / "nonexistent-wt" / "sub" / "report.md"
        proc = fx.ac(
            "--run", "--regression",
            "--spec", str(wt_spec),
            "--cmd", fx.cmd(tests=scenario_tests(MANIFEST), echo_env=str(echo)),
            "--report", str(report_path),
        )
        # AC-ASSERT: ACT_S19_2 規格檔位於另一個 worktree 且該處有未 commit 修改時結束碼 1、標非正式證據與與 HEAD 不同、不執行指令、不建報告
        self._assert_spec_file_rejected(proc, str(wt_spec), "與 HEAD 不同", echo, report_path)
        self.assertFalse(report_path.parent.parent.exists())

    def test_ACT_S19_3_untracked(self):
        fx = make(self)
        untracked_rel = "untracked-spec.md"
        (fx.root / untracked_rel).write_bytes(fx.spec_path.read_bytes())
        echo = fx.tmp / "echo-s19-3-untracked.jsonl"
        report_path = fx.tmp / "nonexistent-untracked" / "sub" / "report.md"
        proc = fx.ac(
            "--run", "--regression",
            "--spec", untracked_rel,
            "--cmd", fx.cmd(tests=scenario_tests(MANIFEST), echo_env=str(echo)),
            "--report", str(report_path),
        )
        # AC-ASSERT: ACT_S19_3 規格檔未被追蹤時結束碼 1、標非正式證據與未追蹤、不執行指令、不建報告
        self._assert_spec_file_rejected(proc, untracked_rel, "未追蹤", echo, report_path)
        self.assertFalse(report_path.parent.parent.exists())

    def test_ACT_S19_3_ignored(self):
        fx = make(self)
        ignored_rel = "ignored-spec.md"
        fx.write(".gitignore", ignored_rel + "\n")
        fx.commit("chore: 設定 gitignore")
        (fx.root / ignored_rel).write_bytes(fx.spec_path.read_bytes())
        self.assertEqual(git(fx.root, "check-ignore", "-q", ignored_rel, check=False).returncode, 0)
        echo = fx.tmp / "echo-s19-3-ignored.jsonl"
        report_path = fx.tmp / "nonexistent-ignored" / "sub" / "report.md"
        proc = fx.ac(
            "--run", "--regression",
            "--spec", ignored_rel,
            "--cmd", fx.cmd(tests=scenario_tests(MANIFEST), echo_env=str(echo)),
            "--report", str(report_path),
        )
        # AC-ASSERT: ACT_S19_3 被 git 忽略的未追蹤規格檔即使內容與核准相同仍結束碼 1、標非正式證據與未追蹤、不執行指令
        self._assert_spec_file_rejected(proc, ignored_rel, "未追蹤", echo, report_path)
        self.assertFalse(report_path.parent.parent.exists())

    def test_ACT_S19_4_object_missing(self):
        fx = make(self)
        blob_sha = hash_object(fx.spec_path)
        fx.remove_loose_object(blob_sha)
        echo = fx.tmp / "echo-s19-4-missing.jsonl"
        report_path = fx.tmp / "nonexistent-obj" / "sub" / "report.md"
        proc = fx.ac(
            "--red", "INV_S01_1",
            "--cmd", fx.cmd(tests=scenario_tests(MANIFEST[:1], "failure", "尚未實作"), echo_env=str(echo)),
            "--report", str(report_path),
        )
        # AC-ASSERT: ACT_S19_4 規格雜湊沒有對應物件時結束碼 1、標非正式證據與沒有對應的物件、不執行指令、不附證據區塊
        self._assert_spec_file_rejected(proc, fx.spec_rel, "沒有對應的物件", echo, report_path)
        self.assertFalse(report_path.parent.parent.exists())

    def test_ACT_S19_4_object_missing_only(self):
        # 1. 規格 commit A（LF），以它核准 v1
        fx = make(self)
        commit_a = fx.init_sha
        # 2. 規格整份改成 CRLF，commit B
        fx.write_spec_bytes(fx.spec_path.read_bytes().replace(b"\n", b"\r\n"))
        fx.commit("docs: 規格改為 CRLF 作為 commit B")
        # 3. 對照組：刪除物件之前執行 --run --regression 必須成功
        echo_ok = fx.tmp / "echo-s19-4-only-ok.jsonl"
        proc_ok = run_full(fx, regression=True, echo_env=str(echo_ok))
        self.assertEqual(proc_ok.returncode, 0, output_of(proc_ok))
        self.assertEqual(result_of(proc_ok), "結論：通過")
        # 4. 刪除 B 的規格 blob 的 loose object
        b_blob = hash_object(fx.spec_path)
        fx.remove_loose_object(b_blob)
        # 5. 前提自我檢查（直接呼叫 git）
        ls_res = git(fx.root, "ls-files", "--error-unmatch", "--", fx.spec_rel, check=False)
        if ls_res.returncode != 0:
            self.fail("fixture 前提不成立：ls-files 失敗（%d）：%s" % (ls_res.returncode, ls_res.stderr))
        diff_res = git(fx.root, "diff", "--quiet", "HEAD", "--", fx.spec_rel, check=False)
        if diff_res.returncode != 0:
            self.fail("fixture 前提不成立：diff --quiet HEAD 失敗（%d）：%s" % (diff_res.returncode, diff_res.stderr))
        cat_a = git(fx.root, "cat-file", "-e", "%s:%s" % (commit_a, fx.spec_rel), check=False)
        if cat_a.returncode != 0:
            self.fail("fixture 前提不成立：A 的規格 blob 應存在（%d）：%s" % (cat_a.returncode, cat_a.stderr))
        cat_b = git(fx.root, "cat-file", "-e", b_blob, check=False)
        if cat_b.returncode == 0:
            self.fail("fixture 前提不成立：B 的規格 blob 應已不存在：%s" % b_blob)
        # 6. 再執行同一個 --run --regression
        echo_bad = fx.tmp / "echo-s19-4-only-bad.jsonl"
        report_path = fx.tmp / "nonexistent-obj-only" / "sub" / "report.md"
        proc = run_full(
            fx, regression=True, extra=["--report", str(report_path)],
            echo_env=str(echo_bad),
        )
        # AC-ASSERT: ACT_S19_4 其他檢查全部成立唯獨規格雜湊沒有對應物件時結束碼 1、標非正式證據與沒有對應的物件且為唯一不符項目、不執行指令
        self._assert_spec_file_rejected(proc, fx.spec_rel, "沒有對應的物件", echo_bad, report_path)
        self.assertFalse(report_path.parent.parent.exists())
        forbidden = (
            "未追蹤",
            "與 HEAD 不同",
            "與規格 commit 的內容不符",
            "找不到規格 commit",
            "不是 HEAD 的祖先",
            "核准後被修改",
        )
        for token in forbidden:
            self.assertNotIn(token, proc.stdout, "不應出現其他不符項目：%s" % token)

    def test_ACT_S19_5_spec_in_other_worktree_committed_clean(self):
        fx = make(self)
        wt = fx.tmp / "wt-clean"
        git(fx.root, "worktree", "add", "-q", "-b", "wt-clean-branch", str(wt), fx.head())
        self.assertEqual(git(wt, "status", "--porcelain").stdout.strip(), "")
        wt_spec = wt / fx.spec_rel
        proc = fx.ac(
            "--run", "--regression",
            "--spec", str(wt_spec),
            "--cmd", fx.cmd(tests=scenario_tests(MANIFEST)),
        )
        # AC-ASSERT: ACT_S19_5 規格檔位於另一個 worktree 且已提交無修改時不因此失敗
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")


if __name__ == "__main__":
    unittest.main()
