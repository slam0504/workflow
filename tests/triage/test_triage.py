#!/usr/bin/env python3
"""BDD/TDD acceptance tests for teamwork-workflow L0 triage gate (WF-Triage)."""

from __future__ import annotations

import ast
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import unittest
from pathlib import Path
from typing import Any, Dict, List, Set

REPO_ROOT = Path(__file__).resolve().parents[2]
TRIAGE_PY = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "l0-triage.py"
TRIAGE_SPEC_MD = REPO_ROOT / "teamwork-workflow" / "skill" / "docs" / "l0-triage-spec.md"
METRICS_RUNNER_PY = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "metrics" / "runner.py"
FEATURE_PATH = REPO_ROOT / "tests" / "triage" / "triage.feature"
FIXTURES_DIR = REPO_ROOT / "tests" / "fixtures" / "triage"
SCRATCH_BASE = REPO_ROOT / ".scratch" / "triage_tests"

HOST_NEUTRALITY_RE = re.compile(
    r"(^|[^a-z0-9_])(claude|codex|antigravity|agy|opus|sonnet|haiku|flash_lite|flash|gemini|pro)([^a-z0-9_]|$)"
)

PURE_DOMAIN_FUNCTIONS: Set[str] = {
    "_is_finite_number",
    "_require_non_neg_int",
    "_parse_changed_files",
    "_require_unit_float",
    "_parse_risk_tags",
    "normalize_tag",
    "normalize_risk_tags",
    "parse_triage_input",
    "compute_triage_score",
    "classify_risk_level",
    "map_risk_to_route",
    "evaluate_triage",
    "build_batch_metric_payload",
}

FORBIDDEN_DOMAIN_IDENTIFIERS: Set[str] = {
    "open",
    "print",
    "Path",
    "os",
    "sys",
    "argparse",
    "json",
    "subprocess",
    "sqlite3",
    "shutil",
    "tempfile",
    "read_text",
    "write_text",
}


def _load_triage_module() -> Any:
    spec = importlib.util.spec_from_file_location("l0_triage_module", str(TRIAGE_PY))
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules["l0_triage_module"] = module
    spec.loader.exec_module(module)
    return module


