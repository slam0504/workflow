#!/usr/bin/env python3
"""Unit and subprocess CLI tests for telemetry record-* subcommands (M3)."""

from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import unittest
import uuid
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPTS_DIR = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts"
STATE_GATE_PY = SCRIPTS_DIR / "l0-state-gate.py"
TELEMETRY_PY = SCRIPTS_DIR / "l0-routing-telemetry.py"
TRIAGE_PY = SCRIPTS_DIR / "l0-triage.py"
SCRATCH_ROOT = REPO_ROOT / ".scratch"
CIRCUIT_BREAKER_TRACE_DIR = SCRATCH_ROOT / "circuit-breaker"

MAX_FILE_BYTES = 1048576
MAX_LINE_BYTES = 8192

EXPECTED_FEATURE_KEYS = {
    "changed_files_count",
    "cross_module_edges",
    "similar_failure_count",
    "spec_ambiguity",
    "coverage_gap",
    "matched_risk_tags",
}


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


def _write_json(path: Path, payload: Any) -> Path:
    path.write_text(json.dumps(payload, ensure_ascii=False) + "\n", encoding="utf-8")
    return path


def _load_telemetry_module() -> Any:
    mod_name = "l0_routing_telemetry_record_test"
    sys.modules.pop(mod_name, None)
    spec = importlib.util.spec_from_file_location(mod_name, str(TELEMETRY_PY))
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = mod
    spec.loader.exec_module(mod)
    return mod


