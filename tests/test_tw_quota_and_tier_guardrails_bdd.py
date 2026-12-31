#!/usr/bin/env python3
"""BDD acceptance tests for Teamwork Quota and Tier Guardrails (docs/acceptance/tw-quota-and-tier-guardrails.md)."""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import unittest
from pathlib import Path
from typing import Dict, List, Optional

REPO_ROOT = Path(__file__).resolve().parent.parent
ADAPTERS_DOC = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "references" / "runtime-adapters.md"
)
TW_SKILL_DOC = REPO_ROOT / "teamwork-workflow" / "skill" / "SKILL.md"
TW_SPEC_DOC = REPO_ROOT / "teamwork-workflow" / "teamwork-spec.md"
GBW_SKILL_DOC = REPO_ROOT / "git-branch-workflow" / "skill" / "SKILL.md"


def record_data_source(case_id: str, test_id: str, mode: str, detail: str) -> None:
    """Append a data-source usage record to $AC_RUN_DIR/data-sources.jsonl if set."""
    run_dir = os.environ.get("AC_RUN_DIR")
    if not run_dir:
        return
    row = {"case": case_id, "test": test_id, "mode": mode, "detail": detail}
    with (Path(run_dir) / "data-sources.jsonl").open(
        "a", encoding="utf-8", newline="\n"
    ) as f:
        f.write(json.dumps(row, ensure_ascii=False) + "\n")


def _clean_env(overrides: Optional[Dict[str, str]] = None) -> Dict[str, str]:
    """Build a subprocess environment free of ambient locale or workflow overrides."""
    env = os.environ.copy()
    for key in (
        "WORKFLOW_LANG",
        "LC_ALL",
        "LC_MESSAGES",
        "LANG",
        "WORKFLOW_LOCALES_DIR",
        "WORKFLOW_HOME",
        "WORKFLOW_CONFIG",
        "XDG_CONFIG_HOME",
        "WORKFLOW_AGENTS_DIR",
    ):
        env.pop(key, None)
    for k in list(env):
        if k.startswith("WORKFLOW_SKILLS_DIR_"):
            env.pop(k, None)
    if overrides:
        env.update(overrides)
    return env


def _bash_bin() -> str:
    """Return /bin/bash on POSIX when present, otherwise resolve bash from PATH."""
    if os.name != "nt" and os.path.exists("/bin/bash"):
        return "/bin/bash"
    return shutil.which("bash") or "/bin/bash"


def _run_bash(
    args: List[str],
    cwd: Optional[Path] = None,
    env_overrides: Optional[Dict[str, str]] = None,
) -> subprocess.CompletedProcess:
    """Execute a command via /bin/bash with a clean environment."""
    return subprocess.run(
        [_bash_bin(), *args],
        cwd=str(cwd or REPO_ROOT),
        env=_clean_env(env_overrides),
        capture_output=True,
        text=True,
        check=False,
    )