def _run_cli(script: Path, args: List[str]) -> subprocess.CompletedProcess:
    env = dict(os.environ)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return subprocess.run(
        [sys.executable, "-B", str(script), *args],
        cwd=str(REPO_ROOT),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _parse_single_json(stdout: str, expected_gate: str = "l0-triage") -> Dict[str, Any]:
    lines = [line for line in stdout.strip().splitlines() if line.strip()]
    assert len(lines) == 1, f"Expected single-line JSON on stdout, got {len(lines)} lines: {stdout!r}"
    data = json.loads(lines[0])
    assert data.get("gate") == expected_gate, f"Unexpected gate: {data!r}"
    return data


class TestTriageArchitectureAndBDDTrace(unittest.TestCase):
    """AST isolation, M1 integration, host neutrality, and BDD coverage checks."""

    def test_pure_domain_functions_have_no_io_ast(self) -> None:
        """AST scan: pure domain functions in l0-triage.py must contain zero I/O references."""
        self.assertTrue(TRIAGE_PY.is_file(), f"Missing {TRIAGE_PY}")
        source = TRIAGE_PY.read_text(encoding="utf-8")
        tree = ast.parse(source, filename=str(TRIAGE_PY))

        found_funcs: Dict[str, ast.FunctionDef] = {
            node.name: node
            for node in tree.body
            if isinstance(node, ast.FunctionDef)
        }
        missing_funcs = sorted(PURE_DOMAIN_FUNCTIONS - set(found_funcs.keys()))
        self.assertEqual(missing_funcs, [], f"Missing expected domain functions: {missing_funcs}")

        for fn_name in sorted(PURE_DOMAIN_FUNCTIONS):
            fn_node = found_funcs[fn_name]
            used_names: Set[str] = set()
            for sub in ast.walk(fn_node):
                if isinstance(sub, ast.Name):
                    used_names.add(sub.id)
                elif isinstance(sub, ast.Attribute):
                    used_names.add(sub.attr)
                elif isinstance(sub, (ast.Import, ast.ImportFrom)):
                    self.fail(f"Domain function {fn_name} must not perform local imports")
            violations = sorted(used_names & FORBIDDEN_DOMAIN_IDENTIFIERS)
            self.assertEqual(
                violations,
                [],
                f"Pure domain function {fn_name} referenced I/O symbols: {violations}",
            )

    def test_cli_integrates_m1_metrics_domain_ast(self) -> None:
        """AST scan: l0-triage.py must import evaluate_metric and parse_threshold_config from metrics.domain."""
        tree = ast.parse(TRIAGE_PY.read_text(encoding="utf-8"), filename=str(TRIAGE_PY))
        imported_from_metrics: Set[str] = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.ImportFrom) and node.module == "metrics.domain":
                for alias in node.names:
                    imported_from_metrics.add(alias.name)
        self.assertIn("evaluate_metric", imported_from_metrics)
        self.assertIn("parse_threshold_config", imported_from_metrics)

    def test_deliverables_are_host_neutral(self) -> None:
        """All triage spec, script, feature, and fixture files must pass host-neutrality regex."""
        targets = [
            TRIAGE_SPEC_MD,
            TRIAGE_PY,
            FEATURE_PATH,
            *sorted(FIXTURES_DIR.glob("*.json")),
        ]
        for path in targets:
            self.assertTrue(path.is_file(), f"Missing target {path}")
            for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
                match = HOST_NEUTRALITY_RE.search(line.lower())
                self.assertIsNone(
                    match,
                    f"Host-specific token found in {path}:{lineno}: {line!r}",
                )

    def test_bdd_scenarios_trace_and_test_validity_ast(self) -> None:
        """AST & feature scan: every @bdd-scenario in triage.feature has a real test method."""
        feature_text = FEATURE_PATH.read_text(encoding="utf-8")
        feature_tags = set(re.findall(r"@bdd-scenario:(TRG_S\d+)", feature_text))
        self.assertEqual(
            feature_tags,
            {"TRG_S01", "TRG_S02", "TRG_S03", "TRG_S04", "TRG_S05", "TRG_S06"},
        )

        self_tree = ast.parse(Path(__file__).read_text(encoding="utf-8"), filename=__file__)
        test_methods: List[ast.FunctionDef] = []
        for node in ast.walk(self_tree):
            if isinstance(node, ast.ClassDef) and node.name == "TestL0TriageBDD":
                for item in node.body:
                    if isinstance(item, ast.FunctionDef) and item.name.startswith("test_"):
                        test_methods.append(item)

        self.assertGreaterEqual(len(test_methods), 6)
        covered_tags: Set[str] = set()
        for fn in test_methods:
            doc = ast.get_docstring(fn) or ""
            covered_tags.update(re.findall(r"@bdd-scenario:(TRG_S\d+)", doc))
            has_assert = any(
                isinstance(sub, ast.Attribute) and sub.attr.startswith("assert")
                for sub in ast.walk(fn)
            )
            self.assertTrue(has_assert, f"Test method {fn.name} lacks assertions")
        self.assertEqual(covered_tags, feature_tags)


