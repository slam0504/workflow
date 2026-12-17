#!/usr/bin/env python3
"""BDD regression tests for M4.5 host-subtask finalize-candidate loop and install copy cache scope."""

from __future__ import annotations

import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

from _sbx_helpers import REPO_ROOT, clean_subprocess_env, run_bash

INSTALL_SH = REPO_ROOT / "install.sh"
INVOKE_PLANNER = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-planner.sh"
)
INVOKE_AUDITOR = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-auditor.sh"
)

BASE_PATH = "/usr/bin:/bin"


def _write_text(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")


def _init_git_workdir(workdir: Path) -> None:
    workdir.mkdir(parents=True, exist_ok=True)
    for args in (
        ["git", "init", "-q"],
        ["git", "config", "user.name", "Test User"],
        ["git", "config", "user.email", "test@example.com"],
        ["git", "config", "commit.gpgsign", "false"],
    ):
        proc = subprocess.run(
            args,
            cwd=str(workdir),
            env=clean_subprocess_env(),
            capture_output=True,
            text=True,
            encoding="utf-8",
            check=False,
        )
        if proc.returncode != 0:
            raise AssertionError(f"{' '.join(args)} failed: {proc.stderr}")
    _write_text(workdir / "README.md", "# Fake Workdir\n")
    for args in (
        ["git", "add", "README.md"],
        ["git", "commit", "-q", "-m", "init"],
    ):
        proc = subprocess.run(
            args,
            cwd=str(workdir),
            env=clean_subprocess_env(),
            capture_output=True,
            text=True,
            encoding="utf-8",
            check=False,
        )
        if proc.returncode != 0:
            raise AssertionError(f"{' '.join(args)} failed: {proc.stderr}")


def _write_roles_conf(path: Path, isolation: str = "host-subtask") -> None:
    _write_text(
        path,
        "\n".join(
            [
                "version=1",
                f"repo_root={REPO_ROOT}",
                "agents=claude",
                "role.host=claude",
                "role.planner=claude",
                "role.auditor=claude",
                "skills=teamwork-workflow",
                f"isolation={isolation}",
            ]
        )
        + "\n",
    )


def _write_valid_request(path: Path) -> None:
    _write_text(
        path,
        (
            "# Request\n\n"
            "## 目標\n\n驗證 host-subtask 候選檔收尾與發布閉環。\n\n"
            "## 非目標\n\n不涵蓋外部部署。\n\n"
            "## 邊界條件與限制\n\n相容 macOS bash 3.2。\n\n"
            "## 可驗證驗收標準\n\n- AC-1: 候選檔經過正規化與驗證後才能發布。\n"
        ),
    )


def _write_valid_milestones(path: Path) -> None:
    _write_text(
        path,
        (
            "# Milestones: 驗證規劃\n\n"
            "## 規劃總覽\n\n單一里程碑規劃。\n\n"
            "## 介面契約與共用規範\n\n遵守候選檔驗證規範。\n\n"
            "## 里程碑清單\n\n"
            "### M1: Demo\n"
            "- **目標**：建立最小範例\n"
            "- **前置依賴**：無\n"
            "- **子任務**：\n"
            "  - 完成驗證腳本\n"
            "- **允許修改檔案**：scripts/demo.sh\n"
            "- **禁止修改檔案**：tests/\n"
            "- **建議 Builder Tier**：`fast`\n"
            "- **自動化驗收指令**：`true`\n"
            "- **對應驗收標準**：AC-1\n\n"
            "## 平行工作軌與風險控管\n\n單軌執行。\n"
        ),
    )


class SandboxSubtaskCompatP5HostSubtaskTests(unittest.TestCase):
    """M4.5 regression tests for host-subtask candidate finalization and install copy cache."""

    def test_planner_host_subtask_retains_candidate_and_finalizes_h1_rejected_and_clarification(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            home = tmp / "home"
            home.mkdir()
            workdir = tmp / "workdir"
            _init_git_workdir(workdir)

            req = workdir / "request.md"
            _write_valid_request(req)
            cfg = tmp / "roles.conf"
            _write_roles_conf(cfg, isolation="host-subtask")

            out_dir = tmp / "out"
            out_dir.mkdir()
            out_plan = out_dir / "milestones.md"
            _write_text(out_plan, "PRIOR_VALID_MILESTONES\n")

            host_env = {"HOME": str(home), "PATH": BASE_PATH}
            p_host = run_bash(
                [
                    str(INVOKE_PLANNER),
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req),
                    "--output",
                    str(out_plan),
                    "--config",
                    str(cfg),
                ],
                env_overrides=host_env,
            )
            self.assertEqual(p_host.returncode, 5, p_host.stderr)
            self.assertEqual(
                out_plan.read_text(encoding="utf-8"),
                "PRIOR_VALID_MILESTONES\n",
            )
            candidates = list(out_dir.glob("milestones.md.pending.*"))
            self.assertEqual(
                len(candidates),
                1,
                f"expected exactly 1 pending candidate, got {candidates}\nstderr:\n{p_host.stderr}",
            )
            self.assertIn("--finalize-candidate", p_host.stderr)
            self.assertIn("check-artifacts.sh milestones", p_host.stderr)

            cand = candidates[0]

            # Scenario A: pure H1 shift failing validation preserves raw .rejected & prior output
            raw_h1_invalid = (
                "# 規劃總覽\n\n"
                "整體單軌規劃。\n\n"
                "# 介面契約與共用規範\n\n"
                "無。\n\n"
                "# 里程碑清單\n\n"
                "## M1: Demo\n"
                "- **前置依賴**：無\n"
                "- **允許修改檔案**：scripts/demo.sh\n"
                "- **禁止修改檔案**：tests/\n"
                "- **建議 Builder Tier**：`fast`\n"
                "- **自動化驗收指令**：`true`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "# 平行工作軌與風險控管\n\n"
                "無平行衝突。\n"
            )
            _write_text(cand, raw_h1_invalid)
            p_fail_h1 = run_bash(
                [
                    str(INVOKE_PLANNER),
                    "--finalize-candidate",
                    str(cand),
                    "--output",
                    str(out_plan),
                ],
                env_overrides=host_env,
            )
            rejected = Path(f"{out_plan}.rejected")
            self.assertEqual(p_fail_h1.returncode, 1, p_fail_h1.stderr)
            self.assertTrue(rejected.is_file(), f"missing rejected file: {rejected}")
            self.assertEqual(rejected.read_text(encoding="utf-8"), raw_h1_invalid)
            self.assertEqual(
                out_plan.read_text(encoding="utf-8"),
                "PRIOR_VALID_MILESTONES\n",
            )

            # Scenario B: valid pure H1 shift auto-normalizes H1->H2 and preserves fenced # comment
            raw_h1_valid = (
                "# 規劃總覽\n\n"
                "整體單軌規劃。\n\n"
                "# 介面契約與共用規範\n\n"
                "```bash\n"
                "# comment\n"
                "echo ok\n"
                "```\n\n"
                "# 里程碑清單\n\n"
                "## M1: Demo\n"
                "- **目標**：建立示範功能\n"
                "- **前置依賴**：無\n"
                "- **子任務**：\n"
                "  - 撰寫腳本與驗證邏輯\n"
                "- **允許修改檔案**：scripts/demo.sh\n"
                "- **禁止修改檔案**：tests/\n"
                "- **建議 Builder Tier**：`fast`\n"
                "- **自動化驗收指令**：`true`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "# 平行工作軌與風險控管\n\n"
                "無平行衝突。\n"
            )
            cand_ok = out_dir / "milestones.md.pending.ok"
            _write_text(cand_ok, raw_h1_valid)
            p_ok_h1 = run_bash(
                [
                    str(INVOKE_PLANNER),
                    "--finalize-candidate",
                    str(cand_ok),
                    "--output",
                    str(out_plan),
                ],
                env_overrides=host_env,
            )
            self.assertEqual(p_ok_h1.returncode, 0, p_ok_h1.stderr)
            self.assertFalse(
                cand_ok.exists(),
                f"expected finalized candidate to be moved/cleaned: {cand_ok}",
            )
            norm_text = out_plan.read_text(encoding="utf-8")
            for heading in (
                "## 規劃總覽",
                "## 介面契約與共用規範",
                "## 里程碑清單",
                "### M1: Demo",
                "## 平行工作軌與風險控管",
            ):
                self.assertIn(heading, norm_text)
            self.assertIn("# comment", norm_text)
            self.assertNotIn("## comment", norm_text)

            # Scenario C: Need-Clarification: yes invalid (exit 1 + .rejected) & valid (exit 6)
            _write_text(out_plan, "PRIOR_VALID_MILESTONES\n")
            nc_invalid = (
                "Need-Clarification: yes\n\n"
                "## 缺漏項\n\n"
                "- 缺少驗收標準細節。\n"
            )
            cand_nc_bad = out_dir / "milestones.md.pending.ncbad"
            _write_text(cand_nc_bad, nc_invalid)
            p_nc_bad = run_bash(
                [
                    str(INVOKE_PLANNER),
                    "--finalize-candidate",
                    str(cand_nc_bad),
                    "--output",
                    str(out_plan),
                ],
                env_overrides=host_env,
            )
            self.assertEqual(p_nc_bad.returncode, 1, p_nc_bad.stderr)
            self.assertTrue(rejected.is_file(), f"missing rejected file: {rejected}")
            self.assertEqual(rejected.read_text(encoding="utf-8"), nc_invalid)
            self.assertEqual(
                out_plan.read_text(encoding="utf-8"),
                "PRIOR_VALID_MILESTONES\n",
            )

            nc_valid = (
                "Need-Clarification: yes\n\n"
                "## 缺漏項\n\n"
                "- 缺少驗收標準細節。\n\n"
                "## 建議問題\n\n"
                "1. 請問允許修改的檔案範圍為何？\n"
            )
            cand_nc_ok = out_dir / "milestones.md.pending.ncok"
            _write_text(cand_nc_ok, nc_valid)
            p_nc_ok = run_bash(
                [
                    str(INVOKE_PLANNER),
                    "--finalize-candidate",
                    str(cand_nc_ok),
                    "--output",
                    str(out_plan),
                ],
                env_overrides=host_env,
            )
            self.assertEqual(p_nc_ok.returncode, 6, p_nc_ok.stderr)
            self.assertEqual(out_plan.read_text(encoding="utf-8"), nc_valid)
            self.assertFalse(
                cand_nc_ok.exists(),
                f"expected finalized candidate to be moved/cleaned: {cand_nc_ok}",
            )

    def test_auditor_host_subtask_finalize_candidate_preserves_rejected_and_publishes_valid(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            home = tmp / "home"
            home.mkdir()
            workdir = tmp / "workdir"
            _init_git_workdir(workdir)

            req = workdir / "request.md"
            ms = workdir / "milestones.md"
            _write_valid_request(req)
            _write_valid_milestones(ms)

            cfg = tmp / "roles.conf"
            _write_roles_conf(cfg, isolation="host-subtask")

            out_dir = tmp / "out"
            out_dir.mkdir()
            out_audit = out_dir / "audit.md"
            _write_text(out_audit, "PRIOR_VALID_AUDIT\n")

            host_env = {"HOME": str(home), "PATH": BASE_PATH}
            p_host = run_bash(
                [
                    str(INVOKE_AUDITOR),
                    "--mode",
                    "final",
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req),
                    "--milestones",
                    str(ms),
                    "--output",
                    str(out_audit),
                    "--config",
                    str(cfg),
                ],
                env_overrides=host_env,
            )
            self.assertEqual(p_host.returncode, 5, p_host.stderr)
            self.assertEqual(
                out_audit.read_text(encoding="utf-8"),
                "PRIOR_VALID_AUDIT\n",
            )
            candidates = list(out_dir.glob("audit.md.pending.*"))
            self.assertEqual(
                len(candidates),
                1,
                f"expected exactly 1 pending candidate, got {candidates}\nstderr:\n{p_host.stderr}",
            )
            self.assertIn("--finalize-candidate", p_host.stderr)
            self.assertIn("check-artifacts.sh audit", p_host.stderr)

            cand = candidates[0]
            bad_audit = (
                "# Audit Report\n\n"
                "1. 審查範圍與依據\n\n"
                "審查 request.md 與 milestones.md。\n\n"
                "2. 驗收標準逐項核對\n\n"
                "- AC-1 已檢查（request.md:1）。\n\n"
                "3. 問題清單\n\n"
                "- [阻塞] 缺少結構化證據\n\n"
                "4. 未驗證項目與原因\n\n"
                "無。\n\n"
                "審計結論：需修正\n"
            )
            _write_text(cand, bad_audit)
            p_fail = run_bash(
                [
                    str(INVOKE_AUDITOR),
                    "--finalize-candidate",
                    str(cand),
                    "--output",
                    str(out_audit),
                ],
                env_overrides=host_env,
            )
            rejected = Path(f"{out_audit}.rejected")
            self.assertEqual(p_fail.returncode, 1, p_fail.stderr)
            self.assertTrue(rejected.is_file(), f"missing rejected file: {rejected}")
            self.assertEqual(rejected.read_text(encoding="utf-8"), bad_audit)
            self.assertEqual(
                out_audit.read_text(encoding="utf-8"),
                "PRIOR_VALID_AUDIT\n",
            )

            valid_audit = (
                "# Audit Report\n\n"
                "1. 審查範圍與依據\n\n"
                "依據 request.md 與 milestones.md 進行審計。\n\n"
                "2. 驗收標準逐項核對\n\n"
                "- AC-1 核對通過（request.md:1）。\n\n"
                "3. 問題清單\n\n"
                "無。\n\n"
                "4. 未驗證項目與原因\n\n"
                "無。\n\n"
                "審計結論：通過\n"
            )
            cand_ok = out_dir / "audit.md.pending.ok"
            _write_text(cand_ok, valid_audit)
            p_ok = run_bash(
                [
                    str(INVOKE_AUDITOR),
                    "--finalize-candidate",
                    str(cand_ok),
                    "--output",
                    str(out_audit),
                ],
                env_overrides=host_env,
            )
            self.assertEqual(p_ok.returncode, 0, p_ok.stderr)
            self.assertEqual(out_audit.read_text(encoding="utf-8"), valid_audit)
            self.assertIn("Audit report verified:", p_ok.stdout)
            self.assertFalse(
                cand_ok.exists(),
                f"expected finalized candidate to be moved/cleaned: {cand_ok}",
            )

    def test_install_project_copy_does_not_delete_preexisting_unrelated_pycache_and_help_lists_finalize(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            iso_home = tmp / "isolated_home"
            iso_home.mkdir()
            proj = tmp / "proj"
            proj.mkdir()

            custom_pyc = (
                proj / ".workflow" / "custom-tool" / "__pycache__" / "keep.cpython-39.pyc"
            )
            custom_pyc.parent.mkdir(parents=True, exist_ok=True)
            custom_pyc.write_bytes(b"KEEP")

            p_inst = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--project-dir",
                    str(proj),
                    "--copy",
                    "--agents",
                    "claude",
                ],
                env_overrides={"HOME": str(iso_home)},
            )
            self.assertEqual(p_inst.returncode, 0, p_inst.stderr)
            self.assertTrue(
                custom_pyc.is_file(),
                f"preexisting unrelated pycache file was deleted: {custom_pyc}",
            )
            self.assertEqual(custom_pyc.read_bytes(), b"KEEP")

            wf_dir = proj / ".workflow"
            builtin_bdd = wf_dir / "bdd-acceptance"
            self.assertTrue(
                builtin_bdd.is_dir(),
                f"missing copied built-in directory: {builtin_bdd}",
            )
            for rel_dir in (
                "lib",
                "agents.d",
                "locales",
                "teamwork-workflow",
                "git-branch-workflow",
                "bdd-acceptance",
            ):
                target_dir = wf_dir / rel_dir
                if not target_dir.exists():
                    continue
                self.assertEqual(
                    list(target_dir.rglob("__pycache__")),
                    [],
                    f"unexpected __pycache__ in copied {target_dir}",
                )
                self.assertEqual(
                    list(target_dir.rglob("*.pyc")),
                    [],
                    f"unexpected .pyc in copied {target_dir}",
                )

            for lang in ("en", "zh-TW"):
                for cli in (INVOKE_PLANNER, INVOKE_AUDITOR):
                    p_help = run_bash(
                        [str(cli), "--help"],
                        env_overrides={"HOME": str(iso_home), "WORKFLOW_LANG": lang},
                    )
                    self.assertEqual(
                        p_help.returncode,
                        0,
                        f"{cli.name} --help ({lang}) failed: {p_help.stderr}",
                    )
                    self.assertIn(
                        "--finalize-candidate",
                        p_help.stdout,
                        f"{cli.name} --help ({lang}) missing --finalize-candidate",
                    )


