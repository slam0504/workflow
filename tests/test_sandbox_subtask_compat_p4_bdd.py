#!/usr/bin/env python3
"""BDD acceptance tests for sandbox-subtask-compat Phase 4 (SBX_S05)."""

from __future__ import annotations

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

CORE_DOC_PATHS = (
    "teamwork-workflow/skill/SKILL.md",
    "teamwork-workflow/skill/references/runtime-adapters.md",
    "teamwork-workflow/teamwork-spec.md",
    "README.md",
)

AFFECTED_SH_SCRIPTS = (
    "install.sh",
    "uninstall.sh",
    "lib/workflow-common.sh",
    "lib/wf-dispatch.sh",
    "lib/installer-lib.sh",
    "locales/en.sh",
    "locales/zh-TW.sh",
    "teamwork-workflow/skill/scripts/invoke-planner.sh",
    "teamwork-workflow/skill/scripts/invoke-auditor.sh",
    "teamwork-workflow/skill/scripts/invoke-swarm.sh",
    "teamwork-workflow/skill/scripts/check-artifacts.sh",
    "git-branch-workflow/skill/scripts/invoke-reviewer.sh",
)

QUALITY_AND_TEST_SUITES = (
    ["workflow-qa/doc-size-gate.sh", "--ci"],
    ["workflow-qa/check-agent-neutrality.sh", "--ci"],
    ["teamwork-workflow/tests/test-entries.sh"],
    ["teamwork-workflow/tests/selftest.sh"],
    ["tests/test-installer.sh"],
    ["tests/test-uninstall.sh"],
)


