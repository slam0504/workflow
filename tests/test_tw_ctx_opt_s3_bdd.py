#!/usr/bin/env python3
"""BDD acceptance tests for Teamwork Workflow Context Optimization Stage 3 (docs/acceptance/tw-ctx-opt-s3.md)."""

import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from datetime import datetime, timedelta
from pathlib import Path
from typing import Dict, List, Optional

REPO_ROOT = Path(__file__).resolve().parent.parent
CHECK_STALE_SCRIPT = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "check-stale.sh"
)
SKILL_DOC = REPO_ROOT / "teamwork-workflow" / "skill" / "SKILL.md"
SPEC_DOC = REPO_ROOT / "teamwork-workflow" / "teamwork-spec.md"
ADAPTERS_DOC = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "references" / "runtime-adapters.md"
)
ROLES_DOC = REPO_ROOT / "teamwork-workflow" / "skill" / "references" / "roles.md"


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


def _run_cmd(
    cmd: List[str],
    cwd: Optional[Path] = None,
    env_overrides: Optional[Dict[str, str]] = None,
) -> subprocess.CompletedProcess:
    """Execute a binary directly with a clean environment."""
    return subprocess.run(
        cmd,
        cwd=str(cwd or REPO_ROOT),
        env=_clean_env(env_overrides),
        capture_output=True,
        text=True,
        check=False,
    )


def _write_progress(path: Path, status: str, updated_at: str) -> None:
    """Write a minimal progress.md fixture with Status and Updated-At fields."""
    path.write_text(
        f"# Progress: stage3-test\n"
        f"- **Status**: {status}\n"
        f"- **Updated-At**: {updated_at}\n",
        encoding="utf-8",
    )


