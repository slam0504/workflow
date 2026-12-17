#!/usr/bin/env python3
"""BDD acceptance tests for sandbox-subtask-compat Phase 3 (SBX_S03..S04)."""

from __future__ import annotations

import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

from _sbx_helpers import REPO_ROOT, clean_subprocess_env, record_data_source, run_bash

INVOKE_PLANNER = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-planner.sh"
INVOKE_AUDITOR = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-auditor.sh"
CHECK_ARTIFACTS = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "check-artifacts.sh"
AUDIT_CHECKLIST = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "references" / "audit-checklist.md"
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


def _write_roles_conf(path: Path, inline_budget: int | None = None) -> None:
    lines = [
        "version=1",
        f"repo_root={REPO_ROOT}",
        "agents=claude",
        "role.host=claude",
        "role.planner=claude",
        "role.auditor=claude",
        "skills=teamwork-workflow",
    ]
    if inline_budget is not None:
        lines.append(f"inline_budget={inline_budget}")
    _write_text(path, "\n".join(lines) + "\n")


def _write_valid_request(path: Path) -> None:
    _write_text(
        path,
        (
            "# Request\n\n"
            "## 目標\n\n建立純規劃審計與預算控制驗證。\n\n"
            "## 非目標\n\n不涵蓋外部部署。\n\n"
            "## 邊界條件與限制\n\n嚴格唯讀，兼容 macOS bash 3.2。\n\n"
            "## 可驗證驗收標準\n\n- AC-1: 規劃與審計流程通過自動化驗收。\n"
        ),
    )


def _write_valid_milestones(path: Path) -> None:
    _write_text(
        path,
        (
            "# Milestones: 驗證規劃\n\n"
            "## 規劃總覽\n\n單一里程碑規劃。\n\n"
            "## 介面契約與共用規範\n\n遵守唯讀規範與結構化輸出。\n\n"
            "## 里程碑清單\n\n"
            "### M1: 核心實作\n"
            "- **目標**：實作指定腳本行為\n"
            "- **前置依賴**：無\n"
            "- **子任務**：\n"
            "  - 完成參數驗證與輸出正規化\n"
            "- **允許修改檔案**：scripts/app.sh\n"
            "- **禁止修改檔案**：tests/\n"
            "- **建議 Builder Tier**：`fast`\n"
            "- **自動化驗收指令**：`true`\n"
            "- **對應驗收標準**：AC-1\n\n"
            "## 平行工作軌與風險控管\n\n單軌執行，失敗保留候選檔。\n"
        ),
    )


def _write_valid_review_pack(path: Path) -> None:
    _write_text(
        path,
        (
            "# Review Pack\n\n"
            "## 審查範圍\n\n"
            "- 規劃階段純事實審查包（無尚未開始之程式碼實作）。\n\n"
            "## 純事實清單\n\n"
            "- 需求規格：request.md:1\n"
            "- 里程碑規劃：milestones.md:1\n\n"
            "<<<審查包結束>>>\n"
        ),
    )


def _write_valid_audit_report(path: Path) -> None:
    _write_text(
        path,
        (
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
        ),
    )


def _write_mock_claude(mock_bin: Path) -> None:
    mock_bin.mkdir(parents=True, exist_ok=True)
    claude_path = mock_bin / "claude"
    _write_text(
        claude_path,
        (
            "#!/bin/sh\n"
            "set -eu\n"
            'if [ -n "${MOCK_PROMPT_OUT:-}" ]; then\n'
            '  cat > "$MOCK_PROMPT_OUT"\n'
            "else\n"
            "  cat >/dev/null\n"
            "fi\n"
            'if [ -n "${MOCK_REPLY_FILE:-}" ]; then\n'
            '  cat "$MOCK_REPLY_FILE"\n'
            "fi\n"
        ),
    )
    claude_path.chmod(0o755)


