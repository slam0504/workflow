#!/usr/bin/env python3
"""BDD/TDD acceptance tests for teamwork-workflow metrics domain & CLI runner."""

from __future__ import annotations

import ast
import json
import os
import re
import shutil
import subprocess
import sys
import unittest
from pathlib import Path
from typing import Any, Dict, List, Optional

REPO_ROOT = Path(__file__).resolve().parents[2]
METRICS_DIR = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "metrics"
DOMAIN_PY = METRICS_DIR / "domain.py"
RUNNER_PY = METRICS_DIR / "runner.py"
CONTRACT_MD = METRICS_DIR / "benchmark-contract.md"
THRESHOLDS_JSON = REPO_ROOT / "teamwork-workflow" / "skill" / "config" / "thresholds.json"
FIXTURES_DIR = REPO_ROOT / "tests" / "fixtures" / "metrics"
SCRATCH_BASE = REPO_ROOT / ".scratch" / "metrics_tests"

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
}

HOST_NEUTRALITY_RE = re.compile(
    r"(^|[^a-z0-9_])(claude|codex|antigravity|agy|opus|sonnet|haiku|flash_lite|flash|gemini|pro)([^a-z0-9_]|$)"
)

ALL_12_METRICS = [
    "triage_misroute_rate",
    "circuit_breaker_false_positive_rate",
    "approval_queue_surface_rate",
    "multi_corpus_rebuild_integrity",
    "stale_conflict_detection_recall",
    "draft_candidate_valid_rate",
    "ece_calibrated",
    "abstain_rate",
    "system1_calls_after_rollback",
    "shadow_obs_persistence_rate",
    "distill_bridge_schema_pass_rate",
    "split_zero_leakage",
]


