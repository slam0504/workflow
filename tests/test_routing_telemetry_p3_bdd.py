#!/usr/bin/env python3
"""BDD acceptance tests for routing-telemetry Phase 3 (WFRT_S03_1..S03_2)."""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import unittest
import uuid
from pathlib import Path
from typing import Any, Dict, List, Tuple

TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

from _wfl0_helpers import clean_subprocess_env, record_data_source

WORKTREE_ROOT = TESTS_DIR.parent
SCRIPTS_DIR = WORKTREE_ROOT / "teamwork-workflow" / "skill" / "scripts"
INIT_RUN_SH = SCRIPTS_DIR / "init-run.sh"
CHECK_ARTIFACTS_SH = SCRIPTS_DIR / "check-artifacts.sh"
STATE_GATE_PY = SCRIPTS_DIR / "l0-state-gate.py"
SCRATCH_ROOT = WORKTREE_ROOT / ".scratch"

VALID_TRIAGE_FEATURE_KEYS = {
    "changed_files_count",
    "cross_module_edges",
    "similar_failure_count",
    "spec_ambiguity",
    "coverage_gap",
    "matched_risk_tags",
}


def _run_init_run(args: List[str]) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["/bin/bash", str(INIT_RUN_SH), *args],
        cwd=str(WORKTREE_ROOT),
        env=clean_subprocess_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _run_check_artifacts(kind: str, file_path: Path) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["/bin/bash", str(CHECK_ARTIFACTS_SH), kind, str(file_path)],
        cwd=str(WORKTREE_ROOT),
        env=clean_subprocess_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _run_state_gate(args: List[str]) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, "-B", str(STATE_GATE_PY), *args],
        cwd=str(WORKTREE_ROOT),
        env=clean_subprocess_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _write_json(path: Path, payload: Dict[str, Any]) -> Path:
    path.write_text(
        json.dumps(payload, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    return path


class RoutingTelemetryP3BddTests(unittest.TestCase):
    """BDD acceptance tests for WFRT_S03 init-run.sh triage telemetry integration."""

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
            "test_routing_telemetry_p3_bdd.RoutingTelemetryP3BddTests"
            f"::{self._testMethodName}"
        )

    def test_WFRT_S03_1_init_run_records_triage_and_rejects_invalid_without_partial(
        self,
    ) -> None:
        record_data_source(
            "WFRT_S03_1",
            self._test_id(),
            "fake",
            "Subprocess /bin/bash init-run.sh with synthetic triage JSON under .scratch for valid and rejected cases",
        )
        scratch = self._new_scratch_dir("wfrt-s03-1")
        target_dir = scratch / "target-repo"
        target_dir.mkdir(parents=True, exist_ok=True)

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
        high_json = _write_json(
            scratch / "triage-high.json",
            {
                "changed_files": 2,
                "cross_module_edges": 1,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.2,
                "coverage_gap": 0.1,
                "risk_tags": ["security_boundary"],
            },
        )

        # 1. Normal A: low-risk input + --adopted-route standard
        run_a = scratch / "run-normal-a"
        proc_a = _run_init_run(
            [
                "--triage-input",
                str(low_json),
                "--adopted-route",
                "standard",
                str(run_a),
                "demo-topic-1",
                str(target_dir),
            ]
        )
        # AC-ASSERT: WFRT_S03_1 合規呼叫 init-run.sh --triage-input 與 --adopted-route 回 exit 0 並寫入合法 triage 遙測
        self.assertEqual(
            proc_a.returncode,
            0,
            f"init-run.sh (normal A) failed:\nSTDOUT:\n{proc_a.stdout}\nSTDERR:\n{proc_a.stderr}",
        )
        req_a = run_a / "request.md"
        prog_a = run_a / "progress.md"
        tel_a = run_a / "routing-telemetry.jsonl"
        self.assertTrue(req_a.is_file(), f"missing request.md at {req_a}")
        self.assertTrue(prog_a.is_file(), f"missing progress.md at {prog_a}")
        self.assertIn("# Request: demo-topic-1", req_a.read_text(encoding="utf-8"))
        self.assertIn("# Progress: demo-topic-1", prog_a.read_text(encoding="utf-8"))
        chk_a = _run_check_artifacts("request", req_a)
        self.assertEqual(
            chk_a.returncode,
            0,
            f"check-artifacts request failed:\nSTDOUT:\n{chk_a.stdout}\nSTDERR:\n{chk_a.stderr}",
        )
        self.assertTrue(tel_a.is_file(), f"missing telemetry file at {tel_a}")

        lines_a = tel_a.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines_a), 1)
        ev_a = json.loads(lines_a[0])
        self.assertEqual(ev_a["schema"], "routing-telemetry/1")
        self.assertEqual(ev_a["event_type"], "triage")
        self.assertEqual(ev_a["task_id"], "demo-topic-1")
        self.assertEqual(ev_a["l0_route"], "fast")
        self.assertEqual(ev_a["adopted_route"], "standard")
        self.assertEqual(set(ev_a["features"].keys()), VALID_TRIAGE_FEATURE_KEYS)
        self.assertEqual(ev_a["features"]["matched_risk_tags"], [])

        val_a = _run_state_gate(
            [
                "telemetry",
                "validate",
                "--allowed-root",
                str(run_a),
                "--file",
                str(tel_a),
            ]
        )
        self.assertEqual(
            val_a.returncode,
            0,
            f"telemetry validate failed:\nSTDOUT:\n{val_a.stdout}\nSTDERR:\n{val_a.stderr}",
        )
        sum_a = _run_state_gate(
            [
                "telemetry",
                "summarize",
                "--json",
                "--allowed-root",
                str(run_a),
                "--file",
                str(tel_a),
            ]
        )
        self.assertEqual(
            sum_a.returncode,
            0,
            f"telemetry summarize failed:\nSTDOUT:\n{sum_a.stdout}\nSTDERR:\n{sum_a.stderr}",
        )
        summary_a = json.loads(sum_a.stdout)
        self.assertEqual(summary_a["state"], "available")
        self.assertEqual(summary_a["event_count"], 1)
        self.assertEqual(summary_a["task_count"], 1)
        self.assertEqual(summary_a["triage_count"], 1)
        self.assertEqual(
            summary_a["l0_route_distribution"],
            {"fast": 1, "standard": 0, "mcts": 0},
        )
        self.assertEqual(
            summary_a["adopted_route_distribution"],
            {"fast": 0, "standard": 1, "mcts": 0},
        )
        self.assertEqual(summary_a["downgrade_violations"], 0)
        self.assertIs(summary_a["executed_abort_all_false"], True)

        # 2. Normal B: omit --adopted-route on high-risk input -> l0_route=mcts, adopted_route=mcts
        run_b = scratch / "run-normal-b"
        proc_b = _run_init_run(
            [
                "--triage-input",
                str(high_json),
                str(run_b),
                "demo-topic-high",
                str(target_dir),
            ]
        )
        self.assertEqual(
            proc_b.returncode,
            0,
            f"init-run.sh (normal B) failed:\nSTDOUT:\n{proc_b.stdout}\nSTDERR:\n{proc_b.stderr}",
        )
        tel_b = run_b / "routing-telemetry.jsonl"
        self.assertTrue(tel_b.is_file(), f"missing telemetry file at {tel_b}")
        lines_b = tel_b.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines_b), 1)
        ev_b = json.loads(lines_b[0])
        self.assertEqual(ev_b["task_id"], "demo-topic-high")
        self.assertEqual(ev_b["l0_route"], "mcts")
        self.assertEqual(ev_b["adopted_route"], "mcts")
        self.assertEqual(ev_b["features"]["matched_risk_tags"], ["security_boundary"])

        val_b = _run_state_gate(
            [
                "telemetry",
                "validate",
                "--allowed-root",
                str(run_b),
                "--file",
                str(tel_b),
            ]
        )
        self.assertEqual(val_b.returncode, 0)
        sum_b = _run_state_gate(
            [
                "telemetry",
                "summarize",
                "--json",
                "--allowed-root",
                str(run_b),
                "--file",
                str(tel_b),
            ]
        )
        self.assertEqual(sum_b.returncode, 0)
        summary_b = json.loads(sum_b.stdout)
        self.assertEqual(summary_b["event_count"], 1)
        self.assertEqual(summary_b["task_count"], 1)

        # 3. Invalid inputs must fail non-zero and leave no partial routing-telemetry.jsonl
        corrupt_json = scratch / "triage-corrupt.json"
        corrupt_json.write_text("{corrupt\n", encoding="utf-8")

        prompt_json = _write_json(
            scratch / "triage-prompt.json",
            {
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.1,
                "coverage_gap": 0.1,
                "risk_tags": [],
                "prompt": "do not persist raw prompt",
            },
        )

        invalid_cases: List[Tuple[str, List[str], Path]] = [
            (
                "downgrade_high_to_fast",
                [
                    "--triage-input",
                    str(high_json),
                    "--adopted-route",
                    "fast",
                    str(scratch / "run-invalid-downgrade"),
                    "bad-downgrade-topic",
                    str(target_dir),
                ],
                scratch / "run-invalid-downgrade",
            ),
            (
                "malformed_json",
                [
                    "--triage-input",
                    str(corrupt_json),
                    str(scratch / "run-invalid-corrupt"),
                    "bad-corrupt-topic",
                    str(target_dir),
                ],
                scratch / "run-invalid-corrupt",
            ),
            (
                "forbidden_prompt_key",
                [
                    "--triage-input",
                    str(prompt_json),
                    str(scratch / "run-invalid-prompt"),
                    "bad-prompt-topic",
                    str(target_dir),
                ],
                scratch / "run-invalid-prompt",
            ),
            (
                "invalid_topic_traversal",
                [
                    "--triage-input",
                    str(low_json),
                    str(scratch / "run-invalid-topic"),
                    "../bad-topic",
                    str(target_dir),
                ],
                scratch / "run-invalid-topic",
            ),
        ]
        for label, cli_args, case_run_dir in invalid_cases:
            proc_bad = _run_init_run(cli_args)
            self.assertNotEqual(
                proc_bad.returncode,
                0,
                f"[{label}] expected non-zero exit code, got 0\nSTDOUT:\n{proc_bad.stdout}",
            )
            self.assertFalse(
                (case_run_dir / "routing-telemetry.jsonl").exists(),
                f"[{label}] must not leave partial routing-telemetry.jsonl",
            )

    def test_WFRT_S03_2_init_run_without_new_flags_is_backward_compatible(
        self,
    ) -> None:
        record_data_source(
            "WFRT_S03_2",
            self._test_id(),
            "fake",
            "Subprocess /bin/bash init-run.sh without new telemetry flags (plain and --with-domain-review) under .scratch",
        )
        scratch = self._new_scratch_dir("wfrt-s03-2")
        target_dir = scratch / "target-repo"
        target_dir.mkdir(parents=True, exist_ok=True)

        # 1. Plain init-run.sh without new flags
        run1 = scratch / "run-compat-1"
        proc1 = _run_init_run([str(run1), "compat-topic", str(target_dir)])
        self.assertEqual(
            proc1.returncode,
            0,
            f"init-run.sh (plain) failed:\nSTDOUT:\n{proc1.stdout}\nSTDERR:\n{proc1.stderr}",
        )
        req1 = run1 / "request.md"
        prog1 = run1 / "progress.md"
        self.assertTrue(req1.is_file(), f"missing request.md at {req1}")
        self.assertTrue(prog1.is_file(), f"missing progress.md at {prog1}")
        self.assertIn("# Request: compat-topic", req1.read_text(encoding="utf-8"))
        self.assertIn("# Progress: compat-topic", prog1.read_text(encoding="utf-8"))
        chk1 = _run_check_artifacts("request", req1)
        self.assertEqual(
            chk1.returncode,
            0,
            f"check-artifacts request (plain) failed:\nSTDOUT:\n{chk1.stdout}\nSTDERR:\n{chk1.stderr}",
        )
        # AC-ASSERT: WFRT_S03_2 不帶新旗標執行 init-run.sh 時維持原產物並不得預建空的 routing-telemetry.jsonl
        self.assertFalse(
            (run1 / "routing-telemetry.jsonl").exists(),
            "plain init-run.sh must not pre-create routing-telemetry.jsonl",
        )

        # 2. --with-domain-review without new flags
        run2 = scratch / "run-compat-2"
        proc2 = _run_init_run(
            ["--with-domain-review", str(run2), "compat-domain", str(target_dir)]
        )
        self.assertEqual(
            proc2.returncode,
            0,
            f"init-run.sh (--with-domain-review) failed:\nSTDOUT:\n{proc2.stdout}\nSTDERR:\n{proc2.stderr}",
        )
        req2 = run2 / "request.md"
        prog2 = run2 / "progress.md"
        self.assertTrue(req2.is_file(), f"missing request.md at {req2}")
        self.assertTrue(prog2.is_file(), f"missing progress.md at {prog2}")
        req2_text = req2.read_text(encoding="utf-8")
        self.assertIn("# Request: compat-domain", req2_text)
        self.assertIn("## 領域隱性前提與盲點確認", req2_text)
        self.assertIn("# Progress: compat-domain", prog2.read_text(encoding="utf-8"))
        self.assertFalse(
            (run2 / "routing-telemetry.jsonl").exists(),
            "init-run.sh --with-domain-review must not pre-create routing-telemetry.jsonl",
        )


if __name__ == "__main__":
    unittest.main()
