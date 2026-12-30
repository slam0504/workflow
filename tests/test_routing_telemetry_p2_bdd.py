#!/usr/bin/env python3
"""BDD acceptance tests for routing-telemetry Phase 2 (WFRT_S02_1..S02_2)."""

from __future__ import annotations

import hashlib
import json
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
STATE_GATE_PY = (
    WORKTREE_ROOT / "teamwork-workflow" / "skill" / "scripts" / "l0-state-gate.py"
)
SCRATCH_ROOT = WORKTREE_ROOT / ".scratch"
CIRCUIT_BREAKER_TRACE_DIR = SCRATCH_ROOT / "circuit-breaker"

VALID_TRIAGE_FEATURE_KEYS = {
    "changed_files_count",
    "cross_module_edges",
    "similar_failure_count",
    "spec_ambiguity",
    "coverage_gap",
    "matched_risk_tags",
}

VALID_BREAKER_REASON_CODES = {
    "consecutive_failures_threshold_reached",
    "scope_out_of_bounds",
    "half_open_probe_failed",
    "circuit_already_open",
    "absolute_path_forbidden",
    "path_traversal_escape",
    "invalid_path_type",
    "invalid_empty_path",
    "invalid_nul_byte",
    "invalid_control_char",
    "invalid_path",
    "missing_observation",
    "empty_sample",
}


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


