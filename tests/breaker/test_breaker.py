#!/usr/bin/env python3
"""BDD/TDD acceptance tests for teamwork-workflow L0 circuit breaker (M3)."""

from __future__ import annotations

import ast
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any, Dict, List, Optional

REPO_ROOT = Path(__file__).resolve().parents[2]
BREAKER_PY = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "l0-circuit-breaker.py"
SPEC_MD = REPO_ROOT / "teamwork-workflow" / "skill" / "docs" / "l0-circuit-breaker-spec.md"
METRICS_RUNNER_PY = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "metrics" / "runner.py"
THRESHOLDS_JSON = REPO_ROOT / "teamwork-workflow" / "skill" / "config" / "thresholds.json"
FIX_DIR = REPO_ROOT / "tests" / "fixtures" / "breaker"

FORBIDDEN_DOMAIN_IMPORTS = {
    "os",
    "pathlib",
    "sqlite3",
    "subprocess",
    "sys",
    "io",
    "shutil",
    "tempfile",
    "glob",
    "json",
    "argparse",
    "datetime",
}

HOST_NEUTRALITY_RE = re.compile(
    r"(^|[^a-z0-9_])(claude|codex|antigravity|agy|opus|sonnet|haiku|flash_lite|flash|gemini|pro)([^a-z0-9_]|$)"
)


def _load_breaker_module() -> Any:
    spec = importlib.util.spec_from_file_location("l0_circuit_breaker", str(BREAKER_PY))
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules["l0_circuit_breaker"] = mod
    spec.loader.exec_module(mod)
    return mod