class SandboxSubtaskCompatP3BddTests(unittest.TestCase):
    """BDD acceptance tests for SBX_S03 and SBX_S04 (p3)."""

    def _test_id(self) -> str:
        return (
            "test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::"
            f"{self._testMethodName}"
        )

    def test_SBX_S03_1_auditor_mode_plan_dry_run_and_full_audit(self) -> None:
        record_data_source(
            "SBX_S03_1",
            self._test_id(),
            "fake",
            "temporary git workdir, compliant artifacts, and mock claude CLI testing invoke-auditor.sh --mode plan",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            home = tmp / "home"
            home.mkdir()
            workdir = tmp / "workdir"
            _init_git_workdir(workdir)

            req = workdir / "request.md"
            ms = workdir / "milestones.md"
            rp = workdir / "review-pack.md"
            prev_audit = workdir / "prev-audit.md"
            _write_valid_request(req)
            _write_valid_milestones(ms)
            _write_valid_review_pack(rp)
            _write_valid_audit_report(prev_audit)

            cfg = tmp / "roles.conf"
            _write_roles_conf(cfg)

            mock_bin = tmp / "mock_bin"
            _write_mock_claude(mock_bin)
            reply_file = tmp / "mock-audit-reply.md"
            _write_valid_audit_report(reply_file)

            # 1) --dry-run
            out_dry = tmp / "audit-dry.md"
            p_dry = run_bash(
                [
                    str(INVOKE_AUDITOR),
                    "--mode",
                    "plan",
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req),
                    "--milestones",
                    str(ms),
                    "--review-pack",
                    str(rp),
                    "--output",
                    str(out_dry),
                    "--config",
                    str(cfg),
                    "--dry-run",
                ],
                env_overrides={"HOME": str(home), "PATH": f"{mock_bin}:{BASE_PATH}"},
            )
            # AC-ASSERT: SBX_S03_1 --mode plan --dry-run 應回傳 0 並印出 plan 與 review-pack
            self.assertEqual(p_dry.returncode, 0, p_dry.stderr)
            self.assertIn("[DRY-RUN] mode:       plan", p_dry.stdout)
            self.assertIn("[DRY-RUN] review-pack:", p_dry.stdout)

            # 2) Full execution omitting --round (default)
            prompt_r1 = tmp / "captured-prompt-r1.txt"
            out_r1 = tmp / "audit-plan-r1.md"
            p_r1 = run_bash(
                [
                    str(INVOKE_AUDITOR),
                    "--mode",
                    "plan",
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req),
                    "--milestones",
                    str(ms),
                    "--review-pack",
                    str(rp),
                    "--output",
                    str(out_r1),
                    "--config",
                    str(cfg),
                ],
                env_overrides={
                    "HOME": str(home),
                    "PATH": f"{mock_bin}:{BASE_PATH}",
                    "MOCK_PROMPT_OUT": str(prompt_r1),
                    "MOCK_REPLY_FILE": str(reply_file),
                },
            )
            # AC-ASSERT: SBX_S03_1 省略 --round 執行 --mode plan 應回傳 0 並產出通過 check-artifacts.sh audit 之報告
            self.assertEqual(p_r1.returncode, 0, p_r1.stderr)
            self.assertTrue(out_r1.is_file(), f"missing output file: {out_r1}")
            chk_r1 = run_bash([str(CHECK_ARTIFACTS), "audit", str(out_r1)])
            self.assertEqual(chk_r1.returncode, 0, chk_r1.stderr)

            captured_r1 = prompt_r1.read_text(encoding="utf-8")
            # AC-ASSERT: SBX_S03_1 審計 prompt 應標示 Plan Audit／規劃審計、要求核對三份依據、重大三條件、領域盲點、未驗證路徑與不檢查程式碼實作
            self.assertTrue(
                "Plan Audit" in captured_r1 or "規劃" in captured_r1,
                f"prompt missing Plan Audit marker:\n{captured_r1}",
            )
            self.assertIn("request.md", captured_r1)
            self.assertIn("milestones.md", captured_r1)
            self.assertIn("review-pack.md", captured_r1)
            self.assertIn("重大三條件", captured_r1)
            self.assertIn("領域盲點", captured_r1)
            self.assertIn("未驗證", captured_r1)
            self.assertRegex(
                captured_r1,
                r"(?:不檢查|無須檢查|不要檢查|不檢核|勿檢查|不以[^\n。]*(?:尚未開始|未實作))[^\n]*(?:程式碼|實作)|(?:程式碼|實作)[^\n]*(?:尚未開始|不檢查|無須檢查)",
            )

            # 3) Full execution with --round 2 --prev-audit
            prompt_r2 = tmp / "captured-prompt-r2.txt"
            out_r2 = tmp / "audit-plan-r2.md"
            p_r2 = run_bash(
                [
                    str(INVOKE_AUDITOR),
                    "--mode",
                    "plan",
                    "--round",
                    "2",
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req),
                    "--milestones",
                    str(ms),
                    "--review-pack",
                    str(rp),
                    "--prev-audit",
                    str(prev_audit),
                    "--output",
                    str(out_r2),
                    "--config",
                    str(cfg),
                ],
                env_overrides={
                    "HOME": str(home),
                    "PATH": f"{mock_bin}:{BASE_PATH}",
                    "MOCK_PROMPT_OUT": str(prompt_r2),
                    "MOCK_REPLY_FILE": str(reply_file),
                },
            )
            # AC-ASSERT: SBX_S03_1 帶 --round 2 --prev-audit 執行 --mode plan 應回傳 0 並通過 check-artifacts.sh audit
            self.assertEqual(p_r2.returncode, 0, p_r2.stderr)
            self.assertTrue(out_r2.is_file(), f"missing output file: {out_r2}")
            chk_r2 = run_bash([str(CHECK_ARTIFACTS), "audit", str(out_r2)])
            self.assertEqual(chk_r2.returncode, 0, chk_r2.stderr)
            captured_r2 = prompt_r2.read_text(encoding="utf-8")
            self.assertIn("prev-audit.md", captured_r2)

    def test_SBX_S03_2_auditor_mode_plan_invalid_args_and_bilingual_help(self) -> None:
        record_data_source(
            "SBX_S03_2",
            self._test_id(),
            "fake",
            "temporary workdir and fixtures testing invoke-auditor.sh --mode plan invalid arg rejections and bilingual --help",
        )
        # 1) Bilingual --help
        for lang in ("en", "zh-TW"):
            p_help = run_bash(
                [str(INVOKE_AUDITOR), "--help"],
                env_overrides={"WORKFLOW_LANG": lang},
            )
            # AC-ASSERT: SBX_S03_2 雙語 --help 應回傳 0 且列出 plan 模式
            self.assertEqual(p_help.returncode, 0, f"{lang} --help failed: {p_help.stderr}")
            self.assertIn(
                "plan",
                p_help.stdout,
                f"{lang} --help missing plan mode:\n{p_help.stdout}",
            )

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            workdir = tmp / "workdir"
            workdir.mkdir()
            req = tmp / "request.md"
            ms = tmp / "milestones.md"
            rp = tmp / "review-pack.md"
            out = tmp / "audit.md"
            cfg = tmp / "roles.conf"
            _write_valid_request(req)
            _write_valid_milestones(ms)
            _write_valid_review_pack(rp)
            _write_roles_conf(cfg)

            base_args = [
                str(INVOKE_AUDITOR),
                "--mode",
                "plan",
                "--workdir",
                str(workdir),
                "--request",
                str(req),
                "--milestones",
                str(ms),
                "--output",
                str(out),
                "--config",
                str(cfg),
            ]

            # 2) Missing --review-pack
            p_no_rp = run_bash(base_args)
            # AC-ASSERT: SBX_S03_2 --mode plan 缺 --review-pack 應回傳 exit 1 且 stderr 含 --review-pack
            self.assertEqual(p_no_rp.returncode, 1, p_no_rp.stderr)
            self.assertIn("--review-pack", p_no_rp.stderr)

            # 3) --confirm-round rejected with --mode plan
            p_confirm = run_bash(
                [
                    *base_args,
                    "--review-pack",
                    str(rp),
                    "--confirm-round",
                    "--confirm-scope",
                    "abc..def",
                ]
            )
            # AC-ASSERT: SBX_S03_2 --mode plan 混用 --confirm-round 應回傳 exit 1 且 stderr 含 --confirm-round
            self.assertEqual(p_confirm.returncode, 1, p_confirm.stderr)
            self.assertIn("--confirm-round", p_confirm.stderr)

            # 4) Invalid --round 0 and --round abc
            for bad_round in ("0", "abc"):
                p_bad_round = run_bash(
                    [
                        *base_args,
                        "--review-pack",
                        str(rp),
                        "--round",
                        bad_round,
                    ]
                )
                # AC-ASSERT: SBX_S03_2 --mode plan 傳入非法 --round 應回傳 exit 1 且 stderr 含 --round
                self.assertEqual(
                    p_bad_round.returncode,
                    1,
                    f"--round {bad_round} stderr: {p_bad_round.stderr}",
                )
                self.assertIn("--round", p_bad_round.stderr)

    def test_SBX_S04_1_inline_budget_override_checklist_inlining_and_external_file_warning(
        self,
    ) -> None:
        record_data_source(
            "SBX_S04_1",
            self._test_id(),
            "fake",
            "temporary workdir, external input file, roles.conf inline_budget, and mock claude CLI testing precedence, CHECKLIST inlining, and warning",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            home = tmp / "home"
            home.mkdir()
            workdir = tmp / "workdir"
            workdir.mkdir()
            ext_dir = tmp / "external-inputs"
            ext_dir.mkdir()

            req = workdir / "request.md"
            ms = workdir / "milestones.md"
            _write_valid_request(req)
            _write_valid_milestones(ms)

            cfg_default = tmp / "roles-default.conf"
            cfg_32k = tmp / "roles-32k.conf"
            _write_roles_conf(cfg_default)
            _write_roles_conf(cfg_32k, inline_budget=32768)

            mock_bin = tmp / "mock_bin"
            _write_mock_claude(mock_bin)
            reply_file = tmp / "mock-audit-reply.md"
            _write_valid_audit_report(reply_file)

            out_aud = tmp / "aud.md"
            out_pln = tmp / "pln.md"
            aud_base = [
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
                str(out_aud),
            ]
            pln_base = [
                str(INVOKE_PLANNER),
                "--workdir",
                str(workdir),
                "--request",
                str(req),
                "--output",
                str(out_pln),
            ]

            # 1) Default compatibility: 8192 (auditor) and 16384 (planner)
            p_def_aud = run_bash(
                [*aud_base, "--config", str(cfg_default), "--dry-run"],
                env_overrides={"HOME": str(home)},
            )
            p_def_pln = run_bash(
                [*pln_base, "--config", str(cfg_default), "--dry-run"],
                env_overrides={"HOME": str(home)},
            )
            # AC-ASSERT: SBX_S04_1 未覆寫時預設 inline-budget 應維持 Auditor 8192 與 Planner 16384
            self.assertEqual(p_def_aud.returncode, 0, p_def_aud.stderr)
            self.assertIn("[DRY-RUN] inline-budget: 8192", p_def_aud.stdout)
            self.assertEqual(p_def_pln.returncode, 0, p_def_pln.stderr)
            self.assertIn("[DRY-RUN] inline-budget: 16384", p_def_pln.stdout)

            # 2) roles.conf inline_budget=32768
            p_cfg_aud = run_bash(
                [*aud_base, "--config", str(cfg_32k), "--dry-run"],
                env_overrides={"HOME": str(home)},
            )
            p_cfg_pln = run_bash(
                [*pln_base, "--config", str(cfg_32k), "--dry-run"],
                env_overrides={"HOME": str(home)},
            )
            # AC-ASSERT: SBX_S04_1 roles.conf 設 inline_budget=32768 時兩支腳本皆應輸出 32768
            self.assertEqual(p_cfg_aud.returncode, 0, p_cfg_aud.stderr)
            self.assertIn("[DRY-RUN] inline-budget: 32768", p_cfg_aud.stdout)
            self.assertEqual(p_cfg_pln.returncode, 0, p_cfg_pln.stderr)
            self.assertIn("[DRY-RUN] inline-budget: 32768", p_cfg_pln.stdout)

            # 3) WORKFLOW_INLINE_BUDGET=24576 overrides roles.conf
            p_env_aud = run_bash(
                [*aud_base, "--config", str(cfg_32k), "--dry-run"],
                env_overrides={"HOME": str(home), "WORKFLOW_INLINE_BUDGET": "24576"},
            )
            p_env_pln = run_bash(
                [*pln_base, "--config", str(cfg_32k), "--dry-run"],
                env_overrides={"HOME": str(home), "WORKFLOW_INLINE_BUDGET": "24576"},
            )
            # AC-ASSERT: SBX_S04_1 WORKFLOW_INLINE_BUDGET 應覆寫 roles.conf 的 inline_budget
            self.assertEqual(p_env_aud.returncode, 0, p_env_aud.stderr)
            self.assertIn("[DRY-RUN] inline-budget: 24576", p_env_aud.stdout)
            self.assertEqual(p_env_pln.returncode, 0, p_env_pln.stderr)
            self.assertIn("[DRY-RUN] inline-budget: 24576", p_env_pln.stdout)

            # 4) CLI --inline-budget 12345 has highest priority
            p_cli_aud = run_bash(
                [
                    *aud_base,
                    "--config",
                    str(cfg_32k),
                    "--inline-budget",
                    "12345",
                    "--dry-run",
                ],
                env_overrides={"HOME": str(home), "WORKFLOW_INLINE_BUDGET": "24576"},
            )
            p_cli_pln = run_bash(
                [
                    *pln_base,
                    "--config",
                    str(cfg_32k),
                    "--inline-budget",
                    "12345",
                    "--dry-run",
                ],
                env_overrides={"HOME": str(home), "WORKFLOW_INLINE_BUDGET": "24576"},
            )
            # AC-ASSERT: SBX_S04_1 CLI --inline-budget 應高於 env 與 roles.conf
            self.assertEqual(p_cli_aud.returncode, 0, p_cli_aud.stderr)
            self.assertIn("[DRY-RUN] inline-budget: 12345", p_cli_aud.stdout)
            self.assertEqual(p_cli_pln.returncode, 0, p_cli_pln.stderr)
            self.assertIn("[DRY-RUN] inline-budget: 12345", p_cli_pln.stdout)

            # 5) CHECKLIST inlining when inline_budget=32768
            prompt_chk = tmp / "prompt-checklist.txt"
            p_chk = run_bash(
                [*aud_base, "--config", str(cfg_32k)],
                env_overrides={
                    "HOME": str(home),
                    "PATH": f"{mock_bin}:{BASE_PATH}",
                    "MOCK_PROMPT_OUT": str(prompt_chk),
                    "MOCK_REPLY_FILE": str(reply_file),
                },
            )
            self.assertEqual(p_chk.returncode, 0, p_chk.stderr)
            captured_chk = prompt_chk.read_text(encoding="utf-8")
            checklist_snippet = "Auditor 反偷懶審計檢查清單"
            self.assertIn(checklist_snippet, AUDIT_CHECKLIST.read_text(encoding="utf-8"))
            # AC-ASSERT: SBX_S04_1 inline_budget=32768 應將 CHECKLIST 完整內嵌至 Auditor prompt
            self.assertIn("--- BEGIN CHECKLIST:", captured_chk)
            self.assertIn(checklist_snippet, captured_chk)

            # 6) External over-budget file warning (outside --workdir, --inline-budget 32)
            ext_req = ext_dir / "external-request.md"
            _write_valid_request(ext_req)
            out_ext = tmp / "aud-ext.md"
            prompt_ext = tmp / "prompt-ext.txt"
            p_ext = run_bash(
                [
                    str(INVOKE_AUDITOR),
                    "--mode",
                    "final",
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(ext_req),
                    "--milestones",
                    str(ms),
                    "--output",
                    str(out_ext),
                    "--config",
                    str(cfg_default),
                    "--inline-budget",
                    "32",
                ],
                env_overrides={
                    "HOME": str(home),
                    "PATH": f"{mock_bin}:{BASE_PATH}",
                    "MOCK_PROMPT_OUT": str(prompt_ext),
                    "MOCK_REPLY_FILE": str(reply_file),
                },
            )
            # AC-ASSERT: SBX_S04_1 位於 --workdir 以外且超預算的依據檔應印出提醒但不阻斷執行（exit 0）
            self.assertEqual(p_ext.returncode, 0, p_ext.stderr)
            self.assertTrue(
                "Warning" in p_ext.stderr or "警告" in p_ext.stderr,
                f"expected warning in stderr, got:\n{p_ext.stderr}",
            )
            self.assertTrue(
                "--workdir" in p_ext.stderr or "inline-budget" in p_ext.stderr,
                f"expected cross-dir/budget hint in stderr, got:\n{p_ext.stderr}",
            )

    def test_SBX_S04_2_check_artifacts_audit_category_blocking_heading_sublist_and_evidence_examples(
        self,
    ) -> None:
        record_data_source(
            "SBX_S04_2",
            self._test_id(),
            "fake",
            "temporary valid and invalid audit report markdown files tested with check-artifacts.sh audit",
        )

        def build_audit(issues_body: str, verdict: str = "審計結論：需修正") -> str:
            return (
                "# Audit Report\n\n"
                "1. 審查範圍與依據\n\n"
                "審查 scripts/ 腳本。\n\n"
                "2. 驗收標準逐項核對\n\n"
                "- AC-1 已檢查（scripts/a.sh:1）。\n\n"
                "3. 問題清單\n\n"
                f"{issues_body}\n\n"
                "4. 未驗證項目與原因\n\n"
                "無。\n\n"
                f"{verdict}\n"
            )

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)

            # Valid A: pure ### [阻塞] category heading with 2 list items, each having structured evidence
            valid_a = tmp / "valid-a.md"
            _write_text(
                valid_a,
                build_audit(
                    "### [阻塞]\n"
                    "- 缺少輸入檢核（scripts/a.sh:12）\n"
                    "- 測試失敗，證據：`bash tests/run.sh` exit 1"
                ),
            )
            p_a = run_bash([str(CHECK_ARTIFACTS), "audit", str(valid_a)])
            # AC-ASSERT: SBX_S04_2 合規 A：純 ### [阻塞] 分類標題下各清單項皆有結構化證據應回傳 0
            self.assertEqual(p_a.returncode, 0, p_a.stderr)

            # Valid B: ### [阻塞] <issue> heading with unlabeled sublist containing path:line
            valid_b = tmp / "valid-b.md"
            _write_text(
                valid_b,
                build_audit(
                    "### [阻塞] 缺少空值檢查\n"
                    "- 位置：scripts/foo.sh:42\n"
                    "- 影響：會崩潰"
                ),
            )
            p_b = run_bash([str(CHECK_ARTIFACTS), "audit", str(valid_b)])
            # AC-ASSERT: SBX_S04_2 合規 B：### [阻塞] 特定問題標題下接無標籤子清單含位置行號應回傳 0
            self.assertEqual(p_b.returncode, 0, p_b.stderr)

            # Invalid C: pure ### [阻塞] category heading where 2nd item lacks evidence
            invalid_c = tmp / "invalid-c.md"
            _write_text(
                invalid_c,
                build_audit(
                    "### [阻塞]\n"
                    "- 有證據（scripts/a.sh:12）\n"
                    "- 這條缺少任何證據"
                ),
            )
            p_c = run_bash([str(CHECK_ARTIFACTS), "audit", str(invalid_c)])
            # AC-ASSERT: SBX_S04_2 違規 C：分類標題下任一條缺證據應回傳 1 且 stderr 含範例
            self.assertEqual(p_c.returncode, 1, p_c.stdout)
            self.assertIn("missing structured evidence", p_c.stderr)
            self.assertTrue(
                ".sh:" in p_c.stderr or ":42" in p_c.stderr,
                f"stderr missing file:line example:\n{p_c.stderr}",
            )
            self.assertIn("證據：", p_c.stderr)
            self.assertIn("exit 1", p_c.stderr)

            # Invalid D: pure ### [阻塞] category heading with no blocking items underneath
            invalid_d1 = tmp / "invalid-d1.md"
            _write_text(
                invalid_d1,
                build_audit(
                    "### [阻塞]\n\n"
                    "### [建議]\n"
                    "- 建議項（scripts/ok.sh:10）"
                ),
            )
            p_d1 = run_bash([str(CHECK_ARTIFACTS), "audit", str(invalid_d1)])
            # AC-ASSERT: SBX_S04_2 違規 D：純 ### [阻塞] 分類標題下無任何阻塞子項應回傳 1
            self.assertEqual(p_d1.returncode, 1, p_d1.stdout)

            invalid_d2 = tmp / "invalid-d2.md"
            _write_text(
                invalid_d2,
                build_audit(
                    "### [阻塞]\n"
                    "- [建議] 建議項（scripts/ok.sh:10）"
                ),
            )
            p_d2 = run_bash([str(CHECK_ARTIFACTS), "audit", str(invalid_d2)])
            self.assertEqual(p_d2.returncode, 1, p_d2.stdout)

            # Invalid E: ### [阻塞] <issue> without evidence followed by top-level [建議] item with evidence
            invalid_e = tmp / "invalid-e.md"
            _write_text(
                invalid_e,
                build_audit(
                    "### [阻塞] 沒有證據的標題問題\n"
                    "- [建議] 另一個頂層項（scripts/ok.sh:10）"
                ),
            )
            p_e = run_bash([str(CHECK_ARTIFACTS), "audit", str(invalid_e)])
            # AC-ASSERT: SBX_S04_2 違規 E：不可跨項借用下方 [建議] 項之證據，應回傳 1 並印出格式範例
            self.assertEqual(p_e.returncode, 1, p_e.stdout)
            self.assertIn("missing structured evidence", p_e.stderr)
            self.assertTrue(
                ".sh:" in p_e.stderr or ":42" in p_e.stderr,
                f"stderr missing file:line example:\n{p_e.stderr}",
            )
            self.assertIn("證據：", p_e.stderr)
            self.assertIn("exit 1", p_e.stderr)

    def test_SBX_S04_3_rejected_candidate_preserved_without_overwriting_prior_output(
        self,
    ) -> None:
        record_data_source(
            "SBX_S04_3",
            self._test_id(),
            "fake",
            "mock claude CLI outputting invalid audit and milestones candidates against existing prior outputs",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            home = tmp / "home"
            home.mkdir()
            workdir = tmp / "workdir"
            workdir.mkdir()

            req = workdir / "request.md"
            ms = workdir / "milestones.md"
            _write_valid_request(req)
            _write_valid_milestones(ms)

            cfg = tmp / "roles.conf"
            _write_roles_conf(cfg)
            mock_bin = tmp / "mock_bin"
            _write_mock_claude(mock_bin)
            cli_env = {"HOME": str(home), "PATH": f"{mock_bin}:{BASE_PATH}"}

            # 1) Auditor preserves prior output and writes .rejected
            out_audit = tmp / "audit-out.md"
            _write_text(out_audit, "prior\n")
            broken_audit_reply = tmp / "broken-audit.txt"
            _write_text(broken_audit_reply, "BROKEN_AUDIT_CANDIDATE\n")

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
                    str(out_audit),
                    "--config",
                    str(cfg),
                ],
                env_overrides={**cli_env, "MOCK_REPLY_FILE": str(broken_audit_reply)},
            )
            aud_rejected = Path(f"{out_audit}.rejected")
            # AC-ASSERT: SBX_S04_3 Auditor 驗證失敗應回傳非 0、不覆寫 prior、並保留 .rejected 且於 stderr 印出路徑
            self.assertNotEqual(p_aud.returncode, 0)
            self.assertEqual(out_audit.read_text(encoding="utf-8"), "prior\n")
            self.assertTrue(aud_rejected.is_file(), f"missing rejected file: {aud_rejected}")
            self.assertEqual(
                aud_rejected.read_text(encoding="utf-8"),
                "BROKEN_AUDIT_CANDIDATE\n",
            )
            self.assertIn(str(aud_rejected), p_aud.stderr)

            # 2) Planner preserves prior output and writes .rejected
            out_plan = tmp / "plan-out.md"
            _write_text(out_plan, "prior\n")
            broken_plan_reply = tmp / "broken-plan.txt"
            _write_text(broken_plan_reply, "BROKEN_PLAN_CANDIDATE\n")

            p_pln = run_bash(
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
                env_overrides={**cli_env, "MOCK_REPLY_FILE": str(broken_plan_reply)},
            )
            plan_rejected = Path(f"{out_plan}.rejected")
            # AC-ASSERT: SBX_S04_3 Planner 驗證失敗應回傳非 0、不覆寫 prior、並保留 .rejected 且於 stderr 印出路徑
            self.assertNotEqual(p_pln.returncode, 0)
            self.assertEqual(out_plan.read_text(encoding="utf-8"), "prior\n")
            self.assertTrue(plan_rejected.is_file(), f"missing rejected file: {plan_rejected}")
            self.assertEqual(
                plan_rejected.read_text(encoding="utf-8"),
                "BROKEN_PLAN_CANDIDATE\n",
            )
            self.assertIn(str(plan_rejected), p_pln.stderr)

    def test_SBX_S04_4_planner_prompt_h1_header_and_pure_h1_to_h2_normalization(
        self,
    ) -> None:
        record_data_source(
            "SBX_S04_4",
            self._test_id(),
            "fake",
            "mock claude CLI returning pure H1-shifted milestones with bash fence and broken H1 missing section",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            home = tmp / "home"
            home.mkdir()
            workdir = tmp / "workdir"
            workdir.mkdir()

            req = workdir / "request.md"
            _write_valid_request(req)
            cfg = tmp / "roles.conf"
            _write_roles_conf(cfg)

            mock_bin = tmp / "mock_bin"
            _write_mock_claude(mock_bin)
            cli_env = {"HOME": str(home), "PATH": f"{mock_bin}:{BASE_PATH}"}

            # 1) Pure H1-shifted milestones output with fenced bash comment
            h1_reply = tmp / "h1-shifted-milestones.md"
            _write_text(
                h1_reply,
                (
                    "# 規劃總覽\n\n"
                    "整體單軌規劃。\n\n"
                    "# 介面契約與共用規範\n\n"
                    "```bash\n"
                    "# keep bash comment intact\n"
                    "echo ok\n"
                    "```\n\n"
                    "# 里程碑清單\n\n"
                    "## M1: 核心實作\n"
                    "- **目標**：建立核心功能\n"
                    "- **前置依賴**：無\n"
                    "- **子任務**：\n"
                    "  - 撰寫腳本與驗證邏輯\n"
                    "- **允許修改檔案**：scripts/core.sh\n"
                    "- **禁止修改檔案**：tests/\n"
                    "- **建議 Builder Tier**：`fast`\n"
                    "- **自動化驗收指令**：`true`\n"
                    "- **對應驗收標準**：AC-1\n\n"
                    "# 平行工作軌與風險控管\n\n"
                    "無平行衝突。\n"
                ),
            )
            prompt_out = tmp / "planner-prompt.txt"
            out_norm = tmp / "normalized-milestones.md"

            p_norm = run_bash(
                [
                    str(INVOKE_PLANNER),
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req),
                    "--output",
                    str(out_norm),
                    "--config",
                    str(cfg),
                ],
                env_overrides={
                    **cli_env,
                    "MOCK_PROMPT_OUT": str(prompt_out),
                    "MOCK_REPLY_FILE": str(h1_reply),
                },
            )
            captured_prompt = prompt_out.read_text(encoding="utf-8")
            # AC-ASSERT: SBX_S04_4 Planner prompt 應包含 # Milestones: 骨架範例並禁止將四個 ## 章節升為單井號 #
            self.assertIn("# Milestones:", captured_prompt)
            self.assertRegex(
                captured_prompt,
                r"(?:不可|禁止|切勿|不要)[^\n]*(?:單井號|單一\s*#|`# `|升為\s*#|降階)",
            )

            # AC-ASSERT: SBX_S04_4 純 H1 偏移里程碑應自動正規化並通過 check-artifacts.sh milestones 回傳 0
            self.assertEqual(p_norm.returncode, 0, p_norm.stderr)
            chk_norm = run_bash([str(CHECK_ARTIFACTS), "milestones", str(out_norm)])
            self.assertEqual(chk_norm.returncode, 0, chk_norm.stderr)

            norm_text = out_norm.read_text(encoding="utf-8")
            # AC-ASSERT: SBX_S04_4 正規化結果應恢復 ## 四固定章節與 ### M1:，且 fenced bash 註解不得被誤改
            for expected_heading in (
                "## 規劃總覽",
                "## 介面契約與共用規範",
                "## 里程碑清單",
                "### M1: 核心實作",
                "## 平行工作軌與風險控管",
            ):
                self.assertIn(expected_heading, norm_text)
            self.assertIn("# keep bash comment intact", norm_text)
            self.assertNotIn("## keep bash comment intact", norm_text)

            # 2) Broken H1 output missing 平行工作軌與風險控管 must still fail and preserve .rejected
            broken_h1_reply = tmp / "broken-h1-milestones.md"
            _write_text(
                broken_h1_reply,
                (
                    "# 規劃總覽\n\n"
                    "整體單軌規劃。\n\n"
                    "# 介面契約與共用規範\n\n"
                    "無。\n\n"
                    "# 里程碑清單\n\n"
                    "## M1: 核心實作\n"
                    "- **目標**：建立核心功能\n"
                    "- **前置依賴**：無\n"
                    "- **子任務**：\n"
                    "  - 撰寫腳本\n"
                    "- **允許修改檔案**：scripts/core.sh\n"
                    "- **禁止修改檔案**：tests/\n"
                    "- **建議 Builder Tier**：`fast`\n"
                    "- **自動化驗收指令**：`true`\n"
                    "- **對應驗收標準**：AC-1\n"
                ),
            )
            out_broken = tmp / "broken-milestones.md"
            p_broken = run_bash(
                [
                    str(INVOKE_PLANNER),
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req),
                    "--output",
                    str(out_broken),
                    "--config",
                    str(cfg),
                ],
                env_overrides={**cli_env, "MOCK_REPLY_FILE": str(broken_h1_reply)},
            )
            broken_rejected = Path(f"{out_broken}.rejected")
            # AC-ASSERT: SBX_S04_4 缺少固定章節之損壞 H1 輸出仍應回傳非 0 並保留 .rejected
            self.assertNotEqual(p_broken.returncode, 0)
            self.assertFalse(out_broken.exists())
            self.assertTrue(
                broken_rejected.is_file(),
                f"missing rejected file: {broken_rejected}",
            )


