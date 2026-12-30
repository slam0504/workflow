#!/usr/bin/env python3
"""Unit tests for l0-routing-telemetry.py pure domain layer (M2)."""

from __future__ import annotations

import ast
import importlib.util
import math
import sys
import unittest
from pathlib import Path
from typing import Any, Dict, List, Optional, Set

REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPTS_DIR = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts"
TELEMETRY_PY = SCRIPTS_DIR / "l0-routing-telemetry.py"
TRIAGE_PY = SCRIPTS_DIR / "l0-triage.py"

DOMAIN_BOUNDARY_MARKER = "# CLI & I/O Outer Layer"

FORBIDDEN_DOMAIN_IMPORTS: Set[str] = {
    "os",
    "sys",
    "pathlib",
    "subprocess",
    "shutil",
    "json",
    "tempfile",
    "io",
    "socket",
    "urllib",
    "http",
    "argparse",
    "stat",
    "errno",
    "sqlite3",
    "glob",
    "importlib",
}

EXPECTED_BREAKER_REASON_CODES = frozenset(
    {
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
)


def _load_module(mod_name: str, path: Path) -> Any:
    sys.modules.pop(mod_name, None)
    spec = importlib.util.spec_from_file_location(mod_name, str(path))
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = module
    spec.loader.exec_module(module)
    return module


def _make_triage_event(
    *,
    task_id: str = "task-alpha_1.0",
    ts: str = "2026-12-30T12:00:00Z",
    l0_route: str = "fast",
    adopted_route: str = "standard",
    risk_level: str = "medium",
    score: float = 0.35,
    matched_risk_tags: Optional[List[str]] = None,
) -> Dict[str, Any]:
    return {
        "schema": "routing-telemetry/1",
        "event_type": "triage",
        "task_id": task_id,
        "ts": ts,
        "features": {
            "changed_files_count": 3,
            "cross_module_edges": 1,
            "similar_failure_count": 0,
            "spec_ambiguity": 0.25,
            "coverage_gap": 0.1,
            "matched_risk_tags": (
                list(matched_risk_tags)
                if matched_risk_tags is not None
                else ["security_boundary", "l0_gate"]
            ),
        },
        "score": score,
        "risk_level": risk_level,
        "l0_route": l0_route,
        "adopted_route": adopted_route,
    }


def _make_breaker_event(
    *,
    task_id: str = "task-alpha_1.0",
    ts: str = "2026-12-30T12:01:00+00:00",
    state: str = "closed",
    should_trip: bool = False,
    recommended_action: str = "continue",
    executed_abort: Any = False,
    consecutive_failures: int = 0,
    reason_codes: Optional[List[str]] = None,
) -> Dict[str, Any]:
    return {
        "schema": "routing-telemetry/1",
        "event_type": "breaker",
        "task_id": task_id,
        "ts": ts,
        "state": state,
        "should_trip": should_trip,
        "recommended_action": recommended_action,
        "executed_abort": executed_abort,
        "consecutive_failures": consecutive_failures,
        "reason_codes": list(reason_codes) if reason_codes is not None else [],
    }


def _make_outcome_event(
    *,
    task_id: str = "task-alpha_1.0",
    ts: str = "2026-12-30T12:02:00Z",
    result: str = "passed",
) -> Dict[str, Any]:
    return {
        "schema": "routing-telemetry/1",
        "event_type": "outcome",
        "task_id": task_id,
        "ts": ts,
        "result": result,
    }


class TestTelemetryPureDomain(unittest.TestCase):
    """Pure domain AST isolation, closed whitelists, invariants, and summary typing."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.telemetry = _load_module("l0_routing_telemetry_domain_test", TELEMETRY_PY)
        cls.triage = _load_module("l0_triage_sync_test", TRIAGE_PY)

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
                type(summary[key]),
                int,
                f"summary[{key!r}] must have exact type int, got {type(summary[key])!r}",
            )
        for dist_key in ("l0_route_distribution", "adopted_route_distribution"):
            for route in ("fast", "standard", "mcts"):
                val = summary[dist_key][route]
                self.assertIs(
                    type(val),
                    int,
                    f"summary[{dist_key!r}][{route!r}] must have exact type int, got {type(val)!r}",
                )
        self.assertIs(summary["executed_abort_all_false"], True)

    def test_pure_domain_ast_has_zero_io_imports_and_no_open(self) -> None:
        source = TELEMETRY_PY.read_text(encoding="utf-8")
        self.assertIn(DOMAIN_BOUNDARY_MARKER, source)
        domain_source = source.split(DOMAIN_BOUNDARY_MARKER, 1)[0]
        tree = ast.parse(domain_source, filename=str(TELEMETRY_PY))

        imported: Set[str] = set()
        open_calls: List[int] = []
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    imported.add(alias.name.split(".")[0])
            elif isinstance(node, ast.ImportFrom) and node.module:
                imported.add(node.module.split(".")[0])
            elif isinstance(node, ast.Call) and isinstance(node.func, ast.Name):
                if node.func.id == "open":
                    open_calls.append(node.lineno)

        self.assertEqual(sorted(imported & FORBIDDEN_DOMAIN_IMPORTS), [])
        self.assertEqual(open_calls, [])
        self.assertTrue(
            imported.issubset({"__future__", "datetime", "math", "re", "typing"}),
            f"Unexpected imports in pure domain layer: {sorted(imported)}",
        )

    def test_valid_risk_tags_matches_triage_hard_risk_tags_exactly(self) -> None:
        self.assertIsInstance(self.telemetry.VALID_RISK_TAGS, frozenset)
        self.assertEqual(len(self.telemetry.VALID_RISK_TAGS), 35)
        self.assertEqual(self.telemetry.VALID_RISK_TAGS, self.triage.HARD_RISK_TAGS)

    def test_risk_tags_closed_whitelist_accepts_all_canonical_and_rejects_unregistered(
        self,
    ) -> None:
        # Empty list and every canonical tag must pass
        ev_empty = self.telemetry.validate_event(
            _make_triage_event(matched_risk_tags=[])
        )
        self.assertEqual(ev_empty["features"]["matched_risk_tags"], [])

        all_tags = sorted(self.telemetry.VALID_RISK_TAGS)
        ev_all = self.telemetry.validate_event(
            _make_triage_event(matched_risk_tags=all_tags)
        )
        self.assertEqual(ev_all["features"]["matched_risk_tags"], all_tags)

        # Free text without path features, unknown tags, unnormalized forms, and paths must fail
        local_user_path = "/" + "Users/alice/secret"
        bad_tags: List[Any] = [
            "請幫我整理這份文件",
            "unknown_custom_tag_999",
            "auth_boundary",
            "schema_v1",
            "PAYMENT",
            " payment ",
            "l0-gate",
            "",
            "../outside",
            local_user_path,
            "a/b",
            123,
            None,
        ]
        for bad in bad_tags:
            ev = _make_triage_event()
            ev["features"]["matched_risk_tags"] = [bad]
            with self.assertRaises(self.telemetry.TelemetryValidationError):
                self.telemetry.validate_event(ev)

    def test_breaker_reason_codes_closed_whitelist_and_counterexamples(self) -> None:
        self.assertIsInstance(self.telemetry.VALID_BREAKER_REASON_CODES, frozenset)
        self.assertEqual(len(self.telemetry.VALID_BREAKER_REASON_CODES), 13)
        self.assertEqual(
            self.telemetry.VALID_BREAKER_REASON_CODES,
            EXPECTED_BREAKER_REASON_CODES,
        )

        # Empty reason_codes (not tripped) and every canonical code must pass
        ev_empty = self.telemetry.validate_event(_make_breaker_event(reason_codes=[]))
        self.assertEqual(ev_empty["reason_codes"], [])

        all_codes = sorted(EXPECTED_BREAKER_REASON_CODES)
        ev_all = self.telemetry.validate_event(
            _make_breaker_event(
                state="open",
                should_trip=True,
                recommended_action="escalate_mcts",
                consecutive_failures=3,
                reason_codes=all_codes,
            )
        )
        self.assertEqual(ev_all["reason_codes"], all_codes)

        # Free text without path features, unknown codes, colonized details, and paths must fail
        local_home_path = "/" + "home/bob/work"
        bad_codes: List[Any] = [
            "not_a_real_reason_987",
            "請幫我整理這份文件",
            "within_threshold",
            "consecutive_failures_threshold_reached:3>=3",
            "scope_out_of_bounds:src/a.py",
            "SCOPE_OUT_OF_BOUNDS",
            "",
            "../outside",
            local_home_path,
            123,
            None,
        ]
        for bad in bad_codes:
            ev = _make_breaker_event(reason_codes=[bad])
            with self.assertRaises(self.telemetry.TelemetryValidationError):
                self.telemetry.validate_event(ev)

    def test_task_id_allows_internal_double_dot_and_rejects_traversal_and_bad_prefixes(
        self,
    ) -> None:
        for valid_id in ("a..b", "A", "task_1-2.3", "x" * 64):
            for ev in (
                _make_triage_event(task_id=valid_id),
                _make_breaker_event(task_id=valid_id),
                _make_outcome_event(task_id=valid_id),
            ):
                normalized = self.telemetry.validate_event(ev)
                self.assertEqual(normalized["task_id"], valid_id)

        local_user_path = "/" + "Users/alice/secret"
        bad_ids: List[Any] = [
            "..",
            ".a",
            ".",
            "../outside",
            "a/../b",
            "a\\..\\b",
            "a/b",
            "a\\b",
            "-leading",
            "_leading",
            "",
            "a" * 65,
            "a\x00b",
            "a\nb",
            "a b",
            local_user_path,
            123,
            None,
        ]
        for bad_id in bad_ids:
            with self.assertRaises(self.telemetry.TelemetryValidationError):
                self.telemetry.validate_event(_make_outcome_event(task_id=bad_id))

        # Double-dot in non-task_id keys/values remains forbidden
        ev_bad_key = _make_outcome_event()
        ev_bad_key["a..b"] = "x"
        with self.assertRaises(self.telemetry.TelemetryValidationError):
            self.telemetry.validate_event(ev_bad_key)

    def test_full_route_downgrade_matrix(self) -> None:
        for l0_route, adopted_route in (
            ("fast", "fast"),
            ("fast", "standard"),
            ("fast", "mcts"),
            ("standard", "standard"),
            ("standard", "mcts"),
            ("mcts", "mcts"),
        ):
            self.telemetry.check_no_downgrade(l0_route, adopted_route)
            ev = self.telemetry.validate_event(
                _make_triage_event(l0_route=l0_route, adopted_route=adopted_route)
            )
            self.assertEqual(ev["l0_route"], l0_route)
            self.assertEqual(ev["adopted_route"], adopted_route)

        for l0_route, adopted_route in (
            ("mcts", "standard"),
            ("mcts", "fast"),
            ("standard", "fast"),
        ):
            with self.assertRaises(self.telemetry.TelemetryValidationError) as ctx:
                self.telemetry.check_no_downgrade(l0_route, adopted_route)
            self.assertEqual(ctx.exception.reason_code, "downgrade_forbidden")
            with self.assertRaises(self.telemetry.TelemetryValidationError) as ev_ctx:
                self.telemetry.validate_event(
                    _make_triage_event(l0_route=l0_route, adopted_route=adopted_route)
                )
            self.assertEqual(ev_ctx.exception.reason_code, "downgrade_forbidden")

    def test_executed_abort_rejects_all_non_literal_false_including_zero(self) -> None:
        valid = self.telemetry.validate_event(_make_breaker_event(executed_abort=False))
        self.assertIs(valid["executed_abort"], False)

        for bad_abort in (True, 0, 1, "false", "False", None, [], {}):
            with self.assertRaises(self.telemetry.TelemetryValidationError) as ctx:
                self.telemetry.validate_event(
                    _make_breaker_event(executed_abort=bad_abort)
                )
            self.assertEqual(ctx.exception.reason_code, "executed_abort_forbidden")

    def test_zero_and_available_summaries_enforce_strict_int_types(self) -> None:
        zero_summary = self.telemetry.summarize_events([])
        self.assertEqual(zero_summary["state"], "zero")
        self.assertEqual(zero_summary["event_count"], 0)
        self.assertEqual(zero_summary["task_count"], 0)
        self.assertEqual(zero_summary["triage_count"], 0)
        self.assertEqual(zero_summary["breaker_event_count"], 0)
        self.assertEqual(zero_summary["outcome_count"], 0)
        self.assertEqual(zero_summary["breaker_recommend_count"], 0)
        self.assertEqual(zero_summary["downgrade_violations"], 0)
        self.assertEqual(
            zero_summary["l0_route_distribution"],
            {"fast": 0, "standard": 0, "mcts": 0},
        )
        self.assertEqual(
            zero_summary["adopted_route_distribution"],
            {"fast": 0, "standard": 0, "mcts": 0},
        )
        self.assertIsNone(zero_summary["reason"])
        self._assert_summary_int_types(zero_summary)

        events = [
            _make_triage_event(
                task_id="a..b",
                l0_route="fast",
                adopted_route="standard",
                matched_risk_tags=["security_boundary"],
            ),
            _make_breaker_event(
                task_id="a..b",
                state="closed",
                should_trip=False,
                recommended_action="continue",
                reason_codes=[],
            ),
            _make_outcome_event(task_id="a..b", result="passed"),
            _make_triage_event(
                task_id="task-2",
                l0_route="mcts",
                adopted_route="mcts",
                risk_level="high",
                score=0.9,
                matched_risk_tags=["l0_gate", "金流"],
            ),
            _make_breaker_event(
                task_id="task-2",
                state="open",
                should_trip=True,
                recommended_action="abort_replan",
                consecutive_failures=3,
                reason_codes=["consecutive_failures_threshold_reached"],
            ),
            _make_outcome_event(task_id="task-2", result="reworked"),
        ]
        avail_summary = self.telemetry.summarize_events(events)
        self.assertEqual(avail_summary["state"], "available")
        self.assertEqual(avail_summary["event_count"], 6)
        self.assertEqual(avail_summary["task_count"], 2)
        self.assertEqual(avail_summary["triage_count"], 2)
        self.assertEqual(avail_summary["breaker_event_count"], 2)
        self.assertEqual(avail_summary["outcome_count"], 2)
        self.assertEqual(avail_summary["breaker_recommend_count"], 1)
        self.assertEqual(avail_summary["downgrade_violations"], 0)
        self.assertEqual(
            avail_summary["l0_route_distribution"],
            {"fast": 1, "standard": 0, "mcts": 1},
        )
        self.assertEqual(
            avail_summary["adopted_route_distribution"],
            {"fast": 0, "standard": 1, "mcts": 1},
        )
        self.assertIsNone(avail_summary["reason"])
        self._assert_summary_int_types(avail_summary)

    def test_numeric_and_timestamp_edge_cases(self) -> None:
        # Reject NaN, inf, bool-as-int, and non-UTC timestamps
        for bad_score in (math.nan, math.inf, -0.01, 1.01, True, False):
            with self.assertRaises(self.telemetry.TelemetryValidationError):
                self.telemetry.validate_event(_make_triage_event(score=bad_score))

        ev_bool_count = _make_triage_event()
        ev_bool_count["features"]["changed_files_count"] = False
        with self.assertRaises(self.telemetry.TelemetryValidationError):
            self.telemetry.validate_event(ev_bool_count)

        # Fractional UTC timestamps with 1..6 digits must be accepted on Python 3.9
        ev_frac = self.telemetry.validate_event(
            _make_outcome_event(ts="2026-12-30T12:00:00.5Z")
        )
        self.assertEqual(ev_frac["ts"], "2026-12-30T12:00:00.5Z")


if __name__ == "__main__":
    unittest.main()
