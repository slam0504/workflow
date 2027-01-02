#!/usr/bin/env python3
"""BDD acceptance tests for exp-breaker-spin-hardstop Phase 2 (EBSH_S02_1..S02_2)."""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import sys
import unittest
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Tuple

TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

from _wfl0_helpers import clean_subprocess_env, record_data_source

WORKTREE_ROOT = TESTS_DIR.parent
SCRIPTS_DIR = WORKTREE_ROOT / "teamwork-workflow" / "skill" / "scripts"
HARD_STOP_SH = SCRIPTS_DIR / "hard-stop.sh"
SLICE_SH = SCRIPTS_DIR / "slice-milestone.sh"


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


def _run_bash(script_path: Path, args: List[str]) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["/bin/bash", str(script_path), *args],
        cwd=str(WORKTREE_ROOT),
        env=clean_subprocess_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _sha256_bytes(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _write_minimal_milestones(path: Path) -> None:
    path.write_text(
        "# Milestones: ebsh-p2-test\n\n"
        "## 規劃總覽\nEBSH Phase 2 hard-stop dispatch block test\n\n"
        "## 介面契約與共用規範\nShared contract v1\n\n"
        "## 里程碑清單\n\n"
        "### M1: First\n"
        "- **目標**：M1 goal\n"
        "- **子任務**：\n"
        "  - [ ] M1 task\n"
        "- **允許修改檔案**：`src/app.sh`\n"
        "- **自動化驗收指令**：`echo ok`\n"
        "- **對應驗收標準**：AC-1\n\n"
        "## 平行工作軌與風險控管\nNone\n",
        encoding="utf-8",
    )


def _assert_utc_iso8601(testcase: unittest.TestCase, ts: Any, context: str) -> None:
    testcase.assertIsInstance(ts, str, f"{context}: stopped_at must be a string")
    testcase.assertTrue(ts, f"{context}: stopped_at must be non-empty")
    normalized = ts[:-1] + "+00:00" if ts.endswith("Z") else ts
    try:
        parsed = datetime.fromisoformat(normalized)
    except ValueError as exc:
        testcase.fail(f"{context}: invalid ISO8601 stopped_at {ts!r}: {exc}")
    testcase.assertIsNotNone(parsed.tzinfo, f"{context}: stopped_at must include timezone")
    testcase.assertEqual(
        parsed.utcoffset(),
        timezone.utc.utcoffset(parsed),
        f"{context}: stopped_at must be UTC, got {ts!r}",
    )


class ExpBreakerSpinHardstopP2BddTests(unittest.TestCase):
    """BDD acceptance tests for EBSH_S02 hard-stop.sh & slice-milestone.sh dispatch guard."""

    def _test_id(self) -> str:
        return (
            "test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests"
            f"::{self._testMethodName}"
        )

    def test_EBSH_S02_1_hard_stop_breaker_explicit_guard_and_slice_block(self) -> None:
        record_data_source(
            "EBSH_S02_1",
            self._test_id(),
            "fake",
            "isolated .scratch run-dir with untripped/tripped breaker JSON, --explicit-reason, --guard, and slice-milestone.sh blocking",
        )

        # (a) HARD_STOP_SH exists, is readable, and --help exits 0
        # AC-ASSERT: EBSH_S02_1 hard-stop.sh 存在且可讀，--help 回傳 exit 0
        self.assertTrue(HARD_STOP_SH.is_file(), f"Missing script: {HARD_STOP_SH}")
        self.assertTrue(os.access(HARD_STOP_SH, os.R_OK), f"Unreadable script: {HARD_STOP_SH}")
        self.assertTrue(SLICE_SH.is_file(), f"Missing script: {SLICE_SH}")

        help_res = _run_bash(HARD_STOP_SH, ["--help"])
        self.assertEqual(help_res.returncode, 0, help_res.stderr)

        scratch, base, base_existed = _make_scratch_dir("ebsh-s02-1")
        try:
            run_dir = scratch / "run-main"
            other_dir = scratch / "other-out"
            run_dir_exp = scratch / "run-explicit"
            run_dir.mkdir(parents=True, exist_ok=True)
            other_dir.mkdir(parents=True, exist_ok=True)
            run_dir_exp.mkdir(parents=True, exist_ok=True)

            ms_file = scratch / "milestones.md"
            _write_minimal_milestones(ms_file)

            untripped_json = scratch / "untripped.json"
            untripped_json.write_text(
                json.dumps(
                    {
                        "schema": "breaker/1",
                        "state": "closed",
                        "should_trip": False,
                        "executed_abort": False,
                        "reasons": [],
                        "consecutive_failures": 0,
                    },
                    indent=2,
                )
                + "\n",
                encoding="utf-8",
            )
            untripped_sha = _sha256_bytes(untripped_json)

            # (b) Untripped breaker -> exit 0, no hard-stop.json, source unchanged, guard=0, slice=0
            # AC-ASSERT: EBSH_S02_1 should_trip=false 時 hard-stop.sh 回傳 exit 0、不寫入 hard-stop.json、原檔零變動且允許切片
            res_untripped = _run_bash(
                HARD_STOP_SH,
                [
                    "--from-breaker",
                    str(untripped_json),
                    "--run-dir",
                    str(run_dir),
                    "--task-id",
                    "ebsh-p2",
                ],
            )
            self.assertEqual(res_untripped.returncode, 0, res_untripped.stderr)
            self.assertFalse((run_dir / "hard-stop.json").exists())
            self.assertEqual(_sha256_bytes(untripped_json), untripped_sha)

            res_guard_ok = _run_bash(HARD_STOP_SH, ["--guard", "--run-dir", str(run_dir)])
            self.assertEqual(res_guard_ok.returncode, 0, res_guard_ok.stderr)

            slice_ok = run_dir / "slice-m1.md"
            res_slice_ok = _run_bash(
                SLICE_SH,
                [
                    "--milestones",
                    str(ms_file),
                    "--milestone",
                    "M1",
                    "--output",
                    str(slice_ok),
                ],
            )
            self.assertEqual(res_slice_ok.returncode, 0, res_slice_ok.stderr)
            self.assertTrue(slice_ok.is_file(), "slice-m1.md should be created before hard-stop")

            # (c) Tripped breaker -> exit 1, source SHA-256 unchanged, compliant hard-stop.json written
            tripped_json = scratch / "tripped.json"
            tripped_json.write_text(
                json.dumps(
                    {
                        "schema": "breaker/1",
                        "state": "open",
                        "should_trip": True,
                        "executed_abort": False,
                        "reasons": [
                            "same_error_signature_repeat:2>=2",
                            "circuit_already_open",
                        ],
                        "consecutive_failures": 2,
                    },
                    indent=2,
                )
                + "\n",
                encoding="utf-8",
            )
            tripped_sha = _sha256_bytes(tripped_json)

            # AC-ASSERT: EBSH_S02_1 should_trip=true 時回傳 exit 1、原檔 SHA-256 零變動且寫出合規 hard-stop.json
            res_tripped = _run_bash(
                HARD_STOP_SH,
                [
                    "--from-breaker",
                    str(tripped_json),
                    "--run-dir",
                    str(run_dir),
                    "--task-id",
                    "ebsh-p2",
                ],
            )
            self.assertEqual(res_tripped.returncode, 1, res_tripped.stderr)
            self.assertEqual(_sha256_bytes(tripped_json), tripped_sha)

            hs_path = run_dir / "hard-stop.json"
            self.assertTrue(hs_path.is_file(), "hard-stop.json must be created on trip")
            hs_data = json.loads(hs_path.read_text(encoding="utf-8"))
            self.assertIsInstance(hs_data, dict)
            self.assertEqual(hs_data.get("schema"), "hard-stop/1")
            self.assertIs(hs_data.get("stopped"), True)
            self.assertEqual(hs_data.get("source"), "breaker")
            self.assertEqual(hs_data.get("task_id"), "ebsh-p2")
            self.assertIs(hs_data.get("breaker_executed_abort"), False)
            reason_codes = hs_data.get("reason_codes")
            self.assertIsInstance(reason_codes, list)
            self.assertIn("same_error_signature_repeat:2>=2", reason_codes)
            self.assertIn("circuit_already_open", reason_codes)
            _assert_utc_iso8601(self, hs_data.get("stopped_at"), "breaker hard-stop")

            # (d) Active hard-stop blocks --guard and slice-milestone.sh (both same-dir and explicit --run-dir)
            # AC-ASSERT: EBSH_S02_1 停派生效後 --guard 與 slice-milestone.sh 皆回傳 exit 1 且不建立切片檔案
            res_guard_blocked = _run_bash(HARD_STOP_SH, ["--guard", "--run-dir", str(run_dir)])
            self.assertEqual(res_guard_blocked.returncode, 1, res_guard_blocked.stderr)

            slice_blocked = run_dir / "slice-m1-blocked.md"
            res_slice_blocked = _run_bash(
                SLICE_SH,
                [
                    "--milestones",
                    str(ms_file),
                    "--milestone",
                    "M1",
                    "--output",
                    str(slice_blocked),
                ],
            )
            self.assertEqual(res_slice_blocked.returncode, 1, res_slice_blocked.stderr)
            self.assertFalse(slice_blocked.exists(), "slice-m1-blocked.md must not be created")

            slice_blocked2 = other_dir / "slice-m1-blocked2.md"
            res_slice_blocked2 = _run_bash(
                SLICE_SH,
                [
                    "--milestones",
                    str(ms_file),
                    "--milestone",
                    "M1",
                    "--run-dir",
                    str(run_dir),
                    "--output",
                    str(slice_blocked2),
                ],
            )
            self.assertEqual(res_slice_blocked2.returncode, 1, res_slice_blocked2.stderr)
            self.assertFalse(slice_blocked2.exists(), "slice-m1-blocked2.md must not be created")

            # (e) Explicit reason in isolated run_dir_exp -> exit 1, compliant hard-stop.json, blocks guard & slice
            # AC-ASSERT: EBSH_S02_1 --explicit-reason 寫入 source="explicit" 之 hard-stop.json 並阻斷後續 --guard 與切片
            res_exp = _run_bash(
                HARD_STOP_SH,
                [
                    "--explicit-reason",
                    "budget_exceeded",
                    "--run-dir",
                    str(run_dir_exp),
                    "--task-id",
                    "ebsh-exp",
                ],
            )
            self.assertEqual(res_exp.returncode, 1, res_exp.stderr)

            hs_exp_path = run_dir_exp / "hard-stop.json"
            self.assertTrue(hs_exp_path.is_file(), "explicit hard-stop.json must be created")
            hs_exp_data = json.loads(hs_exp_path.read_text(encoding="utf-8"))
            self.assertIsInstance(hs_exp_data, dict)
            self.assertEqual(hs_exp_data.get("schema"), "hard-stop/1")
            self.assertIs(hs_exp_data.get("stopped"), True)
            self.assertEqual(hs_exp_data.get("source"), "explicit")
            self.assertEqual(hs_exp_data.get("task_id"), "ebsh-exp")
            self.assertEqual(hs_exp_data.get("reason_codes"), ["budget_exceeded"])
            self.assertIs(hs_exp_data.get("breaker_executed_abort"), False)
            _assert_utc_iso8601(self, hs_exp_data.get("stopped_at"), "explicit hard-stop")

            res_exp_guard = _run_bash(HARD_STOP_SH, ["--guard", "--run-dir", str(run_dir_exp)])
            self.assertEqual(res_exp_guard.returncode, 1, res_exp_guard.stderr)

            slice_exp_blocked = run_dir_exp / "slice-m1-exp-blocked.md"
            res_exp_slice = _run_bash(
                SLICE_SH,
                [
                    "--milestones",
                    str(ms_file),
                    "--milestone",
                    "M1",
                    "--output",
                    str(slice_exp_blocked),
                ],
            )
            self.assertEqual(res_exp_slice.returncode, 1, res_exp_slice.stderr)
            self.assertFalse(slice_exp_blocked.exists())
        finally:
            _cleanup_scratch_dir(scratch, base, base_existed)

    def test_EBSH_S02_2_hard_stop_rejects_escape_tmp_symlink_corrupt_and_abort_true(
        self,
    ) -> None:
        record_data_source(
            "EBSH_S02_2",
            self._test_id(),
            "fake",
            "fail-closed exit 2 checks for missing/escaped/tmp/.private/symlink run-dir, symlink hard-stop.json, corrupt/abort-true breaker JSON, and invalid CLI options",
        )

        # AC-ASSERT: EBSH_S02_2 hard-stop.sh 存在以確保紅燈為乾淨斷言失敗
        self.assertTrue(HARD_STOP_SH.is_file(), f"Missing script: {HARD_STOP_SH}")

        scratch, base, base_existed = _make_scratch_dir("ebsh-s02-2")
        try:
            clean_run = scratch / "clean-run"
            clean_run.mkdir(parents=True, exist_ok=True)

            valid_tripped = scratch / "valid-tripped.json"
            valid_tripped.write_text(
                json.dumps(
                    {
                        "schema": "breaker/1",
                        "state": "open",
                        "should_trip": True,
                        "executed_abort": False,
                        "reasons": ["no_progress_rounds:2>=2"],
                    }
                )
                + "\n",
                encoding="utf-8",
            )

            # (a) Non-existent --run-dir -> exit 2
            # AC-ASSERT: EBSH_S02_2 不存在之 --run-dir fail-closed 回傳 exit 2
            missing_run = scratch / "does-not-exist"
            for args in (
                ["--guard", "--run-dir", str(missing_run)],
                ["--explicit-reason", "budget_exceeded", "--run-dir", str(missing_run)],
            ):
                res = _run_bash(HARD_STOP_SH, args)
                self.assertEqual(res.returncode, 2, f"Expected exit 2 for {args}: {res.stderr}")
                self.assertFalse(missing_run.exists())

            # (b) /tmp, /private/tmp, and .private path segments -> exit 2
            # AC-ASSERT: EBSH_S02_2 /tmp、/private/tmp 與 .private 路徑段一律回傳 exit 2 且不留檔
            private_run = scratch / ".private" / "run1"
            private_run.mkdir(parents=True, exist_ok=True)
            forbidden_dirs: List[str] = ["/tmp", str(private_run)]
            if Path("/private/tmp").exists():
                forbidden_dirs.append("/private/tmp")
            for bad_dir in forbidden_dirs:
                res = _run_bash(
                    HARD_STOP_SH,
                    ["--explicit-reason", "budget_exceeded", "--run-dir", bad_dir],
                )
                self.assertEqual(res.returncode, 2, f"Expected exit 2 for {bad_dir}: {res.stderr}")
            self.assertFalse((private_run / "hard-stop.json").exists())

            # (c) '..' traversal segment -> exit 2
            # AC-ASSERT: EBSH_S02_2 含 '..' 路徑段之 --run-dir 回傳 exit 2 且不留檔
            (scratch / "a").mkdir(parents=True, exist_ok=True)
            (scratch / "b").mkdir(parents=True, exist_ok=True)
            traversal_dir = f"{scratch}/a/../b"
            for args in (
                ["--explicit-reason", "budget_exceeded", "--run-dir", traversal_dir],
                ["--guard", "--run-dir", traversal_dir],
            ):
                res = _run_bash(HARD_STOP_SH, args)
                self.assertEqual(res.returncode, 2, f"Expected exit 2 for {args}: {res.stderr}")
            self.assertFalse((scratch / "b" / "hard-stop.json").exists())

            # (d) Symlink --run-dir and symlink <run_dir>/hard-stop.json -> exit 2, target untouched
            # AC-ASSERT: EBSH_S02_2 symlink --run-dir 與 symlink hard-stop.json 皆回傳 exit 2 且外部目標檔零變動
            real_target_dir = scratch / "real-target-dir"
            real_target_dir.mkdir(parents=True, exist_ok=True)
            sym_run_dir = scratch / "sym-run-dir"
            sym_run_dir.symlink_to(real_target_dir)
            for args in (
                ["--explicit-reason", "budget_exceeded", "--run-dir", str(sym_run_dir)],
                ["--guard", "--run-dir", str(sym_run_dir)],
            ):
                res = _run_bash(HARD_STOP_SH, args)
                self.assertEqual(res.returncode, 2, f"Expected exit 2 for symlink run-dir {args}: {res.stderr}")
            self.assertFalse((real_target_dir / "hard-stop.json").exists())

            sym_file_run_dir = scratch / "run-with-sym-file"
            sym_file_run_dir.mkdir(parents=True, exist_ok=True)
            sentinel_file = scratch / "external-sentinel.txt"
            sentinel_content = "DO_NOT_OVERWRITE_SENTINEL\n"
            sentinel_file.write_text(sentinel_content, encoding="utf-8")
            (sym_file_run_dir / "hard-stop.json").symlink_to(sentinel_file)

            for args in (
                ["--explicit-reason", "budget_exceeded", "--run-dir", str(sym_file_run_dir)],
                [
                    "--from-breaker",
                    str(valid_tripped),
                    "--run-dir",
                    str(sym_file_run_dir),
                ],
                ["--guard", "--run-dir", str(sym_file_run_dir)],
            ):
                res = _run_bash(HARD_STOP_SH, args)
                self.assertEqual(
                    res.returncode,
                    2,
                    f"Expected exit 2 for symlink hard-stop.json {args}: {res.stderr}",
                )
                self.assertTrue((sym_file_run_dir / "hard-stop.json").is_symlink())
                self.assertEqual(sentinel_file.read_text(encoding="utf-8"), sentinel_content)

            # (e) Corrupt, non-object, missing fields, or executed_abort != false breaker JSON -> exit 2
            # AC-ASSERT: EBSH_S02_2 損毀、缺鍵或 executed_abort != false 之斷路器 JSON 回傳 exit 2 且不寫出 hard-stop.json
            bad_breaker_cases: List[Tuple[str, str]] = [
                ("corrupt.json", "{not valid json"),
                ("array.json", "[1, 2, 3]\n"),
                ("missing_should_trip.json", json.dumps({"executed_abort": False})),
                ("missing_executed_abort.json", json.dumps({"should_trip": True})),
                (
                    "abort_true.json",
                    json.dumps({"should_trip": True, "executed_abort": True}),
                ),
                (
                    "abort_zero.json",
                    json.dumps({"should_trip": True, "executed_abort": 0}),
                ),
                (
                    "abort_str_false.json",
                    json.dumps({"should_trip": True, "executed_abort": "false"}),
                ),
            ]
            for filename, raw_text in bad_breaker_cases:
                bad_path = scratch / filename
                bad_path.write_text(raw_text, encoding="utf-8")
                res = _run_bash(
                    HARD_STOP_SH,
                    ["--from-breaker", str(bad_path), "--run-dir", str(clean_run)],
                )
                self.assertEqual(
                    res.returncode,
                    2,
                    f"Expected exit 2 for {filename}: rc={res.returncode}, stderr={res.stderr}",
                )
                self.assertFalse((clean_run / "hard-stop.json").exists())

            missing_breaker_json = scratch / "no-such-breaker.json"
            res_missing_breaker = _run_bash(
                HARD_STOP_SH,
                ["--from-breaker", str(missing_breaker_json), "--run-dir", str(clean_run)],
            )
            self.assertEqual(res_missing_breaker.returncode, 2, res_missing_breaker.stderr)
            self.assertFalse((clean_run / "hard-stop.json").exists())

            # (f) CLI argument errors -> exit 2, no hard-stop.json written
            # AC-ASSERT: EBSH_S02_2 缺動作旗標、互斥旗標、缺 --run-dir、未知旗標或非法 --task-id 皆回傳 exit 2
            invalid_cli_cases: List[List[str]] = [
                ["--run-dir", str(clean_run)],
                [
                    "--from-breaker",
                    str(valid_tripped),
                    "--explicit-reason",
                    "budget_exceeded",
                    "--run-dir",
                    str(clean_run),
                ],
                ["--guard"],
                ["--explicit-reason", "budget_exceeded"],
                ["--guard", "--run-dir", str(clean_run), "--unknown-flag"],
                [
                    "--explicit-reason",
                    "budget_exceeded",
                    "--run-dir",
                    str(clean_run),
                    "--task-id",
                    "../evil",
                ],
                [
                    "--explicit-reason",
                    "budget_exceeded",
                    "--run-dir",
                    str(clean_run),
                    "--task-id",
                    "bad task",
                ],
            ]
            for args in invalid_cli_cases:
                res = _run_bash(HARD_STOP_SH, args)
                self.assertEqual(
                    res.returncode,
                    2,
                    f"Expected exit 2 for CLI args {args}: rc={res.returncode}, stderr={res.stderr}",
                )
                self.assertFalse((clean_run / "hard-stop.json").exists())

            # (g) Same-path / case-variant / hardlink --from-breaker -> exit 2, zero mutation, no temp leftovers
            # AC-ASSERT: EBSH_S02_2 --from-breaker 指向目標 hard-stop.json、大小寫變體或同 inode hardlink 一律回傳 exit 2 且來源 bytes/SHA-256 零變動
            same_path_run = scratch / "same-path-run"
            same_path_run.mkdir(parents=True, exist_ok=True)
            same_path_target = same_path_run / "hard-stop.json"
            same_path_bytes = (
                json.dumps(
                    {
                        "schema": "breaker/1",
                        "state": "open",
                        "should_trip": True,
                        "executed_abort": False,
                        "reasons": ["no_progress_rounds:2>=2"],
                    }
                )
                + "\n"
            ).encode("utf-8")
            same_path_target.write_bytes(same_path_bytes)
            same_path_sha = hashlib.sha256(same_path_bytes).hexdigest()

            hardlink_breaker = scratch / "hardlink-breaker.json"
            os.link(same_path_target, hardlink_breaker)

            for alias_path in (
                same_path_target,
                same_path_run / "HARD-STOP.JSON",
                hardlink_breaker,
            ):
                res_alias = _run_bash(
                    HARD_STOP_SH,
                    ["--from-breaker", str(alias_path), "--run-dir", str(same_path_run)],
                )
                self.assertEqual(
                    res_alias.returncode,
                    2,
                    f"Expected exit 2 for alias {alias_path}: rc={res_alias.returncode}, stderr={res_alias.stderr}",
                )
                self.assertEqual(same_path_target.read_bytes(), same_path_bytes)
                self.assertEqual(_sha256_bytes(same_path_target), same_path_sha)
                self.assertEqual(
                    [p.name for p in same_path_run.iterdir() if p.name.startswith(".hard-stop.tmp.")],
                    [],
                )

            same_path_untripped_run = scratch / "same-path-untripped-run"
            same_path_untripped_run.mkdir(parents=True, exist_ok=True)
            same_path_untripped = same_path_untripped_run / "hard-stop.json"
            same_path_untripped_bytes = (
                json.dumps(
                    {
                        "schema": "breaker/1",
                        "state": "closed",
                        "should_trip": False,
                        "executed_abort": False,
                        "reasons": [],
                    }
                )
                + "\n"
            ).encode("utf-8")
            same_path_untripped.write_bytes(same_path_untripped_bytes)
            same_path_untripped_sha = hashlib.sha256(same_path_untripped_bytes).hexdigest()

            hardlink_untripped = scratch / "hardlink-untripped-breaker.json"
            os.link(same_path_untripped, hardlink_untripped)

            for alias_untripped in (same_path_untripped, hardlink_untripped):
                res_untripped_alias = _run_bash(
                    HARD_STOP_SH,
                    [
                        "--from-breaker",
                        str(alias_untripped),
                        "--run-dir",
                        str(same_path_untripped_run),
                    ],
                )
                self.assertEqual(
                    res_untripped_alias.returncode,
                    2,
                    f"Expected exit 2 for untripped alias {alias_untripped}: rc={res_untripped_alias.returncode}, stderr={res_untripped_alias.stderr}",
                )
                self.assertEqual(same_path_untripped.read_bytes(), same_path_untripped_bytes)
                self.assertEqual(_sha256_bytes(same_path_untripped), same_path_untripped_sha)
                self.assertEqual(
                    [
                        p.name
                        for p in same_path_untripped_run.iterdir()
                        if p.name.startswith(".hard-stop.tmp.")
                    ],
                    [],
                )
        finally:
            _cleanup_scratch_dir(scratch, base, base_existed)


if __name__ == "__main__":
    unittest.main()
