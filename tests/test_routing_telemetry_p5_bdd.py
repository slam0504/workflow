#!/usr/bin/env python3
"""BDD acceptance tests for routing-telemetry Phase 5 (WFRT_S05_1..S05_2)."""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import unittest
import uuid
from pathlib import Path
from typing import Any, Dict, List, Optional

TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

from _wfl0_helpers import clean_subprocess_env, record_data_source

WORKTREE_ROOT = TESTS_DIR.parent
SCRIPTS_DIR = WORKTREE_ROOT / "teamwork-workflow" / "skill" / "scripts"
INIT_RUN_SH = SCRIPTS_DIR / "init-run.sh"
PRE_AUDIT_SH = SCRIPTS_DIR / "pre-audit.sh"
CHECK_ARTIFACTS_SH = SCRIPTS_DIR / "check-artifacts.sh"
STATE_GATE_PY = SCRIPTS_DIR / "l0-state-gate.py"
MANUAL_DOC = (
    WORKTREE_ROOT / "teamwork-workflow" / "skill" / "docs" / "routing-telemetry.md"
)
INTEGRATION_RUN_SH = (
    WORKTREE_ROOT / "tests" / "integration" / "routing_telemetry" / "run.sh"
)
SCRATCH_ROOT = WORKTREE_ROOT / ".scratch"

REVIEW_PACK_END = "<<<審查包結束>>>"
TELEMETRY_HEADING = "### 路由遙測"
TASK_ID_REGEX = "^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$"

_GIT_ENV_VARS = (
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_COMMON_DIR",
    "GIT_INDEX_FILE",
    "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
    "GIT_CONFIG_PARAMETERS",
    "GIT_CONFIG_COUNT",
)


def _isolated_env() -> Dict[str, str]:
    env = clean_subprocess_env()
    for key in _GIT_ENV_VARS:
        env.pop(key, None)
    return env


