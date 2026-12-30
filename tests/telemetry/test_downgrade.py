#!/usr/bin/env python3
"""Full 9-cell route matrix (6 legal, 3 downgrade) tests for record-triage (M3)."""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import sys
import unittest
import uuid
from pathlib import Path
from typing import Any, Dict, List, Tuple

REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPTS_DIR = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts"
STATE_GATE_PY = SCRIPTS_DIR / "l0-state-gate.py"
TRIAGE_PY = SCRIPTS_DIR / "l0-triage.py"
SCRATCH_ROOT = REPO_ROOT / ".scratch"

ROUTE_RANK = {"fast": 0, "standard": 1, "mcts": 2}


def _clean_env() -> Dict[str, str]:
    env = os.environ.copy()
    for key in ("WORKFLOW_LANG", "WORKFLOW_HOME", "WORKFLOW_CONFIG", "AC_RUN_DIR"):
        env.pop(key, None)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return env


def _run_telemetry(args: List[str]) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, "-B", str(STATE_GATE_PY), "telemetry", *args],
        cwd=str(REPO_ROOT),
        env=_clean_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _run_triage(args: List[str]) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, "-B", str(TRIAGE_PY), *args],
        cwd=str(REPO_ROOT),
        env=_clean_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _write_json(path: Path, payload: Dict[str, Any]) -> Path:
    path.write_text(json.dumps(payload, ensure_ascii=False) + "\n", encoding="utf-8")
    return path


def _base_input_for_route(route: str) -> Dict[str, Any]:
    if route == "fast":
        return {
            "changed_files": 1,
            "cross_module_edges": 0,
            "similar_failure_count": 0,
            "spec_ambiguity": 0.1,
            "coverage_gap": 0.1,
            "risk_tags": [],
        }
    if route == "standard":
        return {
            "changed_files": 5,
            "cross_module_edges": 2,
            "similar_failure_count": 1,
            "spec_ambiguity": 0.5,
            "coverage_gap": 0.5,
            "risk_tags": [],
        }
    if route == "mcts":
        return {
            "changed_files": 2,
            "cross_module_edges": 1,
            "similar_failure_count": 0,
            "spec_ambiguity": 0.2,
            "coverage_gap": 0.1,
            "risk_tags": ["security_boundary"],
        }
    raise AssertionError(f"unexpected route: {route}")


