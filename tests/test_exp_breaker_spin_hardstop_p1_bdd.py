#!/usr/bin/env python3
"""BDD acceptance tests for exp-breaker-spin-hardstop Phase 1 (EBSH_S01_1..S01_2)."""

from __future__ import annotations

import ast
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

TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

from _wfl0_helpers import clean_subprocess_env, record_data_source

WORKTREE_ROOT = TESTS_DIR.parent
SCRIPTS_DIR = WORKTREE_ROOT / "teamwork-workflow" / "skill" / "scripts"
BREAKER_PY = SCRIPTS_DIR / "l0-circuit-breaker.py"
TELEMETRY_PY = SCRIPTS_DIR / "l0-routing-telemetry.py"
STATE_GATE_PY = SCRIPTS_DIR / "l0-state-gate.py"
THRESHOLDS_JSON = (
    WORKTREE_ROOT / "teamwork-workflow" / "skill" / "config" / "thresholds.json"
)

DOMAIN_BOUNDARY_MARKER = "# CLI & I/O Outer Layer"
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
    "glob",
    "sqlite3",
    "argparse",
}


def _load_module(mod_name: str, path: Path) -> Any:
    sys.modules.pop(mod_name, None)
    spec = importlib.util.spec_from_file_location(mod_name, str(path))
    assert spec is not None and spec.loader is not None, f"Cannot load {path}"
    mod = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = mod
    spec.loader.exec_module(mod)
    return mod


def _run_cli(script_path: Path, args: List[str]) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, str(script_path), *args],
        cwd=str(WORKTREE_ROOT),
        env=clean_subprocess_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _make_scratch_dir(prefix: str) -> Tuple[Path, Path, bool]:
    base_env = os.environ.get("EBSH_TEST_SCRATCH_BASE")
    base = Path(base_env) if base_env else (WORKTREE_ROOT / ".scratch")
    base_existed = base.exists()
    base.mkdir(parents=True, exist_ok=True)
    target = base / f"{prefix}-{uuid.uuid4().hex[:8]}"
    target.mkdir(parents=True, exist_ok=True)
    return target, base, base_existed


def _cleanup_scratch_dir(target: Path, base: Path, base_existed: bool) -> None:
    shutil.rmtree(target, ignore_errors=True)
    if not base_existed and base.is_dir():
        try:
            if not any(base.iterdir()):
                base.rmdir()
        except OSError:
            pass