class TwQuotaAndTierGuardrailsBddTests(unittest.TestCase):
    """BDD acceptance test suite for Teamwork quota, tier, single-track, and succession guardrails."""

    def _test_id(self) -> str:
        return (
            "test_tw_quota_and_tier_guardrails_bdd."
            f"TwQuotaAndTierGuardrailsBddTests::{self._testMethodName}"
        )

    def test_TWQG_S01_1_explicit_subagent_model_no_default_inherit(self) -> None:
        record_data_source(
            "TWQG_S01_1",
            self._test_id(),
            "fake",
            "reading teamwork-workflow/skill/references/runtime-adapters.md and teamwork-workflow/skill/SKILL.md",
        )
        adapters_text = ADAPTERS_DOC.read_text(encoding="utf-8")
        tw_skill_text = TW_SKILL_DOC.read_text(encoding="utf-8")

        # AC-ASSERT: TWQG_S01_1 runtime-adapters.md requires explicit model parameter for non-default native subagent dispatch and forbids inherit
        self.assertRegex(
            adapters_text,
            r"非\s*`?default`?\s*等級[^\n]*(?:顯式|明確)[^\n]*模型參數",
            "runtime-adapters.md must require explicit model parameter for non-default subagent dispatch",
        )
        self.assertIn(
            "inherit",
            adapters_text,
            "runtime-adapters.md must explicitly prohibit leaving default inherit",
        )
        self.assertRegex(
            adapters_text,
            r"(?:不得|禁止|禁)[^\n]*inherit",
            "runtime-adapters.md must forbid default inherit on non-default native subagents",
        )
        for model_token in ('"flash"', '"flash_lite"', '"pro"'):
            self.assertIn(
                model_token,
                adapters_text,
                f"runtime-adapters.md missing AGY model mapping {model_token}",
            )

        # AC-ASSERT: TWQG_S01_1 SKILL.md requires explicit tier-based model selection and forbids fast inheriting main session model
        self.assertRegex(
            tw_skill_text,
            r"顯式依\s*`?tier`?\s*指定模型",
            "teamwork-workflow/skill/SKILL.md must require explicit tier-based model specification",
        )
        self.assertRegex(
            tw_skill_text,
            r"禁[^\n]*`?fast`?\s*繼承主\s*session\s*模型",
            "teamwork-workflow/skill/SKILL.md must forbid letting fast inherit the main session model",
        )

    def test_TWQG_S02_1_auditor_risk_tier_and_single_track_guardrail(self) -> None:
        record_data_source(
            "TWQG_S02_1",
            self._test_id(),
            "fake",
            "reading teamwork-workflow/skill/SKILL.md, teamwork-workflow/teamwork-spec.md, and git-branch-workflow/skill/SKILL.md",
        )
        tw_skill_text = TW_SKILL_DOC.read_text(encoding="utf-8")
        tw_spec_text = TW_SPEC_DOC.read_text(encoding="utf-8")
        gbw_skill_text = GBW_SKILL_DOC.read_text(encoding="utf-8")

        for doc_name, text in (
            ("teamwork-workflow/skill/SKILL.md", tw_skill_text),
            ("teamwork-workflow/teamwork-spec.md", tw_spec_text),
        ):
            # AC-ASSERT: TWQG_S02_1 teamwork docs specify --tier fast for low-risk milestone audit and default/high for Plan/high-risk/Final audit
            self.assertIn(
                "--tier fast",
                text,
                f"{doc_name} missing '--tier fast' guidance for low-risk milestone audit",
            )
            self.assertRegex(
                text,
                r"低風險里程碑[^\n]*--tier fast",
                f"{doc_name} must link low-risk milestone audit with --tier fast",
            )
            self.assertRegex(
                text,
                r"Plan[^\n]*高風險[^\n]*Final[^\n]*(?:default|high)",
                f"{doc_name} must keep Plan/high-risk/Final audit on default/high",
            )

        for doc_name, text in (
            ("teamwork-workflow/skill/SKILL.md", tw_skill_text),
            ("teamwork-workflow/teamwork-spec.md", tw_spec_text),
            ("git-branch-workflow/skill/SKILL.md", gbw_skill_text),
        ):
            # AC-ASSERT: TWQG_S02_1 docs enforce single-track independent read-only review without duplicate stacking or omission
            self.assertRegex(
                text,
                r"單軌獨立唯讀把關",
                f"{doc_name} missing single-track independent read-only guardrail",
            )
            self.assertRegex(
                text,
                r"不(?:重複疊審|重複疊跑)[^\n]*不(?:省略審查|得省略)",
                f"{doc_name} must forbid both duplicate review stacking and omitting review",
            )

    def test_TWQG_S03_1_self_succession_checkpoint_on_milestone_pass(self) -> None:
        record_data_source(
            "TWQG_S03_1",
            self._test_id(),
            "fake",
            "reading teamwork-workflow/skill/SKILL.md and teamwork-workflow/teamwork-spec.md milestone pass checkpoints",
        )
        tw_skill_text = TW_SKILL_DOC.read_text(encoding="utf-8")
        tw_spec_text = TW_SPEC_DOC.read_text(encoding="utf-8")

        for doc_name, text in (
            ("teamwork-workflow/skill/SKILL.md", tw_skill_text),
            ("teamwork-workflow/teamwork-spec.md", tw_spec_text),
        ):
            # AC-ASSERT: TWQG_S03_1 milestone pass updating progress.md enforces Self-Succession threshold check and handover without pushing through
            self.assertRegex(
                text,
                r"審計結論：通過[^\n]*更新\s*`?progress\.md`?[^\n]*Self-Succession\s*門檻",
                f"{doc_name} must require checking Self-Succession thresholds when updating progress.md on audit pass",
            )
            self.assertRegex(
                text,
                r"handover\.md[^\n]*(?:換實例|開新對話)[^\n]*不得硬撐",
                f"{doc_name} must require producing handover.md and switching/starting a new session rather than pushing through",
            )

    def test_TWQG_S04_1_quality_gates_and_selftest_pass(self) -> None:
        record_data_source(
            "TWQG_S04_1",
            self._test_id(),
            "fake",
            "executing workflow-qa/doc-size-gate.sh --ci, workflow-qa/check-agent-neutrality.sh --ci, and teamwork-workflow/tests/selftest.sh",
        )
        checks = [
            (
                "doc-size-gate",
                _run_bash(
                    [str(REPO_ROOT / "workflow-qa" / "doc-size-gate.sh"), "--ci"]
                ),
            ),
            (
                "check-agent-neutrality",
                _run_bash(
                    [
                        str(REPO_ROOT / "workflow-qa" / "check-agent-neutrality.sh"),
                        "--ci",
                    ]
                ),
            ),
            (
                "selftest",
                _run_bash(
                    [str(REPO_ROOT / "teamwork-workflow" / "tests" / "selftest.sh")]
                ),
            ),
        ]
        for label, res in checks:
            # AC-ASSERT: TWQG_S04_1 QA gate and selftest exit 0
            self.assertEqual(
                res.returncode,
                0,
                f"{label} failed (rc={res.returncode}):\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}",
            )


if __name__ == "__main__":
    unittest.main()
