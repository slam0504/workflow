#!/usr/bin/env python3
"""BDD acceptance tests for routing-telemetry Phase 4 (WFRT_S04_1..S04_2)."""

from __future__ import annotations

import hashlib
import json
import re
import shutil
import subprocess
import sys
import unittest
import uuid
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

from _wfl0_helpers import clean_subprocess_env, record_data_source

WORKTREE_ROOT = TESTS_DIR.parent
SCRIPTS_DIR = WORKTREE_ROOT / "teamwork-workflow" / "skill" / "scripts"
PRE_AUDIT_SH = SCRIPTS_DIR / "pre-audit.sh"
CHECK_ARTIFACTS_SH = SCRIPTS_DIR / "check-artifacts.sh"
SCRATCH_ROOT = WORKTREE_ROOT / ".scratch"
CIRCUIT_BREAKER_TRACE_DIR = SCRATCH_ROOT / "circuit-breaker"

REVIEW_PACK_END = "<<<審查包結束>>>"
TELEMETRY_HEADING = "### 路由遙測"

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


def _run_bash(args: List[str], cwd: Optional[Path] = None) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["/bin/bash", *args],
        cwd=str(cwd or WORKTREE_ROOT),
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
            f"git {' '.join(args)} failed ({proc.returncode}):\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc


def _sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _snapshot_dir(path: Path) -> Optional[List[Tuple[str, str]]]:
    if not path.exists():
        return None
    entries: List[Tuple[str, str]] = []
    for item in sorted(path.rglob("*")):
        rel = item.relative_to(path).as_posix()
        if item.is_file():
            entries.append((rel, _sha256_file(item)))
        else:
            entries.append((rel, "<dir>"))
    return entries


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
        "### M1: Synthetic\n"
        "- **目標**：Synthetic milestone for pre-audit routing telemetry tests\n"
        "- **允許修改檔案**：`README.md`\n",
        encoding="utf-8",
    )
    return path


def _make_triage_event(
    task_id: str = "WFRT-p4-seed",
    l0_route: str = "mcts",
    adopted_route: str = "fast",
) -> Dict[str, Any]:
    return {
        "schema": "routing-telemetry/1",
        "event_type": "triage",
        "task_id": task_id,
        "ts": "2026-12-30T12:00:00Z",
        "features": {
            "changed_files_count": 2,
            "cross_module_edges": 1,
            "similar_failure_count": 0,
            "spec_ambiguity": 0.2,
            "coverage_gap": 0.1,
            "matched_risk_tags": [],
        },
        "score": 0.45,
        "risk_level": "medium",
        "l0_route": l0_route,
        "adopted_route": adopted_route,
    }


def _make_breaker_event(
    task_id: str = "WFRT-p4-seed",
    executed_abort: bool = False,
) -> Dict[str, Any]:
    return {
        "schema": "routing-telemetry/1",
        "event_type": "breaker",
        "task_id": task_id,
        "ts": "2026-12-30T12:01:00Z",
        "state": "open",
        "should_trip": True,
        "recommended_action": "escalate_mcts",
        "executed_abort": executed_abort,
        "consecutive_failures": 3,
        "reason_codes": ["consecutive_failures_threshold_reached"],
    }


def _make_outcome_event(
    task_id: str = "WFRT-p4-seed",
    result: str = "passed",
) -> Dict[str, Any]:
    return {
        "schema": "routing-telemetry/1",
        "event_type": "outcome",
        "task_id": task_id,
        "ts": "2026-12-30T12:02:00Z",
        "result": result,
    }