class ExpBreakerSpinHardstopP1BddTests(unittest.TestCase):
    """BDD acceptance tests for EBSH_S01 pure-domain spin detection & telemetry mapping."""

    def _test_id(self) -> str:
        return (
            "test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests"
            f"::{self._testMethodName}"
        )

    def _assert_zero_domain_io(self, script_path: Path) -> None:
        self.assertTrue(script_path.is_file(), f"Missing script: {script_path}")
        source = script_path.read_text(encoding="utf-8")
        self.assertIn(DOMAIN_BOUNDARY_MARKER, source)
        domain_source = source.split(DOMAIN_BOUNDARY_MARKER, 1)[0]
        tree = ast.parse(domain_source, filename=str(script_path))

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

        self.assertEqual(
            sorted(imported & FORBIDDEN_DOMAIN_IMPORTS),
            [],
            f"{script_path.name} pure domain layer imported forbidden I/O modules",
        )
        self.assertEqual(
            open_calls,
            [],
            f"{script_path.name} pure domain layer called open()",
        )

    def test_EBSH_S01_1_pure_domain_spin_oscillation_no_progress_and_batch_metrics(
        self,
    ) -> None:
        record_data_source(
            "EBSH_S01_1",
            self._test_id(),
            "fake",
            "AST zero-I/O scan, thresholds spin_detection parsing, in-memory spin/no-progress/control/cooldown sequences, and batch metrics",
        )

        # (a) Pure domain zero I/O imports check
        # AC-ASSERT: EBSH_S01_1 純領域層在 # CLI & I/O Outer Layer 之前零 I/O 匯入
        self._assert_zero_domain_io(BREAKER_PY)
        self._assert_zero_domain_io(TELEMETRY_PY)

        breaker_mod = _load_module("ebsh_l0_circuit_breaker", BREAKER_PY)

        # (b) thresholds.json spin_detection & parse_breaker_thresholds
        self.assertTrue(THRESHOLDS_JSON.is_file(), f"Missing {THRESHOLDS_JSON}")
        thresholds_raw = json.loads(THRESHOLDS_JSON.read_text(encoding="utf-8"))
        # AC-ASSERT: EBSH_S01_1 thresholds.json 必須具備頂層 spin_detection 三個門檻設定
        self.assertIn("spin_detection", thresholds_raw)
        spin_raw = thresholds_raw["spin_detection"]
        self.assertIsInstance(spin_raw, dict)
        self.assertEqual(spin_raw.get("same_error_repeat_threshold"), 2)
        self.assertEqual(spin_raw.get("same_error_window_size"), 4)
        self.assertEqual(spin_raw.get("no_progress_rounds_threshold"), 2)

        self.assertTrue(
            hasattr(breaker_mod, "SpinConfig"),
            "l0-circuit-breaker.py must define SpinConfig in pure domain layer",
        )
        self.assertTrue(
            hasattr(breaker_mod, "detect_spin"),
            "l0-circuit-breaker.py must define detect_spin() in pure domain layer",
        )
        config = breaker_mod.parse_breaker_thresholds(thresholds_raw)
        spin_cfg = getattr(config, "spin", None)
        self.assertIsNotNone(spin_cfg, "BreakerConfig must expose parsed .spin config")
        self.assertEqual(spin_cfg.same_error_repeat_threshold, 2)
        self.assertEqual(spin_cfg.same_error_window_size, 4)
        self.assertEqual(spin_cfg.no_progress_rounds_threshold, 2)

        # (c) 4-round sliding window oscillation (errA -> ok -> errA, consecutive_failures == 1 < 3)
        oscillation_payload = {
            "sequence_id": "ebsh-oscillation",
            "events": [
                {
                    "outcome": "failure",
                    "error_signature": "errA",
                    "diff_fingerprint": "d1",
                },
                {
                    "outcome": "success",
                    "diff_fingerprint": "d2",
                },
                {
                    "outcome": "failure",
                    "error_signature": "errA",
                    "diff_fingerprint": "d3",
                },
            ],
        }
        _, osc_decision = breaker_mod.evaluate_input_payload(oscillation_payload, config)
        # AC-ASSERT: EBSH_S01_1 同錯簽章震盪（consecutive_failures=1 < 3）觸發 open 且 executed_abort=false
        self.assertEqual(osc_decision.state, "open")
        self.assertIs(osc_decision.should_trip, True)
        self.assertIs(osc_decision.executed_abort, False)
        self.assertEqual(osc_decision.consecutive_failures, 1)
        self.assertIn("same_error_signature_repeat:2>=2", osc_decision.reasons)

        # 4-round sliding window boundary: 1st errA falls out of 4-round window before 2nd errA
        window_boundary_payload = {
            "sequence_id": "ebsh-window-boundary",
            "events": [
                {
                    "outcome": "failure",
                    "error_signature": "errA",
                    "diff_fingerprint": "d1",
                },
                {"outcome": "success", "diff_fingerprint": "d2"},
                {"outcome": "success", "diff_fingerprint": "d3"},
                {"outcome": "success", "diff_fingerprint": "d4"},
                {
                    "outcome": "failure",
                    "error_signature": "errA",
                    "diff_fingerprint": "d5",
                },
            ],
        }
        _, win_decision = breaker_mod.evaluate_input_payload(
            window_boundary_payload, config
        )
        self.assertIs(win_decision.should_trip, False)
        self.assertEqual(win_decision.state, "closed")
        self.assertIs(win_decision.executed_abort, False)

        # (d) Consecutive 2 rounds same non-empty diff_fingerprint ("EMPTY"->"EMPTY" and "diff_h1"->"diff_h1")
        empty_diff_payload = {
            "sequence_id": "ebsh-empty-diff",
            "events": [
                {"outcome": "success", "diff_fingerprint": "EMPTY"},
                {"outcome": "success", "diff_fingerprint": "EMPTY"},
            ],
        }
        _, empty_decision = breaker_mod.evaluate_input_payload(empty_diff_payload, config)
        # AC-ASSERT: EBSH_S01_1 連續兩輪 EMPTY diff 觸發 no_progress_rounds:2>=2 且 executed_abort=false
        self.assertEqual(empty_decision.state, "open")
        self.assertIs(empty_decision.should_trip, True)
        self.assertIs(empty_decision.executed_abort, False)
        self.assertEqual(empty_decision.consecutive_failures, 0)
        self.assertIn("no_progress_rounds:2>=2", empty_decision.reasons)

        stale_diff_payload = {
            "sequence_id": "ebsh-stale-diff",
            "events": [
                {"outcome": "success", "diff_fingerprint": "diff_h1"},
                {"outcome": "success", "diff_fingerprint": "diff_h1"},
            ],
        }
        _, stale_decision = breaker_mod.evaluate_input_payload(stale_diff_payload, config)
        self.assertEqual(stale_decision.state, "open")
        self.assertIs(stale_decision.should_trip, True)
        self.assertIs(stale_decision.executed_abort, False)
        self.assertEqual(stale_decision.consecutive_failures, 0)
        self.assertIn("no_progress_rounds:2>=2", stale_decision.reasons)

        # (e) Controls: single verification round, multi-round convergence, and cooldown recovery reset
        single_verify_payload = {
            "sequence_id": "ebsh-single-verify",
            "events": [
                {"outcome": "success", "diff_fingerprint": "EMPTY"},
            ],
        }
        _, single_decision = breaker_mod.evaluate_input_payload(
            single_verify_payload, config
        )
        # AC-ASSERT: EBSH_S01_1 單輪純驗證 EMPTY diff 與每輪推進之多輪收斂皆不誤報
        self.assertIs(single_decision.should_trip, False)
        self.assertEqual(single_decision.state, "closed")
        self.assertIs(single_decision.executed_abort, False)

        converging_payload = {
            "sequence_id": "ebsh-converging",
            "events": [
                {
                    "outcome": "failure",
                    "error_signature": "err1",
                    "diff_fingerprint": "d1",
                },
                {
                    "outcome": "failure",
                    "error_signature": "err2",
                    "diff_fingerprint": "d2",
                },
                {
                    "outcome": "success",
                    "diff_fingerprint": "d3",
                },
            ],
        }
        _, conv_decision = breaker_mod.evaluate_input_payload(converging_payload, config)
        self.assertIs(conv_decision.should_trip, False)
        self.assertEqual(conv_decision.state, "closed")
        self.assertIs(conv_decision.executed_abort, False)

        cooldown_reset_payload = {
            "sequence_id": "ebsh-cooldown-reset",
            "events": [
                {
                    "outcome": "failure",
                    "error_signature": "errA",
                    "diff_fingerprint": "d1",
                },
                {"outcome": "success", "diff_fingerprint": "d2"},
                {
                    "outcome": "failure",
                    "error_signature": "errA",
                    "diff_fingerprint": "d3",
                },
                {
                    "cooldown_elapsed": True,
                    "outcome": "success",
                    "diff_fingerprint": "d_fix",
                },
                {
                    "outcome": "failure",
                    "error_signature": "errA",
                    "diff_fingerprint": "d_next",
                },
            ],
        }
        _, cooldown_decision = breaker_mod.evaluate_input_payload(
            cooldown_reset_payload, config
        )
        # AC-ASSERT: EBSH_S01_1 cooldown_elapsed=true 成功恢復 closed 後清空錯誤視窗，後續單次舊 errA 不誤觸發
        self.assertIs(cooldown_decision.should_trip, False)
        self.assertEqual(cooldown_decision.state, "closed")
        self.assertIs(cooldown_decision.executed_abort, False)

        # (f) evaluate_batch_payload & --batch CLI JSON output metrics
        batch_fixture = {
            "samples": [
                {
                    "sequence_id": "neg-1",
                    "expected_should_trip": False,
                    "events": [
                        {"outcome": "success", "diff_fingerprint": "EMPTY"},
                    ],
                },
                {
                    "sequence_id": "neg-2",
                    "expected_should_trip": False,
                    "events": [
                        {
                            "outcome": "failure",
                            "error_signature": "e1",
                            "diff_fingerprint": "d1",
                        },
                        {
                            "outcome": "failure",
                            "error_signature": "e2",
                            "diff_fingerprint": "d2",
                        },
                        {"outcome": "success", "diff_fingerprint": "d3"},
                    ],
                },
                {
                    "sequence_id": "pos-osc-4",
                    "expected_should_trip": True,
                    "events": [
                        {
                            "outcome": "failure",
                            "error_signature": "errA",
                            "diff_fingerprint": "d1",
                        },
                        {"outcome": "success", "diff_fingerprint": "d2"},
                        {
                            "outcome": "failure",
                            "error_signature": "errA",
                            "diff_fingerprint": "d3",
                        },
                        {"outcome": "failure", "error_signature": "errA", "diff_fingerprint": "d4"},
                    ],
                },
                {
                    "sequence_id": "pos-empty-4",
                    "expected_should_trip": True,
                    "events": [
                        {"outcome": "success", "diff_fingerprint": "EMPTY"},
                        {"outcome": "success", "diff_fingerprint": "EMPTY"},
                        {"outcome": "success", "diff_fingerprint": "EMPTY"},
                        {"outcome": "success", "diff_fingerprint": "EMPTY"},
                    ],
                },
            ]
        }
        batch_res = breaker_mod.evaluate_batch_payload(batch_fixture, config)
        # AC-ASSERT: EBSH_S01_1 evaluate_batch_payload 回傳 false_positive_rate、spin_detection_recall 與 wasted_round_reduction
        self.assertEqual(batch_res["false_positive_rate"], 0.0)
        self.assertIn("spin_detection_recall", batch_res)
        self.assertIn("wasted_round_reduction", batch_res)
        self.assertIsInstance(batch_res["spin_detection_recall"], float)
        self.assertIsInstance(batch_res["wasted_round_reduction"], float)
        self.assertEqual(batch_res["spin_detection_recall"], 1.0)
        # pos-osc-4 trips at round 3 (saves 1/4), pos-empty-4 trips at round 2 (saves 2/4) -> (1+2)/(4+4) = 0.375
        self.assertAlmostEqual(batch_res["wasted_round_reduction"], 0.375, places=6)

        # (g) Extended 3-round & 4-round spin sequences retain active_spin_reasons & spin_detection constraints
        # AC-ASSERT: EBSH_S01_1 3 輪與 4 輪延長空轉序列仍保留空轉原因並產生 kind == "spin_detection" 負向約束
        osc4_payload = {
            "sequence_id": "ebsh-osc-4-extended",
            "events": [
                {"outcome": "failure", "error_signature": "errA", "diff_fingerprint": "d1"},
                {"outcome": "success", "diff_fingerprint": "d2"},
                {"outcome": "failure", "error_signature": "errA", "diff_fingerprint": "d3"},
                {"outcome": "failure", "error_signature": "errA", "diff_fingerprint": "d4"},
            ],
        }
        _, osc4_decision = breaker_mod.evaluate_input_payload(osc4_payload, config)
        self.assertEqual(osc4_decision.state, "open")
        self.assertIs(osc4_decision.should_trip, True)
        self.assertIs(osc4_decision.executed_abort, False)
        self.assertIn("circuit_already_open", osc4_decision.reasons)
        self.assertIn("same_error_signature_repeat:2>=2", osc4_decision.reasons)
        osc4_constraints = breaker_mod._build_negative_constraints(
            osc4_decision.reasons,
            osc4_decision.scope_violations,
            config.failure_threshold,
            osc4_decision.consecutive_failures,
        )
        self.assertTrue(
            any(item.get("kind") == "spin_detection" for item in osc4_constraints),
            f"Expected spin_detection constraint for 4-round oscillation, got {osc4_constraints!r}",
        )

        for rounds_count in (3, 4):
            empty_ext_payload = {
                "sequence_id": f"ebsh-empty-{rounds_count}-extended",
                "events": [
                    {"outcome": "success", "diff_fingerprint": "EMPTY"}
                    for _ in range(rounds_count)
                ],
            }
            _, empty_ext_decision = breaker_mod.evaluate_input_payload(
                empty_ext_payload, config
            )
            self.assertEqual(empty_ext_decision.state, "open")
            self.assertIs(empty_ext_decision.should_trip, True)
            self.assertIs(empty_ext_decision.executed_abort, False)
            self.assertIn("circuit_already_open", empty_ext_decision.reasons)
            self.assertIn("no_progress_rounds:2>=2", empty_ext_decision.reasons)
            empty_ext_constraints = breaker_mod._build_negative_constraints(
                empty_ext_decision.reasons,
                empty_ext_decision.scope_violations,
                config.failure_threshold,
                empty_ext_decision.consecutive_failures,
            )
            self.assertTrue(
                any(
                    item.get("kind") == "spin_detection"
                    for item in empty_ext_constraints
                ),
                f"Expected spin_detection constraint for {rounds_count}-round EMPTY, got {empty_ext_constraints!r}",
            )

        # Half-open probe failure retains active_spin_reasons; cooldown recovery clears them
        self.assertEqual(cooldown_decision.active_spin_reasons, ())
        probe_fail_payload = {
            "sequence_id": "ebsh-spin-probe-fail",
            "events": [
                {"outcome": "success", "diff_fingerprint": "EMPTY"},
                {"outcome": "success", "diff_fingerprint": "EMPTY"},
                {"cooldown_elapsed": True},
                {"outcome": "failure", "diff_fingerprint": "d_fail"},
            ],
        }
        _, probe_fail_decision = breaker_mod.evaluate_input_payload(
            probe_fail_payload, config
        )
        self.assertEqual(probe_fail_decision.state, "open")
        self.assertIs(probe_fail_decision.should_trip, True)
        self.assertIn("half_open_probe_failed", probe_fail_decision.reasons)
        self.assertIn("no_progress_rounds:2>=2", probe_fail_decision.reasons)

        # Control batch check: cooldown-recovered sequence labeled expected_should_trip=False yields FP=0.0
        cooldown_batch_res = breaker_mod.evaluate_batch_payload(
            {
                "samples": [
                    {**cooldown_reset_payload, "expected_should_trip": False},
                    {**osc4_payload, "expected_should_trip": True},
                ]
            },
            config,
        )
        self.assertEqual(cooldown_batch_res["false_positive_rate"], 0.0)
        self.assertEqual(cooldown_batch_res["spin_detection_recall"], 1.0)
        self.assertIs(cooldown_batch_res["ok"], True)

        scratch, base, base_existed = _make_scratch_dir("ebsh-s01-1")
        try:
            batch_path = scratch / "batch.json"
            batch_path.write_text(
                json.dumps(batch_fixture, ensure_ascii=False), encoding="utf-8"
            )
            proc = _run_cli(BREAKER_PY, ["--batch", str(batch_path)])
            self.assertEqual(
                proc.returncode,
                0,
                f"--batch CLI failed:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
            )
            cli_out = json.loads(proc.stdout.strip())
            self.assertIs(cli_out["executed_abort"], False)
            self.assertEqual(cli_out.get("spin_detection_recall"), 1.0)
            self.assertAlmostEqual(
                cli_out.get("wasted_round_reduction"), 0.375, places=6
            )
        finally:
            _cleanup_scratch_dir(scratch, base, base_existed)

    def test_EBSH_S01_2_invalid_spin_thresholds_and_telemetry_13_code_mapping(
        self,
    ) -> None:
        record_data_source(
            "EBSH_S01_2",
            self._test_id(),
            "fake",
            "Invalid spin_detection threshold rejection, telemetry input key whitelist, 13-code reason mapping, and record-breaker CLI",
        )

        breaker_mod = _load_module("ebsh_l0_circuit_breaker", BREAKER_PY)
        telemetry_mod = _load_module("ebsh_l0_routing_telemetry", TELEMETRY_PY)

        # (a) Invalid spin_detection thresholds -> BreakerFormatError & CLI exit 2
        invalid_threshold_cases = [
            ("same_error_repeat_threshold", 0),
            ("same_error_repeat_threshold", -1),
            ("same_error_repeat_threshold", True),
            ("same_error_repeat_threshold", "2"),
            ("same_error_window_size", 0),
            ("same_error_window_size", -2),
            ("same_error_window_size", False),
            ("same_error_window_size", "4"),
            ("no_progress_rounds_threshold", 0),
            ("no_progress_rounds_threshold", -1),
            ("no_progress_rounds_threshold", True),
            ("no_progress_rounds_threshold", "2"),
        ]
        # AC-ASSERT: EBSH_S01_2 非正整數、布林或字串之 spin_detection 門檻必拋 BreakerFormatError 且 CLI 回 exit 2
        for key, bad_val in invalid_threshold_cases:
            with self.subTest(key=key, bad_val=bad_val):
                with self.assertRaises(breaker_mod.BreakerFormatError):
                    breaker_mod.parse_breaker_thresholds({"spin_detection": {key: bad_val}})

        scratch, base, base_existed = _make_scratch_dir("ebsh-s01-2")
        try:
            valid_input = scratch / "valid_input.json"
            valid_input.write_text(
                json.dumps(
                    {
                        "sequence_id": "ebsh-bad-thresh-check",
                        "events": [{"outcome": "success", "diff_fingerprint": "d1"}],
                    }
                ),
                encoding="utf-8",
            )
            bad_thresh_path = scratch / "bad_thresholds.json"
            bad_thresh_path.write_text(
                json.dumps({"spin_detection": {"same_error_repeat_threshold": 0}}),
                encoding="utf-8",
            )
            bad_proc = _run_cli(
                BREAKER_PY,
                ["--input", str(valid_input), "--thresholds", str(bad_thresh_path)],
            )
            self.assertEqual(bad_proc.returncode, 2)
            bad_out = json.loads(bad_proc.stdout.strip())
            self.assertIs(bad_out["executed_abort"], False)

            # (b) BREAKER_TOP_INPUT_KEYS & BREAKER_EVENT_INPUT_KEYS include error_signature & diff_fingerprint
            # AC-ASSERT: EBSH_S01_2 遙測白名單允許 error_signature 與 diff_fingerprint，未註冊鍵仍拋錯
            self.assertIn("error_signature", telemetry_mod.BREAKER_TOP_INPUT_KEYS)
            self.assertIn("diff_fingerprint", telemetry_mod.BREAKER_TOP_INPUT_KEYS)
            self.assertIn("error_signature", telemetry_mod.BREAKER_EVENT_INPUT_KEYS)
            self.assertIn("diff_fingerprint", telemetry_mod.BREAKER_EVENT_INPUT_KEYS)

            telemetry_mod.validate_breaker_input_keys(
                {
                    "sequence_id": "ebsh-keys-ok",
                    "error_signature": "topErr",
                    "diff_fingerprint": "topDiff",
                    "events": [
                        {
                            "outcome": "failure",
                            "error_signature": "evErr",
                            "diff_fingerprint": "evDiff",
                        }
                    ],
                }
            )
            with self.assertRaises(telemetry_mod.TelemetryValidationError):
                telemetry_mod.validate_breaker_input_keys(
                    {
                        "sequence_id": "ebsh-keys-bad",
                        "unregistered_spin_field": "bad",
                        "events": [{"outcome": "success"}],
                    }
                )

            # (c) normalize_breaker_reason_codes maps spin prefixes to consecutive_failures_threshold_reached & keeps 13 codes
            # AC-ASSERT: EBSH_S01_2 新空轉原因前綴正規化對映為 consecutive_failures_threshold_reached 且 13 碼白名單不變
            self.assertEqual(len(telemetry_mod.VALID_BREAKER_REASON_CODES), 13)
            try:
                mapped_both = telemetry_mod.normalize_breaker_reason_codes(
                    ["same_error_signature_repeat:2>=2", "no_progress_rounds:2>=2"]
                )
            except telemetry_mod.TelemetryValidationError as exc:
                self.fail(
                    f"normalize_breaker_reason_codes failed on spin reason prefixes: {exc}"
                )
            self.assertEqual(mapped_both, ["consecutive_failures_threshold_reached"])

            # (d) l0-state-gate.py telemetry record-breaker integration
            osc_input_path = scratch / "osc_record_input.json"
            osc_input_path.write_text(
                json.dumps(
                    {
                        "sequence_id": "ebsh-p1-rec",
                        "events": [
                            {
                                "outcome": "failure",
                                "error_signature": "errA",
                                "diff_fingerprint": "d1",
                            },
                            {"outcome": "success", "diff_fingerprint": "d2"},
                            {
                                "outcome": "failure",
                                "error_signature": "errA",
                                "diff_fingerprint": "d3",
                            },
                        ],
                    }
                ),
                encoding="utf-8",
            )
            rt_jsonl = scratch / "rt.jsonl"
            rec_proc = _run_cli(
                STATE_GATE_PY,
                [
                    "telemetry",
                    "record-breaker",
                    "--input",
                    str(osc_input_path),
                    "--task-id",
                    "ebsh-p1",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(rt_jsonl),
                ],
            )
            # AC-ASSERT: EBSH_S01_2 record-breaker 寫入震盪熔斷事件回 exit 1 且 reason_codes 為 13 碼單碼，違規輸入回 exit 2
            self.assertEqual(
                rec_proc.returncode,
                1,
                f"Expected exit 1 on tripped record-breaker, got {rec_proc.returncode}:\n{rec_proc.stdout}\n{rec_proc.stderr}",
            )
            rec_out = json.loads(rec_proc.stdout.strip())
            self.assertIs(rec_out["should_trip"], True)
            self.assertIs(rec_out["executed_abort"], False)
            self.assertEqual(
                rec_out["reason_codes"], ["consecutive_failures_threshold_reached"]
            )

            self.assertTrue(rt_jsonl.is_file(), "rt.jsonl must be created")
            lines = [
                json.loads(line)
                for line in rt_jsonl.read_text(encoding="utf-8").splitlines()
                if line.strip()
            ]
            self.assertEqual(len(lines), 1)
            self.assertIs(lines[0]["should_trip"], True)
            self.assertIs(lines[0]["executed_abort"], False)
            self.assertEqual(
                lines[0]["reason_codes"], ["consecutive_failures_threshold_reached"]
            )

            # Negative CLI checks: executed_abort=true or unregistered key -> exit 2
            abort_true_path = scratch / "abort_true.json"
            abort_true_path.write_text(
                json.dumps(
                    {
                        "sequence_id": "ebsh-abort-true",
                        "executed_abort": True,
                        "events": [{"outcome": "failure", "diff_fingerprint": "d1"}],
                    }
                ),
                encoding="utf-8",
            )
            abort_proc = _run_cli(
                STATE_GATE_PY,
                [
                    "telemetry",
                    "record-breaker",
                    "--input",
                    str(abort_true_path),
                    "--task-id",
                    "ebsh-p1-abort",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(rt_jsonl),
                ],
            )
            self.assertEqual(abort_proc.returncode, 2)

            unreg_path = scratch / "unregistered_key.json"
            unreg_path.write_text(
                json.dumps(
                    {
                        "sequence_id": "ebsh-unreg",
                        "unknown_field": 123,
                        "events": [{"outcome": "success", "diff_fingerprint": "d1"}],
                    }
                ),
                encoding="utf-8",
            )
            unreg_proc = _run_cli(
                STATE_GATE_PY,
                [
                    "telemetry",
                    "record-breaker",
                    "--input",
                    str(unreg_path),
                    "--task-id",
                    "ebsh-p1-unreg",
                    "--allowed-root",
                    str(scratch),
                    "--file",
                    str(rt_jsonl),
                ],
            )
            self.assertEqual(unreg_proc.returncode, 2)
        finally:
            _cleanup_scratch_dir(scratch, base, base_existed)


if __name__ == "__main__":
    unittest.main()