def _run_runner(
    args: List[str],
) -> subprocess.CompletedProcess:
    env = dict(os.environ)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return subprocess.run(
        [sys.executable, "-B", str(RUNNER_PY), *args],
        cwd=str(REPO_ROOT),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _parse_single_json(stdout: str) -> Dict[str, Any]:
    lines = [line for line in stdout.strip().splitlines() if line.strip()]
    assert len(lines) == 1, f"Expected single-line JSON on stdout, got {len(lines)} lines: {stdout!r}"
    data = json.loads(lines[0])
    required_keys = {"gate", "ok", "metric", "value", "threshold", "sample_count", "reason"}
    missing = required_keys - set(data.keys())
    assert not missing, f"Missing JSON keys {missing} in {data!r}"
    assert data["gate"] == "metrics-runner", f"Unexpected gate: {data['gate']!r}"
    return data


class TestArchitectureAndContract(unittest.TestCase):
    """AST dependency direction and contract neutrality tests."""

    def test_domain_has_no_io_imports(self) -> None:
        """AST scan: domain.py must not import os, pathlib, sqlite3, subprocess, sys, io."""
        self.assertTrue(DOMAIN_PY.is_file(), f"Missing {DOMAIN_PY}")
        tree = ast.parse(DOMAIN_PY.read_text(encoding="utf-8"), filename=str(DOMAIN_PY))
        imported: set[str] = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    imported.add(alias.name.split(".")[0])
            elif isinstance(node, ast.ImportFrom):
                if node.module:
                    imported.add(node.module.split(".")[0])
        violations = sorted(imported & FORBIDDEN_DOMAIN_IMPORTS)
        self.assertEqual(
            violations,
            [],
            f"domain.py imported forbidden I/O modules: {violations}",
        )

    def test_benchmark_contract_covers_12_metrics_and_is_host_neutral(self) -> None:
        """Verify benchmark-contract.md defines all 12 metrics and passes host neutrality."""
        self.assertTrue(CONTRACT_MD.is_file(), f"Missing {CONTRACT_MD}")
        text = CONTRACT_MD.read_text(encoding="utf-8")
        for metric in ALL_12_METRICS:
            self.assertIn(metric, text, f"Metric {metric} missing from benchmark-contract.md")
        for lineno, line in enumerate(text.splitlines(), start=1):
            match = HOST_NEUTRALITY_RE.search(line.lower())
            self.assertIsNone(
                match,
                f"Host-specific token found in benchmark-contract.md:{lineno}: {line!r}",
            )

    def test_thresholds_json_has_all_12_metrics_and_guardrails(self) -> None:
        """Verify thresholds.json locks all 12 initial thresholds and guardrails."""
        self.assertTrue(THRESHOLDS_JSON.is_file(), f"Missing {THRESHOLDS_JSON}")
        cfg = json.loads(THRESHOLDS_JSON.read_text(encoding="utf-8"))
        self.assertEqual(cfg.get("triage_high_risk_downgrade_max"), 0)
        self.assertEqual(cfg.get("min_samples_per_class"), 1)
        metrics = cfg.get("metrics", {})
        for metric in ALL_12_METRICS:
            self.assertIn(metric, metrics, f"Metric {metric} missing from thresholds.json")


class TestMetricsRunnerBDD(unittest.TestCase):
    """BDD acceptance scenarios MET_S01..MET_S06 and full 12-metric coverage."""

    def setUp(self) -> None:
        SCRATCH_BASE.mkdir(parents=True, exist_ok=True)
        self._case_dir = SCRATCH_BASE / self._testMethodName
        self._case_dir.mkdir(parents=True, exist_ok=True)

    def tearDown(self) -> None:
        if self._case_dir.exists():
            shutil.rmtree(self._case_dir, ignore_errors=True)
        if SCRATCH_BASE.exists() and not any(SCRATCH_BASE.iterdir()):
            SCRATCH_BASE.rmdir()
        scratch_parent = REPO_ROOT / ".scratch"
        if scratch_parent.exists() and not any(scratch_parent.iterdir()):
            scratch_parent.rmdir()

    def _write_case_json(self, name: str, payload: Any) -> Path:
        path = self._case_dir / name
        path.write_text(json.dumps(payload, indent=2), encoding="utf-8")
        return path

    # @bdd-scenario:MET_S01
    def test_met_s01_normal_pass_all_12_metrics(self) -> None:
        """@bdd-scenario:MET_S01 - Positive and boundary fixtures pass with exit 0."""
        cases = [
            ("triage_misroute_rate", "triage_pass.json", 0.1, 0.1, 10),
            ("circuit_breaker_false_positive_rate", "breaker_pass.json", 0.05, 0.05, 20),
            ("approval_queue_surface_rate", "queue_pass.json", 1.0, 1.0, 2),
            ("multi_corpus_rebuild_integrity", "multi_corpus_pass.json", 1.0, 1.0, 2),
            ("stale_conflict_detection_recall", "memory_consolidate_stale_pass.json", 0.9, 0.9, 10),
            ("draft_candidate_valid_rate", "memory_consolidate_draft_pass.json", 0.9, 0.9, 10),
            ("ece_calibrated", "ece_pass.json", 0.05, 0.05, 10),
            ("abstain_rate", "abstain_pass.json", 0.25, 0.35, 4),
            ("system1_calls_after_rollback", "rollback_pass.json", 0, 0, 2),
            ("shadow_obs_persistence_rate", "shadow_obs_pass.json", 1.0, 1.0, 2),
            ("distill_bridge_schema_pass_rate", "distill_bridge_pass.json", 1.0, 1.0, 2),
            ("split_zero_leakage", "split_pass.json", True, True, 3),
        ]
        for metric, fixture_name, expected_val, expected_thr, expected_count in cases:
            with self.subTest(metric=metric):
                proc = _run_runner(
                    ["--metric", metric, "--fixture", str(FIXTURES_DIR / fixture_name)]
                )
                self.assertEqual(
                    proc.returncode,
                    0,
                    f"{metric} failed unexpectedly: stdout={proc.stdout!r}, stderr={proc.stderr!r}",
                )
                data = _parse_single_json(proc.stdout)
                self.assertTrue(data["ok"])
                self.assertEqual(data["metric"], metric)
                if isinstance(expected_val, bool):
                    self.assertIs(data["value"], expected_val)
                else:
                    self.assertAlmostEqual(float(data["value"]), expected_val, places=6)
                if isinstance(expected_thr, bool):
                    self.assertIs(data["threshold"], expected_thr)
                else:
                    self.assertAlmostEqual(float(data["threshold"]), expected_thr, places=6)
                self.assertEqual(data["sample_count"], expected_count)

    # @bdd-scenario:MET_S02
    def test_met_s02_threshold_exceeded_returns_exit_1(self) -> None:
        """@bdd-scenario:MET_S02 - Threshold violations fail with exit 1."""
        fail_cases = [
            ("triage_misroute_rate", "triage_fail_misroute.json"),
            ("circuit_breaker_false_positive_rate", "breaker_fail.json"),
            ("approval_queue_surface_rate", "queue_fail.json"),
        ]
        for metric, fixture_name in fail_cases:
            with self.subTest(metric=metric):
                proc = _run_runner(
                    ["--metric", metric, "--fixture", str(FIXTURES_DIR / fixture_name)]
                )
                self.assertEqual(proc.returncode, 1, proc.stdout)
                data = _parse_single_json(proc.stdout)
                self.assertFalse(data["ok"])
                self.assertEqual(data["metric"], metric)

        # Also test split leakage, multi_corpus, and remaining non-empty negative regressions
        negative_cases = [
            (
                "split_zero_leakage",
                "split_leak.json",
                {
                    "metric": "split_zero_leakage",
                    "samples": [
                        {"item_id": "1", "group_id": "G1", "split": "train"},
                        {"item_id": "2", "group_id": "G1", "split": "eval"},
                    ],
                },
                False,
            ),
            (
                "multi_corpus_rebuild_integrity",
                "multi_corpus_fail_doc_count.json",
                {
                    "metric": "multi_corpus_rebuild_integrity",
                    "samples": [
                        {
                            "corpus_id": "workflow",
                            "expected_preserved": True,
                            "actual_preserved": True,
                            "expected_doc_count": 12,
                            "actual_doc_count": 11,
                        },
                        {
                            "corpus_id": "rag-harness",
                            "expected_preserved": True,
                            "actual_preserved": True,
                            "expected_doc_count": 8,
                            "actual_doc_count": 8,
                        },
                    ],
                },
                0.5,
            ),
            (
                "multi_corpus_rebuild_integrity",
                "multi_corpus_fail_dropped.json",
                {
                    "metric": "multi_corpus_rebuild_integrity",
                    "samples": [
                        {
                            "corpus_id": "workflow",
                            "expected_preserved": True,
                            "actual_preserved": False,
                            "expected_doc_count": 12,
                            "actual_doc_count": 12,
                        },
                    ],
                },
                0.0,
            ),
            (
                "stale_conflict_detection_recall",
                "stale_fail.json",
                {
                    "metric": "stale_conflict_detection_recall",
                    "samples": [
                        {"memory_id": f"M-{i}", "expected_stale_or_conflict": True, "detected_stale_or_conflict": i < 8}
                        for i in range(10)
                    ],
                },
                0.8,
            ),
            (
                "draft_candidate_valid_rate",
                "draft_fail.json",
                {
                    "metric": "draft_candidate_valid_rate",
                    "samples": [
                        {"candidate_id": f"C-{i}", "expected_valid": True, "passed_w001_w008": i < 8}
                        for i in range(10)
                    ],
                },
                0.8,
            ),
            (
                "ece_calibrated",
                "ece_fail.json",
                {
                    "metric": "ece_calibrated",
                    "num_bins": 10,
                    "samples": [
                        {"sample_id": "E-1", "confidence": 0.95, "correct": False, "abstained": False},
                    ],
                },
                0.95,
            ),
            (
                "abstain_rate",
                "abstain_fail.json",
                {
                    "metric": "abstain_rate",
                    "samples": [
                        {"sample_id": "A-1", "abstained": True},
                        {"sample_id": "A-2", "abstained": True},
                        {"sample_id": "A-3", "abstained": False},
                        {"sample_id": "A-4", "abstained": False},
                    ],
                },
                0.5,
            ),
            (
                "system1_calls_after_rollback",
                "rollback_fail.json",
                {
                    "metric": "system1_calls_after_rollback",
                    "samples": [
                        {"event_id": "R-1", "after_rollback": True, "system1_called": True},
                    ],
                },
                1,
            ),
            (
                "shadow_obs_persistence_rate",
                "shadow_obs_fail.json",
                {
                    "metric": "shadow_obs_persistence_rate",
                    "samples": [
                        {"obs_id": "S-1", "expected_persisted": True, "persisted": True},
                        {"obs_id": "S-2", "expected_persisted": True, "persisted": False},
                    ],
                },
                0.5,
            ),
            (
                "distill_bridge_schema_pass_rate",
                "distill_fail.json",
                {
                    "metric": "distill_bridge_schema_pass_rate",
                    "samples": [
                        {"record_id": "B-1", "schema_valid": True},
                        {"record_id": "B-2", "schema_valid": False},
                    ],
                },
                0.5,
            ),
        ]
        for metric, filename, payload, expected_val in negative_cases:
            with self.subTest(negative_case=filename):
                path = self._write_case_json(filename, payload)
                proc = _run_runner(["--metric", metric, "--fixture", str(path)])
                self.assertEqual(proc.returncode, 1, proc.stdout)
                data = _parse_single_json(proc.stdout)
                self.assertFalse(data["ok"])
                if isinstance(expected_val, bool):
                    self.assertIs(data["value"], expected_val)
                else:
                    self.assertAlmostEqual(float(data["value"]), expected_val, places=6)

    # @bdd-scenario:MET_S03
    def test_met_s03_empty_sample_and_zero_denominator_fail_closed_exit_1(self) -> None:
        """@bdd-scenario:MET_S03 - Empty sample or denominator=0 always fails closed with exit 1."""
        for metric in ALL_12_METRICS:
            with self.subTest(metric=metric):
                proc = _run_runner(
                    ["--metric", metric, "--fixture", str(FIXTURES_DIR / "empty.json")]
                )
                self.assertEqual(
                    proc.returncode,
                    1,
                    f"{metric} on empty.json returned {proc.returncode}: {proc.stdout}",
                )
                data = _parse_single_json(proc.stdout)
                self.assertFalse(data["ok"])
                self.assertEqual(data["sample_count"], 0)
                self.assertIn("empty", data["reason"].lower())

        # Zero denominator even with non-empty samples (e.g., all abstained for ECE)
        all_abstained = self._write_case_json(
            "all_abstained.json",
            {
                "metric": "ece_calibrated",
                "samples": [
                    {"sample_id": "1", "confidence": 0.9, "correct": True, "abstained": True}
                ],
            },
        )
        proc = _run_runner(["--metric", "ece_calibrated", "--fixture", str(all_abstained)])
        self.assertEqual(proc.returncode, 1)
        self.assertFalse(_parse_single_json(proc.stdout)["ok"])

        # Zero post-rollback events for system1_calls_after_rollback
        no_rollback = self._write_case_json(
            "no_rollback.json",
            {
                "metric": "system1_calls_after_rollback",
                "samples": [
                    {"event_id": "1", "after_rollback": False, "system1_called": False}
                ],
            },
        )
        proc = _run_runner(
            ["--metric", "system1_calls_after_rollback", "--fixture", str(no_rollback)]
        )
        self.assertEqual(proc.returncode, 1)
        self.assertFalse(_parse_single_json(proc.stdout)["ok"])

    # @bdd-scenario:MET_S04
    def test_met_s04_thresholds_override(self) -> None:
        """@bdd-scenario:MET_S04 - --thresholds overrides default threshold value."""
        # triage_pass.json has misroute_rate == 0.10 (passes default <= 0.10)
        proc_default = _run_runner(
            ["--metric", "triage_misroute_rate", "--fixture", str(FIXTURES_DIR / "triage_pass.json")]
        )
        self.assertEqual(proc_default.returncode, 0)

        custom_thr = self._write_case_json(
            "strict_thresholds.json",
            {
                "version": 1,
                "min_samples_per_class": 1,
                "triage_high_risk_downgrade_max": 0,
                "metrics": {
                    "triage_misroute_rate": {"op": "<=", "value": 0.05}
                },
            },
        )
        proc_override = _run_runner(
            [
                "--metric",
                "triage_misroute_rate",
                "--fixture",
                str(FIXTURES_DIR / "triage_pass.json"),
                "--thresholds",
                str(custom_thr),
            ]
        )
        self.assertEqual(proc_override.returncode, 1)
        data = _parse_single_json(proc_override.stdout)
        self.assertFalse(data["ok"])
        self.assertAlmostEqual(float(data["threshold"]), 0.05, places=6)

        # Also test min_samples_per_class override failing on insufficient samples
        min_cls_thr = self._write_case_json(
            "min_class_thresholds.json",
            {
                "min_samples_per_class": 5,
            },
        )
        proc_cls = _run_runner(
            [
                "--metric",
                "triage_misroute_rate",
                "--fixture",
                str(FIXTURES_DIR / "triage_pass.json"),
                "--thresholds",
                str(min_cls_thr),
            ]
        )
        self.assertEqual(proc_cls.returncode, 1)
        self.assertFalse(_parse_single_json(proc_cls.stdout)["ok"])

        # Non-triage metric (queue_pass.json has only 2 pending samples) must fail when min_samples_per_class=5
        proc_queue_min = _run_runner(
            [
                "--metric",
                "approval_queue_surface_rate",
                "--fixture",
                str(FIXTURES_DIR / "queue_pass.json"),
                "--thresholds",
                str(min_cls_thr),
            ]
        )
        self.assertEqual(proc_queue_min.returncode, 1, proc_queue_min.stdout)
        queue_min_data = _parse_single_json(proc_queue_min.stdout)
        self.assertFalse(queue_min_data["ok"])
        self.assertIn("min_samples_per_class", queue_min_data["reason"])

        # Unknown required_classes must fail with exit 1 on both class-labeled and non-class metrics
        triage_unknown_cls = self._write_case_json(
            "triage_unknown_cls.json",
            {
                "metric": "triage_misroute_rate",
                "required_classes": ["low", "medium", "high", "nonexistent_class"],
                "samples": [
                    {"task_id": "T-1", "expected_risk": "low", "predicted_risk": "low"},
                    {"task_id": "T-2", "expected_risk": "medium", "predicted_risk": "medium"},
                    {"task_id": "T-3", "expected_risk": "high", "predicted_risk": "high"},
                ],
            },
        )
        proc_triage_req = _run_runner(
            ["--metric", "triage_misroute_rate", "--fixture", str(triage_unknown_cls)]
        )
        self.assertEqual(proc_triage_req.returncode, 1, proc_triage_req.stdout)
        self.assertFalse(_parse_single_json(proc_triage_req.stdout)["ok"])

        queue_unknown_cls = self._write_case_json(
            "queue_unknown_cls.json",
            {
                "metric": "approval_queue_surface_rate",
                "required_classes": ["nonexistent_class"],
                "samples": [
                    {"draft_id": "D-01", "expected_pending": True, "surfaced": True},
                    {"draft_id": "D-02", "expected_pending": True, "surfaced": True},
                ],
            },
        )
        proc_queue_req = _run_runner(
            ["--metric", "approval_queue_surface_rate", "--fixture", str(queue_unknown_cls)]
        )
        self.assertEqual(proc_queue_req.returncode, 1, proc_queue_req.stdout)
        self.assertFalse(_parse_single_json(proc_queue_req.stdout)["ok"])

        # All 12 pass fixtures must fail (exit 1) when min_samples_per_class=99
        high_min_thr = self._write_case_json("high_min_thresholds.json", {"min_samples_per_class": 99})
        pass_fixtures = [
            ("triage_misroute_rate", "triage_pass.json"),
            ("circuit_breaker_false_positive_rate", "breaker_pass.json"),
            ("approval_queue_surface_rate", "queue_pass.json"),
            ("multi_corpus_rebuild_integrity", "multi_corpus_pass.json"),
            ("stale_conflict_detection_recall", "memory_consolidate_stale_pass.json"),
            ("draft_candidate_valid_rate", "memory_consolidate_draft_pass.json"),
            ("ece_calibrated", "ece_pass.json"),
            ("abstain_rate", "abstain_pass.json"),
            ("system1_calls_after_rollback", "rollback_pass.json"),
            ("shadow_obs_persistence_rate", "shadow_obs_pass.json"),
            ("distill_bridge_schema_pass_rate", "distill_bridge_pass.json"),
            ("split_zero_leakage", "split_pass.json"),
        ]
        for metric, fixture_name in pass_fixtures:
            with self.subTest(min_samples_metric=metric):
                proc_m = _run_runner(
                    [
                        "--metric",
                        metric,
                        "--fixture",
                        str(FIXTURES_DIR / fixture_name),
                        "--thresholds",
                        str(high_min_thr),
                    ]
                )
                self.assertEqual(proc_m.returncode, 1, proc_m.stdout)
                self.assertFalse(_parse_single_json(proc_m.stdout)["ok"])

    # @bdd-scenario:MET_S05
    def test_met_s05_high_risk_downgrade_always_fails_exit_1(self) -> None:
        """@bdd-scenario:MET_S05 - Any high-risk downgrade > 0 fails even if misroute rate <= 0.10."""
        proc = _run_runner(
            [
                "--metric",
                "triage_misroute_rate",
                "--fixture",
                str(FIXTURES_DIR / "triage_fail_high_risk_downgrade.json"),
            ]
        )
        self.assertEqual(proc.returncode, 1)
        data = _parse_single_json(proc.stdout)
        self.assertFalse(data["ok"])
        self.assertAlmostEqual(float(data["value"]), 0.05, places=6)
        self.assertIn("high_risk_downgrade", data["reason"])

        # Attempting to relax triage_high_risk_downgrade_max via --thresholds must be rejected (exit 2)
        relaxed_thr = self._write_case_json(
            "relaxed_downgrade_thresholds.json",
            {
                "triage_high_risk_downgrade_max": 1,
            },
        )
        proc_relaxed = _run_runner(
            [
                "--metric",
                "triage_misroute_rate",
                "--fixture",
                str(FIXTURES_DIR / "triage_fail_high_risk_downgrade.json"),
                "--thresholds",
                str(relaxed_thr),
            ]
        )
        self.assertEqual(proc_relaxed.returncode, 2, proc_relaxed.stdout)
        relaxed_data = _parse_single_json(proc_relaxed.stdout)
        self.assertFalse(relaxed_data["ok"])
        self.assertIn("triage_high_risk_downgrade_max", relaxed_data["reason"])

    # @bdd-scenario:MET_S06
    def test_met_s06_invalid_args_or_format_returns_exit_2(self) -> None:
        """@bdd-scenario:MET_S06 - Bad CLI args, unknown metric, or malformed JSON returns exit 2."""
        # Unknown metric
        proc_unknown = _run_runner(
            ["--metric", "nonexistent_metric", "--fixture", str(FIXTURES_DIR / "empty.json")]
        )
        self.assertEqual(proc_unknown.returncode, 2)
        self.assertFalse(_parse_single_json(proc_unknown.stdout)["ok"])

        # Missing file
        proc_missing = _run_runner(
            ["--metric", "triage_misroute_rate", "--fixture", str(self._case_dir / "missing.json")]
        )
        self.assertEqual(proc_missing.returncode, 2)
        self.assertFalse(_parse_single_json(proc_missing.stdout)["ok"])

        # Malformed JSON
        bad_json = self._case_dir / "bad.json"
        bad_json.write_text("{not valid json", encoding="utf-8")
        proc_bad = _run_runner(["--metric", "triage_misroute_rate", "--fixture", str(bad_json)])
        self.assertEqual(proc_bad.returncode, 2)
        self.assertFalse(_parse_single_json(proc_bad.stdout)["ok"])

        # Non-boolean expected_valid in draft_candidate_valid_rate must return exit 2
        for bad_val in ("true", 1):
            bad_draft = self._write_case_json(
                f"bad_draft_{type(bad_val).__name__}.json",
                {
                    "metric": "draft_candidate_valid_rate",
                    "samples": [
                        {
                            "candidate_id": "C-01",
                            "expected_valid": bad_val,
                            "passed_w001_w008": True,
                        }
                    ],
                },
            )
            proc_draft = _run_runner(
                ["--metric", "draft_candidate_valid_rate", "--fixture", str(bad_draft)]
            )
            self.assertEqual(proc_draft.returncode, 2, proc_draft.stdout)
            draft_data = _parse_single_json(proc_draft.stdout)
            self.assertFalse(draft_data["ok"])
            self.assertIn("expected_valid", draft_data["reason"])


if __name__ == "__main__":
    unittest.main()
