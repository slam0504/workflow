#!/usr/bin/env python3
"""CLI and I/O boundary tests for l0-state-gate.py telemetry validate/summarize (M2)."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import unittest
import uuid
from pathlib import Path
from typing import Any, Dict, List

REPO_ROOT = Path(__file__).resolve().parents[2]
STATE_GATE_PY = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "l0-state-gate.py"
)
SCRATCH_ROOT = REPO_ROOT / ".scratch"

MAX_FILE_BYTES = 1048576
MAX_LINE_BYTES = 8192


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


def _sample_events() -> List[Dict[str, Any]]:
    return [
        {
            "schema": "routing-telemetry/1",
            "event_type": "triage",
            "task_id": "a..b",
            "ts": "2026-12-30T12:00:00Z",
            "features": {
                "changed_files_count": 2,
                "cross_module_edges": 1,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.2,
                "coverage_gap": 0.1,
                "matched_risk_tags": ["security_boundary", "l0_gate"],
            },
            "score": 0.85,
            "risk_level": "high",
            "l0_route": "mcts",
            "adopted_route": "mcts",
        },
        {
            "schema": "routing-telemetry/1",
            "event_type": "breaker",
            "task_id": "a..b",
            "ts": "2026-12-30T12:01:00+00:00",
            "state": "open",
            "should_trip": True,
            "recommended_action": "escalate_mcts",
            "executed_abort": False,
            "consecutive_failures": 3,
            "reason_codes": [
                "consecutive_failures_threshold_reached",
                "scope_out_of_bounds",
            ],
        },
        {
            "schema": "routing-telemetry/1",
            "event_type": "outcome",
            "task_id": "a..b",
            "ts": "2026-12-30T12:02:00Z",
            "result": "escalated",
        },
    ]


class TestTelemetrySummarizeCli(unittest.TestCase):
    """Subprocess tests for validate & summarize read-only CLI security boundaries."""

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
            self.assertIs(type(summary[key]), int, f"{key} must be strict int")
        for dist_key in ("l0_route_distribution", "adopted_route_distribution"):
            for route in ("fast", "standard", "mcts"):
                self.assertIs(
                    type(summary[dist_key][route]),
                    int,
                    f"{dist_key}[{route}] must be strict int",
                )
        self.assertIs(summary["executed_abort_all_false"], True)

    def test_valid_validate_and_summarize_json_and_text(self) -> None:
        scratch = self._new_scratch_dir("rt-valid")
        jsonl = scratch / "routing-telemetry.jsonl"
        events = _sample_events()
        jsonl.write_text(
            "".join(json.dumps(ev, ensure_ascii=False) + "\n" for ev in events),
            encoding="utf-8",
        )

        val = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", str(jsonl)]
        )
        self.assertEqual(val.returncode, 0, val.stderr)
        val_data = json.loads(val.stdout)
        self.assertTrue(val_data["ok"])
        self.assertEqual(val_data["command"], "validate")
        self.assertEqual(val_data["state"], "available")
        self.assertEqual(val_data["event_count"], 3)
        self.assertIs(type(val_data["event_count"]), int)

        sum_json = _run_telemetry(
            [
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(jsonl),
            ]
        )
        self.assertEqual(sum_json.returncode, 0, sum_json.stderr)
        summary = json.loads(sum_json.stdout)
        self.assertEqual(summary["state"], "available")
        self.assertEqual(summary["event_count"], 3)
        self.assertEqual(summary["task_count"], 1)
        self.assertEqual(summary["triage_count"], 1)
        self.assertEqual(summary["breaker_event_count"], 1)
        self.assertEqual(summary["outcome_count"], 1)
        self.assertEqual(summary["breaker_recommend_count"], 1)
        self.assertEqual(summary["downgrade_violations"], 0)
        self.assertEqual(
            summary["l0_route_distribution"],
            {"fast": 0, "standard": 0, "mcts": 1},
        )
        self.assertEqual(
            summary["adopted_route_distribution"],
            {"fast": 0, "standard": 0, "mcts": 1},
        )
        self.assertIsNone(summary["reason"])
        self._assert_summary_int_types(summary)

        sum_text = _run_telemetry(
            ["summarize", "--allowed-root", str(scratch), "--file", str(jsonl)]
        )
        self.assertEqual(sum_text.returncode, 0, sum_text.stderr)
        self.assertIn("state=available", sum_text.stdout)
        self.assertIn("event_count=3", sum_text.stdout)

    def test_invalid_subcommand_does_not_leak_local_path(self) -> None:
        probe_path = "/" + "Users/example/test"

        proc = _run_telemetry([probe_path])
        self.assertEqual(proc.returncode, 2)
        payload = json.loads(proc.stdout)
        self.assertIsNone(payload["command"])
        self.assertFalse(payload["ok"])
        self.assertEqual(payload["reason"], "invalid_arguments")
        self.assertNotIn(probe_path, proc.stdout)
        self.assertNotIn(probe_path, proc.stderr)
        self.assertNotIn("Users/example", proc.stdout)
        self.assertNotIn("Users/example", proc.stderr)

        # Also verify unknown flags carrying a local path never leak on stdout or stderr
        for argv in (
            ["--bogus=" + probe_path],
            ["validate", "--bogus", probe_path],
            ["summarize", "--json", "--bogus", probe_path],
        ):
            bad_proc = _run_telemetry(argv)
            self.assertEqual(bad_proc.returncode, 2)
            self.assertNotIn(probe_path, bad_proc.stdout)
            self.assertNotIn(probe_path, bad_proc.stderr)
            self.assertNotIn("Users/example", bad_proc.stdout)
            self.assertNotIn("Users/example", bad_proc.stderr)

    def test_missing_file_unavailable_vs_validate_exit_2(self) -> None:
        scratch = self._new_scratch_dir("rt-missing")
        missing = scratch / "does-not-exist.jsonl"

        sum_proc = _run_telemetry(
            [
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(missing),
            ]
        )
        self.assertEqual(sum_proc.returncode, 0, sum_proc.stderr)
        sum_data = json.loads(sum_proc.stdout)
        self.assertEqual(sum_data["state"], "unavailable")
        self.assertEqual(sum_data["reason"], "file_not_found")
        self.assertIsNone(sum_data["event_count"])
        self.assertIsNone(sum_data["task_count"])
        self.assertIsNone(sum_data["l0_route_distribution"])
        self.assertIsNone(sum_data["executed_abort_all_false"])

        val_proc = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", str(missing)]
        )
        self.assertEqual(val_proc.returncode, 2)
        val_data = json.loads(val_proc.stdout)
        self.assertFalse(val_data["ok"])
        self.assertEqual(val_data["reason"], "file_not_found")

    def test_empty_file_returns_zero_state_with_strict_int_zeros(self) -> None:
        scratch = self._new_scratch_dir("rt-empty")
        empty = scratch / "empty.jsonl"
        empty.write_text("", encoding="utf-8")

        val_proc = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", str(empty)]
        )
        self.assertEqual(val_proc.returncode, 0, val_proc.stderr)
        val_data = json.loads(val_proc.stdout)
        self.assertTrue(val_data["ok"])
        self.assertEqual(val_data["state"], "zero")
        self.assertEqual(val_data["event_count"], 0)
        self.assertIs(type(val_data["event_count"]), int)

        sum_proc = _run_telemetry(
            [
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(empty),
            ]
        )
        self.assertEqual(sum_proc.returncode, 0, sum_proc.stderr)
        summary = json.loads(sum_proc.stdout)
        self.assertEqual(summary["state"], "zero")
        self.assertEqual(summary["event_count"], 0)
        self._assert_summary_int_types(summary)

    def test_file_exceeding_1mib_rejected_as_file_too_large(self) -> None:
        scratch = self._new_scratch_dir("rt-bigfile")
        big_file = scratch / "oversize.jsonl"
        line = json.dumps(_sample_events()[2], ensure_ascii=False) + "\n"
        repeats = (MAX_FILE_BYTES // len(line.encode("utf-8"))) + 2
        big_file.write_text(line * repeats, encoding="utf-8")
        self.assertGreater(big_file.stat().st_size, MAX_FILE_BYTES)

        val_proc = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", str(big_file)]
        )
        self.assertEqual(val_proc.returncode, 2)
        self.assertEqual(json.loads(val_proc.stdout)["reason"], "file_too_large")

        sum_proc = _run_telemetry(
            [
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(big_file),
            ]
        )
        self.assertEqual(sum_proc.returncode, 2)
        sum_data = json.loads(sum_proc.stdout)
        self.assertEqual(sum_data["state"], "unknown")
        self.assertEqual(sum_data["reason"], "file_too_large")

    def test_line_exceeding_8kib_rejected_as_line_too_large(self) -> None:
        scratch = self._new_scratch_dir("rt-bigline")
        big_line_file = scratch / "longline.jsonl"
        base_line = json.dumps(_sample_events()[2], ensure_ascii=False)
        padded_line = base_line + (" " * (MAX_LINE_BYTES - len(base_line) + 16)) + "\n"
        big_line_file.write_text(padded_line, encoding="utf-8")
        self.assertGreater(len(padded_line.encode("utf-8")) - 1, MAX_LINE_BYTES)
        self.assertLess(big_line_file.stat().st_size, MAX_FILE_BYTES)

        val_proc = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", str(big_line_file)]
        )
        self.assertEqual(val_proc.returncode, 2)
        self.assertEqual(json.loads(val_proc.stdout)["reason"], "line_too_large")

        sum_proc = _run_telemetry(
            [
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(big_line_file),
            ]
        )
        self.assertEqual(sum_proc.returncode, 2)
        sum_data = json.loads(sum_proc.stdout)
        self.assertEqual(sum_data["state"], "unknown")
        self.assertEqual(sum_data["reason"], "line_too_large")

    def test_symlinks_file_parent_and_dangling_rejected(self) -> None:
        scratch = self._new_scratch_dir("rt-symlink")
        allowed = scratch / "allowed"
        outside = scratch / "outside"
        allowed.mkdir()
        outside.mkdir()

        real_in_allowed = allowed / "real.jsonl"
        real_in_allowed.write_text("", encoding="utf-8")
        real_outside = outside / "secret.jsonl"
        real_outside.write_text("", encoding="utf-8")

        file_link = allowed / "file-link.jsonl"
        file_link.symlink_to(real_in_allowed)

        parent_link = allowed / "parent-link"
        parent_link.symlink_to(outside)

        dangling_link = allowed / "dangling.jsonl"
        dangling_link.symlink_to(outside / "missing.jsonl")

        for target in (file_link, parent_link / "secret.jsonl", dangling_link):
            val_proc = _run_telemetry(
                ["validate", "--allowed-root", str(allowed), "--file", str(target)]
            )
            self.assertEqual(val_proc.returncode, 2)
            self.assertEqual(
                json.loads(val_proc.stdout)["reason"],
                "symlink_not_allowed",
            )

            sum_proc = _run_telemetry(
                [
                    "summarize",
                    "--json",
                    "--allowed-root",
                    str(allowed),
                    "--file",
                    str(target),
                ]
            )
            self.assertEqual(sum_proc.returncode, 2)
            sum_data = json.loads(sum_proc.stdout)
            self.assertEqual(sum_data["state"], "unknown")
            self.assertEqual(sum_data["reason"], "symlink_not_allowed")

    def test_tmp_private_tmp_traversal_and_default_scratch_boundaries(self) -> None:
        scratch = self._new_scratch_dir("rt-bounds")
        inside_file = scratch / "ok.jsonl"
        inside_file.write_text("", encoding="utf-8")

        # Forbidden /tmp and /private/tmp paths
        for tmp_path in ("/tmp/wfrt-forbidden.jsonl", "/private/tmp/wfrt-forbidden.jsonl"):
            val_proc = _run_telemetry(
                ["validate", "--allowed-root", str(scratch), "--file", tmp_path]
            )
            self.assertEqual(val_proc.returncode, 2)
            self.assertEqual(json.loads(val_proc.stdout)["reason"], "forbidden_tmp_path")

            sum_proc = _run_telemetry(
                [
                    "summarize",
                    "--json",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    tmp_path,
                ]
            )
            self.assertEqual(sum_proc.returncode, 2)
            self.assertEqual(json.loads(sum_proc.stdout)["reason"], "forbidden_tmp_path")

        # Explicit '..' traversal rejected
        traversal_arg = str(scratch / "sub" / ".." / "ok.jsonl")
        trav_proc = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", traversal_arg]
        )
        self.assertEqual(trav_proc.returncode, 2)
        self.assertEqual(
            json.loads(trav_proc.stdout)["reason"], "path_traversal_rejected"
        )

        # Default --allowed-root (<repo>/.scratch) accepts files inside .scratch
        default_ok = _run_telemetry(
            ["summarize", "--json", "--file", str(inside_file)]
        )
        self.assertEqual(default_ok.returncode, 0, default_ok.stderr)
        self.assertEqual(json.loads(default_ok.stdout)["state"], "zero")

        # Default --allowed-root rejects files outside .scratch
        outside_repo_file = REPO_ROOT / "README.md"
        default_reject = _run_telemetry(
            ["summarize", "--json", "--file", str(outside_repo_file)]
        )
        self.assertEqual(default_reject.returncode, 2)
        self.assertEqual(
            json.loads(default_reject.stdout)["reason"],
            "path_outside_allowed_root",
        )

    def test_duplicate_json_key_nan_and_directory_target_rejected(self) -> None:
        scratch = self._new_scratch_dir("rt-strict-json")

        # Duplicate JSON key
        dup_file = scratch / "dup.jsonl"
        dup_file.write_text(
            '{"schema":"routing-telemetry/1","schema":"routing-telemetry/1",'
            '"event_type":"outcome","task_id":"t1","ts":"2026-12-30T12:00:00Z","result":"passed"}\n',
            encoding="utf-8",
        )
        dup_val = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", str(dup_file)]
        )
        self.assertEqual(dup_val.returncode, 2)
        self.assertEqual(json.loads(dup_val.stdout)["reason"], "duplicate_json_key")

        dup_sum = _run_telemetry(
            [
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(dup_file),
            ]
        )
        self.assertEqual(dup_sum.returncode, 2)
        self.assertEqual(json.loads(dup_sum.stdout)["reason"], "duplicate_json_key")

        # NaN constant
        nan_file = scratch / "nan.jsonl"
        nan_file.write_text(
            '{"schema":"routing-telemetry/1","event_type":"triage","task_id":"t1",'
            '"ts":"2026-12-30T12:00:00Z","features":{"changed_files_count":1,'
            '"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.1,'
            '"coverage_gap":0.1,"matched_risk_tags":[]},"score":NaN,'
            '"risk_level":"low","l0_route":"fast","adopted_route":"fast"}\n',
            encoding="utf-8",
        )
        nan_val = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", str(nan_file)]
        )
        self.assertEqual(nan_val.returncode, 2)
        self.assertEqual(json.loads(nan_val.stdout)["reason"], "invalid_json")

        nan_sum = _run_telemetry(
            [
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(nan_file),
            ]
        )
        self.assertEqual(nan_sum.returncode, 2)
        self.assertEqual(json.loads(nan_sum.stdout)["reason"], "invalid_json")

        # Non-regular file (directory)
        sub_dir = scratch / "subdir"
        sub_dir.mkdir()
        dir_val = _run_telemetry(
            ["validate", "--allowed-root", str(scratch), "--file", str(sub_dir)]
        )
        self.assertEqual(dir_val.returncode, 2)
        self.assertEqual(json.loads(dir_val.stdout)["reason"], "not_regular_file")

        dir_sum = _run_telemetry(
            [
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(sub_dir),
            ]
        )
        self.assertEqual(dir_sum.returncode, 2)
        self.assertEqual(json.loads(dir_sum.stdout)["reason"], "not_regular_file")

    def test_domain_invalid_jsonl_events_rejected_by_cli(self) -> None:
        scratch = self._new_scratch_dir("rt-domain-invalid")

        bad_events = [
            (
                "unregistered_tag",
                {
                    **_sample_events()[0],
                    "features": {
                        **_sample_events()[0]["features"],
                        "matched_risk_tags": ["請幫我整理這份文件"],
                    },
                },
                "invalid_risk_tag",
            ),
            (
                "unregistered_reason",
                {
                    **_sample_events()[1],
                    "reason_codes": ["not_a_real_reason_987"],
                },
                "invalid_reason_code",
            ),
            (
                "downgrade",
                {
                    **_sample_events()[0],
                    "l0_route": "mcts",
                    "adopted_route": "standard",
                },
                "downgrade_forbidden",
            ),
            (
                "executed_abort_zero",
                {
                    **_sample_events()[1],
                    "executed_abort": 0,
                },
                "executed_abort_forbidden",
            ),
        ]

        for name, ev, expected_reason in bad_events:
            path = scratch / f"{name}.jsonl"
            path.write_text(json.dumps(ev, ensure_ascii=False) + "\n", encoding="utf-8")

            val_proc = _run_telemetry(
                ["validate", "--allowed-root", str(scratch), "--file", str(path)]
            )
            self.assertEqual(val_proc.returncode, 2)
            self.assertEqual(json.loads(val_proc.stdout)["reason"], expected_reason)

            sum_proc = _run_telemetry(
                [
                    "summarize",
                    "--json",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(path),
                ]
            )
            self.assertEqual(sum_proc.returncode, 2)
            sum_data = json.loads(sum_proc.stdout)
            self.assertEqual(sum_data["state"], "unknown")
            self.assertEqual(sum_data["reason"], expected_reason)


if __name__ == "__main__":
    unittest.main()