class SandboxSubtaskCompatP3Regressions(unittest.TestCase):
    """Round-2 regression tests for blocking sublist isolation and raw .rejected preservation."""

    @staticmethod
    def _build_audit_with_issues(issues_body: str) -> str:
        return (
            "# Audit Report\n\n"
            "1. 審查範圍與依據\n\n"
            "審查 scripts/ 腳本。\n\n"
            "2. 驗收標準逐項核對\n\n"
            "- AC-1 已檢查（scripts/a.sh:1）。\n\n"
            "3. 問題清單\n\n"
            f"{issues_body}\n\n"
            "4. 未驗證項目與原因\n\n"
            "無。\n\n"
            "審計結論：需修正\n"
        )

    def test_r1_blocking_list_cannot_borrow_indented_suggestion_or_reminder_evidence(
        self,
    ) -> None:
        cases = (
            (
                "category_tagged_blocking_with_indented_suggestion.md",
                "### [阻塞]\n"
                "- [阻塞] 缺少檢核，沒有證據\n"
                "  - [建議] 可改善（scripts/ok.sh:10）",
            ),
            (
                "standalone_tagged_blocking_with_indented_suggestion.md",
                "- [阻塞] 無證據\n"
                "  - [建議] 可改善（scripts/ok.sh:10）",
            ),
            (
                "category_untagged_blocking_with_indented_reminder.md",
                "### [阻塞]\n"
                "- 無證據\n"
                "  - [領域提醒] 提醒（scripts/ok.sh:10）",
            ),
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            for filename, issues_body in cases:
                with self.subTest(case=filename):
                    report = tmp / filename
                    _write_text(report, self._build_audit_with_issues(issues_body))
                    proc = run_bash([str(CHECK_ARTIFACTS), "audit", str(report)])
                    self.assertEqual(proc.returncode, 1, proc.stdout)
                    self.assertIn("missing structured evidence", proc.stderr)

    def test_r1_planner_h1_shift_failing_validation_preserves_raw_unnormalized_rejected(
        self,
    ) -> None:
        raw_h1_invalid = (
            "# 規劃總覽\n\n"
            "整體單軌規劃。\n\n"
            "# 介面契約與共用規範\n\n"
            "無。\n\n"
            "# 里程碑清單\n\n"
            "## M1: 缺欄位\n"
            "- **目標**：建立核心功能\n"
            "- **前置依賴**：無\n"
            "- **允許修改檔案**：scripts/core.sh\n"
            "- **禁止修改檔案**：tests/\n"
            "- **建議 Builder Tier**：`fast`\n"
            "- **對應驗收標準**：AC-1\n\n"
            "# 平行工作軌與風險控管\n\n"
            "無平行衝突。\n"
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            home = tmp / "home"
            home.mkdir()
            workdir = tmp / "workdir"
            workdir.mkdir()

            req = workdir / "request.md"
            _write_valid_request(req)
            cfg = tmp / "roles.conf"
            _write_roles_conf(cfg)

            mock_bin = tmp / "mock_bin"
            _write_mock_claude(mock_bin)
            reply_file = tmp / "raw-h1-invalid.md"
            _write_text(reply_file, raw_h1_invalid)

            out_plan = tmp / "plan-out.md"
            _write_text(out_plan, "prior\n")

            proc = run_bash(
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
                env_overrides={
                    "HOME": str(home),
                    "PATH": f"{mock_bin}:{BASE_PATH}",
                    "MOCK_REPLY_FILE": str(reply_file),
                },
            )
            rejected = Path(f"{out_plan}.rejected")
            self.assertNotEqual(proc.returncode, 0)
            self.assertEqual(out_plan.read_text(encoding="utf-8"), "prior\n")
            self.assertTrue(rejected.is_file(), f"missing rejected file: {rejected}")
            self.assertEqual(rejected.read_text(encoding="utf-8"), raw_h1_invalid)
            self.assertIn("# 規劃總覽", rejected.read_text(encoding="utf-8"))
            self.assertNotIn("## 規劃總覽", rejected.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