class RoutingTelemetryP2BddTests(unittest.TestCase):
    """BDD acceptance tests for WFRT_S02 telemetry write CLI & path isolation."""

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
            "test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests"
            f"::{self._testMethodName}"
        )

    def _assert_no_path_leak(
        self, proc: subprocess.CompletedProcess, label: str
    ) -> None:
        local_users = "/" + "Users/"
        local_home = "/" + "home/"
        for stream_name, text in (("stdout", proc.stdout), ("stderr", proc.stderr)):
            self.assertNotIn(
                local_users,
                text,
                f"[{label}] {stream_name} leaked local user path: {text!r}",
            )
            self.assertNotIn(
                local_home,
                text,
                f"[{label}] {stream_name} leaked local home path: {text!r}",
            )

    def _assert_rejected_cli(
        self,
        proc: subprocess.CompletedProcess,
        expected_command: str,
        label: str,
        *,
        require_non_syntax_reason: bool = True,
    ) -> Dict[str, Any]:
        self.assertEqual(
            proc.returncode,
            2,
            f"[{label}] expected exit 2, got {proc.returncode}\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
        )
        self._assert_no_path_leak(proc, label)
        try:
            payload = json.loads(proc.stdout)
        except json.JSONDecodeError as exc:
            self.fail(
                f"[{label}] expected JSON error on stdout, got: {proc.stdout!r} ({exc})"
            )
        self.assertEqual(
            payload.get("command"),
            expected_command,
            f"[{label}] expected command={expected_command!r}, got {payload!r}",
        )
        self.assertIs(
            payload.get("ok"),
            False,
            f"[{label}] expected ok=False, got {payload!r}",
        )
        if require_non_syntax_reason:
            self.assertNotIn(
                payload.get("reason"),
                (None, "", "invalid_arguments"),
                f"[{label}] expected domain/path/size rejection reason, got {payload!r}",
            )
        return payload

    def _assert_summary_int_types(self, summary: Dict[str, Any]) -> None:
        for key in (
            "event_count",
            "task_count",
            "triage_count",
            "breaker_event_count",
            "outcome_count",
            "breaker_recommend_count",
            "downgrade_violations",
        ):
            self.assertIs(
                type(summary[key]), int, f"summary[{key!r}] must be strict int"
            )
        for dist_key in ("l0_route_distribution", "adopted_route_distribution"):
            for route in ("fast", "standard", "mcts"):
                self.assertIs(
                    type(summary[dist_key][route]),
                    int,
                    f"summary[{dist_key!r}][{route!r}] must be strict int",
                )
        self.assertIs(summary["executed_abort_all_false"], True)

    def _assert_null_unknown_summary(
        self,
        proc: subprocess.CompletedProcess,
        allowed_reasons: Tuple[str, ...],
        label: str,
    ) -> None:
        self.assertEqual(
            proc.returncode,
            2,
            f"[{label}] expected exit 2, got {proc.returncode}\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
        )
        self._assert_no_path_leak(proc, label)
        summary = json.loads(proc.stdout)
        self.assertEqual(summary.get("state"), "unknown", f"[{label}] {summary!r}")
        self.assertIn(summary.get("reason"), allowed_reasons, f"[{label}] {summary!r}")
        for key in (
            "event_count",
            "task_count",
            "triage_count",
            "breaker_event_count",
            "outcome_count",
            "l0_route_distribution",
            "adopted_route_distribution",
            "breaker_recommend_count",
            "downgrade_violations",
            "executed_abort_all_false",
        ):
            self.assertIsNone(summary.get(key), f"[{label}] {key} must be None")

    def test_WFRT_S02_1_record_triage_breaker_outcome_and_summarize(self) -> None:
        record_data_source(
            "WFRT_S02_1",
            self._test_id(),
            "fake",
            "Subprocess CLI record-triage (with force_route restoration), record-breaker (zero-side-effect trace), record-outcome, validate, and summarize --json under .scratch",
        )
        scratch = self._new_scratch_dir("wfrt-s02-1")
        jsonl_path = scratch / "routing-telemetry.jsonl"

        # 1. record-triage: low-risk input upgraded via force_route="mcts" & internal ".." task_id
        triage_low_path = _write_json(
            scratch / "triage-low.json",
            {
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.1,
                "coverage_gap": 0.1,
                "risk_tags": [],
                "force_route": "mcts",
            },
        )
        proc_t1 = _run_state_gate(
            [
                "telemetry",
                "record-triage",
                "--input",
                str(triage_low_path),
                "--task-id",
                "WFRT-p2..task1",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl_path),
            ]
        )
        self.assertEqual(
            proc_t1.returncode,
            0,
            f"record-triage (low+force_route) failed:\nSTDOUT:\n{proc_t1.stdout}\nSTDERR:\n{proc_t1.stderr}",
        )
        lines = jsonl_path.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines), 1)
        ev1 = json.loads(lines[0])
        # AC-ASSERT: WFRT_S02_1 record-triage 必須還原未升級的真實 l0_route="fast" 並保留升級後 adopted_route="mcts"
        self.assertEqual(ev1["schema"], "routing-telemetry/1")
        self.assertEqual(ev1["event_type"], "triage")
        self.assertEqual(ev1["task_id"], "WFRT-p2..task1")
        self.assertEqual(ev1["l0_route"], "fast")
        self.assertEqual(ev1["adopted_route"], "mcts")
        self.assertEqual(set(ev1["features"].keys()), VALID_TRIAGE_FEATURE_KEYS)
        self.assertEqual(ev1["features"]["matched_risk_tags"], [])

        # High-risk triage input with security_boundary tag
        triage_high_path = _write_json(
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
        proc_t2 = _run_state_gate(
            [
                "telemetry",
                "record-triage",
                "--input",
                str(triage_high_path),
                "--task-id",
                "WFRT-p2-task2",
                "--adopted-route",
                "mcts",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl_path),
            ]
        )
        self.assertEqual(
            proc_t2.returncode,
            0,
            f"record-triage (high) failed:\nSTDOUT:\n{proc_t2.stdout}\nSTDERR:\n{proc_t2.stderr}",
        )
        lines = jsonl_path.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines), 2)
        ev2 = json.loads(lines[1])
        self.assertEqual(ev2["task_id"], "WFRT-p2-task2")
        self.assertEqual(ev2["features"]["matched_risk_tags"], ["security_boundary"])
        self.assertEqual(ev2["l0_route"], "mcts")
        self.assertEqual(ev2["adopted_route"], "mcts")

        # 2. record-breaker: closed (exit 0) and should_trip=True (exit 1), zero trace side effects
        breaker_snap_before = _snapshot_dir(CIRCUIT_BREAKER_TRACE_DIR)

        breaker_closed_path = _write_json(
            scratch / "breaker-closed.json",
            {
                "state": "closed",
                "consecutive_failures": 0,
                "outcome": "success",
            },
        )
        proc_b1 = _run_state_gate(
            [
                "telemetry",
                "record-breaker",
                "--input",
                str(breaker_closed_path),
                "--task-id",
                "WFRT-p2..task1",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl_path),
            ]
        )
        self.assertEqual(
            proc_b1.returncode,
            0,
            f"record-breaker (closed) failed:\nSTDOUT:\n{proc_b1.stdout}\nSTDERR:\n{proc_b1.stderr}",
        )
        lines = jsonl_path.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines), 3)
        ev3 = json.loads(lines[2])
        self.assertEqual(ev3["schema"], "routing-telemetry/1")
        self.assertEqual(ev3["event_type"], "breaker")
        self.assertEqual(ev3["state"], "closed")
        self.assertIs(ev3["should_trip"], False)
        self.assertEqual(ev3["recommended_action"], "continue")
        self.assertIs(ev3["executed_abort"], False)
        self.assertEqual(ev3["reason_codes"], [])

        breaker_trip_path = _write_json(
            scratch / "breaker-tripped.json",
            {
                "state": "closed",
                "consecutive_failures": 2,
                "outcome": "failure",
                "changed_files": ["outside/secret_path.py"],
                "allowed_files": ["teamwork-workflow/skill/scripts/"],
            },
        )
        proc_b2 = _run_state_gate(
            [
                "telemetry",
                "record-breaker",
                "--input",
                str(breaker_trip_path),
                "--task-id",
                "WFRT-p2-task2",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl_path),
            ]
        )
        # AC-ASSERT: WFRT_S02_1 record-breaker 觸發時回傳 exit 1、落盤且 executed_abort=False、reason_codes 無冒號或路徑後綴
        self.assertEqual(
            proc_b2.returncode,
            1,
            f"record-breaker (tripped) expected exit 1:\nSTDOUT:\n{proc_b2.stdout}\nSTDERR:\n{proc_b2.stderr}",
        )
        self._assert_no_path_leak(proc_b2, "record-breaker tripped")
        lines = jsonl_path.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines), 4)
        ev4 = json.loads(lines[3])
        self.assertEqual(ev4["schema"], "routing-telemetry/1")
        self.assertEqual(ev4["event_type"], "breaker")
        self.assertEqual(ev4["state"], "open")
        self.assertIs(ev4["should_trip"], True)
        self.assertIn(ev4["recommended_action"], ("abort_replan", "escalate_mcts"))
        self.assertIs(ev4["executed_abort"], False)
        self.assertGreaterEqual(len(ev4["reason_codes"]), 1)
        for code in ev4["reason_codes"]:
            self.assertIn(code, VALID_BREAKER_REASON_CODES)
            self.assertNotIn(":", code)
            self.assertNotIn("/", code)

        # AC-ASSERT: WFRT_S02_1 record-breaker 不可在 .scratch/circuit-breaker 產生任何額外 trace 檔
        breaker_snap_after = _snapshot_dir(CIRCUIT_BREAKER_TRACE_DIR)
        self.assertEqual(breaker_snap_after, breaker_snap_before)

        # 3. record-outcome
        for tid, result_val in (
            ("WFRT-p2..task1", "passed"),
            ("WFRT-p2-task2", "escalated"),
        ):
            proc_out = _run_state_gate(
                [
                    "telemetry",
                    "record-outcome",
                    "--task-id",
                    tid,
                    "--result",
                    result_val,
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(jsonl_path),
                ]
            )
            self.assertEqual(
                proc_out.returncode,
                0,
                f"record-outcome ({tid}, {result_val}) failed:\nSTDOUT:\n{proc_out.stdout}\nSTDERR:\n{proc_out.stderr}",
            )

        # 4. validate & summarize --json consistency
        proc_val = _run_state_gate(
            [
                "telemetry",
                "validate",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl_path),
            ]
        )
        self.assertEqual(
            proc_val.returncode,
            0,
            f"validate failed:\nSTDOUT:\n{proc_val.stdout}\nSTDERR:\n{proc_val.stderr}",
        )

        proc_sum = _run_state_gate(
            [
                "telemetry",
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl_path),
            ]
        )
        self.assertEqual(
            proc_sum.returncode,
            0,
            f"summarize --json failed:\nSTDOUT:\n{proc_sum.stdout}\nSTDERR:\n{proc_sum.stderr}",
        )
        summary = json.loads(proc_sum.stdout)
        # AC-ASSERT: WFRT_S02_1 summarize --json 與 JSONL 6 筆事件及雙路由分佈完全吻合
        self.assertEqual(
            summary,
            {
                "state": "available",
                "event_count": 6,
                "task_count": 2,
                "triage_count": 2,
                "breaker_event_count": 2,
                "outcome_count": 2,
                "l0_route_distribution": {"fast": 1, "standard": 0, "mcts": 1},
                "adopted_route_distribution": {"fast": 0, "standard": 0, "mcts": 2},
                "breaker_recommend_count": 1,
                "downgrade_violations": 0,
                "executed_abort_all_false": True,
                "reason": None,
            },
        )
        self._assert_summary_int_types(summary)

    def test_WFRT_S02_2_rejects_path_escape_oversize_downgrade_and_forbidden_keys(
        self,
    ) -> None:
        record_data_source(
            "WFRT_S02_2",
            self._test_id(),
            "fake",
            "Subprocess CLI rejections for path/symlink escape, /tmp, oversize line/file, downgrade, forbidden keys, corrupt JSONL, and zero path leakage",
        )
        scratch = self._new_scratch_dir("wfrt-s02-2")
        jsonl_path = scratch / "routing-telemetry.jsonl"
        seed_event = {
            "schema": "routing-telemetry/1",
            "event_type": "outcome",
            "task_id": "WFRT-seed-1",
            "ts": "2026-12-30T12:00:00Z",
            "result": "passed",
        }
        jsonl_path.write_text(
            json.dumps(seed_event, ensure_ascii=False) + "\n",
            encoding="utf-8",
        )
        initial_sha = _sha256_file(jsonl_path)

        # 1. Path & symlink isolation rejections (exit 2 + original SHA-256 unchanged)
        tmp_file_1 = "/" + "tmp/wfrt-p2-escape.jsonl"
        tmp_file_2 = "/" + "private/tmp/wfrt-p2-escape.jsonl"
        tmp_root_1 = "/" + "tmp"
        tmp_root_2 = "/" + "private/tmp"

        symlink_file = scratch / "link-telemetry.jsonl"
        symlink_file.symlink_to(jsonl_path)

        real_dir = scratch / "real_dir"
        real_dir.mkdir(parents=True, exist_ok=True)
        real_dir_target = real_dir / "rt.jsonl"
        real_dir_target.write_text(
            json.dumps(seed_event, ensure_ascii=False) + "\n",
            encoding="utf-8",
        )
        real_dir_target_sha = _sha256_file(real_dir_target)
        symlink_dir = scratch / "link_dir"
        symlink_dir.symlink_to(real_dir)

        authorized_subdir = scratch / "authorized_sub"
        authorized_subdir.mkdir(parents=True, exist_ok=True)

        path_cases: List[Tuple[str, str, str]] = [
            ("dotdot_traversal", str(scratch), str(scratch) + "/../escape.jsonl"),
            ("tmp_file", str(scratch), tmp_file_1),
            ("private_tmp_file", str(scratch), tmp_file_2),
            ("tmp_allowed_root", tmp_root_1, tmp_file_1),
            ("private_tmp_allowed_root", tmp_root_2, tmp_file_2),
            ("file_symlink", str(scratch), str(symlink_file)),
            ("parent_dir_symlink", str(scratch), str(symlink_dir) + "/rt.jsonl"),
            ("outside_allowed_root", str(authorized_subdir), str(jsonl_path)),
        ]
        for label, allowed_root_val, file_val in path_cases:
            proc = _run_state_gate(
                [
                    "telemetry",
                    "record-outcome",
                    "--task-id",
                    "WFRT-p2-reject",
                    "--result",
                    "passed",
                    "--allowed-root",
                    allowed_root_val,
                    "--file",
                    file_val,
                ]
            )
            # AC-ASSERT: WFRT_S02_2 所有路徑穿越、/tmp、symlink 與授權邊界外寫入必須回傳 exit 2 且原檔 SHA-256 零變動
            self._assert_rejected_cli(proc, "record-outcome", f"path:{label}")
            self.assertEqual(
                _sha256_file(jsonl_path),
                initial_sha,
                f"[path:{label}] modified existing telemetry file",
            )
            self.assertEqual(
                _sha256_file(real_dir_target),
                real_dir_target_sha,
                f"[path:{label}] modified symlinked dir target",
            )

        # 2. Downgrade & forbidden keys rejections (exit 2 + original SHA-256 unchanged)
        high_input = _write_json(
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
        med_input = _write_json(
            scratch / "triage-medium.json",
            {
                "changed_files": 5,
                "cross_module_edges": 2,
                "similar_failure_count": 1,
                "spec_ambiguity": 0.5,
                "coverage_gap": 0.5,
                "risk_tags": [],
            },
        )
        high_force_std = _write_json(
            scratch / "triage-high-force-std.json",
            {
                "changed_files": 2,
                "cross_module_edges": 1,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.2,
                "coverage_gap": 0.1,
                "risk_tags": ["security_boundary"],
                "force_route": "standard",
            },
        )
        high_force_fast = _write_json(
            scratch / "triage-high-force-fast.json",
            {
                "changed_files": 2,
                "cross_module_edges": 1,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.2,
                "coverage_gap": 0.1,
                "risk_tags": ["security_boundary"],
                "force_route": "fast",
            },
        )
        med_force_fast = _write_json(
            scratch / "triage-med-force-fast.json",
            {
                "changed_files": 5,
                "cross_module_edges": 2,
                "similar_failure_count": 1,
                "spec_ambiguity": 0.5,
                "coverage_gap": 0.5,
                "risk_tags": [],
                "force_route": "fast",
            },
        )

        downgrade_cases: List[Tuple[str, Path, Optional[str]]] = [
            ("mcts_to_standard_cli", high_input, "standard"),
            ("mcts_to_fast_cli", high_input, "fast"),
            ("standard_to_fast_cli", med_input, "fast"),
            ("mcts_to_standard_force_route", high_force_std, None),
            ("mcts_to_fast_force_route", high_force_fast, None),
            ("standard_to_fast_force_route", med_force_fast, None),
        ]
        for label, input_path, adopted in downgrade_cases:
            cmd = [
                "telemetry",
                "record-triage",
                "--input",
                str(input_path),
                "--task-id",
                "WFRT-p2-downgrade",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl_path),
            ]
            if adopted is not None:
                cmd.extend(["--adopted-route", adopted])
            proc = _run_state_gate(cmd)
            # AC-ASSERT: WFRT_S02_2 全等級降級請求必須遭 record-triage 拒絕（exit 2）且既有檔零變動
            self._assert_rejected_cli(proc, "record-triage", f"downgrade:{label}")
            self.assertEqual(
                _sha256_file(jsonl_path),
                initial_sha,
                f"[downgrade:{label}] modified existing telemetry file",
            )

        for forbidden_key in ("prompt", "code", "secret"):
            bad_triage = _write_json(
                scratch / f"triage-bad-{forbidden_key}.json",
                {
                    "changed_files": 1,
                    "cross_module_edges": 0,
                    "similar_failure_count": 0,
                    "spec_ambiguity": 0.1,
                    "coverage_gap": 0.1,
                    "risk_tags": [],
                    forbidden_key: "forbidden_value",
                },
            )
            proc_bt = _run_state_gate(
                [
                    "telemetry",
                    "record-triage",
                    "--input",
                    str(bad_triage),
                    "--task-id",
                    "WFRT-p2-badkey",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(jsonl_path),
                ]
            )
            self._assert_rejected_cli(
                proc_bt, "record-triage", f"forbidden_triage:{forbidden_key}"
            )
            self.assertEqual(_sha256_file(jsonl_path), initial_sha)

            bad_breaker = _write_json(
                scratch / f"breaker-bad-{forbidden_key}.json",
                {
                    "state": "closed",
                    "consecutive_failures": 0,
                    "outcome": "success",
                    forbidden_key: "forbidden_value",
                },
            )
            proc_bb = _run_state_gate(
                [
                    "telemetry",
                    "record-breaker",
                    "--input",
                    str(bad_breaker),
                    "--task-id",
                    "WFRT-p2-badkey",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(jsonl_path),
                ]
            )
            self._assert_rejected_cli(
                proc_bb, "record-breaker", f"forbidden_breaker:{forbidden_key}"
            )
            self.assertEqual(_sha256_file(jsonl_path), initial_sha)

        # Invalid --result and --task-id on record-outcome
        proc_bad_res = _run_state_gate(
            [
                "telemetry",
                "record-outcome",
                "--task-id",
                "WFRT-p2-badres",
                "--result",
                "aborted",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl_path),
            ]
        )
        self._assert_rejected_cli(
            proc_bad_res,
            "record-outcome",
            "bad_result:aborted",
            require_non_syntax_reason=False,
        )
        self.assertEqual(_sha256_file(jsonl_path), initial_sha)

        for bad_tid in ("../escape", ".leading-dot"):
            proc_bad_tid = _run_state_gate(
                [
                    "telemetry",
                    "record-outcome",
                    "--task-id",
                    bad_tid,
                    "--result",
                    "passed",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(jsonl_path),
                ]
            )
            self._assert_rejected_cli(
                proc_bad_tid, "record-outcome", f"bad_task_id:{bad_tid}"
            )
            self.assertEqual(_sha256_file(jsonl_path), initial_sha)

        # 3. Size limits (8 KiB per line / 1 MiB per file) & corrupt JSONL
        near_limit_path = scratch / "near-limit.jsonl"
        pad_line = (
            json.dumps(
                {
                    "schema": "routing-telemetry/1",
                    "event_type": "outcome",
                    "task_id": "WFRT-pad",
                    "ts": "2026-12-30T12:00:00Z",
                    "result": "passed",
                },
                separators=(",", ":"),
            )
            + "\n"
        ).encode("utf-8")
        # Fill to 1,048,500 bytes (<= 1,048,576; appending one more event exceeds 1 MiB)
        repeat_count = 1048500 // len(pad_line)
        base_bytes = pad_line * repeat_count
        final_tid_len = 1048500 - len(base_bytes) - (len(pad_line) - len("WFRT-pad"))
        if final_tid_len >= 1:
            tail_line = (
                json.dumps(
                    {
                        "schema": "routing-telemetry/1",
                        "event_type": "outcome",
                        "task_id": "W" + ("p" * (final_tid_len - 1)),
                        "ts": "2026-12-30T12:00:00Z",
                        "result": "passed",
                    },
                    separators=(",", ":"),
                )
                + "\n"
            ).encode("utf-8")
            near_limit_bytes = base_bytes + tail_line
        else:
            near_limit_bytes = base_bytes
        self.assertLessEqual(len(near_limit_bytes), 1048576)
        self.assertGreaterEqual(len(near_limit_bytes), 1048400)
        near_limit_path.write_bytes(near_limit_bytes)
        near_limit_sha = _sha256_file(near_limit_path)

        proc_over_write = _run_state_gate(
            [
                "telemetry",
                "record-outcome",
                "--task-id",
                "WFRT-p2-over",
                "--result",
                "passed",
                "--allowed-root",
                str(scratch),
                "--file",
                str(near_limit_path),
            ]
        )
        # AC-ASSERT: WFRT_S02_2 寫入前檢查總大小超過 1 MiB 必須拒絕（exit 2）且原檔 SHA-256 零變動
        self._assert_rejected_cli(
            proc_over_write, "record-outcome", "prewrite_over_1mib"
        )
        self.assertEqual(_sha256_file(near_limit_path), near_limit_sha)

        oversize_line_path = scratch / "oversize-line.jsonl"
        oversize_line_payload = {
            "schema": "routing-telemetry/1",
            "event_type": "outcome",
            "task_id": "WFRT-bigline",
            "ts": "2026-12-30T12:00:00Z",
            "result": "passed",
            "pad": "x" * 8250,
        }
        oversize_line_path.write_text(
            json.dumps(oversize_line_payload) + "\n", encoding="utf-8"
        )
        self.assertGreater(oversize_line_path.stat().st_size, 8192)
        self.assertLessEqual(oversize_line_path.stat().st_size, 1048576)

        proc_val_bigline = _run_state_gate(
            [
                "telemetry",
                "validate",
                "--allowed-root",
                str(scratch),
                "--file",
                str(oversize_line_path),
            ]
        )
        self._assert_rejected_cli(proc_val_bigline, "validate", "validate_oversize_line")

        proc_sum_bigline = _run_state_gate(
            [
                "telemetry",
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(oversize_line_path),
            ]
        )
        self._assert_null_unknown_summary(
            proc_sum_bigline,
            ("line_too_large", "file_too_large"),
            "summarize_oversize_line",
        )

        oversize_file_path = scratch / "oversize-file.jsonl"
        over_count = (1048576 // len(pad_line)) + 10
        oversize_file_path.write_bytes(pad_line * over_count)
        self.assertGreater(oversize_file_path.stat().st_size, 1048576)

        proc_val_bigfile = _run_state_gate(
            [
                "telemetry",
                "validate",
                "--allowed-root",
                str(scratch),
                "--file",
                str(oversize_file_path),
            ]
        )
        self._assert_rejected_cli(proc_val_bigfile, "validate", "validate_oversize_file")

        proc_sum_bigfile = _run_state_gate(
            [
                "telemetry",
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(oversize_file_path),
            ]
        )
        self._assert_null_unknown_summary(
            proc_sum_bigfile,
            ("file_too_large",),
            "summarize_oversize_file",
        )

        corrupt_path = scratch / "corrupt.jsonl"
        corrupt_path.write_text("{not-valid-json\n", encoding="utf-8")

        proc_val_corrupt = _run_state_gate(
            [
                "telemetry",
                "validate",
                "--allowed-root",
                str(scratch),
                "--file",
                str(corrupt_path),
            ]
        )
        self._assert_rejected_cli(proc_val_corrupt, "validate", "validate_corrupt")

        proc_sum_corrupt = _run_state_gate(
            [
                "telemetry",
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(corrupt_path),
            ]
        )
        self._assert_null_unknown_summary(
            proc_sum_corrupt,
            ("invalid_json",),
            "summarize_corrupt",
        )


if __name__ == "__main__":
    unittest.main()