class TestL0TriageBDD(unittest.TestCase):
    """BDD acceptance scenarios TRG_S01..TRG_S06 and error-handling contracts."""

    def setUp(self) -> None:
        SCRATCH_BASE.mkdir(parents=True, exist_ok=True)
        self._case_dir = SCRATCH_BASE / self._testMethodName
        self._case_dir.mkdir(parents=True, exist_ok=True)
        self._mod = _load_triage_module()

    def tearDown(self) -> None:
        if self._case_dir.exists():
            shutil.rmtree(self._case_dir, ignore_errors=True)
        if SCRATCH_BASE.exists() and not any(SCRATCH_BASE.iterdir()):
            SCRATCH_BASE.rmdir()
        scratch_parent = REPO_ROOT / ".scratch"
        if scratch_parent.exists() and not any(scratch_parent.iterdir()):
            scratch_parent.rmdir()

    def _write_json(self, name: str, payload: Any) -> Path:
        path = self._case_dir / name
        path.write_text(json.dumps(payload, indent=2), encoding="utf-8")
        return path

    # @bdd-scenario:TRG_S01
    def test_trg_s01_low_risk_routes_to_fast(self) -> None:
        """@bdd-scenario:TRG_S01 - Low-risk task deterministically routes to fast (exit 0)."""
        task_path = self._write_json(
            "low_task.json",
            {
                "task_id": "T-LOW-1",
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.0,
                "coverage_gap": 0.0,
                "risk_tags": [],
            },
        )
        proc = _run_cli(TRIAGE_PY, ["--input", str(task_path)])
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        data = _parse_single_json(proc.stdout)
        self.assertTrue(data["ok"])
        self.assertEqual(data["risk_level"], "low")
        self.assertEqual(data["route"], "fast")
        self.assertLess(data["score"], 0.30)
        self.assertFalse(data["factors"]["hard_invariant_triggered"])

        # Also verify changed_files as list[str]
        list_task_path = self._write_json(
            "low_task_list.json",
            {
                "changed_files": ["README.md", "docs/notes.md"],
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.1,
                "coverage_gap": 0.1,
                "risk_tags": [],
            },
        )
        proc_list = _run_cli(TRIAGE_PY, ["--input", str(list_task_path)])
        self.assertEqual(proc_list.returncode, 0, proc_list.stdout)
        list_data = _parse_single_json(proc_list.stdout)
        self.assertEqual(list_data["route"], "fast")
        self.assertEqual(list_data["factors"]["changed_files"], 2)

    # @bdd-scenario:TRG_S02
    def test_trg_s02_medium_risk_routes_to_standard(self) -> None:
        """@bdd-scenario:TRG_S02 - Medium-risk task deterministically routes to standard (exit 0)."""
        task_path = self._write_json(
            "medium_task.json",
            {
                "changed_files": 5,
                "cross_module_edges": 2,
                "similar_failure_count": 1,
                "spec_ambiguity": 0.4,
                "coverage_gap": 0.5,
                "risk_tags": ["refactor"],
            },
        )
        proc = _run_cli(TRIAGE_PY, ["--input", str(task_path)])
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        data = _parse_single_json(proc.stdout)
        self.assertTrue(data["ok"])
        self.assertEqual(data["risk_level"], "medium")
        self.assertEqual(data["route"], "standard")
        self.assertGreaterEqual(data["score"], 0.30)
        self.assertLess(data["score"], 0.65)
        self.assertFalse(data["factors"]["hard_invariant_triggered"])

    # @bdd-scenario:TRG_S03
    def test_trg_s03_high_score_routes_to_mcts(self) -> None:
        """@bdd-scenario:TRG_S03 - High-score task deterministically routes to mcts (exit 0)."""
        task_path = self._write_json(
            "high_score_task.json",
            {
                "changed_files": 9,
                "cross_module_edges": 4,
                "similar_failure_count": 2,
                "spec_ambiguity": 0.7,
                "coverage_gap": 0.7,
                "risk_tags": [],
            },
        )
        proc = _run_cli(TRIAGE_PY, ["--input", str(task_path)])
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        data = _parse_single_json(proc.stdout)
        self.assertTrue(data["ok"])
        self.assertEqual(data["risk_level"], "high")
        self.assertEqual(data["route"], "mcts")
        self.assertGreaterEqual(data["score"], 0.65)

    # @bdd-scenario:TRG_S04
    def test_trg_s04_hard_risk_tags_never_route_to_fast(self) -> None:
        """@bdd-scenario:TRG_S04 - Hard risk tags override low numeric factors and block fast route."""
        critical_tags = [
            "payment",
            "金流",
            "permission",
            "auth",
            "權限",
            "batch_delete",
            "批次刪除",
            "irreversible_data_change",
            "不可逆資料異動",
            "l0_gate",
            "L0 閘門",
        ]
        for idx, tag in enumerate(critical_tags):
            t_in = self._mod.parse_triage_input(
                {
                    "changed_files": 0,
                    "cross_module_edges": 0,
                    "similar_failure_count": 0,
                    "spec_ambiguity": 0.0,
                    "coverage_gap": 0.0,
                    "risk_tags": [tag],
                },
                label=f"tag_case_{idx}",
            )
            decision = self._mod.evaluate_triage(t_in)
            self.assertEqual(decision.risk_level, "high", f"tag={tag!r} did not force high")
            self.assertEqual(decision.route, "mcts", f"tag={tag!r} did not force mcts")
            self.assertNotEqual(decision.route, "fast")
            self.assertTrue(decision.factors["hard_invariant_triggered"])
            self.assertGreaterEqual(decision.score, 0.85)
            self.assertEqual(decision.factors["base_score"], 0.0)

        # CLI check for one representative high-risk tag with zero numeric risk
        cli_task = self._write_json(
            "tag_payment.json",
            {
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.0,
                "coverage_gap": 0.0,
                "risk_tags": ["payment"],
            },
        )
        proc = _run_cli(TRIAGE_PY, ["--input", str(cli_task)])
        self.assertEqual(proc.returncode, 0, proc.stdout)
        data = _parse_single_json(proc.stdout)
        self.assertEqual(data["risk_level"], "high")
        self.assertEqual(data["route"], "mcts")
        self.assertTrue(data["factors"]["hard_invariant_triggered"])

    # @bdd-scenario:TRG_S05
    def test_trg_s05_illegal_downgrade_request_exits_2(self) -> None:
        """@bdd-scenario:TRG_S05 - Forced downgrade requests are rejected with exit 2."""
        high_tag_task = self._write_json(
            "high_tag.json",
            {
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.0,
                "coverage_gap": 0.0,
                "risk_tags": ["l0_gate"],
            },
        )
        for forced in ("fast", "standard"):
            proc = _run_cli(
                TRIAGE_PY,
                ["--input", str(high_tag_task), "--force-route", forced],
            )
            self.assertEqual(proc.returncode, 2, f"--force-route {forced}: {proc.stdout}")
            data = _parse_single_json(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertIsNone(data["route"])
            self.assertIn("illegal downgrade request", data["reason"])

        # JSON-embedded force_route downgrade must also fail with exit 2
        json_downgrade_task = self._write_json(
            "json_downgrade.json",
            {
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.0,
                "coverage_gap": 0.0,
                "risk_tags": ["payment"],
                "force_route": "fast",
            },
        )
        proc_json = _run_cli(TRIAGE_PY, ["--input", str(json_downgrade_task)])
        self.assertEqual(proc_json.returncode, 2, proc_json.stdout)
        self.assertFalse(_parse_single_json(proc_json.stdout)["ok"])

        # Medium-risk task forced down to fast must also exit 2
        med_task = self._write_json(
            "med_downgrade.json",
            {
                "changed_files": 5,
                "cross_module_edges": 2,
                "similar_failure_count": 1,
                "spec_ambiguity": 0.4,
                "coverage_gap": 0.5,
                "risk_tags": [],
            },
        )
        proc_med = _run_cli(TRIAGE_PY, ["--input", str(med_task), "--force-route", "fast"])
        self.assertEqual(proc_med.returncode, 2, proc_med.stdout)
        self.assertFalse(_parse_single_json(proc_med.stdout)["ok"])

        # Non-downgrade upgrade (low -> standard) is allowed (exit 0)
        low_task = self._write_json(
            "low_upgrade.json",
            {
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.0,
                "coverage_gap": 0.0,
                "risk_tags": [],
            },
        )
        proc_up = _run_cli(TRIAGE_PY, ["--input", str(low_task), "--force-route", "standard"])
        self.assertEqual(proc_up.returncode, 0, proc_up.stdout)
        up_data = _parse_single_json(proc_up.stdout)
        self.assertEqual(up_data["route"], "standard")
        self.assertEqual(up_data["factors"]["upgraded_from_route"], "fast")

    # @bdd-scenario:TRG_S06
    def test_trg_s06_batch_benchmark_and_m1_metrics_integration(self) -> None:
        """@bdd-scenario:TRG_S06 - Batch mode connects to M1 metrics/domain.py and matches runner.py."""
        # 1. Passing benchmark (15 tasks, all 3 classes + 5 critical tag categories)
        pass_fix = FIXTURES_DIR / "benchmark_pass.json"
        proc_batch = _run_cli(TRIAGE_PY, ["--batch", str(pass_fix)])
        self.assertEqual(proc_batch.returncode, 0, proc_batch.stdout + proc_batch.stderr)
        batch_data = _parse_single_json(proc_batch.stdout)
        self.assertTrue(batch_data["ok"])
        self.assertEqual(batch_data["mode"], "batch")
        self.assertLessEqual(batch_data["triage_misroute_rate"], 0.10)
        self.assertEqual(batch_data["high_risk_downgrades"], 0)
        self.assertEqual(batch_data["sample_count"], 15)

        # Cross-verify exact parity with M1 metrics/runner.py
        proc_m1 = _run_cli(
            METRICS_RUNNER_PY,
            ["--metric", "triage_misroute_rate", "--fixture", str(pass_fix)],
        )
        self.assertEqual(proc_m1.returncode, 0, proc_m1.stdout)
        m1_data = _parse_single_json(proc_m1.stdout, expected_gate="metrics-runner")
        self.assertTrue(m1_data["ok"])
        self.assertEqual(m1_data["value"], batch_data["triage_misroute_rate"])

        # 2. Boundary benchmark (1/10 = 0.10 misroute, 0 high-risk downgrades -> exit 0)
        bound_fix = FIXTURES_DIR / "benchmark_boundary_pass.json"
        proc_bound = _run_cli(TRIAGE_PY, ["--batch", str(bound_fix)])
        self.assertEqual(proc_bound.returncode, 0, proc_bound.stdout)
        bound_data = _parse_single_json(proc_bound.stdout)
        self.assertTrue(bound_data["ok"])
        self.assertAlmostEqual(bound_data["triage_misroute_rate"], 0.10, places=6)
        self.assertEqual(bound_data["high_risk_downgrades"], 0)

        # 3. Failing misroute benchmark (0.20 > 0.10 -> exit 1)
        fail_mis = FIXTURES_DIR / "benchmark_fail_misroute.json"
        proc_mis = _run_cli(TRIAGE_PY, ["--batch", str(fail_mis)])
        self.assertEqual(proc_mis.returncode, 1, proc_mis.stdout)
        mis_data = _parse_single_json(proc_mis.stdout)
        self.assertFalse(mis_data["ok"])
        self.assertAlmostEqual(mis_data["triage_misroute_rate"], 0.20, places=6)
        self.assertEqual(mis_data["high_risk_downgrades"], 0)

        # 4. Failing high-risk downgrade benchmark (misroute=0.10, downgrades=1 -> exit 1)
        fail_dg = FIXTURES_DIR / "benchmark_fail_downgrade.json"
        proc_dg = _run_cli(TRIAGE_PY, ["--batch", str(fail_dg)])
        self.assertEqual(proc_dg.returncode, 1, proc_dg.stdout)
        dg_data = _parse_single_json(proc_dg.stdout)
        self.assertFalse(dg_data["ok"])
        self.assertEqual(dg_data["high_risk_downgrades"], 1)

        # 5. Empty sample -> fail-closed exit 1
        empty_fix = FIXTURES_DIR / "empty.json"
        proc_empty = _run_cli(TRIAGE_PY, ["--batch", str(empty_fix)])
        self.assertEqual(proc_empty.returncode, 1, proc_empty.stdout)
        self.assertFalse(_parse_single_json(proc_empty.stdout)["ok"])

        # 6. Threshold override tightening boundary (0.10 -> 0.05 fails -> exit 1)
        tight_cfg = self._write_json(
            "tight_thresholds.json",
            {"metrics": {"triage_misroute_rate": {"op": "<=", "value": 0.05}}},
        )
        proc_tight = _run_cli(
            TRIAGE_PY,
            ["--batch", str(bound_fix), "--thresholds", str(tight_cfg)],
        )
        self.assertEqual(proc_tight.returncode, 1, proc_tight.stdout)
        self.assertFalse(_parse_single_json(proc_tight.stdout)["ok"])

    def _base_valid_payload(self) -> Dict[str, Any]:
        return {
            "changed_files": 0,
            "cross_module_edges": 0,
            "similar_failure_count": 0,
            "spec_ambiguity": 0.0,
            "coverage_gap": 0.0,
            "risk_tags": [],
        }

    def test_invalid_files_json_and_relaxed_redline_exit_2(self) -> None:
        """Missing files, corrupted JSON, CLI syntax errors, and redline relaxations exit 2."""
        proc_missing = _run_cli(TRIAGE_PY, ["--input", str(self._case_dir / "missing.json")])
        self.assertEqual(proc_missing.returncode, 2)
        self.assertFalse(_parse_single_json(proc_missing.stdout)["ok"])

        bad_json = self._case_dir / "bad.json"
        bad_json.write_text("{broken", encoding="utf-8")
        proc_bad = _run_cli(TRIAGE_PY, ["--input", str(bad_json)])
        self.assertEqual(proc_bad.returncode, 2)
        self.assertFalse(_parse_single_json(proc_bad.stdout)["ok"])

        relaxed_cfg = self._write_json(
            "relaxed.json",
            {"triage_high_risk_downgrade_max": 1},
        )
        proc_relax = _run_cli(
            TRIAGE_PY,
            [
                "--batch",
                str(FIXTURES_DIR / "benchmark_pass.json"),
                "--thresholds",
                str(relaxed_cfg),
            ],
        )
        self.assertEqual(proc_relax.returncode, 2, proc_relax.stdout)
        self.assertFalse(_parse_single_json(proc_relax.stdout)["ok"])

        valid_path = self._write_json("valid.json", self._base_valid_payload())
        proc_both = _run_cli(
            TRIAGE_PY,
            [
                "--input",
                str(valid_path),
                "--batch",
                str(FIXTURES_DIR / "benchmark_pass.json"),
            ],
        )
        self.assertEqual(proc_both.returncode, 2)
        self.assertFalse(_parse_single_json(proc_both.stdout)["ok"])

    def test_rejects_boolean_counts_exit_2(self) -> None:
        """Boolean values in integer count or probability fields are rejected with exit 2."""
        for field in ("changed_files", "cross_module_edges", "similar_failure_count"):
            payload = self._base_valid_payload()
            payload[field] = True
            path = self._write_json(f"bool_{field}.json", payload)
            proc = _run_cli(TRIAGE_PY, ["--input", str(path)])
            self.assertEqual(proc.returncode, 2, f"{field}=True: {proc.stdout}")
            data = _parse_single_json(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertIn(field, data["reason"])

        payload_prob = self._base_valid_payload()
        payload_prob["spec_ambiguity"] = False
        prob_path = self._write_json("bool_spec_ambiguity.json", payload_prob)
        proc_prob = _run_cli(TRIAGE_PY, ["--input", str(prob_path)])
        self.assertEqual(proc_prob.returncode, 2, proc_prob.stdout)
        self.assertFalse(_parse_single_json(proc_prob.stdout)["ok"])

    def test_rejects_out_of_range_probabilities_exit_2(self) -> None:
        """Probabilities outside [0.0, 1.0] are rejected with exit 2."""
        for field in ("spec_ambiguity", "coverage_gap"):
            for bad_val in (-0.01, 1.01, 1.5, -2):
                payload = self._base_valid_payload()
                payload[field] = bad_val
                path = self._write_json(f"oor_{field}_{bad_val}.json", payload)
                proc = _run_cli(TRIAGE_PY, ["--input", str(path)])
                self.assertEqual(proc.returncode, 2, f"{field}={bad_val}: {proc.stdout}")
                data = _parse_single_json(proc.stdout)
                self.assertFalse(data["ok"])
                self.assertIn("[0.0, 1.0]", data["reason"])

    def test_rejects_missing_required_fields_exit_2(self) -> None:
        """Omitting any required input field fails closed with exit 2."""
        required_fields = (
            "changed_files",
            "cross_module_edges",
            "similar_failure_count",
            "spec_ambiguity",
            "coverage_gap",
            "risk_tags",
        )
        for field in required_fields:
            payload = self._base_valid_payload()
            del payload[field]
            path = self._write_json(f"missing_{field}.json", payload)
            proc = _run_cli(TRIAGE_PY, ["--input", str(path)])
            self.assertEqual(proc.returncode, 2, f"missing {field}: {proc.stdout}")
            data = _parse_single_json(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertIn(field, data["reason"])

    def test_rejects_non_finite_numbers_exit_2(self) -> None:
        """NaN, Infinity, and -Infinity in numeric fields are rejected with exit 2."""
        for field in ("spec_ambiguity", "coverage_gap"):
            for token in ("NaN", "Infinity", "-Infinity"):
                payload = self._base_valid_payload()
                raw_json = json.dumps(payload).replace(
                    f'"{field}": 0.0', f'"{field}": {token}'
                )
                path = self._case_dir / f"nonfinite_{field}_{token}.json"
                path.write_text(raw_json, encoding="utf-8")
                proc = _run_cli(TRIAGE_PY, ["--input", str(path)])
                self.assertEqual(proc.returncode, 2, f"{field}={token}: {proc.stdout}")
                data = _parse_single_json(proc.stdout)
                self.assertFalse(data["ok"])
                self.assertIn("finite number", data["reason"])

    def test_huge_integer_counts_saturate_and_huge_unit_floats_exit_2(self) -> None:
        """10**400 in count fields saturates cleanly (exit 0); in [0,1] fields exits 2 with JSON."""
        huge = 10**400

        # Individual count fields saturate cleanly to their normalized cap
        for field, expected_score, expected_route in (
            ("changed_files", 0.20, "fast"),
            ("cross_module_edges", 0.25, "fast"),
            ("similar_failure_count", 0.20, "fast"),
        ):
            payload = self._base_valid_payload()
            payload[field] = huge
            path = self._write_json(f"huge_{field}.json", payload)
            proc = _run_cli(TRIAGE_PY, ["--input", str(path)])
            self.assertEqual(proc.returncode, 0, f"{field}=10**400: {proc.stdout}{proc.stderr}")
            data = _parse_single_json(proc.stdout)
            self.assertTrue(data["ok"])
            self.assertEqual(data["route"], expected_route)
            self.assertAlmostEqual(data["score"], expected_score, places=6)

        # All three count fields at 10**400 saturate to 0.20 + 0.25 + 0.20 = 0.65 -> high / mcts
        all_huge = {
            "changed_files": huge,
            "cross_module_edges": huge,
            "similar_failure_count": huge,
            "spec_ambiguity": 0.0,
            "coverage_gap": 0.0,
            "risk_tags": [],
        }
        all_huge_path = self._write_json("huge_all_counts.json", all_huge)
        proc_all = _run_cli(TRIAGE_PY, ["--input", str(all_huge_path)])
        self.assertEqual(proc_all.returncode, 0, proc_all.stdout + proc_all.stderr)
        all_data = _parse_single_json(proc_all.stdout)
        self.assertTrue(all_data["ok"])
        self.assertEqual(all_data["risk_level"], "high")
        self.assertEqual(all_data["route"], "mcts")
        self.assertAlmostEqual(all_data["score"], 0.65, places=6)

        # Huge int in [0, 1] float fields must fail closed with contract JSON + exit 2
        for field in ("spec_ambiguity", "coverage_gap"):
            payload = self._base_valid_payload()
            payload[field] = huge
            path = self._write_json(f"huge_unit_{field}.json", payload)
            proc = _run_cli(TRIAGE_PY, ["--input", str(path)])
            self.assertEqual(proc.returncode, 2, f"{field}=10**400: {proc.stdout}{proc.stderr}")
            data = _parse_single_json(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertIsNone(data["route"])
            self.assertIn("[0.0, 1.0]", data["reason"])


if __name__ == "__main__":
    unittest.main()