class TwCtxOptS3BddTests(unittest.TestCase):
    """BDD acceptance test suite for Teamwork Workflow Context Optimization Stage 3."""

    def _test_id(self) -> str:
        return f"test_tw_ctx_opt_s3_bdd.TwCtxOptS3BddTests::{self._testMethodName}"

    def test_TWS3_S01_1_check_stale_alert_only_silent_normal_states(self) -> None:
        record_data_source(
            "TWS3_S01_1",
            self._test_id(),
            "fake",
            "temp progress.md fixtures (running FRESH, done, waiting-handover) tested with check-stale.sh --alert-only and default mode",
        )
        # AC-ASSERT: TWS3_S01_1 check-stale.sh exists
        self.assertTrue(
            CHECK_STALE_SCRIPT.is_file(), f"missing script: {CHECK_STALE_SCRIPT}"
        )

        now_str = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            fixtures = {
                "running": tmp / "progress-running.md",
                "done": tmp / "progress-done.md",
                "waiting-handover": tmp / "progress-waiting.md",
            }
            for status, path in fixtures.items():
                _write_progress(path, status, now_str)

            for status, path in fixtures.items():
                # Flag after positional file path
                res_after = _run_bash(
                    [
                        str(CHECK_STALE_SCRIPT),
                        str(path),
                        "--alert-only",
                        "--max-minutes",
                        "20",
                    ]
                )
                # AC-ASSERT: TWS3_S01_1 --alert-only after file exits 0 with empty stdout and stderr
                self.assertEqual(
                    res_after.returncode,
                    0,
                    f"{status} failed with --alert-only: stderr={res_after.stderr!r}",
                )
                self.assertEqual(
                    res_after.stdout,
                    "",
                    f"{status} emitted unexpected stdout: {res_after.stdout!r}",
                )
                self.assertEqual(
                    res_after.stderr,
                    "",
                    f"{status} emitted unexpected stderr: {res_after.stderr!r}",
                )

                # Flag before positional file path
                res_before = _run_bash(
                    [str(CHECK_STALE_SCRIPT), "--alert-only", str(path)]
                )
                # AC-ASSERT: TWS3_S01_1 --alert-only before file exits 0 with empty stdout and stderr
                self.assertEqual(
                    res_before.returncode,
                    0,
                    f"{status} failed with leading --alert-only: stderr={res_before.stderr!r}",
                )
                self.assertEqual(res_before.stdout, "")
                self.assertEqual(res_before.stderr, "")

            # Default mode (without --alert-only) preserves original output contract
            res_running = _run_bash(
                [str(CHECK_STALE_SCRIPT), str(fixtures["running"]), "--max-minutes", "20"]
            )
            # AC-ASSERT: TWS3_S01_1 default mode prints FRESH: for active running progress
            self.assertEqual(res_running.returncode, 0, res_running.stderr)
            self.assertIn("FRESH:", res_running.stdout)

            for terminal_status in ("done", "waiting-handover"):
                res_term = _run_bash(
                    [str(CHECK_STALE_SCRIPT), str(fixtures[terminal_status])]
                )
                # AC-ASSERT: TWS3_S01_1 default mode prints OK: for done and waiting-handover
                self.assertEqual(res_term.returncode, 0, res_term.stderr)
                self.assertIn("OK:", res_term.stdout)

    def test_TWS3_S01_2_check_stale_alert_only_stale_and_errors(self) -> None:
        record_data_source(
            "TWS3_S01_2",
            self._test_id(),
            "fake",
            "temp stale (45m old) and malformed progress.md fixtures plus invalid CLI args passed to check-stale.sh --alert-only",
        )
        stale_ts = (datetime.now() - timedelta(minutes=45)).strftime(
            "%Y-%m-%d %H:%M:%S"
        )
        fresh_ts = datetime.now().strftime("%Y-%m-%d %H:%M:%S")

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            stale_file = tmp / "stale-progress.md"
            fresh_file = tmp / "fresh-progress.md"
            empty_file = tmp / "empty-progress.md"
            bad_ts_file = tmp / "bad-ts-progress.md"
            missing_file = tmp / "does-not-exist.md"

            _write_progress(stale_file, "running", stale_ts)
            _write_progress(fresh_file, "running", fresh_ts)
            empty_file.write_text("", encoding="utf-8")
            _write_progress(bad_ts_file, "running", "not-a-date")

            # Stale running progress with --alert-only -> exit 1, empty stdout, STALE: in stderr
            res_stale = _run_bash(
                [
                    str(CHECK_STALE_SCRIPT),
                    str(stale_file),
                    "--alert-only",
                    "--max-minutes",
                    "20",
                ]
            )
            # AC-ASSERT: TWS3_S01_2 stale running progress returns exit 1 with empty stdout and STALE: in stderr
            self.assertEqual(res_stale.returncode, 1)
            self.assertEqual(res_stale.stdout, "")
            self.assertIn("STALE:", res_stale.stderr)

            # Exit 2 error conditions under --alert-only
            exit2_cases = [
                ("missing_file", [str(missing_file), "--alert-only"]),
                ("empty_file", [str(empty_file), "--alert-only"]),
                (
                    "non_numeric_max_minutes",
                    [str(fresh_file), "--alert-only", "--max-minutes", "abc"],
                ),
                (
                    "negative_max_minutes",
                    [str(fresh_file), "--alert-only", "--max-minutes", "-5"],
                ),
                ("unparseable_timestamp", [str(bad_ts_file), "--alert-only"]),
            ]
            for label, args in exit2_cases:
                res = _run_bash([str(CHECK_STALE_SCRIPT), *args])
                # AC-ASSERT: TWS3_S01_2 invalid input or file error returns exit 2 with non-empty stderr
                self.assertEqual(
                    res.returncode,
                    2,
                    f"{label} returned {res.returncode} instead of 2: stderr={res.stderr!r}",
                )
                self.assertTrue(
                    res.stderr.strip(), f"{label} produced empty stderr"
                )

            # Exit 1 usage error conditions (--max-minutes missing value, unknown flag)
            exit1_cases = [
                (
                    "missing_max_minutes_value",
                    [str(fresh_file), "--alert-only", "--max-minutes"],
                ),
                (
                    "unknown_option",
                    [str(fresh_file), "--alert-only", "--no-such-flag"],
                ),
                (
                    "unknown_option_only",
                    [str(fresh_file), "--no-such-flag"],
                ),
            ]
            for label, args in exit1_cases:
                res = _run_bash([str(CHECK_STALE_SCRIPT), *args])
                # AC-ASSERT: TWS3_S01_2 CLI usage error returns exit 1 with non-empty stderr (never silent 0)
                self.assertNotEqual(res.returncode, 0, f"{label} silently exited 0")
                self.assertEqual(
                    res.returncode,
                    1,
                    f"{label} returned {res.returncode} instead of 1: stderr={res.stderr!r}",
                )
                self.assertTrue(
                    res.stderr.strip(), f"{label} produced empty stderr"
                )

    def test_TWS3_S02_1_event_driven_patrol_docs_synced(self) -> None:
        record_data_source(
            "TWS3_S02_1",
            self._test_id(),
            "fake",
            "inspecting SKILL.md, teamwork-spec.md, and references/runtime-adapters.md for event-driven patrol + --alert-only",
        )
        patrol_docs = [SKILL_DOC, SPEC_DOC, ADAPTERS_DOC]
        legacy_patrol_phrases = (
            "啟動週期性巡檢（每 10 分鐘",
            "排程工具每 10 分鐘跑",
            "- **支援主動排程的宿主**：每 10 分鐘執行",
        )

        for doc in patrol_docs:
            # AC-ASSERT: TWS3_S02_1 patrol doc exists
            self.assertTrue(doc.is_file(), f"missing doc: {doc}")
            text = doc.read_text(encoding="utf-8")

            # AC-ASSERT: TWS3_S02_1 doc specifies event-driven patrol, --alert-only, and check-stale.sh
            self.assertIn("事件驅動", text, f"{doc.name} missing 事件驅動")
            self.assertIn("--alert-only", text, f"{doc.name} missing --alert-only")
            self.assertIn("check-stale.sh", text, f"{doc.name} missing check-stale.sh")

            # AC-ASSERT: TWS3_S02_1 doc specifies single-shot timeout fallback and preserves passive/periodic degradation
            self.assertRegex(
                text,
                r"單次[^\n]{0,12}逾時",
                f"{doc.name} missing single-shot timeout fallback wording",
            )
            self.assertIn("被動", text, f"{doc.name} missing passive degradation strategy")
            self.assertTrue(
                "週期" in text or "交接點" in text,
                f"{doc.name} missing periodic/handover degradation strategy",
            )

            # AC-ASSERT: TWS3_S02_1 doc removes legacy fixed 10-minute default patrol wording
            for old_phrase in legacy_patrol_phrases:
                self.assertNotIn(
                    old_phrase,
                    text,
                    f"{doc.name} still contains legacy patrol phrase: {old_phrase}",
                )

    def test_TWS3_S02_2_context_aware_self_succession_docs_synced(self) -> None:
        record_data_source(
            "TWS3_S02_2",
            self._test_id(),
            "fake",
            "inspecting SKILL.md, teamwork-spec.md, and references/roles.md for Context-Aware Self-Succession thresholds",
        )
        succession_docs = [SKILL_DOC, SPEC_DOC, ROLES_DOC]
        legacy_thresholds = (
            "每完成 **2 個里程碑**",
            "每完成 2 個里程碑",
            "超過 **6 次子任務**",
            "超過 6 次子任務",
            ">6 次子任務",
            "超過 **3 輪**",
            ">3 輪修正",
        )

        for doc in succession_docs:
            # AC-ASSERT: TWS3_S02_2 succession doc exists
            self.assertTrue(doc.is_file(), f"missing doc: {doc}")
            text = doc.read_text(encoding="utf-8")

            # AC-ASSERT: TWS3_S02_2 doc includes 3-4 lightweight milestones threshold
            self.assertTrue(
                ("3–4" in text or "3-4" in text) and "輕量里程碑" in text,
                f"{doc.name} missing 3–4 lightweight milestones threshold",
            )
            # AC-ASSERT: TWS3_S02_2 doc includes >8 subtasks threshold
            self.assertRegex(
                text,
                r"(?:>|超過)\s*\*{0,2}8\s*次子任務",
                f"{doc.name} missing >8 subtasks threshold",
            )
            # AC-ASSERT: TWS3_S02_2 doc includes >=2 rejection rounds threshold
            self.assertTrue(
                "2 輪" in text and ("≥" in text or ">=" in text) and "退回" in text,
                f"{doc.name} missing >=2 rejection rounds threshold",
            )
            # AC-ASSERT: TWS3_S02_2 doc includes >55% context usage threshold
            self.assertIn("55%", text, f"{doc.name} missing 55% context usage threshold")
            self.assertRegex(
                text,
                r"(?i)context",
                f"{doc.name} missing context reference alongside 55%",
            )

            # AC-ASSERT: TWS3_S02_2 doc removes legacy fixed Self-Succession thresholds
            for old in legacy_thresholds:
                self.assertNotIn(
                    old,
                    text,
                    f"{doc.name} still contains legacy threshold: {old}",
                )

    def test_TWS3_S03_1_quality_gates_static_checks_and_suites(self) -> None:
        record_data_source(
            "TWS3_S03_1",
            self._test_id(),
            "fake",
            "running doc-size-gate.sh, check-agent-neutrality.sh, bash -n, shellcheck, selftest.sh, test-entries.sh, and no-heredoc check",
        )
        tool_path = (
            os.environ.get("PATH", "")
            if os.name == "nt"
            else f"/opt/homebrew/bin:/usr/local/bin:{os.environ.get('PATH', '')}"
        )
        env_with_brew = {"PATH": tool_path}

        # AC-ASSERT: TWS3_S03_1 check-stale.sh contains no here-doc or here-string (<<)
        stale_src = CHECK_STALE_SCRIPT.read_text(encoding="utf-8")
        self.assertNotIn(
            "<<",
            stale_src,
            "check-stale.sh must not contain here-doc or here-string (<<)",
        )

        checks = [
            (
                "doc-size-gate",
                _run_bash(
                    [str(REPO_ROOT / "workflow-qa" / "doc-size-gate.sh"), "--ci"],
                    env_overrides=env_with_brew,
                ),
            ),
            (
                "check-agent-neutrality",
                _run_bash(
                    [
                        str(REPO_ROOT / "workflow-qa" / "check-agent-neutrality.sh"),
                        "--ci",
                    ],
                    env_overrides=env_with_brew,
                ),
            ),
            (
                "bash-n-check-stale",
                _run_bash(
                    ["-n", str(CHECK_STALE_SCRIPT)],
                    env_overrides=env_with_brew,
                ),
            ),
            (
                "shellcheck-check-stale",
                _run_cmd(
                    ["shellcheck", "-S", "warning", str(CHECK_STALE_SCRIPT)],
                    env_overrides=env_with_brew,
                ),
            ),
            (
                "selftest",
                _run_bash(
                    [str(REPO_ROOT / "teamwork-workflow" / "tests" / "selftest.sh")],
                    env_overrides=env_with_brew,
                ),
            ),
            (
                "test-entries",
                _run_bash(
                    [str(REPO_ROOT / "teamwork-workflow" / "tests" / "test-entries.sh")],
                    env_overrides=env_with_brew,
                ),
            ),
        ]

        for label, res in checks:
            # AC-ASSERT: TWS3_S03_1 quality gate / static check / regression suite exits 0
            self.assertEqual(
                res.returncode,
                0,
                f"{label} failed (rc={res.returncode}):\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}",
            )


if __name__ == "__main__":
    unittest.main()
