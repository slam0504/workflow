#!/usr/bin/env python3
"""BDD acceptance tests for sandbox-subtask-compat Phase 1 (SBX_S01..S02 p1)."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

from _sbx_helpers import REPO_ROOT, clean_subprocess_env, record_data_source, run_bash

DISPATCH_SH = REPO_ROOT / "lib" / "wf-dispatch.sh"
INSTALL_SH = REPO_ROOT / "install.sh"
INVOKE_PLANNER = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-planner.sh"
INVOKE_AUDITOR = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-auditor.sh"
INVOKE_SWARM = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-swarm.sh"
INVOKE_REVIEWER = REPO_ROOT / "git-branch-workflow" / "skill" / "scripts" / "invoke-reviewer.sh"
TEST_RAG_CONFIG = REPO_ROOT / "tests" / "test-rag-config.sh"

CLEAN_NO_CLI_PATH = "/usr/bin:/bin"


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


def _write_roles_conf(path: Path, isolation: str | None = None) -> None:
    lines = [
        "version=1",
        f"repo_root={REPO_ROOT}",
        "agents=claude",
        "role.host=claude",
        "role.planner=claude",
        "role.auditor=claude",
        "skills=teamwork-workflow",
    ]
    if isolation is not None:
        lines.append(f"isolation={isolation}")
    _write_text(path, "\n".join(lines) + "\n")


def _write_valid_request(path: Path) -> None:
    _write_text(
        path,
        (
            "# Request\n\n"
            "## 目標\n\n驗證沙盒無 CLI 調度模式。\n\n"
            "## 非目標\n\n無。\n\n"
            "## 邊界條件與限制\n\n嚴格唯讀。\n\n"
            "## 可驗證驗收標準\n\n- AC-1: 可正確調度。\n"
        ),
    )


def _write_valid_milestones(path: Path) -> None:
    _write_text(
        path,
        (
            "# Milestones\n\n"
            "## 規劃總覽\n\n單一里程碑。\n\n"
            "## 介面契約與共用規範\n\n無。\n\n"
            "## 里程碑清單\n\n"
            "### M1: Demo\n"
            "- **目標**：示範\n"
            "- **前置依賴**：無\n"
            "- **子任務**：\n"
            "  - 完成驗證\n"
            "- **允許修改檔案**：src/demo.py\n"
            "- **禁止修改檔案**：tests/\n"
            "- **建議 Builder Tier**：`fast`\n"
            "- **自動化驗收指令**：`true`\n"
            "- **對應驗收標準**：AC-1\n\n"
            "## 平行工作軌與風險控管\n\n單軌。\n"
        ),
    )


def _write_mock_claude(mock_bin: Path) -> None:
    mock_bin.mkdir(parents=True, exist_ok=True)
    claude_path = mock_bin / "claude"
    _write_text(
        claude_path,
        (
            "#!/bin/sh\n"
            "cat >/dev/null\n"
            "printf '1. 審查範圍與依據\\n\\n無異常。\\n\\n'\n"
            "printf '2. 驗收標準逐項核對\\n\\n- AC-1 通過（README.md:1）。\\n\\n'\n"
            "printf '3. 問題清單\\n\\n無。\\n\\n'\n"
            "printf '4. 未驗證項目與原因\\n\\n無。\\n\\n'\n"
            "printf '審計結論：通過\\n'\n"
        ),
    )
    claude_path.chmod(0o755)


class SandboxSubtaskCompatP1BddTests(unittest.TestCase):
    """BDD acceptance tests for SBX_S01 and SBX_S02 (p1)."""

    def _test_id(self) -> str:
        return (
            "test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::"
            f"{self._testMethodName}"
        )

    def test_SBX_S01_1_isolation_host_subtask_and_precedence(self) -> None:
        record_data_source(
            "SBX_S01_1",
            self._test_id(),
            "fake",
            "temporary git workdir, roles.conf, and PATH without claude CLI calling wf-dispatch.sh and invoke-planner.sh",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            home = tmp / "home"
            home.mkdir()
            workdir = tmp / "workdir"
            _init_git_workdir(workdir)
            req = tmp / "request.md"
            prompt = tmp / "prompt.md"
            _write_valid_request(req)
            _write_text(prompt, "Test prompt\n")

            cfg_base = tmp / "roles-base.conf"
            cfg_host = tmp / "roles-host.conf"
            cfg_ext = tmp / "roles-ext.conf"
            _write_roles_conf(cfg_base)
            _write_roles_conf(cfg_host, isolation="host-subtask")
            _write_roles_conf(cfg_ext, isolation="external-cli")

            base_env = {"HOME": str(home), "PATH": CLEAN_NO_CLI_PATH}

            # 1) CLI --isolation host-subtask
            out_dry = tmp / "dry1.md"
            p_dry_cli = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(out_dry),
                    "--config",
                    str(cfg_base),
                    "--isolation",
                    "host-subtask",
                    "--dry-run",
                ],
                env_overrides=base_env,
            )
            # AC-ASSERT: SBX_S01_1 --isolation host-subtask 應使 wf-dispatch.sh --dry-run 輸出 [DRY-RUN] isolation: host-subtask
            self.assertEqual(p_dry_cli.returncode, 0, p_dry_cli.stderr)
            self.assertIn("[DRY-RUN] isolation: host-subtask", p_dry_cli.stdout)

            out_p1 = tmp / "out-cli" / "milestones.md"
            p_plan_cli = run_bash(
                [
                    str(INVOKE_PLANNER),
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req),
                    "--output",
                    str(out_p1),
                    "--config",
                    str(cfg_base),
                    "--isolation",
                    "host-subtask",
                ],
                env_overrides=base_env,
            )
            # AC-ASSERT: SBX_S01_1 在無 claude CLI 的 PATH 下 host-subtask 應回傳 exit 5（非 3）並保留暫存 prompt 檔
            self.assertEqual(p_plan_cli.returncode, 5, p_plan_cli.stderr)
            self.assertTrue(
                list(out_p1.parent.glob(f".{out_p1.name}.prompt.*")),
                f"expected retained prompt file in {out_p1.parent}",
            )

            # 2) Env WORKFLOW_ISOLATION=host-subtask
            env_iso = {**base_env, "WORKFLOW_ISOLATION": "host-subtask"}
            p_dry_env = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(out_dry),
                    "--config",
                    str(cfg_base),
                    "--dry-run",
                ],
                env_overrides=env_iso,
            )
            self.assertEqual(p_dry_env.returncode, 0, p_dry_env.stderr)
            self.assertIn("[DRY-RUN] isolation: host-subtask", p_dry_env.stdout)

            out_p2 = tmp / "out-env" / "milestones.md"
            p_plan_env = run_bash(
                [
                    str(INVOKE_PLANNER),
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req),
                    "--output",
                    str(out_p2),
                    "--config",
                    str(cfg_base),
                ],
                env_overrides=env_iso,
            )
            self.assertEqual(p_plan_env.returncode, 5, p_plan_env.stderr)
            self.assertTrue(list(out_p2.parent.glob(f".{out_p2.name}.prompt.*")))

            # 3) roles.conf isolation=host-subtask
            p_dry_cfg = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(out_dry),
                    "--config",
                    str(cfg_host),
                    "--dry-run",
                ],
                env_overrides=base_env,
            )
            self.assertEqual(p_dry_cfg.returncode, 0, p_dry_cfg.stderr)
            self.assertIn("[DRY-RUN] isolation: host-subtask", p_dry_cfg.stdout)

            out_p3 = tmp / "out-cfg" / "milestones.md"
            p_plan_cfg = run_bash(
                [
                    str(INVOKE_PLANNER),
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req),
                    "--output",
                    str(out_p3),
                    "--config",
                    str(cfg_host),
                ],
                env_overrides=base_env,
            )
            self.assertEqual(p_plan_cfg.returncode, 5, p_plan_cfg.stderr)
            self.assertTrue(list(out_p3.parent.glob(f".{out_p3.name}.prompt.*")))

            # 4) Precedence: CLI > WORKFLOW_ISOLATION > roles.conf
            env_ext = {**base_env, "WORKFLOW_ISOLATION": "external-cli"}
            p_prec_cli = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(out_dry),
                    "--config",
                    str(cfg_ext),
                    "--isolation",
                    "host-subtask",
                    "--dry-run",
                ],
                env_overrides=env_ext,
            )
            # AC-ASSERT: SBX_S01_1 優先序 --isolation > WORKFLOW_ISOLATION > roles.conf
            self.assertEqual(p_prec_cli.returncode, 0, p_prec_cli.stderr)
            self.assertIn("[DRY-RUN] isolation: host-subtask", p_prec_cli.stdout)

            out_p4 = tmp / "out-prec-cli" / "milestones.md"
            p_prec_cli_run = run_bash(
                [
                    str(INVOKE_PLANNER),
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req),
                    "--output",
                    str(out_p4),
                    "--config",
                    str(cfg_ext),
                    "--isolation",
                    "host-subtask",
                ],
                env_overrides=env_ext,
            )
            self.assertEqual(p_prec_cli_run.returncode, 5, p_prec_cli_run.stderr)

            p_prec_env = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(out_dry),
                    "--config",
                    str(cfg_host),
                    "--dry-run",
                ],
                env_overrides=env_ext,
            )
            self.assertEqual(p_prec_env.returncode, 0, p_prec_env.stderr)
            self.assertIn("[DRY-RUN] isolation: external-cli", p_prec_env.stdout)

    def test_SBX_S01_2_isolation_auto_fallback_and_default_exit3_compat(self) -> None:
        record_data_source(
            "SBX_S01_2",
            self._test_id(),
            "fake",
            "mock claude CLI vs /usr/bin:/bin PATH testing isolation=auto fallback and default/external-cli exit 3 compat",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            home = tmp / "home"
            home.mkdir()
            workdir = tmp / "workdir"
            workdir.mkdir()
            req = tmp / "request.md"
            ms = tmp / "milestones.md"
            prompt = tmp / "prompt.md"
            _write_valid_request(req)
            _write_valid_milestones(ms)
            _write_text(prompt, "Test prompt\n")

            cfg_base = tmp / "roles-base.conf"
            cfg_auto = tmp / "roles-auto.conf"
            cfg_ext = tmp / "roles-ext.conf"
            _write_roles_conf(cfg_base)
            _write_roles_conf(cfg_auto, isolation="auto")
            _write_roles_conf(cfg_ext, isolation="external-cli")

            mock_bin = tmp / "mock_bin"
            _write_mock_claude(mock_bin)
            with_cli_env = {"HOME": str(home), "PATH": f"{mock_bin}:{CLEAN_NO_CLI_PATH}"}
            no_cli_env = {"HOME": str(home), "PATH": CLEAN_NO_CLI_PATH}

            out_ok = tmp / "audit-ok.md"
            p_auto_ok = run_bash(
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
                    str(out_ok),
                    "--config",
                    str(cfg_auto),
                ],
                env_overrides=with_cli_env,
            )
            # AC-ASSERT: SBX_S01_2 isolation=auto 且 PATH 含 mock claude CLI 時應走 external-cli 並回傳 exit 0
            self.assertEqual(p_auto_ok.returncode, 0, p_auto_ok.stderr)
            self.assertTrue(out_ok.is_file())

            out_fallback = tmp / "audit-fallback.md"
            p_auto_fb = run_bash(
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
                    str(out_fallback),
                    "--config",
                    str(cfg_base),
                    "--isolation",
                    "auto",
                ],
                env_overrides=no_cli_env,
            )
            # AC-ASSERT: SBX_S01_2 isolation=auto 且 PATH 無 claude CLI 時應自動降級 host-subtask 並回傳 exit 5
            self.assertEqual(p_auto_fb.returncode, 5, p_auto_fb.stderr)

            # Default (unset isolation) and explicit external-cli preserve exit 3 without CLI
            for label, cfg in (("unset", cfg_base), ("external-cli", cfg_ext)):
                p_disp = run_bash(
                    [
                        str(DISPATCH_SH),
                        "--role",
                        "auditor",
                        "--workdir",
                        str(workdir),
                        "--prompt-file",
                        str(prompt),
                        "--output",
                        str(tmp / f"disp-{label}.md"),
                        "--config",
                        str(cfg),
                    ],
                    env_overrides=no_cli_env,
                )
                # AC-ASSERT: SBX_S01_2 未設 isolation 或設 external-cli 且 PATH 無 claude CLI 時應維持回傳 exit 3
                self.assertEqual(
                    p_disp.returncode,
                    3,
                    f"wf-dispatch {label} expected exit 3, got {p_disp.returncode}: {p_disp.stderr}",
                )

                p_aud = run_bash(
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
                        str(tmp / f"aud-{label}.md"),
                        "--config",
                        str(cfg),
                    ],
                    env_overrides=no_cli_env,
                )
                self.assertEqual(
                    p_aud.returncode,
                    3,
                    f"invoke-auditor {label} expected exit 3, got {p_aud.returncode}: {p_aud.stderr}",
                )

    def test_SBX_S01_3_invalid_isolation_rejected_and_five_clis_bilingual_help(self) -> None:
        record_data_source(
            "SBX_S01_3",
            self._test_id(),
            "fake",
            "subprocess tests for invalid isolation values, bilingual --help, and --isolation --dry-run across 5 CLIs",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            home = tmp / "home"
            home.mkdir()
            workdir = tmp / "workdir"
            workdir.mkdir()
            prompt = tmp / "prompt.md"
            req = tmp / "request.md"
            ms = tmp / "milestones.md"
            tasks = tmp / "tasks.json"
            _write_text(prompt, "Test prompt\n")
            _write_valid_request(req)
            _write_valid_milestones(ms)
            _write_text(
                tasks,
                json.dumps({"tasks": [{"id": "t1", "goal": "check repo", "scope": "lib/"}]}),
            )

            cfg_base = tmp / "roles-base.conf"
            cfg_invalid = tmp / "roles-invalid.conf"
            _write_roles_conf(cfg_base)
            _write_roles_conf(cfg_invalid, isolation="invalid")
            base_env = {"HOME": str(home), "PATH": CLEAN_NO_CLI_PATH}

            p_bad_cli = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(tmp / "out.md"),
                    "--config",
                    str(cfg_base),
                    "--isolation",
                    "yolo",
                    "--dry-run",
                ],
                env_overrides=base_env,
            )
            # AC-ASSERT: SBX_S01_3 非法 isolation 值（CLI / 環境變數 / roles.conf）應遭攔截並回傳非 0
            self.assertNotEqual(p_bad_cli.returncode, 0)
            self.assertIn("isolation", p_bad_cli.stderr.lower())
            self.assertNotIn("unknown option", p_bad_cli.stderr.lower())

            p_bad_env = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(tmp / "out.md"),
                    "--config",
                    str(cfg_base),
                    "--dry-run",
                ],
                env_overrides={**base_env, "WORKFLOW_ISOLATION": "invalid"},
            )
            self.assertNotEqual(p_bad_env.returncode, 0)
            self.assertIn("isolation", p_bad_env.stderr.lower())

            p_bad_cfg = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(tmp / "out.md"),
                    "--config",
                    str(cfg_invalid),
                    "--dry-run",
                ],
                env_overrides=base_env,
            )
            self.assertNotEqual(p_bad_cfg.returncode, 0)
            self.assertIn("isolation", p_bad_cfg.stderr.lower())

            five_clis = (
                DISPATCH_SH,
                INVOKE_PLANNER,
                INVOKE_AUDITOR,
                INVOKE_SWARM,
                INVOKE_REVIEWER,
            )
            for lang in ("en", "zh-TW"):
                for cli in five_clis:
                    p_help = run_bash(
                        [str(cli), "--help"],
                        env_overrides={**base_env, "WORKFLOW_LANG": lang},
                    )
                    # AC-ASSERT: SBX_S01_3 五支調度 CLI 於 en 與 zh-TW 的 --help 皆回傳 exit 0 且包含 --isolation
                    self.assertEqual(
                        p_help.returncode,
                        0,
                        f"{cli.name} --help ({lang}) failed: {p_help.stderr}",
                    )
                    self.assertIn(
                        "--isolation",
                        p_help.stdout,
                        f"{cli.name} --help ({lang}) missing --isolation",
                    )

            sha1 = "a" * 40
            sha2 = "b" * 40
            dry_cases = (
                (
                    "invoke-planner",
                    [
                        str(INVOKE_PLANNER),
                        "--workdir",
                        str(workdir),
                        "--request",
                        str(req),
                        "--output",
                        str(tmp / "plan-dry.md"),
                        "--config",
                        str(cfg_base),
                        "--isolation",
                        "host-subtask",
                        "--dry-run",
                    ],
                ),
                (
                    "invoke-auditor",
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
                        str(tmp / "audit-dry.md"),
                        "--config",
                        str(cfg_base),
                        "--isolation",
                        "host-subtask",
                        "--dry-run",
                    ],
                ),
                (
                    "invoke-swarm",
                    [
                        str(INVOKE_SWARM),
                        "--workdir",
                        str(workdir),
                        "--tasks",
                        str(tasks),
                        "--output-dir",
                        str(tmp / "swarm-dry"),
                        "--config",
                        str(cfg_base),
                        "--isolation",
                        "host-subtask",
                        "--dry-run",
                    ],
                ),
                (
                    "invoke-reviewer",
                    [
                        str(INVOKE_REVIEWER),
                        "--workdir",
                        str(workdir),
                        "--base-sha",
                        sha1,
                        "--review-sha",
                        sha2,
                        "--topic",
                        "demo",
                        "--phase",
                        "p1",
                        "--round",
                        "1",
                        "--output",
                        str(tmp / "review-dry.md"),
                        "--config",
                        str(cfg_base),
                        "--isolation",
                        "host-subtask",
                        "--dry-run",
                    ],
                ),
            )
            for label, cmd in dry_cases:
                proc = run_bash(cmd, env_overrides=base_env)
                # AC-ASSERT: SBX_S01_3 四支 invoke-*.sh 傳入 --isolation host-subtask --dry-run 皆回傳 exit 0 且輸出含 host-subtask
                self.assertEqual(proc.returncode, 0, f"{label} failed: {proc.stderr}")
                self.assertIn("host-subtask", proc.stdout, f"{label} missing host-subtask")

    def test_SBX_S02_1_install_project_dir_copy_self_contained_autodiscovery_and_idempotent(
        self,
    ) -> None:
        record_data_source(
            "SBX_S02_1",
            self._test_id(),
            "fake",
            "isolated HOME and temp project dir running install.sh --project-dir --copy and copied invoke-planner.sh",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            iso_home = tmp / "isolated_home"
            iso_home.mkdir()
            proj = tmp / "proj"
            proj.mkdir()

            install_cmd = [
                str(INSTALL_SH),
                "--non-interactive",
                "--project-dir",
                str(proj),
                "--copy",
                "--agents",
                "claude",
            ]
            p1 = run_bash(install_cmd, env_overrides={"HOME": str(iso_home)})
            p2 = run_bash(install_cmd, env_overrides={"HOME": str(iso_home)})
            # AC-ASSERT: SBX_S02_1 install.sh --project-dir --copy 應回傳 exit 0 且重複執行冪等成功
            self.assertEqual(p1.returncode, 0, p1.stderr)
            self.assertEqual(p2.returncode, 0, p2.stderr)

            wf_dir = proj / ".workflow"
            for rel in (
                "lib/wf-dispatch.sh",
                "lib/workflow-common.sh",
                "agents.d/claude.sh",
                "locales/en.sh",
                "locales/zh-TW.sh",
                "teamwork-workflow/skill/scripts/invoke-planner.sh",
                "roles.conf",
            ):
                self.assertTrue((wf_dir / rel).is_file(), f"missing copied file: {wf_dir / rel}")

            roles_text = (wf_dir / "roles.conf").read_text(encoding="utf-8")
            # AC-ASSERT: SBX_S02_1 .workflow/roles.conf 預設應含 isolation=host-subtask 與 inline_budget=32768
            self.assertIn("isolation=host-subtask\n", roles_text)
            self.assertIn("inline_budget=32768\n", roles_text)

            skill_link = proj / ".claude" / "skills" / "teamwork-workflow"
            self.assertTrue(skill_link.is_symlink(), f"expected symlink at {skill_link}")
            self.assertEqual(
                os.readlink(skill_link),
                "../../.workflow/teamwork-workflow/skill",
            )

            proj_auto = tmp / "proj_auto"
            proj_auto.mkdir()
            p_auto = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--project-dir",
                    str(proj_auto),
                    "--copy",
                    "--agents",
                    "claude",
                    "--isolation",
                    "auto",
                ],
                env_overrides={"HOME": str(iso_home)},
            )
            self.assertEqual(p_auto.returncode, 0, p_auto.stderr)
            self.assertIn(
                "isolation=auto\n",
                (proj_auto / ".workflow" / "roles.conf").read_text(encoding="utf-8"),
            )

            req = proj / "request.md"
            out = proj / "milestones.md"
            _write_valid_request(req)
            copied_planner = skill_link / "scripts" / "invoke-planner.sh"
            p_run = run_bash(
                [
                    str(copied_planner),
                    "--workdir",
                    str(proj),
                    "--request",
                    str(req),
                    "--output",
                    str(out),
                ],
                cwd=proj,
                env_overrides={"HOME": str(iso_home), "PATH": CLEAN_NO_CLI_PATH},
            )
            # AC-ASSERT: SBX_S02_1 區內複本腳本免傳 --config/--agent 應自動探測 .workflow/roles.conf 並回傳 exit 5
            self.assertEqual(p_run.returncode, 5, p_run.stderr)

    def test_SBX_S02_2_install_project_dir_link_workdir_autodiscovery_and_home_isolation(
        self,
    ) -> None:
        record_data_source(
            "SBX_S02_2",
            self._test_id(),
            "fake",
            "temp proj2 with install.sh --project-dir (link mode), wf-dispatch.sh --dry-run autodiscovery vs WORKFLOW_HOME isolation, and test-rag-config.sh",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            empty_home = tmp / "empty_home"
            empty_home.mkdir()
            proj2 = tmp / "proj2"
            proj2.mkdir()

            p_inst = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--project-dir",
                    str(proj2),
                    "--agents",
                    "claude",
                ],
                env_overrides={"HOME": str(empty_home)},
            )
            self.assertEqual(p_inst.returncode, 0, p_inst.stderr)
            self.assertTrue((proj2 / ".workflow" / "roles.conf").is_file())
            skill_link = proj2 / ".claude" / "skills" / "teamwork-workflow"
            self.assertTrue(skill_link.is_symlink())
            self.assertEqual(
                skill_link.resolve(),
                (REPO_ROOT / "teamwork-workflow" / "skill").resolve(),
            )

            prompt = tmp / "prompt.md"
            out = tmp / "out.md"
            _write_text(prompt, "Test prompt\n")

            p_auto_disc = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(proj2),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(out),
                    "--dry-run",
                ],
                env_overrides={"HOME": str(empty_home)},
            )
            # AC-ASSERT: SBX_S02_2 未設 WORKFLOW_HOME/WORKFLOW_CONFIG/--config 時，wf-dispatch.sh 應自動探測 <workdir>/.workflow/roles.conf
            self.assertEqual(p_auto_disc.returncode, 0, p_auto_disc.stderr)
            self.assertIn("agent: claude", p_auto_disc.stdout)

            p_home_iso = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(proj2),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(out),
                    "--dry-run",
                ],
                env_overrides={"HOME": str(empty_home), "WORKFLOW_HOME": str(empty_home)},
            )
            # AC-ASSERT: SBX_S02_2 顯式設定 WORKFLOW_HOME 時不得誤讀 <workdir>/.workflow/roles.conf 而應回傳 exit 2
            self.assertEqual(p_home_iso.returncode, 2, p_home_iso.stderr)

            p_rag = run_bash([str(TEST_RAG_CONFIG)])
            # AC-ASSERT: SBX_S02_2 既有 test-rag-config.sh（14/13 參數設定相容性）須通過 exit 0
            self.assertEqual(p_rag.returncode, 0, f"{p_rag.stdout}\n{p_rag.stderr}")

    def test_SBX_S02_3_install_copy_without_project_dir_home_conflict_and_file_conflict_rejected(
        self,
    ) -> None:
        record_data_source(
            "SBX_S02_3",
            self._test_id(),
            "fake",
            "invalid flag combos (--copy without --project-dir, --project-dir with --home) and pre-existing regular file conflict",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            iso_home = tmp / "home"
            iso_home.mkdir()
            custom_home = tmp / "custom_home"
            custom_home.mkdir()
            proj = tmp / "proj"
            proj.mkdir()

            p_copy_only = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--copy",
                    "--agents",
                    "claude",
                ],
                env_overrides={"HOME": str(iso_home)},
            )
            # AC-ASSERT: SBX_S02_3 --copy 未搭配 --project-dir 應回傳非 0 且 stderr 指明需要 --project-dir
            self.assertNotEqual(p_copy_only.returncode, 0)
            self.assertIn("--project-dir", p_copy_only.stderr)
            self.assertNotIn("unknown option", p_copy_only.stderr.lower())

            p_mix_home = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--project-dir",
                    str(proj),
                    "--home",
                    str(custom_home),
                    "--agents",
                    "claude",
                ],
                env_overrides={"HOME": str(iso_home)},
            )
            # AC-ASSERT: SBX_S02_3 --project-dir 與 --home 混用應回傳非 0 且 stderr 指明衝突選項
            self.assertNotEqual(p_mix_home.returncode, 0)
            self.assertIn("--project-dir", p_mix_home.stderr)
            self.assertIn("--home", p_mix_home.stderr)

            conflict_file = proj / ".claude" / "skills" / "teamwork-workflow"
            _write_text(conflict_file, "do-not-overwrite\n")
            p_conflict = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--project-dir",
                    str(proj),
                    "--agents",
                    "claude",
                ],
                env_overrides={"HOME": str(iso_home)},
            )
            # AC-ASSERT: SBX_S02_3 目標存在實體衝突且未帶 --backup 時應回傳非 0、stderr 含衝突路徑且不覆寫原檔
            self.assertNotEqual(p_conflict.returncode, 0)
            self.assertTrue(
                str(conflict_file) in p_conflict.stderr
                or str(conflict_file.resolve()) in p_conflict.stderr,
                f"stderr missing conflict path {conflict_file}: {p_conflict.stderr}",
            )
            self.assertEqual(conflict_file.read_text(encoding="utf-8"), "do-not-overwrite\n")


class SandboxSubtaskCompatP1Regressions(unittest.TestCase):
    """Round 2 regression tests for copy conflict/symlink guards and XDG autodiscovery."""

    def test_r1_copy_runtime_conflict_and_symlink_dir_protected(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            iso_home = tmp / "home"
            iso_home.mkdir()

            # 1. Pre-existing customized file under .workflow/lib/ without roles.conf
            proj_file = tmp / "proj_file"
            custom_common = proj_file / ".workflow" / "lib" / "workflow-common.sh"
            custom_text = "# custom modified workflow-common\n"
            _write_text(custom_common, custom_text)

            base_cmd = [
                str(INSTALL_SH),
                "--non-interactive",
                "--project-dir",
                str(proj_file),
                "--copy",
                "--agents",
                "claude",
            ]
            p_reject = run_bash(base_cmd, env_overrides={"HOME": str(iso_home)})
            self.assertNotEqual(p_reject.returncode, 0)
            self.assertTrue(
                str(custom_common) in p_reject.stderr
                or str(custom_common.resolve()) in p_reject.stderr,
                f"stderr missing conflict path {custom_common}: {p_reject.stderr}",
            )
            self.assertEqual(custom_common.read_text(encoding="utf-8"), custom_text)
            self.assertFalse((proj_file / ".workflow" / "roles.conf").exists())
            self.assertFalse((proj_file / ".claude" / "skills" / "teamwork-workflow").exists())

            p_backup = run_bash(
                [*base_cmd, "--backup"],
                env_overrides={"HOME": str(iso_home)},
            )
            self.assertEqual(p_backup.returncode, 0, p_backup.stderr)

            lib_dir = proj_file / ".workflow" / "lib"
            bak_files = sorted(lib_dir.glob("workflow-common.sh.bak.*"))
            self.assertEqual(len(bak_files), 1, f"expected 1 backup, got: {bak_files}")
            self.assertEqual(bak_files[0].read_text(encoding="utf-8"), custom_text)
            self.assertEqual(
                custom_common.read_text(encoding="utf-8"),
                (REPO_ROOT / "lib" / "workflow-common.sh").read_text(encoding="utf-8"),
            )

            p_idem = run_bash(base_cmd, env_overrides={"HOME": str(iso_home)})
            self.assertEqual(p_idem.returncode, 0, p_idem.stderr)
            bak_files_after = sorted(lib_dir.glob("workflow-common.sh.bak.*"))
            self.assertEqual(bak_files_after, bak_files)

            # 2. Pre-existing symlink .workflow/lib -> external dir with sentinel file
            proj_sym = tmp / "proj_sym"
            (proj_sym / ".workflow").mkdir(parents=True)
            ext_dir = tmp / "ext_dir"
            ext_sentinel = ext_dir / "workflow-common.sh"
            sentinel_text = "# external sentinel must never be overwritten\n"
            _write_text(ext_sentinel, sentinel_text)
            lib_symlink = proj_sym / ".workflow" / "lib"
            os.symlink(ext_dir, lib_symlink)

            sym_cmd = [
                str(INSTALL_SH),
                "--non-interactive",
                "--project-dir",
                str(proj_sym),
                "--copy",
                "--agents",
                "claude",
            ]
            p_sym_reject = run_bash(sym_cmd, env_overrides={"HOME": str(iso_home)})
            self.assertNotEqual(p_sym_reject.returncode, 0)
            self.assertTrue(
                str(lib_symlink) in p_sym_reject.stderr
                or str(proj_sym.resolve() / ".workflow" / "lib") in p_sym_reject.stderr,
                f"stderr missing symlink conflict path {lib_symlink}: {p_sym_reject.stderr}",
            )
            self.assertEqual(ext_sentinel.read_text(encoding="utf-8"), sentinel_text)
            self.assertFalse((proj_sym / ".workflow" / "roles.conf").exists())

            p_sym_backup = run_bash(
                [*sym_cmd, "--backup"],
                env_overrides={"HOME": str(iso_home)},
            )
            self.assertEqual(p_sym_backup.returncode, 0, p_sym_backup.stderr)
            sym_baks = sorted((proj_sym / ".workflow").glob("lib.bak.*"))
            self.assertEqual(len(sym_baks), 1, f"expected 1 lib symlink backup, got: {sym_baks}")
            self.assertTrue(sym_baks[0].is_symlink())
            self.assertTrue(lib_symlink.is_dir() and not lib_symlink.is_symlink())
            self.assertEqual(ext_sentinel.read_text(encoding="utf-8"), sentinel_text)

    def test_r1_xdg_config_home_preserves_project_and_bundle_autodiscovery(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            iso_home = tmp / "home"
            iso_home.mkdir()
            xdg_dir = tmp / "xdg"
            _write_text(
                xdg_dir / "workflow" / "roles.conf",
                "\n".join(
                    [
                        "version=1",
                        f"repo_root={REPO_ROOT}",
                        "agents=codex",
                        "role.host=codex",
                        "role.planner=codex",
                        "role.auditor=codex",
                        "skills=teamwork-workflow",
                    ]
                )
                + "\n",
            )

            # 1. --copy project install with XDG_CONFIG_HOME set
            proj_copy = tmp / "proj_copy"
            proj_copy.mkdir()
            p_copy = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--project-dir",
                    str(proj_copy),
                    "--copy",
                    "--agents",
                    "claude",
                ],
                env_overrides={"HOME": str(iso_home), "XDG_CONFIG_HOME": str(xdg_dir)},
            )
            self.assertEqual(p_copy.returncode, 0, p_copy.stderr)

            req = proj_copy / "request.md"
            out = proj_copy / "milestones.md"
            _write_valid_request(req)
            copied_planner = (
                proj_copy / ".claude" / "skills" / "teamwork-workflow" / "scripts" / "invoke-planner.sh"
            )
            xdg_env = {
                "HOME": str(iso_home),
                "XDG_CONFIG_HOME": str(xdg_dir),
                "PATH": CLEAN_NO_CLI_PATH,
            }

            p_dry = run_bash(
                [
                    str(copied_planner),
                    "--workdir",
                    str(proj_copy),
                    "--request",
                    str(req),
                    "--output",
                    str(out),
                    "--dry-run",
                ],
                cwd=proj_copy,
                env_overrides=xdg_env,
            )
            self.assertEqual(p_dry.returncode, 0, p_dry.stderr)
            self.assertIn("agent: claude", p_dry.stdout)
            self.assertNotIn("agent: codex", p_dry.stdout)

            # Bundle fallback via wf_config_path when workdir is a subdirectory without .workflow/roles.conf
            sub_dir = proj_copy / "sub"
            sub_dir.mkdir()
            p_bundle_dry = run_bash(
                [
                    str(copied_planner),
                    "--workdir",
                    str(sub_dir),
                    "--request",
                    str(req),
                    "--output",
                    str(out),
                    "--dry-run",
                ],
                cwd=sub_dir,
                env_overrides=xdg_env,
            )
            self.assertEqual(p_bundle_dry.returncode, 0, p_bundle_dry.stderr)
            self.assertIn("agent: claude", p_bundle_dry.stdout)
            self.assertNotIn("agent: codex", p_bundle_dry.stdout)

            p_live = run_bash(
                [
                    str(copied_planner),
                    "--workdir",
                    str(proj_copy),
                    "--request",
                    str(req),
                    "--output",
                    str(out),
                ],
                cwd=proj_copy,
                env_overrides=xdg_env,
            )
            self.assertEqual(p_live.returncode, 5, p_live.stderr)

            # 2. --project-dir (link mode) with XDG_CONFIG_HOME set
            proj_link = tmp / "proj_link"
            proj_link.mkdir()
            p_link = run_bash(
                [
                    str(INSTALL_SH),
                    "--non-interactive",
                    "--project-dir",
                    str(proj_link),
                    "--agents",
                    "claude",
                ],
                env_overrides={"HOME": str(iso_home), "XDG_CONFIG_HOME": str(xdg_dir)},
            )
            self.assertEqual(p_link.returncode, 0, p_link.stderr)

            prompt = tmp / "prompt.md"
            dispatch_out = tmp / "dispatch_out.md"
            _write_text(prompt, "Test prompt\n")
            p_link_dispatch = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(proj_link),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(dispatch_out),
                    "--dry-run",
                ],
                env_overrides={"HOME": str(iso_home), "XDG_CONFIG_HOME": str(xdg_dir)},
            )
            self.assertEqual(p_link_dispatch.returncode, 0, p_link_dispatch.stderr)
            self.assertIn("agent: claude", p_link_dispatch.stdout)
            self.assertNotIn("agent: codex", p_link_dispatch.stdout)

            # 3. Plain directory without .workflow/roles.conf falls back to XDG_CONFIG_HOME
            plain_dir = tmp / "plain_dir"
            plain_dir.mkdir()
            p_plain_dispatch = run_bash(
                [
                    str(DISPATCH_SH),
                    "--role",
                    "planner",
                    "--workdir",
                    str(plain_dir),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(dispatch_out),
                    "--dry-run",
                ],
                env_overrides={"HOME": str(iso_home), "XDG_CONFIG_HOME": str(xdg_dir)},
            )
            self.assertEqual(p_plain_dispatch.returncode, 0, p_plain_dispatch.stderr)
            self.assertIn("agent: codex", p_plain_dispatch.stdout)

    def test_r2_project_skills_parent_symlink_escape_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            iso_home = tmp / "home"
            iso_home.mkdir()

            # 1. <proj>/.claude/skills -> ext_skills (without teamwork-workflow)
            proj_skills = tmp / "proj_skills"
            (proj_skills / ".claude").mkdir(parents=True)
            ext_skills = tmp / "ext_skills"
            ext_skills.mkdir()
            skills_link = proj_skills / ".claude" / "skills"
            os.symlink(ext_skills, skills_link)

            for extra_args in (
                ["--copy"],
                ["--copy", "--backup"],
                [],
                ["--backup"],
            ):
                p = run_bash(
                    [
                        str(INSTALL_SH),
                        "--non-interactive",
                        "--project-dir",
                        str(proj_skills),
                        *extra_args,
                        "--agents",
                        "claude",
                    ],
                    env_overrides={"HOME": str(iso_home)},
                )
                self.assertNotEqual(p.returncode, 0)
                self.assertIn("symlink", p.stderr.lower())
                self.assertTrue(
                    str(skills_link) in p.stderr
                    or str(proj_skills.resolve() / ".claude" / "skills") in p.stderr,
                    f"stderr missing unsafe symlink path {skills_link}: {p.stderr}",
                )
                self.assertEqual(list(ext_skills.iterdir()), [])
                self.assertFalse((proj_skills / ".workflow").exists())
                self.assertFalse((proj_skills / ".workflow").is_symlink())

            # 2. <proj>/.claude -> ext_claude
            proj_claude = tmp / "proj_claude"
            proj_claude.mkdir()
            ext_claude = tmp / "ext_claude"
            ext_claude.mkdir()
            claude_link = proj_claude / ".claude"
            os.symlink(ext_claude, claude_link)

            for extra_args in (
                ["--copy"],
                ["--copy", "--backup"],
                [],
                ["--backup"],
            ):
                p = run_bash(
                    [
                        str(INSTALL_SH),
                        "--non-interactive",
                        "--project-dir",
                        str(proj_claude),
                        *extra_args,
                        "--agents",
                        "claude",
                    ],
                    env_overrides={"HOME": str(iso_home)},
                )
                self.assertNotEqual(p.returncode, 0)
                self.assertIn("symlink", p.stderr.lower())
                self.assertTrue(
                    str(claude_link) in p.stderr
                    or str(proj_claude.resolve() / ".claude") in p.stderr,
                    f"stderr missing unsafe symlink path {claude_link}: {p.stderr}",
                )
                self.assertEqual(list(ext_claude.iterdir()), [])
                self.assertFalse((proj_claude / ".workflow").exists())
                self.assertFalse((proj_claude / ".workflow").is_symlink())

            # 3. Link mode with <proj>/.workflow -> ext_wf must also be rejected cleanly
            proj_wf = tmp / "proj_wf"
            proj_wf.mkdir()
            ext_wf = tmp / "ext_wf"
            ext_wf.mkdir()
            wf_link = proj_wf / ".workflow"
            os.symlink(ext_wf, wf_link)

            for extra_args in ([], ["--backup"]):
                p = run_bash(
                    [
                        str(INSTALL_SH),
                        "--non-interactive",
                        "--project-dir",
                        str(proj_wf),
                        *extra_args,
                        "--agents",
                        "claude",
                    ],
                    env_overrides={"HOME": str(iso_home)},
                )
                self.assertNotEqual(p.returncode, 0)
                self.assertIn("symlink", p.stderr.lower())
                self.assertTrue(
                    str(wf_link) in p.stderr
                    or str(proj_wf.resolve() / ".workflow") in p.stderr,
                    f"stderr missing unsafe symlink path {wf_link}: {p.stderr}",
                )
                self.assertEqual(list(ext_wf.iterdir()), [])
                self.assertFalse((proj_wf / ".claude").exists())
                self.assertFalse((proj_wf / ".claude").is_symlink())


if __name__ == "__main__":
    unittest.main()
