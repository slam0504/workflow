#!/usr/bin/env python3
"""BDD acceptance tests for routing-telemetry Phase 1 (WFRT_S01_1..S01_2)."""

from __future__ import annotations

import ast
import importlib.util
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
TELEMETRY_PY = (
    WORKTREE_ROOT
    / "teamwork-workflow"
    / "skill"
    / "scripts"
    / "l0-routing-telemetry.py"
)
STATE_GATE_PY = (
    WORKTREE_ROOT / "teamwork-workflow" / "skill" / "scripts" / "l0-state-gate.py"
)
SCRATCH_ROOT = WORKTREE_ROOT / ".scratch"

FORBIDDEN_DOMAIN_IMPORTS = {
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
}

DOMAIN_BOUNDARY_MARKER = "# CLI & I/O Outer Layer"


def _make_triage_event(
    task_id: str = "WFRT-task_1.a",
    ts: str = "2026-12-30T12:00:00Z",
    l0_route: str = "fast",
    adopted_route: str = "standard",
    risk_level: str = "medium",
    score: float = 0.35,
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
            "matched_risk_tags": ["security_boundary", "l0_gate"],
        },
        "score": score,
        "risk_level": risk_level,
        "l0_route": l0_route,
        "adopted_route": adopted_route,
    }