class TestTelemetryDowngradeMatrix(unittest.TestCase):
    """Verify full 3x3 routing matrix on CLI --adopted-route and JSON force_route."""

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

    def test_full_9_cell_matrix_via_cli_adopted_route(self) -> None:
        scratch = self._new_scratch_dir("rt-matrix-cli")
        jsonl = scratch / "matrix-cli.jsonl"
        seed = {
            "schema": "routing-telemetry/1",
            "event_type": "outcome",
            "task_id": "seed-cli",
            "ts": "2026-12-30T12:00:00Z",
            "result": "passed",
        }
        jsonl.write_text(json.dumps(seed) + "\n", encoding="utf-8")

        legal_count = 0
        downgrade_count = 0
        for l0_route in ("fast", "standard", "mcts"):
            in_path = _write_json(
                scratch / f"base-{l0_route}.json",
                _base_input_for_route(l0_route),
            )
            for adopted_route in ("fast", "standard", "mcts"):
                sha_before = _sha256_file(jsonl)
                proc = _run_telemetry(
                    [
                        "record-triage",
                        "--input",
                        str(in_path),
                        "--adopted-route",
                        adopted_route,
                        "--task-id",
                        f"cli-{l0_route}-to-{adopted_route}",
                        "--allowed-root",
                        str(scratch),
                        "--file",
                        str(jsonl),
                    ]
                )
                if ROUTE_RANK[adopted_route] < ROUTE_RANK[l0_route]:
                    downgrade_count += 1
                    self.assertEqual(
                        proc.returncode,
                        2,
                        f"expected downgrade reject for {l0_route}->{adopted_route}: {proc.stdout}",
                    )
                    data = json.loads(proc.stdout)
                    self.assertEqual(data["command"], "record-triage")
                    self.assertIs(data["ok"], False)
                    self.assertEqual(data["reason"], "downgrade_forbidden")
                    self.assertEqual(_sha256_file(jsonl), sha_before)
                else:
                    legal_count += 1
                    self.assertEqual(
                        proc.returncode,
                        0,
                        f"expected legal accept for {l0_route}->{adopted_route}: {proc.stdout}\n{proc.stderr}",
                    )
                    last_ev = json.loads(jsonl.read_text(encoding="utf-8").splitlines()[-1])
                    self.assertEqual(last_ev["l0_route"], l0_route)
                    self.assertEqual(last_ev["adopted_route"], adopted_route)

        self.assertEqual(legal_count, 6)
        self.assertEqual(downgrade_count, 3)

        sum_proc = _run_telemetry(
            ["summarize", "--json", "--allowed-root", str(scratch), "--file", str(jsonl)]
        )
        self.assertEqual(sum_proc.returncode, 0, sum_proc.stderr)
        summary = json.loads(sum_proc.stdout)
        self.assertEqual(summary["triage_count"], 6)
        self.assertEqual(summary["downgrade_violations"], 0)
        self.assertEqual(
            summary["l0_route_distribution"], {"fast": 3, "standard": 2, "mcts": 1}
        )
        self.assertEqual(
            summary["adopted_route_distribution"], {"fast": 1, "standard": 2, "mcts": 3}
        )

    def test_full_9_cell_matrix_via_json_force_route_and_requested_route(self) -> None:
        scratch = self._new_scratch_dir("rt-matrix-force")
        jsonl = scratch / "matrix-force.jsonl"
        seed = {
            "schema": "routing-telemetry/1",
            "event_type": "outcome",
            "task_id": "seed-force",
            "ts": "2026-12-30T12:00:00Z",
            "result": "passed",
        }
        jsonl.write_text(json.dumps(seed) + "\n", encoding="utf-8")

        for field_name in ("force_route", "requested_route"):
            legal_count = 0
            downgrade_count = 0
            for l0_route in ("fast", "standard", "mcts"):
                for target_route in ("fast", "standard", "mcts"):
                    payload = _base_input_for_route(l0_route)
                    payload[field_name] = target_route
                    in_path = _write_json(
                        scratch / f"{field_name}-{l0_route}-to-{target_route}.json",
                        payload,
                    )
                    sha_before = _sha256_file(jsonl)
                    proc = _run_telemetry(
                        [
                            "record-triage",
                            "--input",
                            str(in_path),
                            "--task-id",
                            f"{field_name[:3]}-{l0_route}-{target_route}",
                            "--allowed-root",
                            str(scratch),
                            "--file",
                            str(jsonl),
                        ]
                    )
                    if ROUTE_RANK[target_route] < ROUTE_RANK[l0_route]:
                        downgrade_count += 1
                        self.assertEqual(
                            proc.returncode,
                            2,
                            f"[{field_name}] {l0_route}->{target_route}: {proc.stdout}",
                        )
                        data = json.loads(proc.stdout)
                        self.assertEqual(data["command"], "record-triage")
                        self.assertIs(data["ok"], False)
                        self.assertEqual(data["reason"], "downgrade_forbidden")
                        self.assertEqual(_sha256_file(jsonl), sha_before)
                    else:
                        legal_count += 1
                        self.assertEqual(
                            proc.returncode,
                            0,
                            f"[{field_name}] {l0_route}->{target_route}: {proc.stdout}",
                        )
                        last_ev = json.loads(
                            jsonl.read_text(encoding="utf-8").splitlines()[-1]
                        )
                        # Must restore real l0_route even when force_route upgraded
                        self.assertEqual(last_ev["l0_route"], l0_route)
                        self.assertEqual(last_ev["adopted_route"], target_route)

            self.assertEqual(legal_count, 6)
            self.assertEqual(downgrade_count, 3)

    def test_combined_upgrade_plus_cli_downgrade_and_preeval_downgrade_rejected(
        self,
    ) -> None:
        scratch = self._new_scratch_dir("rt-matrix-combo")
        jsonl = scratch / "combo.jsonl"
        seed = {
            "schema": "routing-telemetry/1",
            "event_type": "outcome",
            "task_id": "seed-combo",
            "ts": "2026-12-30T12:00:00Z",
            "result": "passed",
        }
        jsonl.write_text(json.dumps(seed) + "\n", encoding="utf-8")
        sha_before = _sha256_file(jsonl)

        # Standard task upgraded via force_route="mcts", then CLI tries --adopted-route fast
        std_up = _base_input_for_route("standard")
        std_up["force_route"] = "mcts"
        std_up_path = _write_json(scratch / "std-up.json", std_up)
        p_combo = _run_telemetry(
            [
                "record-triage",
                "--input",
                str(std_up_path),
                "--adopted-route",
                "fast",
                "--task-id",
                "combo-downgrade",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(p_combo.returncode, 2)
        self.assertEqual(json.loads(p_combo.stdout)["reason"], "downgrade_forbidden")
        self.assertEqual(_sha256_file(jsonl), sha_before)

        # Pre-evaluated mcts output with CLI --adopted-route standard must be rejected
        high_raw = _write_json(scratch / "high.json", _base_input_for_route("mcts"))
        triage_out = _run_triage(["--input", str(high_raw)])
        self.assertEqual(triage_out.returncode, 0)
        preeval_high = _write_json(
            scratch / "preeval-high.json", json.loads(triage_out.stdout)
        )
        for bad_adopted in ("standard", "fast"):
            p_pre = _run_telemetry(
                [
                    "record-triage",
                    "--input",
                    str(preeval_high),
                    "--adopted-route",
                    bad_adopted,
                    "--task-id",
                    f"pre-down-{bad_adopted}",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(jsonl),
                ]
            )
            self.assertEqual(p_pre.returncode, 2)
            self.assertEqual(json.loads(p_pre.stdout)["reason"], "downgrade_forbidden")
            self.assertEqual(_sha256_file(jsonl), sha_before)


if __name__ == "__main__":
    unittest.main()