def _run_bash(
    args: List[str], cwd: Optional[Path] = None
) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["/bin/bash", *args],
        cwd=str(cwd or WORKTREE_ROOT),
        env=_isolated_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _run_state_gate(args: List[str]) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, "-B", str(STATE_GATE_PY), *args],
        cwd=str(WORKTREE_ROOT),
        env=_isolated_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _run_git(repo_dir: Path, args: List[str]) -> subprocess.CompletedProcess:
    env = _isolated_env()
    env["GIT_CONFIG_NOSYSTEM"] = "1"
    env["GIT_CONFIG_GLOBAL"] = "/dev/null"
    proc = subprocess.run(
        ["git", "-C", str(repo_dir), *args],
        cwd=str(repo_dir),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )
    if proc.returncode != 0:
        raise AssertionError(
            f"git {' '.join(args)} failed ({proc.returncode}):\n"
            f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc


def _write_json(path: Path, payload: Dict[str, Any]) -> Path:
    path.write_text(
        json.dumps(payload, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    return path


def _init_synthetic_repo(repo_dir: Path) -> Path:
    repo_dir.mkdir(parents=True, exist_ok=True)
    (repo_dir / "README.md").write_text("# Synthetic Repo\n", encoding="utf-8")
    _run_git(repo_dir, ["init"])
    _run_git(repo_dir, ["add", "README.md"])
    _run_git(
        repo_dir,
        [
            "-c",
            "user.name=Test",
            "-c",
            "user.email=test@example.local",
            "commit",
            "-m",
            "init",
        ],
    )
    return repo_dir


def _write_synthetic_milestones(path: Path) -> Path:
    path.write_text(
        "# Synthetic Milestones\n\n"
        "### M1: Synthetic E2E\n"
        "- **目標**：Synthetic milestone for end-to-end routing telemetry loop\n"
        "- **允許修改檔案**：`README.md`\n",
        encoding="utf-8",
    )
    return path


def _extract_telemetry_section(pack_text: str) -> str:
    if REVIEW_PACK_END not in pack_text:
        raise AssertionError(f"review-pack missing sentinel {REVIEW_PACK_END!r}")
    if TELEMETRY_HEADING not in pack_text:
        raise AssertionError(f"review-pack missing heading {TELEMETRY_HEADING!r}")
    heading_idx = pack_text.index(TELEMETRY_HEADING)
    end_idx = pack_text.index(REVIEW_PACK_END)
    if heading_idx >= end_idx:
        raise AssertionError(
            f"{TELEMETRY_HEADING!r} must appear before {REVIEW_PACK_END!r}"
        )
    tail = pack_text[heading_idx:end_idx]
    lines = tail.splitlines()
    section_lines: List[str] = [lines[0]]
    for line in lines[1:]:
        if re.match(r"^#{2,3}\s+", line):
            break
        section_lines.append(line)
    return "\n".join(section_lines)


class RoutingTelemetryP5BddTests(unittest.TestCase):
    """BDD acceptance tests for WFRT_S05 daily E2E loop, manual doc, and QA gates."""

    def setUp(self) -> None:
        self._scratch_dirs: List[Path] = []
        self._scratch_existed = SCRATCH_ROOT.exists()

    def tearDown(self) -> None:
        for path in reversed(self._scratch_dirs):
            shutil.rmtree(path, ignore_errors=True)
        if not self._scratch_existed and SCRATCH_ROOT.is_dir():
            try:
                if not any(SCRATCH_ROOT.iterdir()):
                    SCRATCH_ROOT.rmdir()
            except OSError:
                pass

    def _new_scratch_dir(self, prefix: str) -> Path:
        SCRATCH_ROOT.mkdir(parents=True, exist_ok=True)
        target = SCRATCH_ROOT / f"{prefix}-{uuid.uuid4().hex[:8]}"
        target.mkdir(parents=True, exist_ok=True)
        self._scratch_dirs.append(target)
        return target

    def _test_id(self) -> str:
        return (
            "test_routing_telemetry_p5_bdd.RoutingTelemetryP5BddTests"
            f"::{self._testMethodName}"
        )

    def test_WFRT_S05_1_e2e_daily_loop_consistency_and_manual_doc(self) -> None:
        record_data_source(
            "WFRT_S05_1",
            self._test_id(),
            "fake",
            "Isolated synthetic git repo & run-dir under .scratch running init-run.sh -> pre-audit.sh -> summarize --json plus manual doc & integration run.sh checks",
        )
        scratch = self._new_scratch_dir("wfrt-s05-1")
        synth_repo = _init_synthetic_repo(scratch / "synth-repo")
        milestones = _write_synthetic_milestones(scratch / "milestones.md")
        run_dir = scratch / "run-e2e"
        task_id = "e2e-topic-1"

        low_json = _write_json(
            scratch / "triage-low.json",
            {
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.1,
                "coverage_gap": 0.1,
                "risk_tags": [],
            },
        )
        tripped_json = _write_json(
            scratch / "breaker-tripped.json",
            {
                "state": "closed",
                "consecutive_failures": 3,
                "outcome": "failure",
            },
        )

        # 1. End-to-end daily loop: init-run.sh -> pre-audit.sh -> summarize --json
        proc_init = _run_bash(
            [
                str(INIT_RUN_SH),
                "--triage-input",
                str(low_json),
                "--adopted-route",
                "standard",
                str(run_dir),
                task_id,
                str(synth_repo),
            ]
        )
        self.assertEqual(
            proc_init.returncode,
            0,
            f"init-run.sh failed ({proc_init.returncode}):\n"
            f"STDOUT:\n{proc_init.stdout}\nSTDERR:\n{proc_init.stderr}",
        )

        telemetry_file = run_dir / "routing-telemetry.jsonl"
        review_pack = run_dir / "review-pack.md"

        proc_audit = _run_bash(
            [
                str(PRE_AUDIT_SH),
                "--workdir",
                str(synth_repo),
                "--milestones",
                str(milestones),
                "--milestone",
                "M1",
                "--round",
                "1",
                "--verify-cmd",
                "true",
                "--output",
                str(review_pack),
                "--telemetry-file",
                str(telemetry_file),
                "--telemetry-allowed-root",
                str(run_dir),
                "--breaker-input",
                str(tripped_json),
                "--task-id",
                task_id,
                "--record-outcome",
                "escalated",
            ]
        )
        self.assertEqual(
            proc_audit.returncode,
            0,
            f"pre-audit.sh failed ({proc_audit.returncode}):\n"
            f"STDOUT:\n{proc_audit.stdout}\nSTDERR:\n{proc_audit.stderr}",
        )

        proc_sum = _run_state_gate(
            [
                "telemetry",
                "summarize",
                "--json",
                "--allowed-root",
                str(run_dir),
                "--file",
                str(telemetry_file),
            ]
        )
        self.assertEqual(
            proc_sum.returncode,
            0,
            f"telemetry summarize failed ({proc_sum.returncode}):\n"
            f"STDOUT:\n{proc_sum.stdout}\nSTDERR:\n{proc_sum.stderr}",
        )
        summary = json.loads(proc_sum.stdout)

        # Verify JSONL events directly
        self.assertTrue(telemetry_file.is_file(), f"missing {telemetry_file}")
        raw_lines = [
            ln
            for ln in telemetry_file.read_text(encoding="utf-8").splitlines()
            if ln.strip()
        ]
        events = [json.loads(ln) for ln in raw_lines]
        self.assertEqual(len(events), 3, f"expected 3 events in JSONL, got {events!r}")
        self.assertEqual(
            [ev.get("event_type") for ev in events],
            ["triage", "breaker", "outcome"],
        )
        self.assertTrue(all(ev.get("task_id") == task_id for ev in events))
        self.assertEqual(events[0].get("l0_route"), "fast")
        self.assertEqual(events[0].get("adopted_route"), "standard")
        self.assertIs(events[1].get("should_trip"), True)
        self.assertIs(events[1].get("executed_abort"), False)
        self.assertEqual(events[2].get("result"), "escalated")

        # AC-ASSERT: WFRT_S05_1 JSONL、review-pack.md 與 summarize --json 同一快照數值完全一致且通過 check-artifacts.sh
        self.assertEqual(summary["state"], "available")
        self.assertEqual(summary["event_count"], 3)
        self.assertEqual(summary["task_count"], 1)
        self.assertEqual(summary["triage_count"], 1)
        self.assertEqual(summary["breaker_event_count"], 1)
        self.assertEqual(summary["outcome_count"], 1)
        self.assertEqual(
            summary["l0_route_distribution"],
            {"fast": 1, "standard": 0, "mcts": 0},
        )
        self.assertEqual(
            summary["adopted_route_distribution"],
            {"fast": 0, "standard": 1, "mcts": 0},
        )
        self.assertEqual(summary["breaker_recommend_count"], 1)
        self.assertEqual(summary["downgrade_violations"], 0)
        self.assertIs(summary["executed_abort_all_false"], True)

        pack_text = review_pack.read_text(encoding="utf-8")
        tel_section = _extract_telemetry_section(pack_text)
        expected_lines = [
            "- state: available",
            "- event_count: 3",
            "- task_count: 1",
            "- triage_count: 1",
            "- breaker_event_count: 1",
            "- outcome_count: 1",
            "- l0_route_distribution: fast=1, standard=0, mcts=0",
            "- adopted_route_distribution: fast=0, standard=1, mcts=0",
            "- breaker_recommend_count: 1",
            "- downgrade_violations: 0",
            "- executed_abort_all_false: true",
        ]
        for expected_line in expected_lines:
            self.assertIn(
                expected_line,
                tel_section,
                f"review-pack telemetry section missing {expected_line!r}:\n{tel_section}",
            )

        proc_chk = _run_bash([str(CHECK_ARTIFACTS_SH), "review-pack", str(review_pack)])
        self.assertEqual(
            proc_chk.returncode,
            0,
            f"check-artifacts.sh review-pack failed ({proc_chk.returncode}):\n"
            f"STDOUT:\n{proc_chk.stdout}\nSTDERR:\n{proc_chk.stderr}",
        )

        # 2. Verify operation manual exists and documents required contracts
        # AC-ASSERT: WFRT_S05_1 新操作手冊存在並載明責任角色、呼叫時點、task_id 規則、每任務獨立 run-dir、全等級禁降級與 2A recommend-only 且無本機路徑
        self.assertTrue(
            MANUAL_DOC.is_file(),
            f"missing operation manual at {MANUAL_DOC}",
        )
        doc_text = MANUAL_DOC.read_text(encoding="utf-8")
        self.assertIn("init-run.sh", doc_text)
        self.assertIn("pre-audit.sh", doc_text)
        self.assertIn("orchestrator", doc_text.lower())
        self.assertIn("triage", doc_text.lower())
        self.assertIn("breaker", doc_text.lower())
        self.assertIn("outcome", doc_text.lower())
        self.assertIn("task_id", doc_text)
        self.assertIn(TASK_ID_REGEX, doc_text)
        self.assertIn("<run-dir>", doc_text)
        self.assertTrue(
            "禁降級" in doc_text
            or "不可降級" in doc_text
            or "不得降級" in doc_text
            or "downgrade" in doc_text.lower(),
            "manual must document no-downgrade invariant",
        )
        self.assertTrue(
            "recommend-only" in doc_text.lower() or "2a" in doc_text.lower(),
            "manual must document 2A recommend-only semantics",
        )
        self.assertRegex(
            doc_text,
            re.compile(r"executed_abort[`\"':\s=]+false", re.IGNORECASE),
        )
        self.assertNotIn("/" + "Users/", doc_text)
        self.assertNotIn("/" + "home/", doc_text)

        # 3. Verify and run tests/integration/routing_telemetry/run.sh
        self.assertTrue(
            INTEGRATION_RUN_SH.is_file(),
            f"missing integration runner at {INTEGRATION_RUN_SH}",
        )
        proc_int = _run_bash([str(INTEGRATION_RUN_SH)])
        self.assertEqual(
            proc_int.returncode,
            0,
            f"integration run.sh failed ({proc_int.returncode}):\n"
            f"STDOUT:\n{proc_int.stdout}\nSTDERR:\n{proc_int.stderr}",
        )

    def test_WFRT_S05_2_quality_gates_and_l0_regressions(self) -> None:
        record_data_source(
            "WFRT_S05_2",
            self._test_id(),
            "fake",
            "Existing repo quality gates (doc-size-gate, check-agent-neutrality) and L0 triage/breaker regression suites",
        )
        gates = [
            "workflow-qa/doc-size-gate.sh --ci",
            "workflow-qa/check-agent-neutrality.sh --ci",
            "tests/triage/run.sh",
            "tests/breaker/run.sh",
        ]
        # AC-ASSERT: WFRT_S05_2 既有文件大小、Agent 中立性與 L0 triage/breaker 四項守門全數通過 exit 0
        for cmd_str in gates:
            parts = cmd_str.split()
            proc = _run_bash(parts, cwd=WORKTREE_ROOT)
            self.assertEqual(
                proc.returncode,
                0,
                f"[{cmd_str}] expected exit 0, got {proc.returncode}\n"
                f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
            )


if __name__ == "__main__":
    unittest.main()