class TestTelemetryRecordCli(unittest.TestCase):
    """Subprocess and API tests for record-triage, record-breaker, record-outcome."""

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

    def _seed_jsonl(self, path: Path) -> str:
        seed = {
            "schema": "routing-telemetry/1",
            "event_type": "outcome",
            "task_id": "seed-1",
            "ts": "2026-12-30T12:00:00Z",
            "result": "passed",
        }
        path.write_text(json.dumps(seed, ensure_ascii=False) + "\n", encoding="utf-8")
        return _sha256_file(path)

    def _assert_no_local_path_leak(
        self, proc: subprocess.CompletedProcess, label: str
    ) -> None:
        for stream_name, text in (("stdout", proc.stdout), ("stderr", proc.stderr)):
            self.assertNotIn("/" + "Users/", text, f"[{label}] {stream_name} leaked Users")
            self.assertNotIn("/" + "home/", text, f"[{label}] {stream_name} leaked home")

    def test_record_triage_raw_list_files_force_route_and_tag_filtering(self) -> None:
        scratch = self._new_scratch_dir("rt-rec-triage")
        jsonl = scratch / "telemetry.jsonl"

        # 1. Raw input with changed_files list and mixed risk_tags (non-hard filtered out)
        raw_high = _write_json(
            scratch / "triage-list.json",
            {
                "changed_files": ["src/a.py", "src/b.py", "src/c.py"],
                "cross_module_edges": 1,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.2,
                "coverage_gap": 0.1,
                "risk_tags": ["ui-copy", "SECURITY-BOUNDARY", "payment", "security_boundary"],
            },
        )
        p1 = _run_telemetry(
            [
                "record-triage",
                "--input",
                str(raw_high),
                "--task-id",
                "task..triage-1",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(p1.returncode, 0, p1.stdout + p1.stderr)
        out1 = json.loads(p1.stdout)
        self.assertTrue(out1["ok"])
        self.assertEqual(out1["command"], "record-triage")
        self.assertEqual(out1["l0_route"], "mcts")
        self.assertEqual(out1["adopted_route"], "mcts")

        # 2. Low-risk input with force_route upgrade restores real l0_route="fast"
        raw_low_upgrade = _write_json(
            scratch / "triage-force.json",
            {
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.1,
                "coverage_gap": 0.1,
                "risk_tags": ["non_hard_tag"],
                "force_route": "mcts",
            },
        )
        p2 = _run_telemetry(
            [
                "record-triage",
                "--input",
                str(raw_low_upgrade),
                "--task-id",
                "task-triage-2",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(p2.returncode, 0, p2.stdout + p2.stderr)

        lines = jsonl.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines), 2)
        ev1 = json.loads(lines[0])
        self.assertEqual(set(ev1["features"].keys()), EXPECTED_FEATURE_KEYS)
        self.assertEqual(ev1["features"]["changed_files_count"], 3)
        self.assertEqual(
            ev1["features"]["matched_risk_tags"], ["security_boundary", "payment"]
        )
        self.assertNotIn("src/a.py", lines[0])
        self.assertNotIn("ui-copy", lines[0])
        self.assertTrue(ev1["ts"].endswith("Z"))

        ev2 = json.loads(lines[1])
        self.assertEqual(ev2["l0_route"], "fast")
        self.assertEqual(ev2["adopted_route"], "mcts")
        self.assertEqual(ev2["features"]["matched_risk_tags"], [])

    def test_record_triage_preevaluated_single_output_and_tamper_rejection(self) -> None:
        scratch = self._new_scratch_dir("rt-rec-preeval")
        jsonl = scratch / "telemetry.jsonl"

        raw_low = _write_json(
            scratch / "raw-low.json",
            {
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.1,
                "coverage_gap": 0.1,
                "risk_tags": [],
            },
        )
        triage_proc = _run_triage(["--input", str(raw_low), "--force-route", "mcts"])
        self.assertEqual(triage_proc.returncode, 0, triage_proc.stdout + triage_proc.stderr)
        preeval_payload = json.loads(triage_proc.stdout)
        preeval_path = _write_json(scratch / "preeval-upgraded.json", preeval_payload)

        proc_ok = _run_telemetry(
            [
                "record-triage",
                "--input",
                str(preeval_path),
                "--task-id",
                "preeval-task-1",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(proc_ok.returncode, 0, proc_ok.stdout + proc_ok.stderr)
        ev = json.loads(jsonl.read_text(encoding="utf-8").splitlines()[0])
        self.assertEqual(ev["l0_route"], "fast")
        self.assertEqual(ev["adopted_route"], "mcts")
        sha_before = _sha256_file(jsonl)

        # Extra forbidden key inside factors must be rejected
        bad_factors = json.loads(json.dumps(preeval_payload))
        bad_factors["factors"]["prompt"] = "raw prompt"
        bad_factors_path = _write_json(scratch / "preeval-bad-factors.json", bad_factors)
        proc_bad_f = _run_telemetry(
            [
                "record-triage",
                "--input",
                str(bad_factors_path),
                "--task-id",
                "preeval-task-2",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(proc_bad_f.returncode, 2)
        self.assertEqual(json.loads(proc_bad_f.stdout)["reason"], "unexpected_keys")
        self.assertEqual(_sha256_file(jsonl), sha_before)

        # Tampered high-risk pre-evaluated output claiming route="fast" must be rejected
        tampered = json.loads(json.dumps(preeval_payload))
        tampered["route"] = "fast"
        tampered["risk_level"] = "low"
        tampered["factors"].pop("upgraded_from_route", None)
        tampered["factors"]["risk_tags"] = ["security_boundary"]
        tampered["factors"]["matched_hard_risk_tags"] = ["security_boundary"]
        tampered_path = _write_json(scratch / "preeval-tampered.json", tampered)
        proc_tampered = _run_telemetry(
            [
                "record-triage",
                "--input",
                str(tampered_path),
                "--task-id",
                "preeval-task-3",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(proc_tampered.returncode, 2)
        self.assertEqual(json.loads(proc_tampered.stdout)["reason"], "downgrade_forbidden")
        self.assertEqual(_sha256_file(jsonl), sha_before)

    def test_record_triage_rejects_non_whitelist_keys_without_modifying_file(self) -> None:
        scratch = self._new_scratch_dir("rt-rec-triage-badkeys")
        jsonl = scratch / "telemetry.jsonl"
        sha_before = self._seed_jsonl(jsonl)

        for key in ("prompt", "code", "diff", "path", "cwd", "token", "secret"):
            bad_path = _write_json(
                scratch / f"bad-{key}.json",
                {
                    "changed_files": 1,
                    "cross_module_edges": 0,
                    "similar_failure_count": 0,
                    "spec_ambiguity": 0.1,
                    "coverage_gap": 0.1,
                    "risk_tags": [],
                    key: "sensitive",
                },
            )
            proc = _run_telemetry(
                [
                    "record-triage",
                    "--input",
                    str(bad_path),
                    "--task-id",
                    "triage-bad-key",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(jsonl),
                ]
            )
            self.assertEqual(proc.returncode, 2)
            self._assert_no_local_path_leak(proc, f"triage-bad-key:{key}")
            payload = json.loads(proc.stdout)
            self.assertEqual(payload["command"], "record-triage")
            self.assertIs(payload["ok"], False)
            self.assertEqual(payload["reason"], "unexpected_keys")
            self.assertEqual(_sha256_file(jsonl), sha_before)

    def test_record_breaker_closed_tripped_reason_sanitization_and_zero_trace_side_effects(
        self,
    ) -> None:
        scratch = self._new_scratch_dir("rt-rec-breaker")
        jsonl = scratch / "telemetry.jsonl"
        trace_before = _snapshot_dir(CIRCUIT_BREAKER_TRACE_DIR)

        # 1. Closed (exit 0)
        closed_path = _write_json(
            scratch / "closed.json",
            {
                "state": "closed",
                "consecutive_failures": 0,
                "outcome": "success",
                "changed_files": ["teamwork-workflow/skill/scripts/l0-routing-telemetry.py"],
                "allowed_files": ["teamwork-workflow/skill/scripts/"],
            },
        )
        p_closed = _run_telemetry(
            [
                "record-breaker",
                "--input",
                str(closed_path),
                "--task-id",
                "brk-task-1",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(p_closed.returncode, 0, p_closed.stdout + p_closed.stderr)
        out_closed = json.loads(p_closed.stdout)
        self.assertTrue(out_closed["ok"])
        self.assertIs(out_closed["should_trip"], False)
        self.assertIs(out_closed["executed_abort"], False)

        # 2. Tripped with duplicate scope violations + absolute path + failure threshold (exit 1)
        local_abs = "/" + "Users/alice/private/secret.py"
        tripped_path = _write_json(
            scratch / "tripped.json",
            {
                "sequence_id": "seq-scope-1",
                "state": "closed",
                "consecutive_failures": 2,
                "outcome": "failure",
                "changed_files": [
                    "outside/file1.py",
                    "outside/file2.py",
                    local_abs,
                ],
                "allowed_files": ["teamwork-workflow/skill/scripts/"],
            },
        )
        p_trip = _run_telemetry(
            [
                "record-breaker",
                "--input",
                str(tripped_path),
                "--task-id",
                "brk-task-2",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(p_trip.returncode, 1, p_trip.stdout + p_trip.stderr)
        self._assert_no_local_path_leak(p_trip, "breaker-tripped")
        out_trip = json.loads(p_trip.stdout)
        self.assertIs(out_trip["should_trip"], True)
        self.assertIs(out_trip["executed_abort"], False)
        self.assertEqual(
            out_trip["reason_codes"],
            [
                "scope_out_of_bounds",
                "absolute_path_forbidden",
                "consecutive_failures_threshold_reached",
            ],
        )

        # 3. Event sequence tripping cleanly
        events_path = _write_json(
            scratch / "events-trip.json",
            {
                "state": "closed",
                "events": [
                    {"outcome": "failure"},
                    {"outcome": "failure"},
                    {"outcome": "failure"},
                ],
            },
        )
        p_ev = _run_telemetry(
            [
                "record-breaker",
                "--input",
                str(events_path),
                "--task-id",
                "brk-task-3",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(p_ev.returncode, 1, p_ev.stdout + p_ev.stderr)

        lines = jsonl.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines), 3)
        for raw_line in lines:
            self.assertNotIn("outside/file", raw_line)
            self.assertNotIn("Users/alice", raw_line)
            ev = json.loads(raw_line)
            self.assertIs(ev["executed_abort"], False)
            for code in ev["reason_codes"]:
                self.assertNotIn(":", code)
                self.assertNotIn("/", code)

        # Zero side effects under .scratch/circuit-breaker
        trace_after = _snapshot_dir(CIRCUIT_BREAKER_TRACE_DIR)
        self.assertEqual(trace_after, trace_before)

    def test_record_breaker_empty_sample_and_non_whitelist_fail_closed(self) -> None:
        scratch = self._new_scratch_dir("rt-rec-breaker-fail")
        jsonl = scratch / "telemetry.jsonl"
        sha_before = self._seed_jsonl(jsonl)
        trace_before = _snapshot_dir(CIRCUIT_BREAKER_TRACE_DIR)

        cases = [
            ("missing_obs", {}, "empty_sample"),
            ("empty_events", {"events": []}, "empty_sample"),
            ("empty_event_elem", {"events": [{}]}, "empty_sample"),
            (
                "top_extra_key",
                {"state": "closed", "outcome": "success", "prompt": "secret"},
                "unexpected_keys",
            ),
            (
                "event_extra_key",
                {"events": [{"outcome": "success", "secret": "leak"}]},
                "unexpected_keys",
            ),
        ]
        for label, payload, expected_reason in cases:
            in_path = _write_json(scratch / f"{label}.json", payload)
            proc = _run_telemetry(
                [
                    "record-breaker",
                    "--input",
                    str(in_path),
                    "--task-id",
                    "brk-fail",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(jsonl),
                ]
            )
            self.assertEqual(proc.returncode, 2, f"[{label}] {proc.stdout}")
            data = json.loads(proc.stdout)
            self.assertEqual(data["command"], "record-breaker")
            self.assertIs(data["ok"], False)
            self.assertEqual(data["reason"], expected_reason)
            self.assertEqual(_sha256_file(jsonl), sha_before)

        self.assertEqual(_snapshot_dir(CIRCUIT_BREAKER_TRACE_DIR), trace_before)

    def test_record_outcome_all_valid_results_and_invalid_rejections(self) -> None:
        scratch = self._new_scratch_dir("rt-rec-outcome")
        jsonl = scratch / "telemetry.jsonl"

        valid_results = ("passed", "failed", "reworked", "escalated")
        for idx, res in enumerate(valid_results, start=1):
            proc = _run_telemetry(
                [
                    "record-outcome",
                    "--task-id",
                    f"out..task-{idx}",
                    "--result",
                    res,
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(jsonl),
                ]
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            out = json.loads(proc.stdout)
            self.assertTrue(out["ok"])
            self.assertEqual(out["result"], res)

        lines = jsonl.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines), 4)
        self.assertEqual(
            [json.loads(ln)["result"] for ln in lines], list(valid_results)
        )
        sha_before = _sha256_file(jsonl)

        for bad_res in ("aborted", "unknown", "PASS", ""):
            proc = _run_telemetry(
                [
                    "record-outcome",
                    "--task-id",
                    "out-bad",
                    "--result",
                    bad_res,
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(jsonl),
                ]
            )
            self.assertEqual(proc.returncode, 2)
            self.assertEqual(json.loads(proc.stdout)["command"], "record-outcome")
            self.assertIs(json.loads(proc.stdout)["ok"], False)
            self.assertEqual(_sha256_file(jsonl), sha_before)

        for bad_tid in ("..", ".a", "../escape", "a/b"):
            proc = _run_telemetry(
                [
                    "record-outcome",
                    "--task-id",
                    bad_tid,
                    "--result",
                    "passed",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(jsonl),
                ]
            )
            self.assertEqual(proc.returncode, 2)
            self.assertEqual(json.loads(proc.stdout)["reason"], "invalid_task_id")
            self.assertEqual(_sha256_file(jsonl), sha_before)

    def test_prewrite_size_limits_and_python39_recursion_error_handling(self) -> None:
        scratch = self._new_scratch_dir("rt-rec-limits")

        # 1. Near 1 MiB file: appending one more event must fail pre-write with SHA-256 unchanged
        near_path = scratch / "near-1mib.jsonl"
        pad_line = (
            json.dumps(
                {
                    "schema": "routing-telemetry/1",
                    "event_type": "outcome",
                    "task_id": "pad-1",
                    "ts": "2026-12-30T12:00:00Z",
                    "result": "passed",
                },
                separators=(",", ":"),
            )
            + "\n"
        ).encode("utf-8")
        near_bytes = pad_line * (MAX_FILE_BYTES // len(pad_line))
        self.assertLessEqual(len(near_bytes), MAX_FILE_BYTES)
        self.assertGreater(len(near_bytes) + len(pad_line), MAX_FILE_BYTES)
        near_path.write_bytes(near_bytes)
        near_sha = _sha256_file(near_path)

        proc_over = _run_telemetry(
            [
                "record-outcome",
                "--task-id",
                "pad-overflow",
                "--result",
                "passed",
                "--allowed-root",
                str(scratch),
                "--file",
                str(near_path),
            ]
        )
        self.assertEqual(proc_over.returncode, 2)
        self.assertEqual(json.loads(proc_over.stdout)["reason"], "file_too_large")
        self.assertEqual(_sha256_file(near_path), near_sha)

        # 2. Pre-write 8 KiB single-line guard (direct API check with oversized valid schema event)
        mod = _load_telemetry_module()
        line_guard_path = scratch / "line-guard.jsonl"
        line_guard_sha = self._seed_jsonl(line_guard_path)
        oversized_event = {
            "schema": "routing-telemetry/1",
            "event_type": "triage",
            "task_id": "big-line-task",
            "ts": "2026-12-30T12:00:00Z",
            "features": {
                "changed_files_count": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.1,
                "coverage_gap": 0.1,
                "matched_risk_tags": ["security_boundary"] * 450,
            },
            "score": 0.85,
            "risk_level": "high",
            "l0_route": "mcts",
            "adopted_route": "mcts",
        }
        self.assertGreater(
            len(json.dumps(oversized_event, separators=(",", ":")).encode("utf-8")),
            MAX_LINE_BYTES,
        )
        with self.assertRaises(mod._TelemetryOversizeError) as ctx:
            mod.append_telemetry_event(oversized_event, str(line_guard_path), str(scratch))
        self.assertEqual(ctx.exception.reason_code, "line_too_large")
        self.assertEqual(_sha256_file(line_guard_path), line_guard_sha)

        # 3. Deeply nested JSON (triggers RecursionError on Python 3.9; safely rejected on newer Pythons)
        deep_json = ('{"a":' * 1200) + "1" + ("}" * 1200)
        deep_input = scratch / "deep-input.json"
        deep_input.write_text(deep_json, encoding="utf-8")
        deep_jsonl = scratch / "deep-read.jsonl"
        deep_jsonl.write_text(deep_json + "\n", encoding="utf-8")
        target = scratch / "target.jsonl"
        target_sha = self._seed_jsonl(target)

        triggers_recursion_error = False
        try:
            json.loads(deep_json)
        except RecursionError:
            triggers_recursion_error = True
        if sys.version_info[:2] <= (3, 9):
            self.assertTrue(
                triggers_recursion_error,
                "expected RecursionError on Python <= 3.9 for 1200-level nested JSON",
            )

        allowed_deep_reasons = (
            ("invalid_json",)
            if triggers_recursion_error
            else (
                "invalid_json",
                "unexpected_keys",
                "invalid_structure",
                "event_not_object",
                "input_not_object",
            )
        )

        proc_in = _run_telemetry(
            [
                "record-triage",
                "--input",
                str(deep_input),
                "--task-id",
                "deep-1",
                "--allowed-root",
                str(scratch),
                "--file",
                str(target),
            ]
        )
        self.assertEqual(proc_in.returncode, 2)
        self.assertNotIn("Traceback", proc_in.stdout + proc_in.stderr)
        in_data = json.loads(proc_in.stdout)
        self.assertIs(in_data["ok"], False)
        self.assertIn(in_data["reason"], allowed_deep_reasons)
        self.assertEqual(_sha256_file(target), target_sha)

        proc_val = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", str(deep_jsonl)]
        )
        self.assertEqual(proc_val.returncode, 2)
        self.assertNotIn("Traceback", proc_val.stdout + proc_val.stderr)
        val_data = json.loads(proc_val.stdout)
        self.assertIs(val_data["ok"], False)
        self.assertEqual(val_data["state"], "unknown")
        self.assertIn(val_data["reason"], allowed_deep_reasons)

        proc_sum = _run_telemetry(
            [
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(deep_jsonl),
            ]
        )
        self.assertEqual(proc_sum.returncode, 2)
        self.assertNotIn("Traceback", proc_sum.stdout + proc_sum.stderr)
        sum_data = json.loads(proc_sum.stdout)
        self.assertEqual(sum_data["state"], "unknown")
        self.assertIn(sum_data["reason"], allowed_deep_reasons)

        # 4. Strict JSON input checks: NaN, duplicate keys, symlinked --input
        nan_input = scratch / "nan-input.json"
        nan_input.write_text(
            '{"changed_files":1,"cross_module_edges":0,"similar_failure_count":0,'
            '"spec_ambiguity":NaN,"coverage_gap":0.1,"risk_tags":[]}',
            encoding="utf-8",
        )
        dup_input = scratch / "dup-input.json"
        dup_input.write_text(
            '{"changed_files":1,"changed_files":2,"cross_module_edges":0,'
            '"similar_failure_count":0,"spec_ambiguity":0.1,"coverage_gap":0.1,"risk_tags":[]}',
            encoding="utf-8",
        )
        good_input = _write_json(
            scratch / "good-input.json",
            {
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.1,
                "coverage_gap": 0.1,
                "risk_tags": [],
            },
        )
        link_input = scratch / "link-input.json"
        link_input.symlink_to(good_input)

        for label, bad_in, expected_reason in (
            ("nan", nan_input, "invalid_json"),
            ("dup", dup_input, "duplicate_json_key"),
            ("symlink_in", link_input, "symlink_not_allowed"),
        ):
            proc = _run_telemetry(
                [
                    "record-triage",
                    "--input",
                    str(bad_in),
                    "--task-id",
                    "strict-in",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(target),
                ]
            )
            self.assertEqual(proc.returncode, 2, f"[{label}] {proc.stdout}")
            self.assertEqual(json.loads(proc.stdout)["reason"], expected_reason)
            self.assertEqual(_sha256_file(target), target_sha)

    def test_record_outcome_appends_safely_when_existing_file_lacks_trailing_newline(
        self,
    ) -> None:
        scratch = self._new_scratch_dir("rt-rec-no-nl")
        jsonl = scratch / "no-trailing-nl.jsonl"
        first_event = {
            "schema": "routing-telemetry/1",
            "event_type": "outcome",
            "task_id": "first-no-nl",
            "ts": "2026-12-30T12:00:00Z",
            "result": "passed",
        }
        first_line = json.dumps(first_event, ensure_ascii=False, separators=(",", ":"))
        jsonl.write_bytes(first_line.encode("utf-8"))
        self.assertFalse(jsonl.read_bytes().endswith(b"\n"))

        proc = _run_telemetry(
            [
                "record-outcome",
                "--task-id",
                "second-after-no-nl",
                "--result",
                "reworked",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        out = json.loads(proc.stdout)
        self.assertTrue(out["ok"])
        self.assertEqual(out["task_id"], "second-after-no-nl")
        self.assertEqual(out["result"], "reworked")

        raw = jsonl.read_bytes()
        self.assertTrue(raw.endswith(b"\n"))
        self.assertNotIn(b"\n\n", raw)
        lines = raw.decode("utf-8").splitlines()
        self.assertEqual(len(lines), 2)
        ev1 = json.loads(lines[0])
        ev2 = json.loads(lines[1])
        self.assertEqual(ev1, first_event)
        self.assertEqual(ev2["task_id"], "second-after-no-nl")
        self.assertEqual(ev2["result"], "reworked")

        val_proc = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", str(jsonl)]
        )
        self.assertEqual(val_proc.returncode, 0, val_proc.stdout + val_proc.stderr)
        self.assertTrue(json.loads(val_proc.stdout)["ok"])

        sum_proc = _run_telemetry(
            ["summarize", "--json", "--allowed-root", str(scratch), "--file", str(jsonl)]
        )
        self.assertEqual(sum_proc.returncode, 0, sum_proc.stdout + sum_proc.stderr)
        summary = json.loads(sum_proc.stdout)
        self.assertEqual(summary["state"], "available")
        self.assertEqual(summary["event_count"], 2)
        self.assertEqual(summary["outcome_count"], 2)

    def test_record_outcome_missing_trailing_newline_at_1mib_boundary_rejected_unchanged(
        self,
    ) -> None:
        scratch = self._new_scratch_dir("rt-rec-no-nl-1mib")
        boundary_path = scratch / "boundary-no-nl.jsonl"

        new_task_id = "boundary-no-nl-2"
        new_line_template = (
            json.dumps(
                {
                    "schema": "routing-telemetry/1",
                    "event_type": "outcome",
                    "task_id": new_task_id,
                    "ts": "2026-12-30T12:00:00Z",
                    "result": "passed",
                },
                ensure_ascii=False,
                separators=(",", ":"),
            )
            + "\n"
        ).encode("utf-8")
        new_line_bytes_len = len(new_line_template)
        target_existing_size = MAX_FILE_BYTES - new_line_bytes_len

        def _make_pad_line(suffix_len: int) -> bytes:
            tid = "p" + ("x" * suffix_len)
            return json.dumps(
                {
                    "schema": "routing-telemetry/1",
                    "event_type": "outcome",
                    "task_id": tid,
                    "ts": "2026-12-30T12:00:00Z",
                    "result": "passed",
                },
                ensure_ascii=False,
                separators=(",", ":"),
            ).encode("utf-8")

        base_len = len(_make_pad_line(0))
        with_nl_len = base_len + 1
        full_lines_count = (target_existing_size - base_len) // with_nl_len
        rem = target_existing_size - (full_lines_count * with_nl_len + base_len)
        extra_penultimate = min(rem, 63)
        extra_last = rem - extra_penultimate
        self.assertLessEqual(extra_last, 63)

        chunks = [(_make_pad_line(0) + b"\n")] * (full_lines_count - 1)
        chunks.append(_make_pad_line(extra_penultimate) + b"\n")
        chunks.append(_make_pad_line(extra_last))
        existing_bytes = b"".join(chunks)

        self.assertEqual(len(existing_bytes), target_existing_size)
        self.assertFalse(existing_bytes.endswith(b"\n"))
        self.assertEqual(
            len(existing_bytes) + 1 + new_line_bytes_len, MAX_FILE_BYTES + 1
        )

        boundary_path.write_bytes(existing_bytes)
        sha_before = _sha256_file(boundary_path)

        proc = _run_telemetry(
            [
                "record-outcome",
                "--task-id",
                new_task_id,
                "--result",
                "passed",
                "--allowed-root",
                str(scratch),
                "--file",
                str(boundary_path),
            ]
        )
        self.assertEqual(proc.returncode, 2, proc.stdout + proc.stderr)
        payload = json.loads(proc.stdout)
        self.assertIs(payload["ok"], False)
        self.assertEqual(payload["reason"], "file_too_large")
        self.assertEqual(_sha256_file(boundary_path), sha_before)

    def test_record_outcome_existing_trailing_newline_appends_without_blank_line(
        self,
    ) -> None:
        scratch = self._new_scratch_dir("rt-rec-with-nl")
        jsonl = scratch / "with-trailing-nl.jsonl"
        self._seed_jsonl(jsonl)
        self.assertTrue(jsonl.read_bytes().endswith(b"\n"))

        proc = _run_telemetry(
            [
                "record-outcome",
                "--task-id",
                "second-with-nl",
                "--result",
                "failed",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertTrue(json.loads(proc.stdout)["ok"])

        raw = jsonl.read_bytes()
        self.assertTrue(raw.endswith(b"\n"))
        self.assertNotIn(b"\n\n", raw)
        lines = raw.decode("utf-8").splitlines()
        self.assertEqual(len(lines), 2)
        self.assertEqual(json.loads(lines[0])["task_id"], "seed-1")
        self.assertEqual(json.loads(lines[1])["task_id"], "second-with-nl")
        self.assertEqual(json.loads(lines[1])["result"], "failed")

        val_proc = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", str(jsonl)]
        )
        self.assertEqual(val_proc.returncode, 0, val_proc.stdout + val_proc.stderr)
        self.assertTrue(json.loads(val_proc.stdout)["ok"])

        sum_proc = _run_telemetry(
            ["summarize", "--json", "--allowed-root", str(scratch), "--file", str(jsonl)]
        )
        self.assertEqual(sum_proc.returncode, 0, sum_proc.stdout + sum_proc.stderr)
        summary = json.loads(sum_proc.stdout)
        self.assertEqual(summary["state"], "available")
        self.assertEqual(summary["event_count"], 2)
        self.assertEqual(summary["outcome_count"], 2)


if __name__ == "__main__":
    unittest.main()