class RoutingTelemetryP4BddTests(unittest.TestCase):
    """BDD acceptance tests for WFRT_S04 pre-audit.sh breaker/outcome & four-state review-pack."""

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
            "test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests"
            f"::{self._testMethodName}"
        )

    def _extract_telemetry_section(self, pack_text: str, label: str) -> str:
        self.assertIn(
            REVIEW_PACK_END,
            pack_text,
            f"[{label}] review-pack missing sentinel {REVIEW_PACK_END!r}",
        )
        self.assertIn(
            TELEMETRY_HEADING,
            pack_text,
            f"[{label}] review-pack missing section heading {TELEMETRY_HEADING!r}",
        )
        heading_idx = pack_text.index(TELEMETRY_HEADING)
        end_idx = pack_text.index(REVIEW_PACK_END)
        self.assertLess(
            heading_idx,
            end_idx,
            f"[{label}] {TELEMETRY_HEADING!r} must appear before {REVIEW_PACK_END!r}",
        )
        tail = pack_text[heading_idx:end_idx]
        lines = tail.splitlines()
        section_lines: List[str] = [lines[0]]
        for line in lines[1:]:
            if re.match(r"^#{2,3}\s+", line):
                break
            section_lines.append(line)
        return "\n".join(section_lines)

    def _assert_check_artifacts_valid(self, review_pack: Path, label: str) -> None:
        chk = _run_bash([str(CHECK_ARTIFACTS_SH), "review-pack", str(review_pack)])
        self.assertEqual(
            chk.returncode,
            0,
            f"[{label}] check-artifacts.sh review-pack failed ({chk.returncode}):\nSTDOUT:\n{chk.stdout}\nSTDERR:\n{chk.stderr}",
        )

    def test_WFRT_S04_1_pre_audit_four_states_breaker_outcome_and_review_pack(
        self,
    ) -> None:
        record_data_source(
            "WFRT_S04_1",
            self._test_id(),
            "fake",
            "Synthetic git repo, milestones.md, and run-dir under .scratch invoking real pre-audit.sh across omitted/missing/tripped+outcome telemetry scenarios",
        )
        scratch = self._new_scratch_dir("wfrt-s04-1")
        repo = _init_synthetic_repo(scratch / "synth-repo")
        milestones = _write_synthetic_milestones(scratch / "milestones.md")

        # Scenario (1): No telemetry flags passed -> exit 0, unavailable before sentinel, check-artifacts passes
        run_dir_1 = scratch / "run-1"
        run_dir_1.mkdir(parents=True, exist_ok=True)
        rp_1 = run_dir_1 / "review-pack.md"
        proc_1 = _run_bash(
            [
                str(PRE_AUDIT_SH),
                "--workdir",
                str(repo),
                "--milestones",
                str(milestones),
                "--milestone",
                "M1",
                "--round",
                "1",
                "--verify-cmd",
                "true",
                "--output",
                str(rp_1),
            ]
        )
        # AC-ASSERT: WFRT_S04_1 情境(1) 未傳遙測旗標回 exit 0 且審查包於 <<<審查包結束>>> 前呈現 unavailable 並通過 check-artifacts.sh
        self.assertEqual(
            proc_1.returncode,
            0,
            f"[scenario-1] expected exit 0, got {proc_1.returncode}\nSTDOUT:\n{proc_1.stdout}\nSTDERR:\n{proc_1.stderr}",
        )
        sec_1 = self._extract_telemetry_section(
            rp_1.read_text(encoding="utf-8"), "scenario-1"
        )
        self.assertIn("unavailable", sec_1)
        self._assert_check_artifacts_valid(rp_1, "scenario-1")

        # Scenario (2): --telemetry-file <nonexistent> + --telemetry-allowed-root <run-dir> -> exit 0, unavailable, no empty file created
        run_dir_2 = scratch / "run-2"
        run_dir_2.mkdir(parents=True, exist_ok=True)
        rp_2 = run_dir_2 / "review-pack.md"
        missing_telemetry = run_dir_2 / "missing-routing-telemetry.jsonl"
        proc_2 = _run_bash(
            [
                str(PRE_AUDIT_SH),
                "--workdir",
                str(repo),
                "--milestones",
                str(milestones),
                "--milestone",
                "M1",
                "--round",
                "1",
                "--verify-cmd",
                "true",
                "--output",
                str(rp_2),
                "--telemetry-file",
                str(missing_telemetry),
                "--telemetry-allowed-root",
                str(run_dir_2),
            ]
        )
        # AC-ASSERT: WFRT_S04_1 情境(2) 指定不存在遙測檔回 exit 0、不建立空遙測檔、審查包標示 unavailable 並通過 check-artifacts.sh
        self.assertEqual(
            proc_2.returncode,
            0,
            f"[scenario-2] expected exit 0, got {proc_2.returncode}\nSTDOUT:\n{proc_2.stdout}\nSTDERR:\n{proc_2.stderr}",
        )
        self.assertFalse(
            missing_telemetry.exists(),
            "[scenario-2] must not create an empty telemetry file when target does not exist",
        )
        sec_2 = self._extract_telemetry_section(
            rp_2.read_text(encoding="utf-8"), "scenario-2"
        )
        self.assertIn("unavailable", sec_2)
        self._assert_check_artifacts_valid(rp_2, "scenario-2")

        # Scenario (3): --telemetry-file + --telemetry-allowed-root + tripped --breaker-input + --task-id + --record-outcome escalated
        run_dir_3 = scratch / "run-3"
        run_dir_3.mkdir(parents=True, exist_ok=True)
        rp_3 = run_dir_3 / "review-pack.md"
        telemetry_3 = run_dir_3 / "routing-telemetry.jsonl"
        breaker_input_3 = _write_json(
            run_dir_3 / "breaker-tripped.json",
            {
                "state": "closed",
                "consecutive_failures": 3,
                "outcome": "failure",
            },
        )
        breaker_snap_before = _snapshot_dir(CIRCUIT_BREAKER_TRACE_DIR)

        proc_3 = _run_bash(
            [
                str(PRE_AUDIT_SH),
                "--workdir",
                str(repo),
                "--milestones",
                str(milestones),
                "--milestone",
                "M1",
                "--round",
                "1",
                "--verify-cmd",
                "true",
                "--output",
                str(rp_3),
                "--telemetry-file",
                str(telemetry_3),
                "--telemetry-allowed-root",
                str(run_dir_3),
                "--breaker-input",
                str(breaker_input_3),
                "--task-id",
                "WFRT-p4-task1",
                "--record-outcome",
                "escalated",
            ]
        )
        # AC-ASSERT: WFRT_S04_1 情境(3) 即使熔斷觸發 should_trip=true 仍回 exit 0 且不中止審查包產出
        self.assertEqual(
            proc_3.returncode,
            0,
            f"[scenario-3] expected exit 0 even when breaker trips (2A recommend-only), got {proc_3.returncode}\nSTDOUT:\n{proc_3.stdout}\nSTDERR:\n{proc_3.stderr}",
        )
        breaker_snap_after = _snapshot_dir(CIRCUIT_BREAKER_TRACE_DIR)
        self.assertEqual(
            breaker_snap_after,
            breaker_snap_before,
            "[scenario-3] pre-audit breaker recording must not create trace files under .scratch/circuit-breaker",
        )

        # AC-ASSERT: WFRT_S04_1 情境(3) JSONL 落盤 breaker (should_trip=True, executed_abort=False) 與 outcome (result=escalated)
        self.assertTrue(
            telemetry_3.is_file(),
            "[scenario-3] routing-telemetry.jsonl must be persisted",
        )
        raw_lines = [
            ln for ln in telemetry_3.read_text(encoding="utf-8").splitlines() if ln.strip()
        ]
        self.assertEqual(
            len(raw_lines),
            2,
            f"[scenario-3] expected 2 telemetry events (breaker + outcome), got {len(raw_lines)}: {raw_lines!r}",
        )
        events = [json.loads(ln) for ln in raw_lines]
        breaker_events = [ev for ev in events if ev.get("event_type") == "breaker"]
        outcome_events = [ev for ev in events if ev.get("event_type") == "outcome"]
        self.assertEqual(len(breaker_events), 1, f"expected 1 breaker event: {events!r}")
        self.assertEqual(len(outcome_events), 1, f"expected 1 outcome event: {events!r}")
        self.assertEqual(breaker_events[0].get("task_id"), "WFRT-p4-task1")
        self.assertIs(breaker_events[0].get("should_trip"), True)
        self.assertIs(breaker_events[0].get("executed_abort"), False)
        self.assertEqual(outcome_events[0].get("task_id"), "WFRT-p4-task1")
        self.assertEqual(outcome_events[0].get("result"), "escalated")

        # AC-ASSERT: WFRT_S04_1 情境(3) 審查包嵌入 ### 路由遙測 完整統計摘要且通過 check-artifacts.sh
        sec_3 = self._extract_telemetry_section(
            rp_3.read_text(encoding="utf-8"), "scenario-3"
        )
        self.assertRegex(sec_3, r"\bavailable\b")
        for field_name, expected_val in (
            ("event_count", "2"),
            ("task_count", "1"),
            ("breaker_event_count", "1"),
            ("outcome_count", "1"),
            ("breaker_recommend_count", "1"),
            ("downgrade_violations", "0"),
        ):
            self.assertRegex(
                sec_3,
                rf"{field_name}[`*:\s=]+{expected_val}\b",
                f"[scenario-3] missing {field_name}={expected_val} in telemetry section:\n{sec_3}",
            )
        self.assertRegex(
            sec_3,
            r"executed_abort_all_false[`*:\s=]+true\b",
            f"[scenario-3] missing executed_abort_all_false=true in telemetry section:\n{sec_3}",
        )
        self._assert_check_artifacts_valid(rp_3, "scenario-3")

    def test_WFRT_S04_2_pre_audit_fail_closed_invalid_telemetry_and_fixture_only(
        self,
    ) -> None:
        record_data_source(
            "WFRT_S04_2",
            self._test_id(),
            "fake",
            "Corrupt/escaped/symlink/downgrade/executed_abort=true telemetry files passed to real pre-audit.sh plus --fixture-only regression",
        )
        scratch = self._new_scratch_dir("wfrt-s04-2")
        repo = _init_synthetic_repo(scratch / "synth-repo")
        milestones = _write_synthetic_milestones(scratch / "milestones.md")

        run_dir = scratch / "run-fail-closed"
        run_dir.mkdir(parents=True, exist_ok=True)

        # (a) Corrupt JSONL
        corrupt_file = run_dir / "corrupt.jsonl"
        corrupt_file.write_text("{not-valid-json\n", encoding="utf-8")

        # (b) Path escapes: dotdot, tmp string, symlink to valid file
        dotdot_escape = str(run_dir) + "/../escape.jsonl"
        tmp_escape = "/" + "tmp/wfrt-p4-escape.jsonl"
        valid_target = run_dir / "valid-target.jsonl"
        valid_target.write_text(
            json.dumps(_make_outcome_event(), ensure_ascii=False) + "\n",
            encoding="utf-8",
        )
        symlink_escape = run_dir / "symlink-telemetry.jsonl"
        symlink_escape.symlink_to(valid_target)

        # (c) Downgrade record (l0_route="mcts", adopted_route="fast")
        downgrade_file = run_dir / "downgrade.jsonl"
        downgrade_file.write_text(
            json.dumps(
                _make_triage_event(l0_route="mcts", adopted_route="fast"),
                ensure_ascii=False,
            )
            + "\n",
            encoding="utf-8",
        )

        # (d) executed_abort=true record
        abort_true_file = run_dir / "abort-true.jsonl"
        abort_true_file.write_text(
            json.dumps(
                _make_breaker_event(executed_abort=True),
                ensure_ascii=False,
            )
            + "\n",
            encoding="utf-8",
        )

        invalid_cases: List[Tuple[str, str, str]] = [
            ("corrupt_jsonl", str(corrupt_file), str(run_dir)),
            ("dotdot_escape", dotdot_escape, str(run_dir)),
            ("tmp_escape", tmp_escape, str(run_dir)),
            ("symlink_escape", str(symlink_escape), str(run_dir)),
            ("downgrade_record", str(downgrade_file), str(run_dir)),
            ("executed_abort_true", str(abort_true_file), str(run_dir)),
        ]

        # AC-ASSERT: WFRT_S04_2 明確指定毀損、越界（含 ..、tmp 與 symlink）、降級或 executed_abort=true 遙測檔皆 fail-closed 回 exit 2
        for label, telemetry_arg, allowed_root_arg in invalid_cases:
            out_rp = run_dir / f"review-pack-{label}.md"
            proc = _run_bash(
                [
                    str(PRE_AUDIT_SH),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(milestones),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--verify-cmd",
                    "true",
                    "--output",
                    str(out_rp),
                    "--telemetry-file",
                    telemetry_arg,
                    "--telemetry-allowed-root",
                    allowed_root_arg,
                ]
            )
            self.assertEqual(
                proc.returncode,
                2,
                f"[{label}] expected fail-closed exit 2, got {proc.returncode}\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
            )
            self.assertFalse(
                (scratch / "escape.jsonl").exists(),
                f"[{label}] unexpected escape.jsonl created outside allowed root",
            )

        # Regression: pre-audit.sh --fixture-only -> exit 0
        proc_fix = _run_bash([str(PRE_AUDIT_SH), "--fixture-only"])
        # AC-ASSERT: WFRT_S04_2 pre-audit.sh --fixture-only 回歸維持 exit 0
        self.assertEqual(
            proc_fix.returncode,
            0,
            f"[fixture-only] expected exit 0, got {proc_fix.returncode}\nSTDOUT:\n{proc_fix.stdout}\nSTDERR:\n{proc_fix.stderr}",
        )


if __name__ == "__main__":
    unittest.main()
