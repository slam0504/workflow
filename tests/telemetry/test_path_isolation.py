#!/usr/bin/env python3
"""Path isolation, anti-symlink dir_fd chain, and zero-leak tests (M3)."""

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
from typing import Any, Dict, List, Tuple

REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPTS_DIR = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts"
STATE_GATE_PY = SCRIPTS_DIR / "l0-state-gate.py"
TELEMETRY_PY = SCRIPTS_DIR / "l0-routing-telemetry.py"
SCRATCH_ROOT = REPO_ROOT / ".scratch"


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


def _sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _write_json(path: Path, payload: Dict[str, Any]) -> Path:
    path.write_text(json.dumps(payload, ensure_ascii=False) + "\n", encoding="utf-8")
    return path


def _load_telemetry_module() -> Any:
    mod_name = "l0_routing_telemetry_path_test"
    sys.modules.pop(mod_name, None)
    spec = importlib.util.spec_from_file_location(mod_name, str(TELEMETRY_PY))
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = mod
    spec.loader.exec_module(mod)
    return mod


class TestTelemetryPathIsolation(unittest.TestCase):
    """Verify strict dir_fd + O_NOFOLLOW path isolation and zero path leakage."""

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

    def _seed_file(self, path: Path) -> str:
        seed = {
            "schema": "routing-telemetry/1",
            "event_type": "outcome",
            "task_id": "seed-path-1",
            "ts": "2026-12-30T12:00:00Z",
            "result": "passed",
        }
        path.write_text(json.dumps(seed, ensure_ascii=False) + "\n", encoding="utf-8")
        return _sha256_file(path)

    def _assert_no_path_leak(
        self, proc: subprocess.CompletedProcess, scratch: Path, label: str
    ) -> None:
        markers = ("/" + "Users/", "/" + "home/", scratch.name)
        for stream_name, text in (("stdout", proc.stdout), ("stderr", proc.stderr)):
            for marker in markers:
                self.assertNotIn(
                    marker,
                    text,
                    f"[{label}] {stream_name} leaked {marker!r}: {text!r}",
                )

    def test_write_commands_reject_tmp_traversal_symlinks_and_outside_root(self) -> None:
        scratch = self._new_scratch_dir("rt-iso-write")
        allowed_real = scratch / "allowed_real"
        allowed_real.mkdir()
        nested_real = allowed_real / "nested"
        nested_real.mkdir()
        outside_real = scratch / "outside_real"
        outside_real.mkdir()

        seed_allowed = allowed_real / "rt.jsonl"
        sha_allowed = self._seed_file(seed_allowed)
        seed_nested = nested_real / "rt.jsonl"
        sha_nested = self._seed_file(seed_nested)
        seed_outside = outside_real / "secret.jsonl"
        sha_outside = self._seed_file(seed_outside)

        # Symlinks at file, parent dir, allowed_root itself, and allowed_root ancestor
        file_symlink = allowed_real / "file-link.jsonl"
        file_symlink.symlink_to(seed_allowed)

        dangling_symlink = allowed_real / "dangling-link.jsonl"
        dangling_symlink.symlink_to(outside_real / "not-created.jsonl")

        parent_dir_symlink = allowed_real / "dir-link"
        parent_dir_symlink.symlink_to(outside_real)

        root_symlink = scratch / "root-link"
        root_symlink.symlink_to(allowed_real)

        ancestor_symlink = scratch / "ancestor-link"
        ancestor_symlink.symlink_to(allowed_real)

        triage_in = _write_json(
            scratch / "triage-in.json",
            {
                "changed_files": 1,
                "cross_module_edges": 0,
                "similar_failure_count": 0,
                "spec_ambiguity": 0.1,
                "coverage_gap": 0.1,
                "risk_tags": [],
            },
        )
        breaker_in = _write_json(
            scratch / "breaker-in.json",
            {"state": "closed", "consecutive_failures": 0, "outcome": "success"},
        )

        tmp_file = "/" + "tmp/rt-iso-escape.jsonl"
        priv_tmp_file = "/" + "private/tmp/rt-iso-escape.jsonl"
        upper_tmp_file = "/" + "TMP/rt-iso-escape.jsonl"

        cases: List[Tuple[str, str, str, str]] = [
            ("tmp_file", str(allowed_real), tmp_file, "forbidden_tmp_path"),
            ("private_tmp_file", str(allowed_real), priv_tmp_file, "forbidden_tmp_path"),
            ("upper_tmp_file", str(allowed_real), upper_tmp_file, "forbidden_tmp_path"),
            ("tmp_root", "/" + "tmp", tmp_file, "forbidden_tmp_path"),
            ("private_tmp_root", "/" + "private/tmp", priv_tmp_file, "forbidden_tmp_path"),
            (
                "dotdot_file",
                str(allowed_real),
                str(allowed_real) + "/../outside_real/secret.jsonl",
                "path_traversal_rejected",
            ),
            (
                "dotdot_root",
                str(allowed_real) + "/../allowed_real",
                str(seed_allowed),
                "path_traversal_rejected",
            ),
            ("file_symlink", str(allowed_real), str(file_symlink), "symlink_not_allowed"),
            (
                "dangling_symlink",
                str(allowed_real),
                str(dangling_symlink),
                "symlink_not_allowed",
            ),
            (
                "parent_dir_symlink",
                str(allowed_real),
                str(parent_dir_symlink) + "/secret.jsonl",
                "symlink_not_allowed",
            ),
            (
                "allowed_root_is_symlink",
                str(root_symlink),
                str(root_symlink) + "/rt.jsonl",
                "symlink_not_allowed",
            ),
            (
                "allowed_root_ancestor_is_symlink",
                str(ancestor_symlink / "nested"),
                str(ancestor_symlink / "nested" / "rt.jsonl"),
                "symlink_not_allowed",
            ),
            (
                "outside_allowed_root",
                str(nested_real),
                str(seed_allowed),
                "path_outside_allowed_root",
            ),
            (
                "equal_to_allowed_root",
                str(allowed_real),
                str(allowed_real),
                "path_outside_allowed_root",
            ),
            (
                "target_is_directory",
                str(allowed_real),
                str(nested_real),
                "not_regular_file",
            ),
            (
                "nonexistent_explicit_root",
                str(scratch / "missing_root"),
                str(scratch / "missing_root" / "new.jsonl"),
                "allowed_root_not_found",
            ),
        ]

        command_templates: List[Tuple[str, List[str]]] = [
            (
                "record-triage",
                ["record-triage", "--input", str(triage_in), "--task-id", "iso-t"],
            ),
            (
                "record-breaker",
                ["record-breaker", "--input", str(breaker_in), "--task-id", "iso-b"],
            ),
            (
                "record-outcome",
                ["record-outcome", "--task-id", "iso-o", "--result", "passed"],
            ),
        ]

        for label, root_val, file_val, expected_reason in cases:
            for cmd_name, base_args in command_templates:
                proc = _run_telemetry(
                    [*base_args, "--allowed-root", root_val, "--file", file_val]
                )
                self.assertEqual(
                    proc.returncode,
                    2,
                    f"[{cmd_name}:{label}] expected exit 2, got {proc.returncode}: {proc.stdout}\n{proc.stderr}",
                )
                self._assert_no_path_leak(proc, scratch, f"{cmd_name}:{label}")
                payload = json.loads(proc.stdout)
                self.assertEqual(payload["command"], cmd_name)
                self.assertIs(payload["ok"], False)
                self.assertEqual(
                    payload["reason"],
                    expected_reason,
                    f"[{cmd_name}:{label}] unexpected reason: {payload}",
                )

        # Verify zero mutation and zero leftover files
        self.assertEqual(_sha256_file(seed_allowed), sha_allowed)
        self.assertEqual(_sha256_file(seed_nested), sha_nested)
        self.assertEqual(_sha256_file(seed_outside), sha_outside)
        self.assertFalse((outside_real / "not-created.jsonl").exists())
        self.assertFalse((scratch / "missing_root").exists())

    def test_read_commands_also_reject_allowed_root_and_ancestor_symlinks(self) -> None:
        scratch = self._new_scratch_dir("rt-iso-read")
        real_root = scratch / "real_root"
        real_sub = real_root / "sub"
        real_sub.mkdir(parents=True)
        real_file = real_sub / "rt.jsonl"
        self._seed_file(real_file)

        root_link = scratch / "root_link"
        root_link.symlink_to(real_root)

        for label, root_val, file_val in (
            ("root_is_symlink", str(root_link), str(root_link / "sub" / "rt.jsonl")),
            (
                "root_ancestor_is_symlink",
                str(root_link / "sub"),
                str(root_link / "sub" / "rt.jsonl"),
            ),
        ):
            val_proc = _run_telemetry(
                ["validate", "--allowed-root", root_val, "--file", file_val]
            )
            self.assertEqual(val_proc.returncode, 2)
            self._assert_no_path_leak(val_proc, scratch, f"validate:{label}")
            self.assertEqual(
                json.loads(val_proc.stdout)["reason"], "symlink_not_allowed"
            )

            sum_proc = _run_telemetry(
                [
                    "summarize",
                    "--json",
                    "--allowed-root",
                    root_val,
                    "--file",
                    file_val,
                ]
            )
            self.assertEqual(sum_proc.returncode, 2)
            self._assert_no_path_leak(sum_proc, scratch, f"summarize:{label}")
            sum_data = json.loads(sum_proc.stdout)
            self.assertEqual(sum_data["state"], "unknown")
            self.assertEqual(sum_data["reason"], "symlink_not_allowed")

    def test_nul_control_chars_and_cli_unknown_flags_never_leak_paths(self) -> None:
        scratch = self._new_scratch_dir("rt-iso-leak")
        mod = _load_telemetry_module()

        ev = {
            "schema": "routing-telemetry/1",
            "event_type": "outcome",
            "task_id": "nul-test",
            "ts": "2026-12-30T12:00:00Z",
            "result": "passed",
        }
        for bad_file in (
            str(scratch / "bad\x00name.jsonl"),
            str(scratch / "bad\nname.jsonl"),
            "C:\\Users\\alice\\rt.jsonl",
        ):
            with self.assertRaises(mod._PathSecurityError):
                mod.append_telemetry_event(ev, bad_file, str(scratch))

        probe = "/" + "Users/example/secret_dir/probe.jsonl"
        for argv in (
            ["record-triage", "--bogus", probe],
            ["record-breaker", "--bogus", probe],
            ["record-outcome", "--bogus", probe],
            ["record-outcome", "--task-id", "ok-1", "--result", "passed", "--file", probe],
        ):
            proc = _run_telemetry(argv)
            self.assertEqual(proc.returncode, 2)
            self.assertNotIn(probe, proc.stdout)
            self.assertNotIn(probe, proc.stderr)
            self.assertNotIn("Users/example", proc.stdout)
            self.assertNotIn("Users/example", proc.stderr)


if __name__ == "__main__":
    unittest.main()