def _run_cli(args: List[str]) -> subprocess.CompletedProcess:
    env = dict(os.environ)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return subprocess.run(
        [sys.executable, "-B", str(BREAKER_PY), *args],
        cwd=str(REPO_ROOT),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _parse_single_json(stdout: str) -> Dict[str, Any]:
    lines = [line for line in stdout.strip().splitlines() if line.strip()]
    assert len(lines) == 1, f"Expected single-line JSON on stdout, got {len(lines)}: {stdout!r}"
    data = json.loads(lines[0])
    assert data.get("gate") == "l0-circuit-breaker", f"Unexpected gate: {data!r}"
    assert "executed_abort" in data, f"Missing executed_abort in {data!r}"
    assert data["executed_abort"] is False, f"2A violated: executed_abort={data['executed_abort']!r}"
    return data


class TestArchitectureAndSpec(unittest.TestCase):
    """Architecture separation and host-neutral spec verification."""

    def test_pure_domain_layer_has_no_io_imports(self) -> None:
        self.assertTrue(BREAKER_PY.is_file(), f"Missing {BREAKER_PY}")
        source = BREAKER_PY.read_text(encoding="utf-8")
        marker = "# CLI & I/O Outer Layer"
        self.assertIn(marker, source)
        domain_source = source.split(marker, 1)[0]
        tree = ast.parse(domain_source, filename=str(BREAKER_PY))

        imported: set[str] = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    imported.add(alias.name.split(".")[0])
            elif isinstance(node, ast.ImportFrom) and node.module:
                imported.add(node.module.split(".")[0])

        violations = sorted(imported & FORBIDDEN_DOMAIN_IMPORTS)
        self.assertEqual(
            violations,
            [],
            f"Domain layer imported forbidden I/O modules: {violations}",
        )

    def test_spec_is_host_neutral_and_complete(self) -> None:
        self.assertTrue(SPEC_MD.is_file(), f"Missing {SPEC_MD}")
        text = SPEC_MD.read_text(encoding="utf-8")
        for required_token in (
            "closed",
            "open",
            "half-open",
            "abort_replan",
            "escalate_mcts",
            "continue",
            ".scratch/",
            "executed_abort",
        ):
            self.assertIn(required_token, text)
        for lineno, line in enumerate(text.splitlines(), start=1):
            match = HOST_NEUTRALITY_RE.search(line.lower())
            self.assertIsNone(
                match,
                f"Host-specific token found in {SPEC_MD}:{lineno}: {line!r}",
            )


class TestCircuitBreakerDomainAndCli(unittest.TestCase):
    """BDD/TDD scenarios BRK_S01..BRK_S07."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.mod = _load_breaker_module()

    def setUp(self) -> None:
        scratch_parent = REPO_ROOT / ".scratch"
        scratch_parent.mkdir(parents=True, exist_ok=True)
        self.scratch_test_dir = Path(
            tempfile.mkdtemp(prefix="circuit-breaker-unit-", dir=str(scratch_parent))
        )
        self.scratch_rel = self.scratch_test_dir.relative_to(REPO_ROOT).as_posix()

    def tearDown(self) -> None:
        if getattr(self, "scratch_test_dir", None) and self.scratch_test_dir.exists():
            shutil.rmtree(self.scratch_test_dir, ignore_errors=True)
        scratch_parent = REPO_ROOT / ".scratch"
        if scratch_parent.exists() and not any(scratch_parent.iterdir()):
            scratch_parent.rmdir()

    def test_brk_s01_three_consecutive_failures_trip_and_write_trace(self) -> None:
        """@bdd-scenario:BRK_S01"""
        trace_target = f"{self.scratch_rel}/s01_trace.json"
        proc = _run_cli(
            [
                "--input",
                str(FIX_DIR / "trip_3_failures.json"),
                "--trace-out",
                trace_target,
            ]
        )
        self.assertEqual(proc.returncode, 1, proc.stdout + proc.stderr)
        data = _parse_single_json(proc.stdout)
        self.assertFalse(data["ok"])
        self.assertEqual(data["state"], "open")
        self.assertTrue(data["should_trip"])
        self.assertEqual(data["recommended_action"], "abort_replan")
        self.assertFalse(data["executed_abort"])
        self.assertEqual(data["trace_path"], trace_target)

        trace_file = REPO_ROOT / trace_target
        self.assertTrue(trace_file.is_file())
        trace_doc = json.loads(trace_file.read_text(encoding="utf-8"))
        self.assertEqual(trace_doc["state"], "open")
        self.assertFalse(trace_doc["executed_abort"])
        self.assertTrue(trace_doc["negative_constraints"])

    def test_brk_s02_success_resets_consecutive_failure_counter(self) -> None:
        """@bdd-scenario:BRK_S02"""
        proc = _run_cli(["--input", str(FIX_DIR / "reset_after_success.json")])
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        data = _parse_single_json(proc.stdout)
        self.assertTrue(data["ok"])
        self.assertEqual(data["state"], "closed")
        self.assertFalse(data["should_trip"])
        self.assertEqual(data["recommended_action"], "continue")
        self.assertFalse(data["executed_abort"])
        self.assertEqual(data["consecutive_failures"], 2)
        self.assertIsNone(data["trace_path"])

    def test_brk_s03_half_open_recovery_and_probe_failure(self) -> None:
        """@bdd-scenario:BRK_S03"""
        proc_ok = _run_cli(["--input", str(FIX_DIR / "half_open_recover.json")])
        self.assertEqual(proc_ok.returncode, 0, proc_ok.stdout + proc_ok.stderr)
        data_ok = _parse_single_json(proc_ok.stdout)
        self.assertTrue(data_ok["ok"])
        self.assertEqual(data_ok["state"], "closed")
        self.assertFalse(data_ok["should_trip"])
        self.assertEqual(data_ok["recommended_action"], "continue")

        proc_fail = _run_cli(
            [
                "--input",
                str(FIX_DIR / "half_open_fail.json"),
                "--trace-out",
                f"{self.scratch_rel}/s03_half_open_fail.json",
            ]
        )
        self.assertEqual(proc_fail.returncode, 1, proc_fail.stdout + proc_fail.stderr)
        data_fail = _parse_single_json(proc_fail.stdout)
        self.assertFalse(data_fail["ok"])
        self.assertEqual(data_fail["state"], "open")
        self.assertTrue(data_fail["should_trip"])
        self.assertEqual(data_fail["recommended_action"], "escalate_mcts")
        self.assertFalse(data_fail["executed_abort"])

        # Pure domain open -> half-open -> closed sequence without auto-reset on plain success
        cfg = self.mod.BreakerConfig(failure_threshold=3)
        _, d_open = self.mod.evaluate_input_payload(
            {
                "sequence_id": "S03-SEQ",
                "events": [
                    {"outcome": "failure"},
                    {"outcome": "failure"},
                    {"outcome": "failure"},
                    {"outcome": "success", "cooldown_elapsed": False},
                ],
            },
            cfg,
        )
        self.assertEqual(d_open.state, "open")
        self.assertTrue(d_open.should_trip)

        _, d_recovered = self.mod.evaluate_input_payload(
            {
                "sequence_id": "S03-SEQ-REC",
                "events": [
                    {"outcome": "failure"},
                    {"outcome": "failure"},
                    {"outcome": "failure"},
                    {"cooldown_elapsed": True},
                    {"outcome": "success"},
                ],
            },
            cfg,
        )
        self.assertEqual(d_recovered.state, "closed")
        self.assertFalse(d_recovered.should_trip)
        self.assertEqual(d_recovered.consecutive_failures, 0)

    def test_brk_s04_thresholds_override(self) -> None:
        """@bdd-scenario:BRK_S04"""
        proc_relax = _run_cli(
            [
                "--input",
                str(FIX_DIR / "trip_3_failures.json"),
                "--thresholds",
                str(FIX_DIR / "thresholds_override_5.json"),
            ]
        )
        self.assertEqual(proc_relax.returncode, 0, proc_relax.stdout + proc_relax.stderr)
        data_relax = _parse_single_json(proc_relax.stdout)
        self.assertTrue(data_relax["ok"])
        self.assertEqual(data_relax["state"], "closed")
        self.assertEqual(data_relax["recommended_action"], "continue")

        snap_2_fail = self.scratch_test_dir / "snap_2_fail.json"
        snap_2_fail.write_text(
            json.dumps(
                {
                    "sequence_id": "BRK-OVR-2",
                    "consecutive_failures": 2,
                    "changed_files": ["tests/breaker/a.py"],
                    "allowed_files": ["tests/breaker/**"],
                }
            ),
            encoding="utf-8",
        )
        proc_tight = _run_cli(
            [
                "--input",
                str(snap_2_fail),
                "--thresholds",
                str(FIX_DIR / "thresholds_override_2.json"),
                "--trace-out",
                f"{self.scratch_rel}/s04_tight_trace.json",
            ]
        )
        self.assertEqual(proc_tight.returncode, 1, proc_tight.stdout + proc_tight.stderr)
        data_tight = _parse_single_json(proc_tight.stdout)
        self.assertFalse(data_tight["ok"])
        self.assertEqual(data_tight["state"], "open")
        self.assertEqual(data_tight["recommended_action"], "abort_replan")

    def test_brk_s05_scope_normalization_and_traversal_bypass_prevention(self) -> None:
        """@bdd-scenario:BRK_S05"""
        proc_bypass = _run_cli(
            [
                "--input",
                str(FIX_DIR / "scope_traversal_bypass.json"),
                "--trace-out",
                f"{self.scratch_rel}/s05_bypass.json",
            ]
        )
        self.assertEqual(proc_bypass.returncode, 1, proc_bypass.stdout + proc_bypass.stderr)
        data_bypass = _parse_single_json(proc_bypass.stdout)
        self.assertEqual(data_bypass["state"], "open")
        self.assertTrue(data_bypass["should_trip"])
        self.assertEqual(data_bypass["recommended_action"], "escalate_mcts")
        self.assertFalse(data_bypass["executed_abort"])

        proc_valid = _run_cli(["--input", str(FIX_DIR / "scope_valid_normalized.json")])
        self.assertEqual(proc_valid.returncode, 0, proc_valid.stdout + proc_valid.stderr)
        data_valid = _parse_single_json(proc_valid.stdout)
        self.assertTrue(data_valid["ok"])
        self.assertEqual(data_valid["state"], "closed")
        self.assertEqual(data_valid["recommended_action"], "continue")

        # Domain-level check for Windows backslash traversal, root escape, prefix collision, absolute paths
        bad_paths = [
            "../outside.py",
            "tests/breaker/../../l0-state-gate.py",
            "tests\\breaker\\..\\..\\l0-state-gate.py",
            "tests/breaker_evil/x.py",
            " tests/breaker/a.py",
            " ./tests/breaker/a.py",
            "/etc/passwd",
            "C:\\Windows\\System32\\cmd.exe",
            ".",
            "",
        ]
        for bad in bad_paths:
            d = self.mod.step_circuit_breaker(
                changed_files=[bad],
                allowed_files=["tests/breaker/**"],
            )
            self.assertTrue(d.should_trip, f"Expected trip for {bad!r}")
            self.assertEqual(d.state, "open")
            self.assertEqual(d.recommended_action, "escalate_mcts")
            self.assertFalse(d.executed_abort)

        # Preserve POSIX filename semantics: leading/trailing spaces must not match stripped patterns
        reasons_lead, bad_lead = self.mod.check_scope_violations(
            [" tests/breaker/a.py"],
            ["tests/breaker/**"],
        )
        self.assertTrue(reasons_lead)
        self.assertEqual(bad_lead, [" tests/breaker/a.py"])

        reasons_trail, bad_trail = self.mod.check_scope_violations(
            ["tests/breaker/a.py "],
            ["tests/breaker/*.py"],
        )
        self.assertTrue(reasons_trail)
        self.assertEqual(bad_trail, ["tests/breaker/a.py "])

        lead_input = self.scratch_test_dir / "leading_space_input.json"
        lead_input.write_text(
            json.dumps(
                {
                    "sequence_id": "BRK-LEAD-SPACE",
                    "consecutive_failures": 0,
                    "changed_files": [" tests/breaker/a.py"],
                    "allowed_files": ["tests/breaker/**"],
                }
            ),
            encoding="utf-8",
        )
        proc_lead = _run_cli(
            [
                "--input",
                str(lead_input),
                "--trace-out",
                f"{self.scratch_rel}/s05_lead_space.json",
            ]
        )
        self.assertEqual(proc_lead.returncode, 1, proc_lead.stdout + proc_lead.stderr)
        data_lead = _parse_single_json(proc_lead.stdout)
        self.assertEqual(data_lead["state"], "open")
        self.assertTrue(data_lead["should_trip"])
        self.assertEqual(data_lead["recommended_action"], "escalate_mcts")
        self.assertFalse(data_lead["executed_abort"])

        # Trailing newline / CR / NUL control characters must never match exact paths or globs
        exact_pat = self.mod._compile_glob_pattern("tests/breaker/a.py")
        glob_pat = self.mod._compile_glob_pattern("tests/breaker/**")
        self.assertIsNone(exact_pat.fullmatch("tests/breaker/a.py\n"))
        self.assertIsNone(glob_pat.fullmatch("tests/breaker/a.py\n"))

        cfg = self.mod.BreakerConfig(failure_threshold=3)
        for bad_ctrl in ("tests/breaker/a.py\n", "tests/breaker/a.py\r", "tests/breaker/a.py\x00"):
            for allowed in (["tests/breaker/a.py"], ["tests/breaker/**"]):
                reasons_ctrl, bad_ctrl_paths = self.mod.check_scope_violations(
                    [bad_ctrl],
                    allowed,
                )
                self.assertTrue(
                    reasons_ctrl,
                    f"Expected scope violation for {bad_ctrl!r} against {allowed!r}",
                )
                self.assertEqual(bad_ctrl_paths, [bad_ctrl])

                _, dec_ctrl = self.mod.evaluate_input_payload(
                    {
                        "sequence_id": "BRK-CTRL-CHAR",
                        "consecutive_failures": 0,
                        "changed_files": [bad_ctrl],
                        "allowed_files": allowed,
                    },
                    cfg,
                )
                self.assertEqual(dec_ctrl.state, "open")
                self.assertTrue(dec_ctrl.should_trip)
                self.assertEqual(dec_ctrl.recommended_action, "escalate_mcts")
                self.assertFalse(dec_ctrl.executed_abort)

        for label, allowed in (
            ("exact", ["tests/breaker/a.py"]),
            ("glob", ["tests/breaker/**"]),
        ):
            nl_input = self.scratch_test_dir / f"trailing_newline_{label}.json"
            nl_input.write_text(
                json.dumps(
                    {
                        "sequence_id": f"BRK-NEWLINE-{label.upper()}",
                        "consecutive_failures": 0,
                        "changed_files": ["tests/breaker/a.py\n"],
                        "allowed_files": allowed,
                    }
                ),
                encoding="utf-8",
            )
            proc_nl = _run_cli(
                [
                    "--input",
                    str(nl_input),
                    "--trace-out",
                    f"{self.scratch_rel}/s05_newline_{label}.json",
                ]
            )
            self.assertEqual(proc_nl.returncode, 1, proc_nl.stdout + proc_nl.stderr)
            data_nl = _parse_single_json(proc_nl.stdout)
            self.assertEqual(data_nl["state"], "open")
            self.assertTrue(data_nl["should_trip"])
            self.assertEqual(data_nl["recommended_action"], "escalate_mcts")
            self.assertFalse(data_nl["executed_abort"])

    def test_brk_s06_trace_out_rejects_tmp_and_scratch_escapes_with_exit2(self) -> None:
        """@bdd-scenario:BRK_S06"""
        symlink_escape = self.scratch_test_dir / "symlink_to_tmp"
        if not symlink_escape.exists():
            symlink_escape.symlink_to("/tmp")

        bad_trace_paths = [
            "/tmp/evil_breaker_trace.json",
            "/private/tmp/evil_breaker_trace.json",
            ".scratch/../escape_breaker_trace.json",
            "escape_outside_scratch.json",
            f"{self.scratch_rel}/symlink_to_tmp/evil.json",
            ".scratch",
        ]
        for bad_trace in bad_trace_paths:
            proc = _run_cli(
                [
                    "--input",
                    str(FIX_DIR / "trip_3_failures.json"),
                    "--trace-out",
                    bad_trace,
                ]
            )
            self.assertEqual(
                proc.returncode,
                2,
                f"Expected exit 2 for trace_out={bad_trace!r}, got {proc.returncode}: {proc.stdout}",
            )
            data = _parse_single_json(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertIsNone(data["trace_path"])
            self.assertFalse(data["executed_abort"])

        self.assertFalse(Path("/tmp/evil_breaker_trace.json").exists())
        self.assertFalse((REPO_ROOT / "escape_breaker_trace.json").exists())
        self.assertFalse((REPO_ROOT / "escape_outside_scratch.json").exists())

    def test_brk_s07_offline_benchmark_fp_rate_and_empty_fail_closed(self) -> None:
        """@bdd-scenario:BRK_S07"""
        proc = _run_cli(["--batch", str(FIX_DIR / "offline_benchmark_pass.json")])
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        data = _parse_single_json(proc.stdout)
        self.assertTrue(data["ok"])
        self.assertLessEqual(data["false_positive_rate"], 0.05)
        self.assertEqual(data["false_positive_count"], 0)
        self.assertEqual(data["false_negative_count"], 0)
        self.assertFalse(data["executed_abort"])

        # Cross-verify predictions from pure Domain against M1 metrics/runner.py
        benchmark_raw = json.loads((FIX_DIR / "offline_benchmark_pass.json").read_text(encoding="utf-8"))
        cfg = self.mod.parse_breaker_thresholds(
            json.loads(THRESHOLDS_JSON.read_text(encoding="utf-8"))
        )
        scored_samples: List[Dict[str, Any]] = []
        for sample in benchmark_raw["samples"]:
            _, dec = self.mod.evaluate_input_payload(sample, cfg)
            self.assertFalse(dec.executed_abort)
            scored_samples.append(
                {
                    "sequence_id": sample["sequence_id"],
                    "consecutive_failures": sample.get("consecutive_failures", 0),
                    "changed_files": sample.get("changed_files", []),
                    "allowed_files": sample.get("allowed_files", []),
                    "expected_should_trip": sample["expected_should_trip"],
                    "actual_tripped": dec.should_trip,
                }
            )
        scored_path = self.scratch_test_dir / "scored_benchmark.json"
        scored_path.write_text(
            json.dumps({"metric": "circuit_breaker_false_positive_rate", "samples": scored_samples}),
            encoding="utf-8",
        )
        env = dict(os.environ)
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        m1_proc = subprocess.run(
            [
                sys.executable,
                "-B",
                str(METRICS_RUNNER_PY),
                "--metric",
                "circuit_breaker_false_positive_rate",
                "--fixture",
                str(scored_path),
            ],
            cwd=str(REPO_ROOT),
            env=env,
            capture_output=True,
            text=True,
            encoding="utf-8",
            check=False,
        )
        self.assertEqual(m1_proc.returncode, 0, m1_proc.stdout + m1_proc.stderr)
        m1_data = json.loads(m1_proc.stdout.strip())
        self.assertTrue(m1_data["ok"])
        self.assertLessEqual(m1_data["value"], 0.05)

        # Tightened threshold (2) causes negative samples with consecutive_failures=2 to FP -> exit 1
        proc_fp_fail = _run_cli(
            [
                "--batch",
                str(FIX_DIR / "offline_benchmark_pass.json"),
                "--thresholds",
                str(FIX_DIR / "thresholds_override_2.json"),
                "--trace-out",
                f"{self.scratch_rel}/s07_fp_fail.json",
            ]
        )
        self.assertEqual(proc_fp_fail.returncode, 1, proc_fp_fail.stdout + proc_fp_fail.stderr)
        data_fp_fail = _parse_single_json(proc_fp_fail.stdout)
        self.assertFalse(data_fp_fail["ok"])
        self.assertGreater(data_fp_fail["false_positive_rate"], 0.05)
        self.assertFalse(data_fp_fail["executed_abort"])

        # Empty sample fail-closed -> exit 1
        proc_empty = _run_cli(["--batch", str(FIX_DIR / "empty_batch.json")])
        self.assertEqual(proc_empty.returncode, 1, proc_empty.stdout + proc_empty.stderr)
        data_empty = _parse_single_json(proc_empty.stdout)
        self.assertFalse(data_empty["ok"])
        self.assertFalse(data_empty["executed_abort"])

    def test_missing_observation_fail_closed(self) -> None:
        """Missing observation payloads must fail-closed with exit 1 in both input and batch modes."""
        empty_obj = self.scratch_test_dir / "empty_obj.json"
        empty_obj.write_text("{}", encoding="utf-8")

        empty_event = self.scratch_test_dir / "empty_event.json"
        empty_event.write_text(json.dumps({"events": [{}]}), encoding="utf-8")

        empty_events_list = self.scratch_test_dir / "empty_events_list.json"
        empty_events_list.write_text(json.dumps({"events": []}), encoding="utf-8")

        batch_missing_obs = self.scratch_test_dir / "batch_missing_obs.json"
        batch_missing_obs.write_text(
            json.dumps(
                {
                    "samples": [
                        {"sequence_id": "BM-MISSING", "expected_should_trip": False}
                    ]
                }
            ),
            encoding="utf-8",
        )

        for path in (
            empty_obj,
            empty_event,
            empty_events_list,
            FIX_DIR / "thresholds_override_2.json",
        ):
            proc = _run_cli(["--input", str(path)])
            self.assertEqual(proc.returncode, 1, f"{path}: {proc.stdout} {proc.stderr}")
            data = _parse_single_json(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertTrue(data["should_trip"])
            self.assertEqual(data["state"], "open")
            self.assertFalse(data["executed_abort"])
            self.assertIsNone(data["trace_path"])

        proc_batch = _run_cli(["--batch", str(batch_missing_obs)])
        self.assertEqual(proc_batch.returncode, 1, proc_batch.stdout + proc_batch.stderr)
        data_batch = _parse_single_json(proc_batch.stdout)
        self.assertFalse(data_batch["ok"])
        self.assertTrue(data_batch["should_trip"])
        self.assertFalse(data_batch["executed_abort"])

        # Cooldown probe without prior open state is not a valid standalone observation
        cfg = self.mod.BreakerConfig(failure_threshold=3)
        with self.assertRaises(self.mod.BreakerEmptySampleError):
            self.mod.evaluate_input_payload({"events": [{"cooldown_elapsed": True}]}, cfg)

        # Explicit zero-failure snapshot remains valid and returns exit 0 / not tripped
        zero_snap = self.scratch_test_dir / "zero_snap.json"
        zero_snap.write_text(
            json.dumps({"sequence_id": "ZERO-OK", "consecutive_failures": 0}),
            encoding="utf-8",
        )
        proc_zero = _run_cli(["--input", str(zero_snap)])
        self.assertEqual(proc_zero.returncode, 0, proc_zero.stdout + proc_zero.stderr)
        data_zero = _parse_single_json(proc_zero.stdout)
        self.assertTrue(data_zero["ok"])
        self.assertFalse(data_zero["should_trip"])
        self.assertEqual(data_zero["state"], "closed")

    def test_teardown_does_not_delete_default_circuit_breaker_dir(self) -> None:
        """Default .scratch/circuit-breaker/ must never be deleted by test teardown."""
        default_dir = REPO_ROOT / ".scratch" / "circuit-breaker"
        pre_existed = default_dir.exists()
        sentinel = default_dir / f".keep_check_{os.getpid()}.tmp"
        default_dir.mkdir(parents=True, exist_ok=True)
        sentinel.write_text("preserve\n", encoding="utf-8")
        try:
            other_tmp = self.scratch_test_dir / "sub"
            other_tmp.mkdir(parents=True, exist_ok=True)
            self.tearDown()
            self.assertFalse(self.scratch_test_dir.exists())
            self.assertTrue(sentinel.is_file(), "Default trace dir sentinel was unexpectedly deleted")
            self.assertEqual(sentinel.read_text(encoding="utf-8"), "preserve\n")
        finally:
            if sentinel.exists():
                sentinel.unlink()
            if not pre_existed and default_dir.exists() and not any(default_dir.iterdir()):
                default_dir.rmdir()


if __name__ == "__main__":
    unittest.main()