class SandboxSubtaskCompatP5PublishFailureTests(unittest.TestCase):
    """M4.5 regression tests ensuring publish failures exit non-zero and preserve candidates."""

    def test_finalize_candidate_publish_failure_on_readonly_output_dir_preserves_raw_candidates(
        self,
    ) -> None:
        if os.geteuid() == 0:
            self.skipTest("cannot verify read-only directory permission errors as root")

        h1_content = (
            "# 規劃總覽\n\n"
            "整體單軌規劃。\n\n"
            "# 介面契約與共用規範\n\n"
            "無。\n\n"
            "# 里程碑清單\n\n"
            "## M1: Demo\n"
            "- **目標**：建立示範功能\n"
            "- **前置依賴**：無\n"
            "- **子任務**：\n"
            "  - 撰寫腳本與驗證邏輯\n"
            "- **允許修改檔案**：scripts/demo.sh\n"
            "- **禁止修改檔案**：tests/\n"
            "- **建議 Builder Tier**：`fast`\n"
            "- **自動化驗收指令**：`true`\n"
            "- **對應驗收標準**：AC-1\n\n"
            "# 平行工作軌與風險控管\n\n"
            "無平行衝突。\n"
        )
        audit_content = (
            "# Audit Report\n\n"
            "1. 審查範圍與依據\n\n"
            "依據 request.md 與 milestones.md 進行審計。\n\n"
            "2. 驗收標準逐項核對\n\n"
            "- AC-1 核對通過（request.md:1）。\n\n"
            "3. 問題清單\n\n"
            "無。\n\n"
            "4. 未驗證項目與原因\n\n"
            "無。\n\n"
            "審計結論：通過\n"
        )

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            cand_dir = tmp / "cand"
            cand_dir.mkdir()
            ro_dir = tmp / "ro_out"
            ro_dir.mkdir()

            h1_plan = cand_dir / "h1_plan.md"
            _write_text(h1_plan, h1_content)
            valid_audit = cand_dir / "valid_audit.md"
            _write_text(valid_audit, audit_content)

            os.chmod(ro_dir, 0o555)
            try:
                p_plan = run_bash(
                    [
                        str(INVOKE_PLANNER),
                        "--finalize-candidate",
                        str(h1_plan),
                        "--output",
                        str(ro_dir / "milestones.md"),
                    ],
                    env_overrides={"PATH": BASE_PATH},
                )
                self.assertEqual(p_plan.returncode, 1, p_plan.stderr)
                self.assertIn(
                    "Error: failed to create temporary normalization file in",
                    p_plan.stderr,
                )
                self.assertNotIn("Milestones plan generated and verified:", p_plan.stdout)
                self.assertTrue(h1_plan.is_file(), f"missing planner candidate: {h1_plan}")
                self.assertEqual(h1_plan.read_text(encoding="utf-8"), h1_content)

                p_audit = run_bash(
                    [
                        str(INVOKE_AUDITOR),
                        "--finalize-candidate",
                        str(valid_audit),
                        "--output",
                        str(ro_dir / "audit.md"),
                    ],
                    env_overrides={"PATH": BASE_PATH},
                )
                self.assertEqual(p_audit.returncode, 1, p_audit.stderr)
                self.assertIn("OK: audit artifact valid", p_audit.stdout)
                self.assertIn(
                    "Error: failed to publish audit report to:",
                    p_audit.stderr,
                )
                self.assertNotIn("Audit report verified:", p_audit.stdout)
                self.assertTrue(
                    valid_audit.is_file(), f"missing auditor candidate: {valid_audit}"
                )
                self.assertEqual(valid_audit.read_text(encoding="utf-8"), audit_content)
            finally:
                os.chmod(ro_dir, 0o755)

    def test_finalize_candidate_publish_failure_on_immutable_target_preserves_candidate_and_prior_output(
        self,
    ) -> None:
        if not (hasattr(os, "chflags") and hasattr(stat, "UF_IMMUTABLE")):
            self.skipTest("UF_IMMUTABLE is not supported on this platform")

        h1_content = (
            "# 規劃總覽\n\n"
            "整體單軌規劃。\n\n"
            "# 介面契約與共用規範\n\n"
            "無。\n\n"
            "# 里程碑清單\n\n"
            "## M1: Demo\n"
            "- **目標**：建立示範功能\n"
            "- **前置依賴**：無\n"
            "- **子任務**：\n"
            "  - 撰寫腳本與驗證邏輯\n"
            "- **允許修改檔案**：scripts/demo.sh\n"
            "- **禁止修改檔案**：tests/\n"
            "- **建議 Builder Tier**：`fast`\n"
            "- **自動化驗收指令**：`true`\n"
            "- **對應驗收標準**：AC-1\n\n"
            "# 平行工作軌與風險控管\n\n"
            "無平行衝突。\n"
        )

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            cand_dir = tmp / "cand"
            cand_dir.mkdir()
            lock_dir = tmp / "lock_out"
            lock_dir.mkdir()

            h1_plan = cand_dir / "h1_plan.md"
            _write_text(h1_plan, h1_content)
            locked_out = lock_dir / "milestones.md"
            _write_text(locked_out, "PRIOR_LOCKED_PLAN\n")

            os.chflags(locked_out, stat.UF_IMMUTABLE)
            try:
                p_plan = run_bash(
                    [
                        str(INVOKE_PLANNER),
                        "--finalize-candidate",
                        str(h1_plan),
                        "--output",
                        str(locked_out),
                    ],
                    env_overrides={"PATH": BASE_PATH},
                )
                self.assertEqual(p_plan.returncode, 1, p_plan.stderr)
                self.assertIn("OK: milestones artifact valid", p_plan.stdout)
                self.assertIn(
                    "Error: failed to publish normalized milestones output to:",
                    p_plan.stderr,
                )
                self.assertNotIn("Milestones plan generated and verified:", p_plan.stdout)
                self.assertEqual(list(lock_dir.glob("milestones.md.norm.*")), [])
                self.assertEqual(
                    locked_out.read_text(encoding="utf-8"),
                    "PRIOR_LOCKED_PLAN\n",
                )
                self.assertTrue(h1_plan.is_file(), f"missing planner candidate: {h1_plan}")
                self.assertEqual(h1_plan.read_text(encoding="utf-8"), h1_content)
            finally:
                os.chflags(locked_out, 0)


if __name__ == "__main__":
    unittest.main()
