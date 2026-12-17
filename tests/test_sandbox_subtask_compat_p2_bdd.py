#!/usr/bin/env python3
"""BDD acceptance tests for sandbox-subtask-compat Phase 2 (SBX_S02_4)."""

from __future__ import annotations

import os
import re
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

from _sbx_helpers import REPO_ROOT, record_data_source, run_bash

INSTALL_SH = REPO_ROOT / "install.sh"
UNINSTALL_SH = REPO_ROOT / "uninstall.sh"
SKILL_NAMES = ("teamwork-workflow", "bdd-acceptance", "git-branch-workflow")


def _write_text(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")


class SandboxSubtaskCompatP2BddTests(unittest.TestCase):
    """BDD acceptance tests for SBX_S02_4 (p2)."""

    def _test_id(self) -> str:
        return (
            "test_sandbox_subtask_compat_p2_bdd.SandboxSubtaskCompatP2BddTests::"
            f"{self._testMethodName}"
        )

    def test_SBX_S02_4_uninstall_project_dir_safe_preview_execute_and_no_recursive_delete(
        self,
    ) -> None:
        record_data_source(
            "SBX_S02_4",
            self._test_id(),
            "fake",
            "isolated HOME and temporary project dirs testing uninstall.sh --project-dir preview, execute, --copy protection, --purge-config, and symlink rejection",
        )

        # 1. Static safety & bilingual --help
        uninstall_text = UNINSTALL_SH.read_text(encoding="utf-8")
        # AC-ASSERT: SBX_S02_4 uninstall.sh 不得含遞迴 rm 與 << 且雙語 --help 應顯示 --project-dir
        self.assertIsNone(
            re.search(r"\brm\s+-[A-Za-z]*[rR]|\brm\s+--recursive", uninstall_text),
            "uninstall.sh must not contain recursive rm",
        )
        self.assertNotIn("<<", uninstall_text, "uninstall.sh must not contain <<")

        for lang in ("en", "zh-TW"):
            p_help = run_bash(
                [str(UNINSTALL_SH), "--help"],
                env_overrides={"WORKFLOW_LANG": lang},
            )
            self.assertEqual(p_help.returncode, 0, f"{lang} --help failed: {p_help.stderr}")
            self.assertIn(
                "--project-dir",
                p_help.stdout,
                f"{lang} --help missing --project-dir: {p_help.stdout}",
            )

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            iso_home = tmp / "isolated_home"
            iso_home.mkdir()
            home_env = {"HOME": str(iso_home)}

            # 2. Non---copy project-level install & uninstall
            proj_link = tmp / "proj_link"
            proj_link.mkdir()
            p_inst_link = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--project-dir",
                    str(proj_link),
                    "--agents",
                    "claude",
                ],
                env_overrides=home_env,
            )
            self.assertEqual(p_inst_link.returncode, 0, p_inst_link.stderr)
            self.assertEqual(list(iso_home.iterdir()), [])

            link_skills_dir = proj_link / ".claude" / "skills"
            link_cfg = proj_link / ".workflow" / "roles.conf"
            for name in SKILL_NAMES:
                self.assertTrue((link_skills_dir / name).is_symlink())
            self.assertTrue(link_cfg.is_file() and not link_cfg.is_symlink())

            # Preview without --yes
            p_link_preview = run_bash(
                [str(UNINSTALL_SH), "--project-dir", str(proj_link)],
                env_overrides=home_env,
            )
            # AC-ASSERT: SBX_S02_4 未帶 --yes 預覽應 exit 0、輸出含 [DRY-RUN]、保留連結與 roles.conf 且不污染 HOME
            self.assertEqual(p_link_preview.returncode, 0, p_link_preview.stderr)
            self.assertIn("[DRY-RUN]", p_link_preview.stdout)
            for name in SKILL_NAMES:
                self.assertTrue((link_skills_dir / name).is_symlink())
            self.assertTrue(link_cfg.is_file())
            self.assertEqual(list(iso_home.iterdir()), [])

            # Execute --yes without --purge-config
            p_link_yes = run_bash(
                [str(UNINSTALL_SH), "--project-dir", str(proj_link), "--yes"],
                env_overrides=home_env,
            )
            # AC-ASSERT: SBX_S02_4 帶 --yes（未帶 --purge-config）應僅移除三個 skill symlink 並保留 .workflow/roles.conf
            self.assertEqual(p_link_yes.returncode, 0, p_link_yes.stderr)
            for name in SKILL_NAMES:
                link_path = link_skills_dir / name
                self.assertFalse(link_path.exists() or link_path.is_symlink())
            self.assertTrue(link_cfg.is_file())

            # Execute --yes --purge-config and verify idempotent re-run
            p_link_purge = run_bash(
                [
                    str(UNINSTALL_SH),
                    "--project-dir",
                    str(proj_link),
                    "--yes",
                    "--purge-config",
                ],
                env_overrides=home_env,
            )
            # AC-ASSERT: SBX_S02_4 帶 --yes --purge-config 應移除正則 roles.conf 且重複執行冪等 exit 0
            self.assertEqual(p_link_purge.returncode, 0, p_link_purge.stderr)
            self.assertFalse(link_cfg.exists() or link_cfg.is_symlink())

            p_link_idem = run_bash(
                [
                    str(UNINSTALL_SH),
                    "--project-dir",
                    str(proj_link),
                    "--yes",
                    "--purge-config",
                ],
                env_overrides=home_env,
            )
            self.assertEqual(p_link_idem.returncode, 0, p_link_idem.stderr)

            # 3. --copy self-contained install & mixed protection
            proj_copy = tmp / "proj_copy"
            proj_copy.mkdir()
            p_inst_copy = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--project-dir",
                    str(proj_copy),
                    "--copy",
                    "--agents",
                    "claude",
                ],
                env_overrides=home_env,
            )
            self.assertEqual(p_inst_copy.returncode, 0, p_inst_copy.stderr)

            copy_skills_dir = proj_copy / ".claude" / "skills"
            copy_tw = copy_skills_dir / "teamwork-workflow"
            self.assertTrue(copy_tw.is_symlink())
            self.assertEqual(
                os.readlink(copy_tw),
                "../../.workflow/teamwork-workflow/skill",
            )

            # Replace bdd-acceptance with real directory containing keep.txt
            copy_bdd = copy_skills_dir / "bdd-acceptance"
            copy_bdd.unlink()
            copy_bdd_keep = copy_bdd / "keep.txt"
            _write_text(copy_bdd_keep, "keep-real-dir\n")

            # Replace git-branch-workflow with foreign symlink pointing to ext_target/ext.txt
            ext_target = tmp / "ext_target"
            ext_file = ext_target / "ext.txt"
            _write_text(ext_file, "external-target-intact\n")
            copy_gbw = copy_skills_dir / "git-branch-workflow"
            copy_gbw.unlink()
            os.symlink(ext_target, copy_gbw)

            # Add third-party real directory custom-skill/SKILL.md
            custom_skill_md = copy_skills_dir / "custom-skill" / "SKILL.md"
            _write_text(custom_skill_md, "# Custom Skill\n")

            copy_wf_dir = proj_copy / ".workflow"
            copy_cfg = copy_wf_dir / "roles.conf"
            copy_dispatch = copy_wf_dir / "lib" / "wf-dispatch.sh"
            copy_tw_skill_md = copy_wf_dir / "teamwork-workflow" / "skill" / "SKILL.md"
            self.assertTrue(copy_cfg.is_file())
            self.assertTrue(copy_dispatch.is_file())
            self.assertTrue(copy_tw_skill_md.is_file())

            # Preview without --yes
            p_copy_preview = run_bash(
                [str(UNINSTALL_SH), "--project-dir", str(proj_copy)],
                env_overrides=home_env,
            )
            self.assertEqual(p_copy_preview.returncode, 0, p_copy_preview.stderr)
            self.assertIn("[DRY-RUN]", p_copy_preview.stdout)
            self.assertTrue(copy_tw.is_symlink())
            self.assertEqual(copy_bdd_keep.read_text(encoding="utf-8"), "keep-real-dir\n")
            self.assertTrue(copy_gbw.is_symlink())
            self.assertEqual(ext_file.read_text(encoding="utf-8"), "external-target-intact\n")
            self.assertEqual(custom_skill_md.read_text(encoding="utf-8"), "# Custom Skill\n")
            self.assertTrue(copy_cfg.is_file())

            # Execute --yes without --purge-config
            p_copy_yes = run_bash(
                [str(UNINSTALL_SH), "--project-dir", str(proj_copy), "--yes"],
                env_overrides=home_env,
            )
            # AC-ASSERT: SBX_S02_4 --copy 模式帶 --yes 僅移除經驗證相對 symlink，保留實體目錄、外部連結與 .workflow 複製檔
            self.assertEqual(p_copy_yes.returncode, 0, p_copy_yes.stderr)
            self.assertFalse(copy_tw.exists() or copy_tw.is_symlink())
            self.assertTrue(copy_bdd.is_dir() and not copy_bdd.is_symlink())
            self.assertEqual(copy_bdd_keep.read_text(encoding="utf-8"), "keep-real-dir\n")
            self.assertTrue(copy_gbw.is_symlink())
            self.assertEqual(copy_gbw.resolve(), ext_target.resolve())
            self.assertEqual(ext_file.read_text(encoding="utf-8"), "external-target-intact\n")
            self.assertEqual(custom_skill_md.read_text(encoding="utf-8"), "# Custom Skill\n")
            self.assertTrue(copy_wf_dir.is_dir() and not copy_wf_dir.is_symlink())
            self.assertTrue(copy_dispatch.is_file())
            self.assertTrue(copy_tw_skill_md.is_file())
            self.assertTrue(copy_cfg.is_file())

            # Execute --yes --purge-config: removes roles.conf but keeps .workflow/ and copied files
            p_copy_purge = run_bash(
                [
                    str(UNINSTALL_SH),
                    "--project-dir",
                    str(proj_copy),
                    "--yes",
                    "--purge-config",
                ],
                env_overrides=home_env,
            )
            # AC-ASSERT: SBX_S02_4 --copy 模式帶 --yes --purge-config 僅移除 roles.conf 且保留 .workflow 目錄與複製的 skill/lib 檔案
            self.assertEqual(p_copy_purge.returncode, 0, p_copy_purge.stderr)
            self.assertFalse(copy_cfg.exists() or copy_cfg.is_symlink())
            self.assertTrue(copy_wf_dir.is_dir() and not copy_wf_dir.is_symlink())
            self.assertTrue(copy_dispatch.is_file())
            self.assertTrue(copy_tw_skill_md.is_file())

            # 4. Invalid flags & dangerous symlink rejections
            other_home = tmp / "other_home"
            other_home.mkdir()
            p_mix = run_bash(
                [
                    str(UNINSTALL_SH),
                    "--project-dir",
                    str(proj_link),
                    "--home",
                    str(other_home),
                ],
                env_overrides=home_env,
            )
            # AC-ASSERT: SBX_S02_4 --project-dir 與 --home 混用及 symlink roles.conf/父目錄應回傳非 0 並保護外部檔案
            self.assertNotEqual(p_mix.returncode, 0)

            # Symlink roles.conf -> ext_cfg
            proj_sym_cfg = tmp / "proj_sym_cfg"
            proj_sym_cfg.mkdir()
            self.assertEqual(
                run_bash(
                    [
                        str(INSTALL_SH),
                        "--non-interactive",
                        "--project-dir",
                        str(proj_sym_cfg),
                        "--agents",
                        "claude",
                    ],
                    env_overrides=home_env,
                ).returncode,
                0,
            )
            ext_cfg = tmp / "ext_roles.conf"
            cfg_target = proj_sym_cfg / ".workflow" / "roles.conf"
            shutil.move(str(cfg_target), str(ext_cfg))
            os.symlink(ext_cfg, cfg_target)
            ext_cfg_text = ext_cfg.read_text(encoding="utf-8")

            p_sym_cfg = run_bash(
                [
                    str(UNINSTALL_SH),
                    "--project-dir",
                    str(proj_sym_cfg),
                    "--yes",
                    "--purge-config",
                ],
                env_overrides=home_env,
            )
            self.assertNotEqual(p_sym_cfg.returncode, 0)
            self.assertTrue(ext_cfg.is_file())
            self.assertEqual(ext_cfg.read_text(encoding="utf-8"), ext_cfg_text)

            # Symlink .claude/skills -> ext_skills
            proj_sym_parent = tmp / "proj_sym_parent"
            proj_sym_parent.mkdir()
            self.assertEqual(
                run_bash(
                    [
                        str(INSTALL_SH),
                        "--non-interactive",
                        "--project-dir",
                        str(proj_sym_parent),
                        "--agents",
                        "claude",
                    ],
                    env_overrides=home_env,
                ).returncode,
                0,
            )
            ext_skills = tmp / "ext_skills"
            shutil.move(str(proj_sym_parent / ".claude" / "skills"), str(ext_skills))
            ext_skills_sentinel = ext_skills / "keep-external.txt"
            _write_text(ext_skills_sentinel, "do-not-touch\n")
            os.symlink(ext_skills, proj_sym_parent / ".claude" / "skills")

            p_sym_parent = run_bash(
                [
                    str(UNINSTALL_SH),
                    "--project-dir",
                    str(proj_sym_parent),
                    "--yes",
                    "--purge-config",
                ],
                env_overrides=home_env,
            )
            self.assertNotEqual(p_sym_parent.returncode, 0)
            self.assertEqual(ext_skills_sentinel.read_text(encoding="utf-8"), "do-not-touch\n")
            self.assertTrue((ext_skills / "teamwork-workflow").is_symlink())

            # Symlink .workflow -> ext_wf
            proj_sym_wf = tmp / "proj_sym_wf"
            proj_sym_wf.mkdir()
            self.assertEqual(
                run_bash(
                    [
                        str(INSTALL_SH),
                        "--non-interactive",
                        "--project-dir",
                        str(proj_sym_wf),
                        "--agents",
                        "claude",
                    ],
                    env_overrides=home_env,
                ).returncode,
                0,
            )
            ext_wf = tmp / "ext_wf"
            shutil.move(str(proj_sym_wf / ".workflow"), str(ext_wf))
            ext_wf_sentinel = ext_wf / "keep-wf.txt"
            _write_text(ext_wf_sentinel, "wf-intact\n")
            os.symlink(ext_wf, proj_sym_wf / ".workflow")

            p_sym_wf = run_bash(
                [
                    str(UNINSTALL_SH),
                    "--project-dir",
                    str(proj_sym_wf),
                    "--yes",
                    "--purge-config",
                ],
                env_overrides=home_env,
            )
            self.assertNotEqual(p_sym_wf.returncode, 0)
            self.assertTrue((ext_wf / "roles.conf").is_file())
            self.assertEqual(ext_wf_sentinel.read_text(encoding="utf-8"), "wf-intact\n")