class SandboxSubtaskCompatP4BddTests(unittest.TestCase):
    """BDD acceptance tests for Phase 4 documentation sync and quality gates."""

    def _test_id(self) -> str:
        return (
            "test_sandbox_subtask_compat_p4_bdd.SandboxSubtaskCompatP4BddTests::"
            f"{self._testMethodName}"
        )

    def test_SBX_S05_1_core_docs_sync_sandbox_subtask_copy_plan_workdir_and_redaction(
        self,
    ) -> None:
        record_data_source(
            "SBX_S05_1",
            self._test_id(),
            "fake",
            "reading repository core markdown documentation files to verify synchronized sandbox subtask, project copy, plan audit, common parent workdir, redaction, and anti-self-review clauses",
        )

        missing_clauses: list[str] = []

        for rel_path in CORE_DOC_PATHS:
            doc_path = REPO_ROOT / rel_path
            self.assertTrue(
                doc_path.is_file(),
                f"Core documentation file must exist: {rel_path}",
            )
            content = doc_path.read_text(encoding="utf-8")

            # AC-ASSERT: SBX_S05_1 (a) each core doc documents --isolation and host-subtask sandbox flags
            if "--isolation" not in content or "host-subtask" not in content:
                missing_clauses.append(
                    f"{rel_path}: missing (a) --isolation / host-subtask"
                )

            # AC-ASSERT: SBX_S05_1 (b) each core doc documents --project-dir and --copy, and README drops legacy no-copy claim
            if "--project-dir" not in content or "--copy" not in content:
                missing_clauses.append(
                    f"{rel_path}: missing (b) --project-dir / --copy"
                )
            if rel_path == "README.md" and "不支援複製檔案安裝" in content:
                missing_clauses.append(
                    f"{rel_path}: still contains legacy '不支援複製檔案安裝'"
                )

            # AC-ASSERT: SBX_S05_1 (c) each core doc documents --mode plan audit mode
            if "--mode plan" not in content:
                missing_clauses.append(f"{rel_path}: missing (c) --mode plan")

            # AC-ASSERT: SBX_S05_1 (d) each core doc documents common parent --workdir guidance
            has_common_parent_workdir = bool(
                re.search(
                    r"共同上層[^\n]*--workdir|--workdir[^\n]*共同上層",
                    content,
                )
                or ("共同上層" in content and "--workdir" in content)
            )
            if not has_common_parent_workdir:
                missing_clauses.append(
                    f"{rel_path}: missing (d) 共同上層 + --workdir guidance"
                )

            # AC-ASSERT: SBX_S05_1 (e) each core doc enforces secret redaction (key/location only, never raw value) and omits private domains
            has_redaction = bool(
                re.search(r"(?:敏感|機密|憑證)", content)
                and re.search(r"(?:鍵名|去識別化)", content)
                and re.search(
                    r"(?:不印|不得輸出|不輸出|禁止輸出)[^\n]*(?:原值|明文)",
                    content,
                )
            )
            if not has_redaction:
                missing_clauses.append(
                    f"{rel_path}: missing (e) secret scan redaction rule (鍵名/去識別化 + 不印原值)"
                )
            if "swissknife" in content.lower():
                missing_clauses.append(
                    f"{rel_path}: contains private company domain 'swissknife'"
                )

            # AC-ASSERT: SBX_S05_1 (f) each core doc preserves independent readonly and anti-self-review guardrails
            has_anti_self_review = (
                "唯讀" in content
                and bool(
                    re.search(
                        r"禁止[^\n]*同[^\n]*(?:對話|session)[^\n]*自(?:我)?審",
                        content,
                    )
                )
            )
            if not has_anti_self_review:
                missing_clauses.append(
                    f"{rel_path}: missing (f) independent 唯讀 & anti-self-review guardrail"
                )

        # AC-ASSERT: SBX_S05_1 all four core docs satisfy clauses (a)-(f) without discrepancies
        self.assertEqual(
            [],
            missing_clauses,
            "Core documentation synchronization gaps detected:\n- "
            + "\n- ".join(missing_clauses),
        )

    def test_SBX_S05_2_static_no_heredoc_doc_gates_and_core_suites_green(self) -> None:
        record_data_source(
            "SBX_S05_2",
            self._test_id(),
            "fake",
            "executing /bin/bash -n, static << check, doc-size-gate.sh, check-agent-neutrality.sh, and existing core shell test suites",
        )

        for rel_path in AFFECTED_SH_SCRIPTS:
            script_path = REPO_ROOT / rel_path
            self.assertTrue(
                script_path.is_file(),
                f"Expected shell script must exist: {rel_path}",
            )

            # AC-ASSERT: SBX_S05_2 every affected .sh script passes /bin/bash -n syntax check
            syntax_proc = subprocess.run(
                ["/bin/bash", "-n", str(script_path)],
                cwd=str(REPO_ROOT),
                env=clean_subprocess_env(),
                text=True,
                encoding="utf-8",
                errors="replace",
                capture_output=True,
                check=False,
            )
            self.assertEqual(
                0,
                syntax_proc.returncode,
                f"/bin/bash -n failed for {rel_path}:\n{syntax_proc.stderr}",
            )

            # AC-ASSERT: SBX_S05_2 static no-heredoc check across all 12 affected .sh scripts
            script_text = script_path.read_text(encoding="utf-8")
            self.assertNotIn(
                "<<",
                script_text,
                f"{rel_path} must not contain '<<'",
            )

        # AC-ASSERT: SBX_S05_2 doc-size-gate.sh --ci, check-agent-neutrality.sh --ci, and all four core suites exit 0
        with tempfile.TemporaryDirectory() as tmp_dir:
            for cmd_args in QUALITY_AND_TEST_SUITES:
                proc = run_bash(
                    cmd_args,
                    cwd=REPO_ROOT,
                    env_overrides={"WORKFLOW_TEST_TMP": tmp_dir},
                )
                self.assertEqual(
                    0,
                    proc.returncode,
                    f"{' '.join(cmd_args)} failed with exit {proc.returncode}:\n"
                    f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )


class SandboxSubtaskCompatP4Regressions(unittest.TestCase):
    """Regression checks ensuring auto fallback docs match runtime behavior."""

    def test_auto_fallback_docs_only_claim_missing_cli_not_no_network(self) -> None:
        for rel_path in CORE_DOC_PATHS:
            content = (REPO_ROOT / rel_path).read_text(encoding="utf-8")
            self.assertIsNone(
                re.search(r"無網路[^\n]*自動(?:降級|切換)", content),
                f"{rel_path} must not claim automatic fallback on no-network",
            )
            self.assertIsNotNone(
                re.search(
                    r"(?:缺外部|無)[^\n]*CLI[^\n]*(?:自動降級|走\s*`?host-subtask`?)",
                    content,
                ),
                f"{rel_path} must document fallback to host-subtask when external CLI is missing",
            )
            if rel_path != "teamwork-workflow/skill/SKILL.md":
                self.assertIn(
                    "缺外部 CLI 時自動降級",
                    content,
                    f"{rel_path} must state auto falls back only when external CLI is missing",
                )
                self.assertRegex(
                    content,
                    r"(?:網路受限|封鎖網路)[^\n]*明確指定\s*`host-subtask`",
                    f"{rel_path} must advise explicitly specifying host-subtask when network is blocked",
                )


if __name__ == "__main__":
    unittest.main()