def _make_breaker_event(
    task_id: str = "WFRT-task_1.a",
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
    task_id: str = "WFRT-task_1.a",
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


class RoutingTelemetryP1BddTests(unittest.TestCase):
    """BDD acceptance tests for WFRT_S01 pure domain & read-only telemetry CLI."""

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
            "test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests"
            f"::{self._testMethodName}"
        )

    def _load_telemetry_module(self) -> Any:
        self.assertTrue(
            TELEMETRY_PY.is_file(),
            f"Missing target telemetry module: {TELEMETRY_PY}",
        )
        mod_name = "l0_routing_telemetry_under_test"
        sys.modules.pop(mod_name, None)
        spec = importlib.util.spec_from_file_location(mod_name, str(TELEMETRY_PY))
        self.assertIsNotNone(spec)
        assert spec is not None and spec.loader is not None
        mod = importlib.util.module_from_spec(spec)
        sys.modules[mod_name] = mod
        spec.loader.exec_module(mod)
        return mod

    @staticmethod
    def _validation_error_types(mod: Any) -> Tuple[type[BaseException], ...]:
        err_cls = getattr(mod, "TelemetryValidationError", None)
        if isinstance(err_cls, type) and issubclass(err_cls, BaseException):
            return (err_cls, ValueError)
        return (ValueError,)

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
            self.assertIs(type(summary[key]), int, f"summary[{key!r}] must be strict int")
        for dist_key in ("l0_route_distribution", "adopted_route_distribution"):
            for route in ("fast", "standard", "mcts"):
                self.assertIs(
                    type(summary[dist_key][route]),
                    int,
                    f"summary[{dist_key!r}][{route!r}] must be strict int",
                )
        self.assertIs(summary["executed_abort_all_false"], True)

    def test_WFRT_S01_1_pure_domain_whitelist_no_downgrade_summary_and_readonly_cli(
        self,
    ) -> None:
        record_data_source(
            "WFRT_S01_1",
            self._test_id(),
            "fake",
            "AST pure-domain scan, in-memory routing-telemetry/1 events, and read-only CLI validate/summarize under .scratch",
        )
        mod = self._load_telemetry_module()

        source = TELEMETRY_PY.read_text(encoding="utf-8")
        self.assertIn(DOMAIN_BOUNDARY_MARKER, source)
        domain_source = source.split(DOMAIN_BOUNDARY_MARKER, 1)[0]
        tree = ast.parse(domain_source, filename=str(TELEMETRY_PY))

        imported: set[str] = set()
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

        # AC-ASSERT: WFRT_S01_1 純領域層（# CLI & I/O Outer Layer 之前）不得匯入 I/O 模組或呼叫 open()
        self.assertEqual(sorted(imported & FORBIDDEN_DOMAIN_IMPORTS), [])
        self.assertEqual(open_calls, [])

        self.assertEqual(mod.SCHEMA_VERSION, "routing-telemetry/1")

        for l0_route, adopted_route in (
            ("fast", "fast"),
            ("fast", "standard"),
            ("fast", "mcts"),
            ("standard", "standard"),
            ("standard", "mcts"),
            ("mcts", "mcts"),
        ):
            mod.check_no_downgrade(l0_route, adopted_route)

        events = [
            _make_triage_event(
                task_id="WFRT-task_1.a",
                ts="2026-12-30T12:00:00Z",
                l0_route="fast",
                adopted_route="standard",
                risk_level="medium",
                score=0.35,
            ),
            _make_breaker_event(
                task_id="WFRT-task_1.a",
                ts="2026-12-30T12:01:00+00:00",
                state="closed",
                should_trip=False,
                recommended_action="continue",
                executed_abort=False,
                consecutive_failures=0,
                reason_codes=[],
            ),
            _make_outcome_event(
                task_id="WFRT-task_1.a",
                ts="2026-12-30T12:02:00Z",
                result="passed",
            ),
            _make_triage_event(
                task_id="WFRT-task_2",
                ts="2026-12-30T12:03:00Z",
                l0_route="mcts",
                adopted_route="mcts",
                risk_level="high",
                score=0.88,
            ),
            _make_breaker_event(
                task_id="WFRT-task_2",
                ts="2026-12-30T12:04:00Z",
                state="open",
                should_trip=True,
                recommended_action="escalate_mcts",
                executed_abort=False,
                consecutive_failures=2,
                reason_codes=[
                    "consecutive_failures_threshold_reached",
                    "scope_out_of_bounds",
                ],
            ),
            _make_outcome_event(
                task_id="WFRT-task_2",
                ts="2026-12-30T12:05:00Z",
                result="escalated",
            ),
        ]

        normalized = [mod.validate_event(ev) for ev in events]
        self.assertEqual(len(normalized), 6)
        for item in normalized:
            self.assertEqual(item["schema"], "routing-telemetry/1")

        summary = mod.summarize_events(events)
        # AC-ASSERT: WFRT_S01_1 summarize_events 回傳精準統計口徑、不重複 task_count 與雙路由分佈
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
                "adopted_route_distribution": {"fast": 0, "standard": 1, "mcts": 1},
                "breaker_recommend_count": 1,
                "downgrade_violations": 0,
                "executed_abort_all_false": True,
                "reason": None,
            },
        )
        self._assert_summary_int_types(summary)

        # Valid task_id containing internal double-dot (no path separators, not dot-prefixed)
        dotted_ev = mod.validate_event(_make_outcome_event(task_id="a..b"))
        self.assertEqual(dotted_ev["task_id"], "a..b")

        scratch = self._new_scratch_dir("wfrt-s01-1")
        jsonl_path = scratch / "routing-telemetry.jsonl"
        jsonl_path.write_text(
            "".join(json.dumps(ev, ensure_ascii=False) + "\n" for ev in events),
            encoding="utf-8",
        )

        val_proc = _run_state_gate(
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
            val_proc.returncode,
            0,
            f"validate failed:\nSTDOUT:\n{val_proc.stdout}\nSTDERR:\n{val_proc.stderr}",
        )

        sum_proc = _run_state_gate(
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
            sum_proc.returncode,
            0,
            f"summarize --json failed:\nSTDOUT:\n{sum_proc.stdout}\nSTDERR:\n{sum_proc.stderr}",
        )
        cli_summary = json.loads(sum_proc.stdout)
        self.assertEqual(cli_summary, summary)
        self._assert_summary_int_types(cli_summary)

    def test_WFRT_S01_2_rejects_downgrade_abort_leaks_and_handles_zero_state(
        self,
    ) -> None:
        record_data_source(
            "WFRT_S01_2",
            self._test_id(),
            "fake",
            "In-memory downgrade/abort/leak counterexamples, zero-event summary, and read-only CLI empty/corrupt file checks",
        )
        mod = self._load_telemetry_module()
        err_types = self._validation_error_types(mod)

        # AC-ASSERT: WFRT_S01_2 全等級降級組合（mcts->standard、mcts->fast、standard->fast）皆遭拒絕
        for l0_route, adopted_route in (
            ("mcts", "standard"),
            ("mcts", "fast"),
            ("standard", "fast"),
        ):
            with self.assertRaises(err_types):
                mod.check_no_downgrade(l0_route, adopted_route)
            downgrade_ev = _make_triage_event(
                l0_route=l0_route,
                adopted_route=adopted_route,
            )
            with self.assertRaises(err_types):
                mod.validate_event(downgrade_ev)

        # AC-ASSERT: WFRT_S01_2 executed_abort 非字面量 False（含 True、0）一律遭領域驗證拒絕
        for bad_abort in (True, 0, 1, "false", None):
            ev = _make_breaker_event(executed_abort=bad_abort)
            with self.assertRaises(err_types):
                mod.validate_event(ev)

        # Forbidden extra keys across all event types and nested features
        for extra_key in ("prompt", "code", "diff", "path", "cwd", "token", "secret"):
            ev = _make_triage_event()
            ev[extra_key] = "redacted"
            with self.assertRaises(err_types):
                mod.validate_event(ev)

            ev = _make_triage_event()
            ev["features"][extra_key] = 1
            with self.assertRaises(err_types):
                mod.validate_event(ev)

            ev = _make_breaker_event()
            ev[extra_key] = "redacted"
            with self.assertRaises(err_types):
                mod.validate_event(ev)

            ev = _make_outcome_event()
            ev[extra_key] = "redacted"
            with self.assertRaises(err_types):
                mod.validate_event(ev)

        # Forbidden path patterns, free text, and unregistered enum values
        local_user_path = "/" + "Users/alice/secret"
        local_home_path = "/" + "home/bob/work"
        etc_path = "/" + "etc/passwd"
        win_path = "C:" + "\\work\\repo"
        traversal_path = "../outside"

        bad_triage_tags = [
            local_user_path,
            local_home_path,
            etc_path,
            win_path,
            traversal_path,
            "domain/slash_tag",
            "請幫我整理這份文件",
            "unknown_custom_tag_999",
            "auth_boundary",
            "PAYMENT",
            " payment ",
            "",
        ]
        for bad_tag in bad_triage_tags:
            ev = _make_triage_event()
            ev["features"]["matched_risk_tags"] = [bad_tag]
            with self.assertRaises(err_types):
                mod.validate_event(ev)

        for bad_reason in (
            local_user_path,
            local_home_path,
            etc_path,
            win_path,
            traversal_path,
            "reason/with/slash",
            "請幫我整理這份文件",
            "not_a_real_reason_987",
            "within_threshold",
            "scope_out_of_bounds:foo.py",
            "",
        ):
            ev = _make_breaker_event(reason_codes=[bad_reason])
            with self.assertRaises(err_types):
                mod.validate_event(ev)

        # Invalid task_id, result, ts, schema, event_type, and numeric bounds
        for bad_task_id in (
            "",
            ".leading_dot",
            ".a",
            "..",
            "../outside",
            "a/../b",
            "a\\..\\b",
            "-leading_dash",
            "bad/slash",
            "a" * 65,
            "a\nb",
            local_user_path,
        ):
            with self.assertRaises(err_types):
                mod.validate_event(_make_outcome_event(task_id=bad_task_id))

        for bad_result in ("unknown", "aborted", "", local_home_path):
            with self.assertRaises(err_types):
                mod.validate_event(_make_outcome_event(result=bad_result))

        for bad_ts in ("not-a-timestamp", "2026-12-30T12:00:00", "2026-12-30T12:00:00+08:00"):
            with self.assertRaises(err_types):
                mod.validate_event(_make_outcome_event(ts=bad_ts))

        bad_schema = _make_outcome_event()
        bad_schema["schema"] = "routing-telemetry/99"
        with self.assertRaises(err_types):
            mod.validate_event(bad_schema)

        bad_score = _make_triage_event(score=1.5)
        with self.assertRaises(err_types):
            mod.validate_event(bad_score)

        # summarize_events must also reject invalid events
        with self.assertRaises(err_types):
            mod.summarize_events([_make_breaker_event(executed_abort=True)])

        # Zero-event boundary
        zero_summary = mod.summarize_events([])
        # AC-ASSERT: WFRT_S01_2 合法 0 筆空清單回傳 state="zero" 且各計數為 0
        self.assertEqual(
            zero_summary,
            {
                "state": "zero",
                "event_count": 0,
                "task_count": 0,
                "triage_count": 0,
                "breaker_event_count": 0,
                "outcome_count": 0,
                "l0_route_distribution": {"fast": 0, "standard": 0, "mcts": 0},
                "adopted_route_distribution": {"fast": 0, "standard": 0, "mcts": 0},
                "breaker_recommend_count": 0,
                "downgrade_violations": 0,
                "executed_abort_all_false": True,
                "reason": None,
            },
        )
        self._assert_summary_int_types(zero_summary)

        # Read-only CLI: empty 0-line file -> exit 0 & state="zero"; invalid/corrupt file -> exit 2
        scratch = self._new_scratch_dir("wfrt-s01-2")
        empty_file = scratch / "empty.jsonl"
        empty_file.write_text("", encoding="utf-8")

        val_empty = _run_state_gate(
            [
                "telemetry",
                "validate",
                "--allowed-root",
                str(scratch),
                "--file",
                str(empty_file),
            ]
        )
        self.assertEqual(val_empty.returncode, 0, val_empty.stderr)

        sum_empty = _run_state_gate(
            [
                "telemetry",
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(empty_file),
            ]
        )
        self.assertEqual(sum_empty.returncode, 0, sum_empty.stderr)
        cli_zero_summary = json.loads(sum_empty.stdout)
        self.assertEqual(cli_zero_summary, zero_summary)
        self._assert_summary_int_types(cli_zero_summary)

        # Invalid subcommand containing a local path must not echo the path on stdout/stderr
        probe_path_cmd = "/" + "Users/example/test"
        bad_sub_proc = _run_state_gate(["telemetry", probe_path_cmd])
        self.assertEqual(bad_sub_proc.returncode, 2)
        bad_sub_payload = json.loads(bad_sub_proc.stdout)
        self.assertIsNone(bad_sub_payload["command"])
        self.assertFalse(bad_sub_payload["ok"])
        self.assertEqual(bad_sub_payload["reason"], "invalid_arguments")
        self.assertNotIn(probe_path_cmd, bad_sub_proc.stdout)
        self.assertNotIn(probe_path_cmd, bad_sub_proc.stderr)
        self.assertNotIn("Users/example", bad_sub_proc.stdout)
        self.assertNotIn("Users/example", bad_sub_proc.stderr)

        corrupt_file = scratch / "corrupt.jsonl"
        corrupt_file.write_text("{not-valid-json\n", encoding="utf-8")

        val_corrupt = _run_state_gate(
            [
                "telemetry",
                "validate",
                "--allowed-root",
                str(scratch),
                "--file",
                str(corrupt_file),
            ]
        )
        self.assertEqual(val_corrupt.returncode, 2)

        sum_corrupt = _run_state_gate(
            [
                "telemetry",
                "summarize",
                "--json",
                "--allowed-root",
                str(scratch),
                "--file",
                str(corrupt_file),
            ]
        )
        self.assertEqual(sum_corrupt.returncode, 2)


if __name__ == "__main__":
    unittest.main()