class SandboxSubtaskCompatP2Regressions(unittest.TestCase):
    """Round 1 regression tests for --copy source symlink/boundary checks."""

    def test_r1_copy_source_symlink_escape_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            home = tmp / "home"
            home.mkdir()
            home_env = {"HOME": str(home)}

            ext_skill = tmp / "ext_skill"
            ext_skill_md = ext_skill / "SKILL.md"
            _write_text(ext_skill_md, "# External Skill\n")

            # Scenario A: .workflow/teamwork-workflow/skill -> ext_skill and
            # .claude/skills/teamwork-workflow -> ext_skill
            proj_a = tmp / "proj_a"
            proj_a.mkdir()
            p_inst_a = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--project-dir",
                    str(proj_a),
                    "--copy",
                    "--agents",
                    "claude",
                ],
                env_overrides=home_env,
            )
            self.assertEqual(p_inst_a.returncode, 0, p_inst_a.stderr)

            tw_skill_dir = proj_a / ".workflow" / "teamwork-workflow" / "skill"
            shutil.rmtree(tw_skill_dir)
            os.symlink(ext_skill, tw_skill_dir)

            claude_tw = proj_a / ".claude" / "skills" / "teamwork-workflow"
            claude_tw.unlink()
            os.symlink(ext_skill, claude_tw)

            p_a = run_bash(
                [
                    str(UNINSTALL_SH),
                    "--project-dir",
                    str(proj_a),
                    "--yes",
                    "--purge-config",
                ],
                env_overrides=home_env,
            )
            self.assertNotEqual(p_a.returncode, 0)
            self.assertIn("symlink", p_a.stderr.lower(), p_a.stderr)
            self.assertIn(
                str(proj_a.resolve() / ".workflow" / "teamwork-workflow" / "skill"),
                p_a.stderr,
                p_a.stderr,
            )
            self.assertTrue(claude_tw.is_symlink())
            self.assertEqual(claude_tw.resolve(), ext_skill.resolve())
            for other_skill in ("bdd-acceptance", "git-branch-workflow"):
                self.assertTrue((proj_a / ".claude" / "skills" / other_skill).is_symlink())
            self.assertTrue((proj_a / ".workflow" / "roles.conf").is_file())
            self.assertEqual(ext_skill_md.read_text(encoding="utf-8"), "# External Skill\n")

            # Scenario B: intermediate dir .workflow/teamwork-workflow -> ext_mid
            proj_b = tmp / "proj_b"
            proj_b.mkdir()
            p_inst_b = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--project-dir",
                    str(proj_b),
                    "--copy",
                    "--agents",
                    "claude",
                ],
                env_overrides=home_env,
            )
            self.assertEqual(p_inst_b.returncode, 0, p_inst_b.stderr)

            ext_mid = tmp / "ext_mid"
            ext_mid_skill_md = ext_mid / "skill" / "SKILL.md"
            _write_text(ext_mid_skill_md, "# External Mid Skill\n")

            tw_parent_dir = proj_b / ".workflow" / "teamwork-workflow"
            shutil.rmtree(tw_parent_dir)
            os.symlink(ext_mid, tw_parent_dir)

            p_b = run_bash(
                [
                    str(UNINSTALL_SH),
                    "--project-dir",
                    str(proj_b),
                    "--yes",
                ],
                env_overrides=home_env,
            )
            self.assertNotEqual(p_b.returncode, 0)
            self.assertIn("symlink", p_b.stderr.lower(), p_b.stderr)
            self.assertIn(
                str(proj_b.resolve() / ".workflow" / "teamwork-workflow"),
                p_b.stderr,
                p_b.stderr,
            )
            for skill_name in SKILL_NAMES:
                self.assertTrue((proj_b / ".claude" / "skills" / skill_name).is_symlink())
            self.assertTrue((proj_b / ".workflow" / "roles.conf").is_file())
            self.assertEqual(ext_mid_skill_md.read_text(encoding="utf-8"), "# External Mid Skill\n")


if __name__ == "__main__":
    unittest.main()
