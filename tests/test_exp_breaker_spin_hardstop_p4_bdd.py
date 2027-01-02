#!/usr/bin/env python3
"""BDD acceptance tests for exp-breaker-spin-hardstop Phase 4 (EBSH_S04_1..S05_2)."""

from __future__ import annotations

import importlib.util
import json
import os
import re
import shutil
import stat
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
PRE_AUDIT_SH = SCRIPTS_DIR / "pre-audit.sh"
CHECK_STALE_SH = SCRIPTS_DIR / "check-stale.sh"
CHECK_ARTIFACTS_SH = SCRIPTS_DIR / "check-artifacts.sh"
HARD_STOP_SH = SCRIPTS_DIR / "hard-stop.sh"
SLICE_SH = SCRIPTS_DIR / "slice-milestone.sh"
INVOKE_AUDITOR_SH = SCRIPTS_DIR / "invoke-auditor.sh"
INVOKE_CODEX_AUDITOR_SH = SCRIPTS_DIR / "invoke-codex-auditor.sh"
BREAKER_PY = SCRIPTS_DIR / "l0-circuit-breaker.py"
METRICS_RUNNER_PY = SCRIPTS_DIR / "metrics" / "runner.py"
THRESHOLDS_JSON = WORKTREE_ROOT / "teamwork-workflow" / "skill" / "config" / "thresholds.json"
REPLAY_CORPUS_JSON = (
    WORKTREE_ROOT / "tests" / "fixtures" / "exp_breaker_spin" / "replay_corpus.json"
)
DOC_SIZE_GATE_SH = WORKTREE_ROOT / "workflow-qa" / "doc-size-gate.sh"
NEUTRALITY_GATE_SH = WORKTREE_ROOT / "workflow-qa" / "check-agent-neutrality.sh"
BREAKER_SUITE_SH = WORKTREE_ROOT / "tests" / "breaker" / "run.sh"
TELEMETRY_SUITE_SH = WORKTREE_ROOT / "tests" / "telemetry" / "run.sh"
METRICS_SUITE_SH = WORKTREE_ROOT / "tests" / "metrics" / "run.sh"

_GIT_ENV_VARS = (
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_COMMON_DIR",
    "GIT_INDEX_FILE",
    "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
    "GIT_CONFIG_PARAMETERS",
    "GIT_CONFIG_COUNT",
)


def _bash_bin() -> str:
    if os.name != "nt" and os.path.exists("/bin/bash"):
        return "/bin/bash"
    return shutil.which("bash") or "/bin/bash"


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


def _isolated_env(overrides: Optional[Dict[str, str]] = None) -> Dict[str, str]:
    env = clean_subprocess_env()
    for key in (
        *_GIT_ENV_VARS,
        "WORKFLOW_LOCALES_DIR",
        "WORKFLOW_DISABLE_MCP_ISOLATION",
        "WORKFLOW_CODEX_TIER_HIGH",
        "WORKFLOW_CODEX_TIER_FAST",
        "WORKFLOW_CODEX_TIER_LITE",
        "WORKFLOW_RAG_HARNESS_ROOT",
        "WORKFLOW_RAG_DB",
        "WORKFLOW_AC_ROOT",
        "WORKFLOW_AC_PYTHON",
        "WORKFLOW_AC_CONFIG_DIR",
        "WORKFLOW_AC_LOCAL_CONFIG",
    ):
        env.pop(key, None)
    if overrides:
        env.update(overrides)
    return env


def _run_cmd(
    cmd: List[str],
    cwd: Path = WORKTREE_ROOT,
    env_overrides: Optional[Dict[str, str]] = None,
) -> subprocess.CompletedProcess:
    return subprocess.run(
        cmd,
        cwd=str(cwd),
        env=_isolated_env(env_overrides),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _run_bash(
    script_path: Path,
    args: List[str],
    cwd: Path = WORKTREE_ROOT,
    env_overrides: Optional[Dict[str, str]] = None,
) -> subprocess.CompletedProcess:
    return _run_cmd(
        [_bash_bin(), str(script_path), *args],
        cwd=cwd,
        env_overrides=env_overrides,
    )


def _run_py(
    script_path: Path,
    args: List[str],
    cwd: Path = WORKTREE_ROOT,
    env_overrides: Optional[Dict[str, str]] = None,
) -> subprocess.CompletedProcess:
    return _run_cmd(
        [sys.executable, str(script_path), *args],
        cwd=cwd,
        env_overrides=env_overrides,
    )


def _git(repo: Path, *args: str) -> str:
    env = _isolated_env(
        {
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_CONFIG_GLOBAL": "/dev/null",
        }
    )
    proc = subprocess.run(
        ["git", "-C", str(repo), *args],
        cwd=str(repo),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )
    if proc.returncode != 0:
        raise AssertionError(
            f"git {' '.join(args)} failed ({proc.returncode}):\n"
            f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc.stdout.strip()


def _write_text(path: Path, content: str) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    return path


def _setup_project_workspace(
    scratch: Path, name: str = "main"
) -> Dict[str, Any]:
    ws = scratch / f"ws-{name}"
    repo = ws / "repo"
    repo.mkdir(parents=True, exist_ok=True)
    _git(repo, "init", "-q")
    _git(repo, "checkout", "-q", "-b", "main")
    _git(repo, "config", "user.name", "Test User")
    _git(repo, "config", "user.email", "test@example.local")
    _git(repo, "config", "commit.gpgsign", "false")

    app_py = repo / "src" / "app.py"
    _write_text(app_py, "v = 1\n")
    _git(repo, "add", "src/app.py")
    _git(repo, "commit", "-q", "-m", "chore: initial commit")
    base_sha = _git(repo, "rev-parse", "HEAD")

    ms = ws / "milestones.md"
    _write_text(
        ms,
        "# Milestones: ebsh-p4\n"
        "Plan-Audit-Status: reviewed\n\n"
        "## 規劃總覽\nEBSH Phase 4 pre-audit run-dir & replay tests\n\n"
        "## 介面契約與共用規範\nShared contract v1\n\n"
        "## 里程碑清單\n\n"
        "### M1: Core\n"
        "- **目標**：Verify M1\n"
        "- **子任務**：\n"
        "  - [ ] Task 1\n"
        "- **允許修改檔案**：`src/app.py`\n"
        "- **禁止修改檔案**：`無`\n"
        "- **自動化驗收指令**：`echo ok`\n"
        "- **對應驗收標準**：AC-1\n\n"
        "## 平行工作軌與風險控管\nNone\n",
    )

    req = ws / "request.md"
    _write_text(
        req,
        "# Request: ebsh-p4\n\n"
        "## 目標\n- Verify pre-audit --run-dir spin hard-stop loop\n\n"
        "## 非目標\n- None\n\n"
        "## 邊界條件與限制\n- Bash 3.2 compatible\n\n"
        "## 可驗證驗收標準\n- [ ] AC-1: ok\n",
    )

    cfg = ws / "roles.conf"
    _write_text(
        cfg,
        "# workflow roles configuration\n"
        "version=1\n"
        f"repo_root={WORKTREE_ROOT}\n"
        "agents=agy,claude,codex\n"
        "role.host=agy\n"
        "role.planner=claude\n"
        "role.auditor=codex\n"
        "skills=teamwork-workflow\n",
    )

    mock_bin = ws / "mock-bin"
    mock_bin.mkdir(parents=True, exist_ok=True)
    call_count_log = ws / "codex_calls.log"
    mock_codex = mock_bin / "codex"
    _write_text(
        mock_codex,
        "#!/usr/bin/env bash\n"
        "set -euo pipefail\n"
        'if [ -n "${MOCK_CODEX_COUNT_LOG:-}" ]; then\n'
        '  printf "called\\n" >> "$MOCK_CODEX_COUNT_LOG"\n'
        "fi\n"
        'out_file=""\n'
        'while [ "$#" -gt 0 ]; do\n'
        '  if [ "$1" = "-o" ] && [ "$#" -ge 2 ]; then\n'
        '    out_file="$2"\n'
        "    shift 2\n"
        "    continue\n"
        "  fi\n"
        "  shift\n"
        "done\n"
        "cat >/dev/null\n"
        'if [ -n "$out_file" ]; then\n'
        '  mkdir -p "$(dirname "$out_file")"\n'
        "  printf '%s\\n' \\\n"
        '    "# Audit Report" "" \\\n'
        '    "1. 審查範圍與依據" "- M1" "" \\\n'
        '    "2. 驗收標準逐項核對" "- AC-1: src/app.py:1" "" \\\n'
        '    "3. 問題清單" "- [阻塞] 無" "" \\\n'
        '    "4. 未驗證項目與原因" "- 無" "" \\\n'
        '    "審計結論：通過" > "$out_file"\n'
        "fi\n",
    )
    mock_codex.chmod(
        mock_codex.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH
    )

    return {
        "ws": ws,
        "repo": repo,
        "app_py": app_py,
        "base_sha": base_sha,
        "milestones": ms,
        "request": req,
        "config": cfg,
        "mock_bin": mock_bin,
        "call_count_log": call_count_log,
    }


def _read_call_count(log_path: Path) -> int:
    if not log_path.exists():
        return 0
    return len(
        [ln for ln in log_path.read_text(encoding="utf-8").splitlines() if ln.strip()]
    )


def _extract_telemetry_section(
    testcase: unittest.TestCase, pack_text: str, label: str
) -> str:
    end_marker = "<<<審查包結束>>>"
    heading = "### 路由遙測"
    testcase.assertIn(end_marker, pack_text, f"[{label}] missing {end_marker!r}")
    testcase.assertIn(heading, pack_text, f"[{label}] missing {heading!r}")
    heading_idx = pack_text.index(heading)
    end_idx = pack_text.index(end_marker)
    testcase.assertLess(heading_idx, end_idx, f"[{label}] telemetry after end marker")
    lines = pack_text[heading_idx:end_idx].splitlines()
    section_lines: List[str] = [lines[0]]
    for line in lines[1:]:
        if re.match(r"^#{2,3}\s+", line):
            break
        section_lines.append(line)
    return "\n".join(section_lines)


def _max_consecutive_failures(events: List[Dict[str, Any]]) -> int:
    best = 0
    cur = 0
    for ev in events:
        if ev.get("outcome") == "failure":
            cur += 1
            if cur > best:
                best = cur
        elif ev.get("outcome") == "success":
            cur = 0
    return best


def _is_oscillation_spin_sample(sample: Dict[str, Any]) -> bool:
    if sample.get("expected_should_trip") is not True:
        return False
    events = sample.get("events")
    if not isinstance(events, list) or len(events) < 3:
        return False
    if _max_consecutive_failures(events) >= 3:
        return False
    sig_indices: Dict[str, List[int]] = {}
    for idx, ev in enumerate(events):
        if ev.get("outcome") == "failure":
            sig = ev.get("error_signature")
            if isinstance(sig, str) and sig.strip():
                sig_indices.setdefault(sig, []).append(idx)
    for indices in sig_indices.values():
        if len(indices) >= 2:
            for a, b in zip(indices, indices[1:]):
                if any(events[k].get("outcome") == "success" for k in range(a + 1, b)):
                    return True
    return False


def _is_no_progress_diff_spin_sample(sample: Dict[str, Any]) -> bool:
    if sample.get("expected_should_trip") is not True:
        return False
    events = sample.get("events")
    if not isinstance(events, list) or len(events) < 2:
        return False
    if _max_consecutive_failures(events) >= 3:
        return False
    prev_fp: Optional[str] = None
    for ev in events:
        fp = ev.get("diff_fingerprint")
        if isinstance(fp, str) and fp.strip():
            if fp == prev_fp:
                return True
            prev_fp = fp
        else:
            prev_fp = None
    return False


class ExpBreakerSpinHardstopP4BddTests(unittest.TestCase):
    """BDD acceptance tests for EBSH_S04 pre-audit --run-dir loop and EBSH_S05 dynamic replay."""

    def _test_id(self) -> str:
        return (
            "test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests"
            f"::{self._testMethodName}"
        )

    def test_EBSH_S04_1_pre_audit_run_dir_heartbeat_history_telemetry_and_hard_stop_loop(
        self,
    ) -> None:
        record_data_source(
            "EBSH_S04_1",
            self._test_id(),
            "fake",
            "isolated .scratch git repos & run-dirs verifying pre-audit.sh --run-dir heartbeat, breaker-history, telemetry, hard-stop.json, and round-3 entry blocking",
        )

        scratch, base, base_existed = _make_scratch_dir("ebsh-s04-1")
        try:
            # --- Sub-scenario A: two consecutive EMPTY diff rounds -> no_progress_rounds -> hard-stop -> round 3 blocked ---
            fx_a = _setup_project_workspace(scratch, "sub-a")
            run_dir_a = scratch / "run-a"
            run_dir_a.mkdir(parents=True, exist_ok=True)
            progress_a = run_dir_a / "progress.md"
            _write_text(
                progress_a,
                "# Progress\n"
                "- **Status**: running\n"
                "- **Updated-At**: 2020-01-01 00:00:00\n",
            )

            stale_before = _run_bash(CHECK_STALE_SH, [str(progress_a)])
            self.assertEqual(
                stale_before.returncode,
                1,
                f"Expected stale progress before round 1: {stale_before.stderr}",
            )

            rp_a = run_dir_a / "review-pack.md"
            r1_a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_a["repo"]),
                    "--milestones",
                    str(fx_a["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_a["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_a),
                    "--output",
                    str(rp_a),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境A第1輪 pre-audit.sh --run-dir 回傳 exit 0、更新心跳並記錄首筆 EMPTY diff 歷史與遙測
            self.assertEqual(
                r1_a.returncode,
                0,
                f"Sub-scenario A round 1 failed ({r1_a.returncode}):\nSTDOUT:\n{r1_a.stdout}\nSTDERR:\n{r1_a.stderr}",
            )
            self.assertNotIn("2020-01-01 00:00:00", progress_a.read_text(encoding="utf-8"))
            stale_after_r1 = _run_bash(CHECK_STALE_SH, [str(progress_a)])
            self.assertEqual(
                stale_after_r1.returncode,
                0,
                f"Expected fresh progress after round 1: {stale_after_r1.stderr}",
            )

            hist_path_a = run_dir_a / "breaker-history.json"
            tel_path_a = run_dir_a / "routing-telemetry.jsonl"
            hs_path_a = run_dir_a / "hard-stop.json"
            self.assertTrue(hist_path_a.is_file(), "breaker-history.json missing after R1")
            hist_r1 = json.loads(hist_path_a.read_text(encoding="utf-8"))
            self.assertEqual(len(hist_r1.get("events", [])), 1)
            self.assertEqual(hist_r1["events"][0].get("diff_fingerprint"), "EMPTY")

            self.assertTrue(tel_path_a.is_file(), "routing-telemetry.jsonl missing after R1")
            tel_lines_r1 = [
                json.loads(ln)
                for ln in tel_path_a.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_r1), 1)
            self.assertEqual(tel_lines_r1[0].get("event_type"), "breaker")
            self.assertIs(tel_lines_r1[0].get("should_trip"), False)
            self.assertIs(tel_lines_r1[0].get("executed_abort"), False)
            self.assertFalse(hs_path_a.exists(), "hard-stop.json must not exist after R1")

            # Round 2 with no effective diff -> triggers no_progress_rounds, still exit 0 & compliant review-pack.md
            r2_a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_a["repo"]),
                    "--milestones",
                    str(fx_a["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_a["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_a),
                    "--output",
                    str(rp_a),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境A第2輪連續無有效 diff 維持 exit 0 產出合規 review-pack.md，同時寫出遙測與 hard-stop.json
            self.assertEqual(
                r2_a.returncode,
                0,
                f"Sub-scenario A round 2 failed ({r2_a.returncode}):\nSTDOUT:\n{r2_a.stdout}\nSTDERR:\n{r2_a.stderr}",
            )
            chk_rp = _run_bash(CHECK_ARTIFACTS_SH, ["review-pack", str(rp_a)])
            self.assertEqual(chk_rp.returncode, 0, chk_rp.stderr)

            hist_r2 = json.loads(hist_path_a.read_text(encoding="utf-8"))
            self.assertEqual(len(hist_r2.get("events", [])), 2)

            tel_lines_r2 = [
                json.loads(ln)
                for ln in tel_path_a.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_r2), 2)
            self.assertEqual(tel_lines_r2[1].get("event_type"), "breaker")
            self.assertIs(tel_lines_r2[1].get("should_trip"), True)
            self.assertIs(tel_lines_r2[1].get("executed_abort"), False)
            self.assertIn(
                "consecutive_failures_threshold_reached",
                tel_lines_r2[1].get("reason_codes", []),
            )

            self.assertTrue(hs_path_a.is_file(), "hard-stop.json must be written on R2 trip")
            hs_a = json.loads(hs_path_a.read_text(encoding="utf-8"))
            self.assertEqual(hs_a.get("schema"), "hard-stop/1")
            self.assertIs(hs_a.get("stopped"), True)
            self.assertIs(hs_a.get("breaker_executed_abort"), False)
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_a.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_a.get('reason_codes')!r}",
            )

            # Round 3 entry blocking across pre-audit.sh, invoke-auditor.sh, and slice-milestone.sh
            rp_a_r3 = run_dir_a / "review-pack-r3.md"
            r3_a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_a["repo"]),
                    "--milestones",
                    str(fx_a["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_a["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_a),
                    "--output",
                    str(rp_a_r3),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 停派生效後第3輪 pre-audit.sh、invoke-auditor.sh 與 slice-milestone.sh 皆回 exit 1 且遙測不增加
            self.assertEqual(
                r3_a.returncode,
                1,
                f"Expected hard-stop block exit 1 on R3 pre-audit, got {r3_a.returncode}:\n{r3_a.stderr}",
            )
            self.assertFalse(rp_a_r3.exists(), "Blocked R3 pre-audit must not write review-pack-r3.md")
            tel_lines_r3 = [
                json.loads(ln)
                for ln in tel_path_a.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_r3), 2)

            mock_env = {
                "PATH": f"{fx_a['mock_bin']}:{os.environ.get('PATH', '/usr/bin:/bin')}",
                "MOCK_CODEX_COUNT_LOG": str(fx_a["call_count_log"]),
            }
            audit_out_a = run_dir_a / "audit.md"
            inv_blocked = _run_bash(
                INVOKE_AUDITOR_SH,
                [
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--workdir",
                    str(fx_a["repo"]),
                    "--request",
                    str(fx_a["request"]),
                    "--milestones",
                    str(fx_a["milestones"]),
                    "--review-pack",
                    str(rp_a),
                    "--output",
                    str(audit_out_a),
                    "--config",
                    str(fx_a["config"]),
                ],
                env_overrides=mock_env,
            )
            self.assertEqual(
                inv_blocked.returncode,
                1,
                f"Expected invoke-auditor.sh blocked exit 1, got {inv_blocked.returncode}:\n{inv_blocked.stderr}",
            )
            self.assertEqual(_read_call_count(fx_a["call_count_log"]), 0)
            self.assertFalse(audit_out_a.exists())

            slice_out_a = run_dir_a / "slice-m1.md"
            slc_blocked = _run_bash(
                SLICE_SH,
                [
                    "--milestones",
                    str(fx_a["milestones"]),
                    "--milestone",
                    "M1",
                    "--output",
                    str(slice_out_a),
                ],
            )
            self.assertEqual(
                slc_blocked.returncode,
                1,
                f"Expected slice-milestone.sh blocked exit 1, got {slc_blocked.returncode}:\n{slc_blocked.stderr}",
            )
            self.assertFalse(slice_out_a.exists())

            # --- Sub-scenario B: different real diffs + noisy identical error signature -> same_error_signature_repeat ---
            fx_b = _setup_project_workspace(scratch, "sub-b")
            run_dir_b = scratch / "run-b"
            run_dir_b.mkdir(parents=True, exist_ok=True)
            rp_b = run_dir_b / "review-pack.md"
            hs_path_b = run_dir_b / "hard-stop.json"
            hist_path_b = run_dir_b / "breaker-history.json"
            tel_path_b = run_dir_b / "routing-telemetry.jsonl"

            _write_text(fx_b["app_py"], "v = 10\n")
            r1_b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_b["repo"]),
                    "--milestones",
                    str(fx_b["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_b["request"]),
                    "--verify-cmd",
                    "printf 'FAIL: ValueError bad token at 2027-01-02T10:00:01Z pid=1111\\n' >&2; exit 1",
                    "--run-dir",
                    str(run_dir_b),
                    "--output",
                    str(rp_b),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境B第1輪驗收失敗回 exit 2 且尚未建立 hard-stop.json
            self.assertEqual(
                r1_b.returncode,
                2,
                f"Sub-scenario B round 1 expected exit 2, got {r1_b.returncode}:\n{r1_b.stderr}",
            )
            self.assertFalse(hs_path_b.exists(), "hard-stop.json must not exist after B round 1")

            _write_text(fx_b["app_py"], "v = 20\n")
            r2_b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_b["repo"]),
                    "--milestones",
                    str(fx_b["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_b["request"]),
                    "--verify-cmd",
                    "printf 'FAIL: ValueError bad token at 2027-01-02T11:59:59Z pid=9999\\n' >&2; exit 1",
                    "--run-dir",
                    str(run_dir_b),
                    "--output",
                    str(rp_b),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境B第2輪不同有效 diff 但去雜訊後相同錯誤簽章觸發 same_error_signature_repeat 並寫出 hard-stop.json，第3輪入口阻斷回 exit 1
            self.assertEqual(
                r2_b.returncode,
                2,
                f"Sub-scenario B round 2 expected exit 2 (verify failure), got {r2_b.returncode}:\n{r2_b.stderr}",
            )
            self.assertTrue(hist_path_b.is_file())
            hist_b = json.loads(hist_path_b.read_text(encoding="utf-8"))
            self.assertEqual(len(hist_b.get("events", [])), 2)
            fp1 = hist_b["events"][0].get("diff_fingerprint")
            fp2 = hist_b["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp1, "EMPTY")
            self.assertNotEqual(fp2, "EMPTY")
            self.assertNotEqual(fp1, fp2, "diff_fingerprint must change when src/app.py changed")

            self.assertTrue(hs_path_b.is_file(), "hard-stop.json must exist after B round 2")
            hs_b = json.loads(hs_path_b.read_text(encoding="utf-8"))
            self.assertEqual(hs_b.get("schema"), "hard-stop/1")
            self.assertIs(hs_b.get("stopped"), True)
            self.assertIs(hs_b.get("breaker_executed_abort"), False)
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("same_error_signature_repeat:")
                    for r in hs_b.get("reason_codes", [])
                ),
                f"Expected same_error_signature_repeat:* in reason_codes, got {hs_b.get('reason_codes')!r}",
            )

            tel_lines_b = [
                json.loads(ln)
                for ln in tel_path_b.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_b), 2)
            self.assertIs(tel_lines_b[1].get("should_trip"), True)
            self.assertIs(tel_lines_b[1].get("executed_abort"), False)

            r3_b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_b["repo"]),
                    "--milestones",
                    str(fx_b["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_b["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_b),
                    "--output",
                    str(run_dir_b / "review-pack-r3.md"),
                ],
            )
            self.assertEqual(
                r3_b.returncode,
                1,
                f"Expected hard-stop entry block exit 1 on B round 3, got {r3_b.returncode}:\n{r3_b.stderr}",
            )

            # --- Sub-scenario C: distinct binary edits & mode changes must not map to EMPTY or trip hard-stop ---
            fx_c = _setup_project_workspace(scratch, "sub-c")
            ms_c_text = fx_c["milestones"].read_text(encoding="utf-8").replace(
                "- **允許修改檔案**：`src/app.py`",
                "- **允許修改檔案**：`src/app.py`, `src/payload.bin`",
            )
            _write_text(fx_c["milestones"], ms_c_text)
            payload_bin_c = fx_c["repo"] / "src" / "payload.bin"
            payload_bin_c.parent.mkdir(parents=True, exist_ok=True)
            payload_bin_c.write_bytes(b"\x00\x89BIN_V0\xff")
            _git(fx_c["repo"], "add", "src/payload.bin")
            _git(fx_c["repo"], "commit", "-q", "-m", "chore: add binary payload")

            run_dir_c = scratch / "run-c"
            run_dir_c.mkdir(parents=True, exist_ok=True)
            rp_c = run_dir_c / "review-pack.md"
            hs_path_c = run_dir_c / "hard-stop.json"
            hist_path_c = run_dir_c / "breaker-history.json"
            tel_path_c = run_dir_c / "routing-telemetry.jsonl"

            payload_bin_c.write_bytes(b"\x00\x89BIN_V1\xfe")
            r1_c = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_c["repo"]),
                    "--milestones",
                    str(fx_c["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_c["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_c),
                    "--output",
                    str(rp_c),
                ],
            )
            self.assertEqual(
                r1_c.returncode,
                0,
                f"Sub-scenario C round 1 expected exit 0, got {r1_c.returncode}:\n{r1_c.stderr}",
            )

            payload_bin_c.write_bytes(b"\x00\x89BIN_V2\xfd")
            r2_c = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_c["repo"]),
                    "--milestones",
                    str(fx_c["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_c["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_c),
                    "--output",
                    str(rp_c),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境C連續兩輪不同 binary 修改皆為非 EMPTY 且互異指紋，不觸發硬停派
            self.assertEqual(
                r2_c.returncode,
                0,
                f"Sub-scenario C round 2 expected exit 0, got {r2_c.returncode}:\n{r2_c.stderr}",
            )
            self.assertFalse(hs_path_c.exists(), "hard-stop.json must not exist after C round 2")
            self.assertTrue(hist_path_c.is_file())
            hist_c = json.loads(hist_path_c.read_text(encoding="utf-8"))
            self.assertEqual(len(hist_c.get("events", [])), 2)
            fp_c1 = hist_c["events"][0].get("diff_fingerprint")
            fp_c2 = hist_c["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_c1, "EMPTY")
            self.assertNotEqual(fp_c2, "EMPTY")
            self.assertNotEqual(fp_c1, fp_c2, "diff_fingerprint must change between distinct binary edits")

            tel_lines_c = [
                json.loads(ln)
                for ln in tel_path_c.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_c), 2)
            self.assertIs(tel_lines_c[0].get("should_trip"), False)
            self.assertIs(tel_lines_c[1].get("should_trip"), False)

            payload_bin_c.chmod(0o755)
            r3_c = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_c["repo"]),
                    "--milestones",
                    str(fx_c["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_c["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_c),
                    "--output",
                    str(rp_c),
                ],
            )
            self.assertEqual(
                r3_c.returncode,
                0,
                f"Sub-scenario C round 3 (mode change) expected exit 0, got {r3_c.returncode}:\n{r3_c.stderr}",
            )
            self.assertFalse(hs_path_c.exists(), "hard-stop.json must not exist after C round 3")
            hist_c3 = json.loads(hist_path_c.read_text(encoding="utf-8"))
            self.assertEqual(len(hist_c3.get("events", [])), 3)
            fp_c3 = hist_c3["events"][2].get("diff_fingerprint")
            self.assertNotEqual(fp_c3, "EMPTY")
            self.assertNotEqual(fp_c3, fp_c2, "diff_fingerprint must change on binary file mode change")
            tel_lines_c3 = [
                json.loads(ln)
                for ln in tel_path_c.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_c3), 3)
            self.assertIs(tel_lines_c3[2].get("should_trip"), False)
            self.assertEqual(
                [p.name for p in run_dir_c.glob(".preaudit-breaker-out*")],
                [],
                "No temporary breaker output file may remain inside run_dir_c",
            )

            # --- Sub-scenario D: gitattributes -diff UTF-8 file distinct edits vs identical round & comment-only control ---
            fx_d = _setup_project_workspace(scratch, "sub-d")
            ms_d_text = fx_d["milestones"].read_text(encoding="utf-8").replace(
                "- **允許修改檔案**：`src/app.py`",
                "- **允許修改檔案**：`src/app.py`, `.gitattributes`, `src/attr_payload.dat`",
            )
            _write_text(fx_d["milestones"], ms_d_text)
            gitattributes_d = fx_d["repo"] / ".gitattributes"
            _write_text(gitattributes_d, "*.dat -diff\n")
            attr_dat_d = fx_d["repo"] / "src" / "attr_payload.dat"
            _write_text(attr_dat_d, "utf8 payload v0\n")
            _git(fx_d["repo"], "add", ".gitattributes", "src/attr_payload.dat")
            _git(fx_d["repo"], "commit", "-q", "-m", "chore: add gitattributes -diff utf8 payload")

            run_dir_d = scratch / "run-d"
            run_dir_d.mkdir(parents=True, exist_ok=True)
            rp_d = run_dir_d / "review-pack.md"
            hs_path_d = run_dir_d / "hard-stop.json"
            hist_path_d = run_dir_d / "breaker-history.json"
            tel_path_d = run_dir_d / "routing-telemetry.jsonl"

            _write_text(attr_dat_d, "utf8 payload v1\n")
            r1_d = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_d["repo"]),
                    "--milestones",
                    str(fx_d["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_d["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_d),
                    "--output",
                    str(rp_d),
                ],
            )
            self.assertEqual(
                r1_d.returncode,
                0,
                f"Sub-scenario D round 1 expected exit 0, got {r1_d.returncode}:\n{r1_d.stderr}",
            )
            self.assertFalse(hs_path_d.exists(), "hard-stop.json must not exist after D round 1")
            hist_d1 = json.loads(hist_path_d.read_text(encoding="utf-8"))
            self.assertEqual(len(hist_d1.get("events", [])), 1)
            fp_d1 = hist_d1["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_d1, "EMPTY")

            _write_text(attr_dat_d, "utf8 payload v2\n")
            r2_d = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_d["repo"]),
                    "--milestones",
                    str(fx_d["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_d["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_d),
                    "--output",
                    str(rp_d),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境D針對 .gitattributes -diff 純 UTF-8 檔案之兩輪不同實質內容產生非 EMPTY 且互異指紋，不誤觸發硬停派
            self.assertEqual(
                r2_d.returncode,
                0,
                f"Sub-scenario D round 2 expected exit 0, got {r2_d.returncode}:\n{r2_d.stderr}",
            )
            self.assertFalse(hs_path_d.exists(), "hard-stop.json must not exist after D round 2")
            hist_d2 = json.loads(hist_path_d.read_text(encoding="utf-8"))
            self.assertEqual(len(hist_d2.get("events", [])), 2)
            fp_d2 = hist_d2["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_d2, "EMPTY")
            self.assertNotEqual(
                fp_d2,
                fp_d1,
                "diff_fingerprint must change between distinct UTF-8 edits under -diff",
            )
            tel_lines_d2 = [
                json.loads(ln)
                for ln in tel_path_d.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_d2), 2)
            self.assertIs(tel_lines_d2[1].get("should_trip"), False)

            r3_d = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_d["repo"]),
                    "--milestones",
                    str(fx_d["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_d["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_d),
                    "--output",
                    str(rp_d),
                ],
            )
            self.assertEqual(
                r3_d.returncode,
                0,
                f"Sub-scenario D round 3 expected exit 0, got {r3_d.returncode}:\n{r3_d.stderr}",
            )
            hist_d3 = json.loads(hist_path_d.read_text(encoding="utf-8"))
            self.assertEqual(len(hist_d3.get("events", [])), 3)
            fp_d3 = hist_d3["events"][2].get("diff_fingerprint")
            self.assertEqual(fp_d3, fp_d2)
            tel_lines_d3 = [
                json.loads(ln)
                for ln in tel_path_d.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_d3), 3)
            self.assertIs(tel_lines_d3[2].get("should_trip"), True)
            self.assertTrue(hs_path_d.is_file(), "hard-stop.json must exist after D round 3")
            hs_d = json.loads(hs_path_d.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_d.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_d.get('reason_codes')!r}",
            )

            fx_e = _setup_project_workspace(scratch, "sub-e")
            run_dir_e = scratch / "run-e"
            run_dir_e.mkdir(parents=True, exist_ok=True)
            rp_e = run_dir_e / "review-pack.md"
            hist_path_e = run_dir_e / "breaker-history.json"
            _write_text(fx_e["app_py"], "v = 1\n# comment only\n")
            r1_e = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_e["repo"]),
                    "--milestones",
                    str(fx_e["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_e["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_e),
                    "--output",
                    str(rp_e),
                ],
            )
            self.assertEqual(
                r1_e.returncode,
                0,
                f"Sub-scenario E comment-only control expected exit 0, got {r1_e.returncode}:\n{r1_e.stderr}",
            )
            hist_e = json.loads(hist_path_e.read_text(encoding="utf-8"))
            self.assertEqual(len(hist_e.get("events", [])), 1)
            self.assertEqual(hist_e["events"][0].get("diff_fingerprint"), "EMPTY")

            # --- Sub-scenario F: identical text diff across different files and different hunk coordinates must not false-trip ---
            fx_f = _setup_project_workspace(scratch, "sub-f")
            _write_text(
                fx_f["milestones"],
                "# Milestones: ebsh-p5-f\n"
                "Plan-Audit-Status: reviewed\n\n"
                "## 規劃總覽\nSub-scenario F\n\n"
                "## 介面契約與共用規範\nShared contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: Core\n"
                "- **目標**：Verify M1\n"
                "- **子任務**：\n"
                "  - [ ] Task 1\n"
                "- **允許修改檔案**：`src/a.py`, `src/b.py`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "## 平行工作軌與風險控管\nNone\n",
            )
            a_py_f = fx_f["repo"] / "src" / "a.py"
            b_py_f = fx_f["repo"] / "src" / "b.py"
            _write_text(a_py_f, "v = 1\nk1 = 1\nk2 = 2\nk3 = 3\nv = 1\n")
            _write_text(b_py_f, "v = 1\n")
            _git(fx_f["repo"], "add", "src/a.py", "src/b.py")
            _git(fx_f["repo"], "commit", "-q", "-m", "chore: init sub-f files")
            init_sha_f = _git(fx_f["repo"], "rev-parse", "HEAD")

            run_dir_f = scratch / "run-f"
            run_dir_f.mkdir(parents=True, exist_ok=True)
            rp_f = run_dir_f / "review-pack.md"
            hs_path_f = run_dir_f / "hard-stop.json"
            hist_path_f = run_dir_f / "breaker-history.json"
            tel_path_f = run_dir_f / "routing-telemetry.jsonl"

            _write_text(a_py_f, "v = 2\nk1 = 1\nk2 = 2\nk3 = 3\nv = 1\n")
            r1_f = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_f["repo"]),
                    "--milestones",
                    str(fx_f["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--base-ref",
                    init_sha_f,
                    "--request",
                    str(fx_f["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_f),
                    "--output",
                    str(rp_f),
                ],
            )
            self.assertEqual(r1_f.returncode, 0, r1_f.stderr)
            self.assertFalse(hs_path_f.exists(), "hard-stop.json must not exist after F round 1")
            hist_f1 = json.loads(hist_path_f.read_text(encoding="utf-8"))
            fp_f1 = hist_f1["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_f1, "EMPTY")

            _write_text(a_py_f, "v = 1\nk1 = 1\nk2 = 2\nk3 = 3\nv = 1\n")
            _write_text(b_py_f, "v = 2\n")
            r2_f = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_f["repo"]),
                    "--milestones",
                    str(fx_f["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--base-ref",
                    init_sha_f,
                    "--request",
                    str(fx_f["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_f),
                    "--output",
                    str(rp_f),
                ],
            )
            self.assertEqual(r2_f.returncode, 0, r2_f.stderr)
            self.assertFalse(hs_path_f.exists(), "hard-stop.json must not exist after F round 2")
            hist_f2 = json.loads(hist_path_f.read_text(encoding="utf-8"))
            fp_f2 = hist_f2["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_f2, "EMPTY")
            self.assertNotEqual(fp_f2, fp_f1)

            _write_text(b_py_f, "v = 1\n")
            _write_text(a_py_f, "v = 1\nk1 = 1\nk2 = 2\nk3 = 3\nv = 2\n")
            r3_f = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_f["repo"]),
                    "--milestones",
                    str(fx_f["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--base-ref",
                    init_sha_f,
                    "--request",
                    str(fx_f["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_f),
                    "--output",
                    str(rp_f),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境F跨檔案及同檔不同基準行之相同文字增刪產生互異指紋且不誤觸硬停派
            self.assertEqual(r3_f.returncode, 0, r3_f.stderr)
            self.assertFalse(hs_path_f.exists(), "hard-stop.json must not exist after F round 3")
            hist_f3 = json.loads(hist_path_f.read_text(encoding="utf-8"))
            fp_f3 = hist_f3["events"][2].get("diff_fingerprint")
            self.assertNotEqual(fp_f3, "EMPTY")
            self.assertNotEqual(fp_f3, fp_f1)
            self.assertNotEqual(fp_f3, fp_f2)
            tel_lines_f = [
                json.loads(ln)
                for ln in tel_path_f.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_f), 3)
            self.assertTrue(all(t.get("should_trip") is False for t in tel_lines_f))

            # --- Sub-scenario G: milestone switch M1 -> M2 in same --run-dir must preserve per-event allowed_files ---
            fx_g = _setup_project_workspace(scratch, "sub-g")
            _write_text(
                fx_g["milestones"],
                "# Milestones: ebsh-p5-g\n"
                "Plan-Audit-Status: reviewed\n\n"
                "## 規劃總覽\nSub-scenario G\n\n"
                "## 介面契約與共用規範\nShared contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: First\n"
                "- **目標**：Verify M1\n"
                "- **子任務**：\n"
                "  - [ ] Task 1\n"
                "- **允許修改檔案**：`src/a.py`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "### M2: Second\n"
                "- **目標**：Verify M2\n"
                "- **子任務**：\n"
                "  - [ ] Task 2\n"
                "- **允許修改檔案**：`src/b.py`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "## 平行工作軌與風險控管\nNone\n",
            )
            a_py_g = fx_g["repo"] / "src" / "a.py"
            b_py_g = fx_g["repo"] / "src" / "b.py"
            _write_text(a_py_g, "a = 1\n")
            _write_text(b_py_g, "b = 1\n")
            _git(fx_g["repo"], "add", "src/a.py", "src/b.py")
            _git(fx_g["repo"], "commit", "-q", "-m", "chore: init sub-g files")
            init_sha_g = _git(fx_g["repo"], "rev-parse", "HEAD")

            run_dir_g = scratch / "run-g"
            run_dir_g.mkdir(parents=True, exist_ok=True)
            rp_g = run_dir_g / "review-pack.md"
            hs_path_g = run_dir_g / "hard-stop.json"
            hist_path_g = run_dir_g / "breaker-history.json"
            tel_path_g = run_dir_g / "routing-telemetry.jsonl"

            _write_text(a_py_g, "a = 2\n")
            _git(fx_g["repo"], "add", "src/a.py")
            _git(fx_g["repo"], "commit", "-q", "-m", "feat: M1 update a.py")
            r1_g = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_g["repo"]),
                    "--milestones",
                    str(fx_g["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--base-ref",
                    init_sha_g,
                    "--request",
                    str(fx_g["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_g),
                    "--output",
                    str(rp_g),
                ],
            )
            self.assertEqual(r1_g.returncode, 0, r1_g.stderr)
            self.assertFalse(hs_path_g.exists(), "hard-stop.json must not exist after G M1")
            hist_g1 = json.loads(hist_path_g.read_text(encoding="utf-8"))
            self.assertEqual(hist_g1["events"][0].get("allowed_files"), ["src/a.py"])
            m1_sha_g = _git(fx_g["repo"], "rev-parse", "HEAD")

            _write_text(b_py_g, "b = 2\n")
            _git(fx_g["repo"], "add", "src/b.py")
            _git(fx_g["repo"], "commit", "-q", "-m", "feat: M2 update b.py")
            r2_g = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_g["repo"]),
                    "--milestones",
                    str(fx_g["milestones"]),
                    "--milestone",
                    "M2",
                    "--round",
                    "1",
                    "--base-ref",
                    m1_sha_g,
                    "--request",
                    str(fx_g["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_g),
                    "--output",
                    str(rp_g),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境G同一 --run-dir 跨里程碑切換 allowed_files 保存每筆事件當輪範圍且不追溯誤停
            self.assertEqual(r2_g.returncode, 0, r2_g.stderr)
            self.assertFalse(hs_path_g.exists(), "hard-stop.json must not exist after G M2")
            hist_g2 = json.loads(hist_path_g.read_text(encoding="utf-8"))
            self.assertEqual(hist_g2["events"][0].get("allowed_files"), ["src/a.py"])
            self.assertEqual(hist_g2["events"][1].get("allowed_files"), ["src/b.py"])
            tel_lines_g2 = [
                json.loads(ln)
                for ln in tel_path_g.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_g2), 2)
            self.assertIs(tel_lines_g2[1].get("should_trip"), False)

            # --- Sub-scenario H: deleting/editing adjacent baseline comments must keep identical diff_fingerprint and trip no_progress_rounds ---
            fx_h = _setup_project_workspace(scratch, "sub-h")
            _write_text(
                fx_h["app_py"],
                "# header comment\nv = 1\n# trailing comment\n",
            )
            _git(fx_h["repo"], "add", "src/app.py")
            _git(fx_h["repo"], "commit", "-q", "-m", "chore: init sub-h comments")

            run_dir_h = scratch / "run-h"
            run_dir_h.mkdir(parents=True, exist_ok=True)
            rp_h = run_dir_h / "review-pack.md"
            hs_path_h = run_dir_h / "hard-stop.json"
            hist_path_h = run_dir_h / "breaker-history.json"
            tel_path_h = run_dir_h / "routing-telemetry.jsonl"

            _write_text(
                fx_h["app_py"],
                "# header comment\nv = 2\n# trailing comment\n",
            )
            r1_h = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_h["repo"]),
                    "--milestones",
                    str(fx_h["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_h["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_h),
                    "--output",
                    str(rp_h),
                ],
            )
            self.assertEqual(r1_h.returncode, 0, r1_h.stderr)
            self.assertFalse(hs_path_h.exists(), "hard-stop.json must not exist after H round 1")
            hist_h1 = json.loads(hist_path_h.read_text(encoding="utf-8"))
            fp_h1 = hist_h1["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_h1, "EMPTY")

            _write_text(fx_h["app_py"], "v = 2\n")
            r2_h = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_h["repo"]),
                    "--milestones",
                    str(fx_h["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_h["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_h),
                    "--output",
                    str(rp_h),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境H刪改鄰接基準註解之無進展重送產生相同指紋並觸發 no_progress_rounds 硬停派
            self.assertEqual(r2_h.returncode, 0, r2_h.stderr)
            hist_h2 = json.loads(hist_path_h.read_text(encoding="utf-8"))
            fp_h2 = hist_h2["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_h2, fp_h1)
            self.assertTrue(hs_path_h.is_file(), "hard-stop.json must exist after H round 2")
            hs_h = json.loads(hs_path_h.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_h.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_h.get('reason_codes')!r}",
            )
            tel_lines_h2 = [
                json.loads(ln)
                for ln in tel_path_h.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_h2), 2)
            self.assertIs(tel_lines_h2[1].get("should_trip"), True)

            # --- Sub-scenario I: legacy breaker-history.json event missing per-event allowed_files must be backfilled from top-level allowed_files ---
            fx_i = _setup_project_workspace(scratch, "sub-i")
            _write_text(
                fx_i["milestones"],
                "# Milestones: ebsh-p5-i\n"
                "Plan-Audit-Status: reviewed\n\n"
                "## 規劃總覽\nSub-scenario I\n\n"
                "## 介面契約與共用規範\nShared contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: First\n"
                "- **目標**：Verify M1\n"
                "- **子任務**：\n"
                "  - [ ] Task 1\n"
                "- **允許修改檔案**：`src/a.py`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "### M2: Second\n"
                "- **目標**：Verify M2\n"
                "- **子任務**：\n"
                "  - [ ] Task 2\n"
                "- **允許修改檔案**：`src/b.py`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "## 平行工作軌與風險控管\nNone\n",
            )
            a_py_i = fx_i["repo"] / "src" / "a.py"
            b_py_i = fx_i["repo"] / "src" / "b.py"
            _write_text(a_py_i, "a = 1\n")
            _write_text(b_py_i, "b = 1\n")
            _git(fx_i["repo"], "add", "src/a.py", "src/b.py")
            _git(fx_i["repo"], "commit", "-q", "-m", "chore: init sub-i files")

            run_dir_i = scratch / "run-i"
            run_dir_i.mkdir(parents=True, exist_ok=True)
            rp_i = run_dir_i / "review-pack.md"
            hs_path_i = run_dir_i / "hard-stop.json"
            hist_path_i = run_dir_i / "breaker-history.json"
            tel_path_i = run_dir_i / "routing-telemetry.jsonl"
            _write_text(
                hist_path_i,
                json.dumps(
                    {
                        "sequence_id": "M1",
                        "allowed_files": ["src/a.py"],
                        "events": [
                            {
                                "outcome": "success",
                                "changed_files": ["src/a.py"],
                                "diff_fingerprint": "diff:legacy01",
                            }
                        ],
                    },
                    ensure_ascii=False,
                    indent=2,
                )
                + "\n",
            )

            _write_text(b_py_i, "b = 2\n")
            r1_i = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_i["repo"]),
                    "--milestones",
                    str(fx_i["milestones"]),
                    "--milestone",
                    "M2",
                    "--round",
                    "1",
                    "--request",
                    str(fx_i["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_i),
                    "--output",
                    str(rp_i),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境I既有舊歷史事件缺少事件級 allowed_files 時正確回填舊頂層範圍且 M2 不追溯誤停
            self.assertEqual(r1_i.returncode, 0, r1_i.stderr)
            self.assertFalse(hs_path_i.exists(), "hard-stop.json must not exist after I M2")
            hist_i = json.loads(hist_path_i.read_text(encoding="utf-8"))
            self.assertEqual(len(hist_i.get("events", [])), 2)
            self.assertEqual(hist_i["events"][0].get("allowed_files"), ["src/a.py"])
            self.assertEqual(hist_i["events"][1].get("allowed_files"), ["src/b.py"])
            tel_lines_i = [
                json.loads(ln)
                for ln in tel_path_i.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_i), 1)
            self.assertIs(tel_lines_i[0].get("should_trip"), False)

            # --- Sub-scenario J: pure insertion followed by deleting adjacent trailing comment must keep identical diff_fingerprint and trip no_progress_rounds ---
            fx_j = _setup_project_workspace(scratch, "sub-j")
            _write_text(
                fx_j["app_py"],
                "x = 1\n# trailing comment\n",
            )
            _git(fx_j["repo"], "add", "src/app.py")
            _git(fx_j["repo"], "commit", "-q", "-m", "chore: init sub-j trailing comment")

            run_dir_j = scratch / "run-j"
            run_dir_j.mkdir(parents=True, exist_ok=True)
            rp_j = run_dir_j / "review-pack.md"
            hs_path_j = run_dir_j / "hard-stop.json"
            hist_path_j = run_dir_j / "breaker-history.json"
            tel_path_j = run_dir_j / "routing-telemetry.jsonl"

            _write_text(
                fx_j["app_py"],
                "x = 1\nv = 2\n# trailing comment\n",
            )
            r1_j = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_j["repo"]),
                    "--milestones",
                    str(fx_j["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_j["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_j),
                    "--output",
                    str(rp_j),
                ],
            )
            self.assertEqual(r1_j.returncode, 0, r1_j.stderr)
            self.assertFalse(hs_path_j.exists(), "hard-stop.json must not exist after J round 1")
            hist_j1 = json.loads(hist_path_j.read_text(encoding="utf-8"))
            fp_j1 = hist_j1["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_j1, "EMPTY")

            _write_text(fx_j["app_py"], "x = 1\nv = 2\n")
            r2_j = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_j["repo"]),
                    "--milestones",
                    str(fx_j["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_j["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_j),
                    "--output",
                    str(rp_j),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境J純新增程式碼並於次輪刪除鄰接註解時指紋完全相等且觸發 no_progress_rounds 硬停派
            self.assertEqual(r2_j.returncode, 0, r2_j.stderr)
            hist_j2 = json.loads(hist_path_j.read_text(encoding="utf-8"))
            fp_j2 = hist_j2["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_j2, fp_j1)
            self.assertTrue(hs_path_j.is_file(), "hard-stop.json must exist after J round 2")
            hs_j = json.loads(hs_path_j.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_j.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_j.get('reason_codes')!r}",
            )
            tel_lines_j2 = [
                json.loads(ln)
                for ln in tel_path_j.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_j2), 2)
            self.assertIs(tel_lines_j2[1].get("should_trip"), True)

            # --- Sub-scenario K: editing # / // lines inside a multi-line string must NOT become EMPTY or false-trip ---
            fx_k = _setup_project_workspace(scratch, "sub-k")
            _write_text(
                fx_k["app_py"],
                'PROMPT = """\n# Mode: initial\n// Submode: v0\n"""\n',
            )
            _git(fx_k["repo"], "add", "src/app.py")
            _git(fx_k["repo"], "commit", "-q", "-m", "chore: init sub-k multiline prompt")

            run_dir_k = scratch / "run-k"
            run_dir_k.mkdir(parents=True, exist_ok=True)
            rp_k = run_dir_k / "review-pack.md"
            hs_path_k = run_dir_k / "hard-stop.json"
            hist_path_k = run_dir_k / "breaker-history.json"
            tel_path_k = run_dir_k / "routing-telemetry.jsonl"

            _write_text(
                fx_k["app_py"],
                'PROMPT = """\n# Mode: review\n// Submode: v1\n"""\n',
            )
            r1_k = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_k["repo"]),
                    "--milestones",
                    str(fx_k["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_k["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_k),
                    "--output",
                    str(rp_k),
                ],
            )
            self.assertEqual(r1_k.returncode, 0, r1_k.stderr)
            self.assertFalse(hs_path_k.exists(), "hard-stop.json must not exist after K round 1")
            hist_k1 = json.loads(hist_path_k.read_text(encoding="utf-8"))
            fp_k1 = hist_k1["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_k1, "EMPTY")

            _write_text(
                fx_k["app_py"],
                'PROMPT = """\n# Mode: approve\n// Submode: v2\n"""\n',
            )
            r2_k = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_k["repo"]),
                    "--milestones",
                    str(fx_k["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_k["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_k),
                    "--output",
                    str(rp_k),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境K多行字串內以#或//開頭之有效內容修改產出互異指紋且不誤判EMPTY或誤停
            self.assertEqual(r2_k.returncode, 0, r2_k.stderr)
            self.assertFalse(hs_path_k.exists(), "hard-stop.json must not exist after K round 2")
            hist_k2 = json.loads(hist_path_k.read_text(encoding="utf-8"))
            fp_k2 = hist_k2["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_k2, "EMPTY")
            self.assertNotEqual(fp_k2, fp_k1)
            tel_lines_k2 = [
                json.loads(ln)
                for ln in tel_path_k.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_k2), 2)
            self.assertIs(tel_lines_k2[1].get("should_trip"), False)

            # Shell lexical edge cases: single-quoted backslash x='\' + non-comment foo#1 / ${v#a}
            fx_k_sh = _setup_project_workspace(scratch, "sub-k-sh")
            _write_text(
                fx_k_sh["milestones"],
                "# Milestones: ebsh-p6-k-sh\n"
                "Plan-Audit-Status: reviewed\n\n"
                "## 規劃總覽\nSub-scenario K shell lexical\n\n"
                "## 介面契約與共用規範\nShared contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: Core\n"
                "- **目標**：Verify M1\n"
                "- **子任務**：\n"
                "  - [ ] Task 1\n"
                "- **允許修改檔案**：`src/app.py`, `src/run.sh`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "## 平行工作軌與風險控管\nNone\n",
            )
            run_sh_k = fx_k_sh["repo"] / "src" / "run.sh"
            _write_text(run_sh_k, "x='\\'\n# c0\necho foo#0 ${v#a}\n")
            _git(fx_k_sh["repo"], "add", "src/run.sh")
            _git(fx_k_sh["repo"], "commit", "-q", "-m", "chore: init sub-k-sh run.sh")

            run_dir_k_sh_same = scratch / "run-k-sh-same"
            run_dir_k_sh_same.mkdir(parents=True, exist_ok=True)
            rp_k_sh_same = run_dir_k_sh_same / "review-pack.md"
            hist_path_k_sh_same = run_dir_k_sh_same / "breaker-history.json"

            _write_text(run_sh_k, "x='\\'\n# c1\necho foo#1 ${v#a}\n")
            r1_ks = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_k_sh["repo"]),
                    "--milestones",
                    str(fx_k_sh["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_k_sh["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_k_sh_same),
                    "--output",
                    str(rp_k_sh_same),
                ],
            )
            self.assertEqual(r1_ks.returncode, 0, r1_ks.stderr)
            fp_ks1 = json.loads(hist_path_k_sh_same.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_ks1, "EMPTY")

            _write_text(run_sh_k, "x='\\'\n# c2\necho foo#1 ${v#a}\n")
            r2_ks = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_k_sh["repo"]),
                    "--milestones",
                    str(fx_k_sh["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_k_sh["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_k_sh_same),
                    "--output",
                    str(rp_k_sh_same),
                ],
            )
            self.assertEqual(r2_ks.returncode, 0, r2_ks.stderr)
            fp_ks2 = json.loads(hist_path_k_sh_same.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_ks2, fp_ks1)

            run_dir_k_sh_diff = scratch / "run-k-sh-diff"
            run_dir_k_sh_diff.mkdir(parents=True, exist_ok=True)
            rp_k_sh_diff = run_dir_k_sh_diff / "review-pack.md"
            hs_path_k_sh_diff = run_dir_k_sh_diff / "hard-stop.json"
            hist_path_k_sh_diff = run_dir_k_sh_diff / "breaker-history.json"
            tel_path_k_sh_diff = run_dir_k_sh_diff / "routing-telemetry.jsonl"

            _write_text(run_sh_k, "x='\\'\n# c1\necho foo#1 ${v#a}\n")
            r1_kd = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_k_sh["repo"]),
                    "--milestones",
                    str(fx_k_sh["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_k_sh["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_k_sh_diff),
                    "--output",
                    str(rp_k_sh_diff),
                ],
            )
            self.assertEqual(r1_kd.returncode, 0, r1_kd.stderr)
            self.assertFalse(hs_path_k_sh_diff.exists())
            fp_kd1 = json.loads(hist_path_k_sh_diff.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertEqual(fp_kd1, fp_ks1)

            _write_text(run_sh_k, "x='\\'\n# c2\necho foo#2 ${v#a}\n")
            r2_kd = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_k_sh["repo"]),
                    "--milestones",
                    str(fx_k_sh["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_k_sh["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_k_sh_diff),
                    "--output",
                    str(rp_k_sh_diff),
                ],
            )
            self.assertEqual(r2_kd.returncode, 0, r2_kd.stderr)
            self.assertFalse(hs_path_k_sh_diff.exists())
            fp_kd2 = json.loads(hist_path_k_sh_diff.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_kd2, "EMPTY")
            self.assertNotEqual(fp_kd2, fp_kd1)
            tel_lines_kd2 = [
                json.loads(ln)
                for ln in tel_path_k_sh_diff.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_kd2), 2)
            self.assertIs(tel_lines_kd2[1].get("should_trip"), False)

            # --- Sub-scenario L: untracked text file comment-only edits must trip hard-stop, substantive edits must proceed ---
            fx_l = _setup_project_workspace(scratch, "sub-l")
            _write_text(
                fx_l["milestones"],
                "# Milestones: ebsh-p6-l\n"
                "Plan-Audit-Status: reviewed\n\n"
                "## 規劃總覽\nSub-scenario L\n\n"
                "## 介面契約與共用規範\nShared contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: Core\n"
                "- **目標**：Verify M1\n"
                "- **子任務**：\n"
                "  - [ ] Task 1\n"
                "- **允許修改檔案**：`src/app.py`, `src/new.py`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "## 平行工作軌與風險控管\nNone\n",
            )
            new_py_l = fx_l["repo"] / "src" / "new.py"

            run_dir_l_code = scratch / "run-l-code"
            run_dir_l_code.mkdir(parents=True, exist_ok=True)
            rp_l_code = run_dir_l_code / "review-pack.md"
            hs_path_l_code = run_dir_l_code / "hard-stop.json"
            hist_path_l_code = run_dir_l_code / "breaker-history.json"

            _write_text(new_py_l, "x = 1\n")
            r1_lc = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_l["repo"]),
                    "--milestones",
                    str(fx_l["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_l["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_l_code),
                    "--output",
                    str(rp_l_code),
                ],
            )
            self.assertEqual(r1_lc.returncode, 0, r1_lc.stderr)
            self.assertFalse(hs_path_l_code.exists())

            _write_text(new_py_l, "x = 2\n")
            r2_lc = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_l["repo"]),
                    "--milestones",
                    str(fx_l["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_l["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_l_code),
                    "--output",
                    str(rp_l_code),
                ],
            )
            self.assertEqual(r2_lc.returncode, 0, r2_lc.stderr)
            self.assertFalse(hs_path_l_code.exists())
            hist_lc = json.loads(hist_path_l_code.read_text(encoding="utf-8"))
            fp_lc1 = hist_lc["events"][0].get("diff_fingerprint")
            fp_lc2 = hist_lc["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_lc1, "EMPTY")
            self.assertNotEqual(fp_lc2, "EMPTY")
            self.assertNotEqual(fp_lc2, fp_lc1)

            new_py_l.unlink()
            run_dir_l_spin = scratch / "run-l-spin"
            run_dir_l_spin.mkdir(parents=True, exist_ok=True)
            rp_l_spin = run_dir_l_spin / "review-pack.md"
            hs_path_l_spin = run_dir_l_spin / "hard-stop.json"
            hist_path_l_spin = run_dir_l_spin / "breaker-history.json"
            tel_path_l_spin = run_dir_l_spin / "routing-telemetry.jsonl"

            _write_text(new_py_l, "# comment 1\n")
            r1_ls = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_l["repo"]),
                    "--milestones",
                    str(fx_l["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_l["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_l_spin),
                    "--output",
                    str(rp_l_spin),
                ],
            )
            self.assertEqual(r1_ls.returncode, 0, r1_ls.stderr)
            self.assertFalse(hs_path_l_spin.exists())
            hist_ls1 = json.loads(hist_path_l_spin.read_text(encoding="utf-8"))
            self.assertEqual(hist_ls1["events"][0].get("diff_fingerprint"), "EMPTY")

            _write_text(new_py_l, "# comment 2\n")
            r2_ls = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_l["repo"]),
                    "--milestones",
                    str(fx_l["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_l["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_l_spin),
                    "--output",
                    str(rp_l_spin),
                ],
            )
            self.assertEqual(r2_ls.returncode, 0, r2_ls.stderr)
            hist_ls2 = json.loads(hist_path_l_spin.read_text(encoding="utf-8"))
            self.assertEqual(hist_ls2["events"][1].get("diff_fingerprint"), "EMPTY")
            tel_lines_ls2 = [
                json.loads(ln)
                for ln in tel_path_l_spin.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_ls2), 2)
            self.assertIs(tel_lines_ls2[1].get("should_trip"), True)
            self.assertTrue(hs_path_l_spin.is_file(), "hard-stop.json must exist after L spin round 2")
            hs_ls = json.loads(hs_path_l_spin.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_ls.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_ls.get('reason_codes')!r}",
            )

            _write_text(new_py_l, "# comment 3\n")
            r3_ls = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_l["repo"]),
                    "--milestones",
                    str(fx_l["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_l["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_l_spin),
                    "--output",
                    str(rp_l_spin),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境L未追蹤文字檔連續純註解修改收斂EMPTY觸發停派而實質程式碼修改正常放行
            self.assertEqual(
                r3_ls.returncode,
                1,
                f"Sub-scenario L spin round 3 expected entry guard exit 1, got {r3_ls.returncode}:\n{r3_ls.stderr}",
            )

            # --- Sub-scenario M: review-p6-r1 four lexical blockers end-to-end regression ---
            fx_m = _setup_project_workspace(scratch, "sub-m")
            _write_text(
                fx_m["milestones"],
                "# Milestones: ebsh-p6-m\n"
                "Plan-Audit-Status: reviewed\n\n"
                "## 規劃總覽\nSub-scenario M lexical blockers\n\n"
                "## 介面契約與共用規範\nShared contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: Core\n"
                "- **目標**：Verify M1\n"
                "- **子任務**：\n"
                "  - [ ] Task 1\n"
                "- **允許修改檔案**：`src/app.py`, `src/run.sh`, `src/untracked.sh`, `src/cfg.yaml`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "## 平行工作軌與風險控管\nNone\n",
            )
            run_sh_m = fx_m["repo"] / "src" / "run.sh"
            untracked_sh_m = fx_m["repo"] / "src" / "untracked.sh"
            cfg_yaml_m = fx_m["repo"] / "src" / "cfg.yaml"

            # M1 (Blocker 1a): unquoted shell escape before # preserves substantive difference
            _write_text(run_sh_m, "printf '%s\\n' a\\ #zero\n")
            _git(fx_m["repo"], "add", "src/run.sh")
            _git(fx_m["repo"], "commit", "-q", "-m", "chore: init sub-m1 escaped space")

            run_dir_m1 = scratch / "run-m1"
            run_dir_m1.mkdir(parents=True, exist_ok=True)
            rp_m1 = run_dir_m1 / "review-pack.md"
            hs_path_m1 = run_dir_m1 / "hard-stop.json"
            hist_path_m1 = run_dir_m1 / "breaker-history.json"
            tel_path_m1 = run_dir_m1 / "routing-telemetry.jsonl"

            _write_text(run_sh_m, "printf '%s\\n' a\\ #one\n")
            r1_m1 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m1),
                    "--output",
                    str(rp_m1),
                ],
            )
            self.assertEqual(r1_m1.returncode, 0, r1_m1.stderr)
            self.assertFalse(hs_path_m1.exists(), "hard-stop.json must not exist after M1 round 1")
            fp_m1_1 = json.loads(hist_path_m1.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_m1_1, "EMPTY")

            _write_text(run_sh_m, "printf '%s\\n' a\\ #two\n")
            r2_m1 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m1),
                    "--output",
                    str(rp_m1),
                ],
            )
            self.assertEqual(r2_m1.returncode, 0, r2_m1.stderr)
            self.assertFalse(hs_path_m1.exists(), "hard-stop.json must not exist after M1 round 2")
            fp_m1_2 = json.loads(hist_path_m1.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_m1_2, "EMPTY")
            self.assertNotEqual(fp_m1_2, fp_m1_1)
            tel_lines_m1 = [
                json.loads(ln)
                for ln in tel_path_m1.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_m1), 2)
            self.assertIs(tel_lines_m1[1].get("should_trip"), False)

            _git(fx_m["repo"], "checkout", "--", "src/run.sh")

            # M2 (Blocker 1b): untracked shell file with escaped quote + comment-only edits converges & trips
            run_dir_m2 = scratch / "run-m2"
            run_dir_m2.mkdir(parents=True, exist_ok=True)
            rp_m2 = run_dir_m2 / "review-pack.md"
            hs_path_m2 = run_dir_m2 / "hard-stop.json"
            hist_path_m2 = run_dir_m2 / "breaker-history.json"
            tel_path_m2 = run_dir_m2 / "routing-telemetry.jsonl"

            _write_text(untracked_sh_m, 'echo \\"\n# comment 1\n')
            r1_m2 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m2),
                    "--output",
                    str(rp_m2),
                ],
            )
            self.assertEqual(r1_m2.returncode, 0, r1_m2.stderr)
            self.assertFalse(hs_path_m2.exists(), "hard-stop.json must not exist after M2 round 1")
            fp_m2_1 = json.loads(hist_path_m2.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_m2_1, "EMPTY")

            _write_text(untracked_sh_m, 'echo \\"\n# comment 2\n')
            r2_m2 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m2),
                    "--output",
                    str(rp_m2),
                ],
            )
            self.assertEqual(r2_m2.returncode, 0, r2_m2.stderr)
            fp_m2_2 = json.loads(hist_path_m2.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_m2_2, fp_m2_1)
            tel_lines_m2 = [
                json.loads(ln)
                for ln in tel_path_m2.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_m2), 2)
            self.assertIs(tel_lines_m2[1].get("should_trip"), True)
            self.assertTrue(hs_path_m2.is_file(), "hard-stop.json must exist after M2 round 2")
            hs_m2 = json.loads(hs_path_m2.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_m2.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_m2.get('reason_codes')!r}",
            )

            _write_text(untracked_sh_m, 'echo \\"\n# comment 3\n')
            r3_m2 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m2),
                    "--output",
                    str(rp_m2),
                ],
            )
            self.assertEqual(
                r3_m2.returncode,
                1,
                f"Sub-scenario M2 round 3 expected entry guard exit 1, got {r3_m2.returncode}:\n{r3_m2.stderr}",
            )
            untracked_sh_m.unlink()

            # M3 (Blocker 2): multiline ${...} parameter expansion preserves #one / #two
            _write_text(run_sh_m, "unset v\nprintf '%s' ${v:-\n#zero}\n")
            _git(fx_m["repo"], "add", "src/run.sh")
            _git(fx_m["repo"], "commit", "-q", "-m", "chore: init sub-m3 multiline param")

            run_dir_m3 = scratch / "run-m3"
            run_dir_m3.mkdir(parents=True, exist_ok=True)
            rp_m3 = run_dir_m3 / "review-pack.md"
            hs_path_m3 = run_dir_m3 / "hard-stop.json"
            hist_path_m3 = run_dir_m3 / "breaker-history.json"
            tel_path_m3 = run_dir_m3 / "routing-telemetry.jsonl"

            _write_text(run_sh_m, "unset v\nprintf '%s' ${v:-\n#one}\n")
            r1_m3 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m3),
                    "--output",
                    str(rp_m3),
                ],
            )
            self.assertEqual(r1_m3.returncode, 0, r1_m3.stderr)
            self.assertFalse(hs_path_m3.exists(), "hard-stop.json must not exist after M3 round 1")
            fp_m3_1 = json.loads(hist_path_m3.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_m3_1, "EMPTY")

            _write_text(run_sh_m, "unset v\nprintf '%s' ${v:-\n#two}\n")
            r2_m3 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m3),
                    "--output",
                    str(rp_m3),
                ],
            )
            self.assertEqual(r2_m3.returncode, 0, r2_m3.stderr)
            self.assertFalse(hs_path_m3.exists(), "hard-stop.json must not exist after M3 round 2")
            fp_m3_2 = json.loads(hist_path_m3.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_m3_2, "EMPTY")
            self.assertNotEqual(fp_m3_2, fp_m3_1)
            tel_lines_m3 = [
                json.loads(ln)
                for ln in tel_path_m3.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_m3), 2)
            self.assertIs(tel_lines_m3[1].get("should_trip"), False)

            # M4 (Blocker 3): heredoc delimiter followed by semicolon protects body lines
            _write_text(run_sh_m, "cat \x3c\x3cEOF; :\n#zero\nEOF\n")
            _git(fx_m["repo"], "add", "src/run.sh")
            _git(fx_m["repo"], "commit", "-q", "-m", "chore: init sub-m4 heredoc semicolon")

            run_dir_m4 = scratch / "run-m4"
            run_dir_m4.mkdir(parents=True, exist_ok=True)
            rp_m4 = run_dir_m4 / "review-pack.md"
            hs_path_m4 = run_dir_m4 / "hard-stop.json"
            hist_path_m4 = run_dir_m4 / "breaker-history.json"
            tel_path_m4 = run_dir_m4 / "routing-telemetry.jsonl"

            _write_text(run_sh_m, "cat \x3c\x3cEOF; :\n#one\nEOF\n")
            r1_m4 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m4),
                    "--output",
                    str(rp_m4),
                ],
            )
            self.assertEqual(r1_m4.returncode, 0, r1_m4.stderr)
            self.assertFalse(hs_path_m4.exists(), "hard-stop.json must not exist after M4 round 1")
            fp_m4_1 = json.loads(hist_path_m4.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_m4_1, "EMPTY")

            _write_text(run_sh_m, "cat \x3c\x3cEOF; :\n#two\nEOF\n")
            r2_m4 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m4),
                    "--output",
                    str(rp_m4),
                ],
            )
            self.assertEqual(r2_m4.returncode, 0, r2_m4.stderr)
            self.assertFalse(hs_path_m4.exists(), "hard-stop.json must not exist after M4 round 2")
            fp_m4_2 = json.loads(hist_path_m4.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_m4_2, "EMPTY")
            self.assertNotEqual(fp_m4_2, fp_m4_1)
            tel_lines_m4 = [
                json.loads(ln)
                for ln in tel_path_m4.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_m4), 2)
            self.assertIs(tel_lines_m4[1].get("should_trip"), False)

            _git(fx_m["repo"], "checkout", "--", "src/run.sh")

            # M5 (Blocker 4): YAML block scalar preserves body vs outside-block comments converge & trip
            _write_text(cfg_yaml_m, "prompt: |\n  #zero\n")
            _git(fx_m["repo"], "add", "src/cfg.yaml")
            _git(fx_m["repo"], "commit", "-q", "-m", "chore: init sub-m5 yaml block")

            run_dir_m5 = scratch / "run-m5"
            run_dir_m5.mkdir(parents=True, exist_ok=True)
            rp_m5 = run_dir_m5 / "review-pack.md"
            hs_path_m5 = run_dir_m5 / "hard-stop.json"
            hist_path_m5 = run_dir_m5 / "breaker-history.json"
            tel_path_m5 = run_dir_m5 / "routing-telemetry.jsonl"

            _write_text(cfg_yaml_m, "prompt: |\n  #one\n")
            r1_m5 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m5),
                    "--output",
                    str(rp_m5),
                ],
            )
            self.assertEqual(r1_m5.returncode, 0, r1_m5.stderr)
            self.assertFalse(hs_path_m5.exists(), "hard-stop.json must not exist after M5 round 1")
            fp_m5_1 = json.loads(hist_path_m5.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_m5_1, "EMPTY")

            _write_text(cfg_yaml_m, "prompt: |\n  #two\n")
            r2_m5 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m5),
                    "--output",
                    str(rp_m5),
                ],
            )
            self.assertEqual(r2_m5.returncode, 0, r2_m5.stderr)
            self.assertFalse(hs_path_m5.exists(), "hard-stop.json must not exist after M5 round 2")
            fp_m5_2 = json.loads(hist_path_m5.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_m5_2, "EMPTY")
            self.assertNotEqual(fp_m5_2, fp_m5_1)
            tel_lines_m5 = [
                json.loads(ln)
                for ln in tel_path_m5.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_m5), 2)
            self.assertIs(tel_lines_m5[1].get("should_trip"), False)

            _git(fx_m["repo"], "add", "src/cfg.yaml")
            _git(fx_m["repo"], "commit", "-q", "-m", "chore: commit yaml #two baseline")

            run_dir_m5_spin = scratch / "run-m5-spin"
            run_dir_m5_spin.mkdir(parents=True, exist_ok=True)
            rp_m5_spin = run_dir_m5_spin / "review-pack.md"
            hs_path_m5_spin = run_dir_m5_spin / "hard-stop.json"
            hist_path_m5_spin = run_dir_m5_spin / "breaker-history.json"
            tel_path_m5_spin = run_dir_m5_spin / "routing-telemetry.jsonl"

            _write_text(cfg_yaml_m, "prompt: | # c1\n  #two\n")
            r1_m5s = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m5_spin),
                    "--output",
                    str(rp_m5_spin),
                ],
            )
            self.assertEqual(r1_m5s.returncode, 0, r1_m5s.stderr)
            self.assertFalse(hs_path_m5_spin.exists(), "hard-stop.json must not exist after M5 spin round 1")
            fp_m5s_1 = json.loads(hist_path_m5_spin.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertEqual(fp_m5s_1, "EMPTY")

            _write_text(cfg_yaml_m, "prompt: | # c2\n  #two\n")
            r2_m5s = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m5_spin),
                    "--output",
                    str(rp_m5_spin),
                ],
            )
            self.assertEqual(r2_m5s.returncode, 0, r2_m5s.stderr)
            fp_m5s_2 = json.loads(hist_path_m5_spin.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_m5s_2, "EMPTY")
            tel_lines_m5s = [
                json.loads(ln)
                for ln in tel_path_m5_spin.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_m5s), 2)
            self.assertIs(tel_lines_m5s[1].get("should_trip"), True)
            self.assertTrue(hs_path_m5_spin.is_file(), "hard-stop.json must exist after M5 spin round 2")
            hs_m5s = json.loads(hs_path_m5_spin.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_m5s.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_m5s.get('reason_codes')!r}",
            )

            _write_text(cfg_yaml_m, "prompt: | # c3\n  #two\n")
            r3_m5s = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_m["repo"]),
                    "--milestones",
                    str(fx_m["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_m["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_m5_spin),
                    "--output",
                    str(rp_m5_spin),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境M涵蓋shell跳脫、跨行參數展開、heredoc分號與YAML區塊字串之指紋區分及純註解停派回歸
            self.assertEqual(
                r3_m5s.returncode,
                1,
                f"Sub-scenario M5 spin round 3 expected entry guard exit 1, got {r3_m5s.returncode}:\n{r3_m5s.stderr}",
            )

            # --- Sub-scenario N: review-p6-r2 two lexical blockers end-to-end regression ---
            fx_n = _setup_project_workspace(scratch, "sub-n")
            _write_text(
                fx_n["milestones"],
                "# Milestones: ebsh-p6-n\n"
                "Plan-Audit-Status: reviewed\n\n"
                "## 規劃總覽\nSub-scenario N R2 lexical blockers\n\n"
                "## 介面契約與共用規範\nShared contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: Core\n"
                "- **目標**：Verify M1\n"
                "- **子任務**：\n"
                "  - [ ] Task 1\n"
                "- **允許修改檔案**：`src/app.py`, `src/run.sh`, `src/cfg.yaml`, `src/new_cfg.yaml`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "## 平行工作軌與風險控管\nNone\n",
            )
            run_sh_n = fx_n["repo"] / "src" / "run.sh"
            cfg_yaml_n = fx_n["repo"] / "src" / "cfg.yaml"
            new_cfg_yaml_n = fx_n["repo"] / "src" / "new_cfg.yaml"

            # N1a (R2 Blocker 1): backtick command substitution with inner single quotes preserves #one / #two
            _write_text(run_sh_n, "x=`printf 'a #zero'`\nprintf '%s' \"$x\"\n")
            _git(fx_n["repo"], "add", "src/run.sh")
            _git(fx_n["repo"], "commit", "-q", "-m", "chore: init sub-n1a backtick squote")

            run_dir_n1a = scratch / "run-n1a"
            run_dir_n1a.mkdir(parents=True, exist_ok=True)
            rp_n1a = run_dir_n1a / "review-pack.md"
            hs_path_n1a = run_dir_n1a / "hard-stop.json"
            hist_path_n1a = run_dir_n1a / "breaker-history.json"
            tel_path_n1a = run_dir_n1a / "routing-telemetry.jsonl"

            _write_text(run_sh_n, "x=`printf 'a #one'`\nprintf '%s' \"$x\"\n")
            r1_n1a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n1a),
                    "--output",
                    str(rp_n1a),
                ],
            )
            self.assertEqual(r1_n1a.returncode, 0, r1_n1a.stderr)
            self.assertFalse(hs_path_n1a.exists(), "hard-stop.json must not exist after N1a round 1")
            fp_n1a_1 = json.loads(hist_path_n1a.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_n1a_1, "EMPTY")

            _write_text(run_sh_n, "x=`printf 'a #two'`\nprintf '%s' \"$x\"\n")
            r2_n1a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n1a),
                    "--output",
                    str(rp_n1a),
                ],
            )
            self.assertEqual(r2_n1a.returncode, 0, r2_n1a.stderr)
            self.assertFalse(hs_path_n1a.exists(), "hard-stop.json must not exist after N1a round 2")
            fp_n1a_2 = json.loads(hist_path_n1a.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_n1a_2, "EMPTY")
            self.assertNotEqual(fp_n1a_2, fp_n1a_1)
            tel_lines_n1a = [
                json.loads(ln)
                for ln in tel_path_n1a.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_n1a), 2)
            self.assertIs(tel_lines_n1a[1].get("should_trip"), False)

            # N1b (R2 Blocker 1): backtick inside double quotes with escaped double quotes preserves #one / #two
            _write_text(run_sh_n, 'x="`printf \\"a #zero\\"`"\n')
            _git(fx_n["repo"], "add", "src/run.sh")
            _git(fx_n["repo"], "commit", "-q", "-m", "chore: init sub-n1b dquote backtick")

            run_dir_n1b = scratch / "run-n1b"
            run_dir_n1b.mkdir(parents=True, exist_ok=True)
            rp_n1b = run_dir_n1b / "review-pack.md"
            hs_path_n1b = run_dir_n1b / "hard-stop.json"
            hist_path_n1b = run_dir_n1b / "breaker-history.json"
            tel_path_n1b = run_dir_n1b / "routing-telemetry.jsonl"

            _write_text(run_sh_n, 'x="`printf \\"a #one\\"`"\n')
            r1_n1b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n1b),
                    "--output",
                    str(rp_n1b),
                ],
            )
            self.assertEqual(r1_n1b.returncode, 0, r1_n1b.stderr)
            self.assertFalse(hs_path_n1b.exists(), "hard-stop.json must not exist after N1b round 1")
            fp_n1b_1 = json.loads(hist_path_n1b.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_n1b_1, "EMPTY")

            _write_text(run_sh_n, 'x="`printf \\"a #two\\"`"\n')
            r2_n1b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n1b),
                    "--output",
                    str(rp_n1b),
                ],
            )
            self.assertEqual(r2_n1b.returncode, 0, r2_n1b.stderr)
            self.assertFalse(hs_path_n1b.exists(), "hard-stop.json must not exist after N1b round 2")
            fp_n1b_2 = json.loads(hist_path_n1b.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_n1b_2, "EMPTY")
            self.assertNotEqual(fp_n1b_2, fp_n1b_1)
            tel_lines_n1b = [
                json.loads(ln)
                for ln in tel_path_n1b.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_n1b), 2)
            self.assertIs(tel_lines_n1b[1].get("should_trip"), False)

            # N1c (R2 Blocker 1): comment-only edits inside backtick command substitution converge EMPTY & trip
            _write_text(run_sh_n, "x=`echo ok # c0`\n")
            _git(fx_n["repo"], "add", "src/run.sh")
            _git(fx_n["repo"], "commit", "-q", "-m", "chore: init sub-n1c backtick comment spin")

            run_dir_n1c = scratch / "run-n1c"
            run_dir_n1c.mkdir(parents=True, exist_ok=True)
            rp_n1c = run_dir_n1c / "review-pack.md"
            hs_path_n1c = run_dir_n1c / "hard-stop.json"
            hist_path_n1c = run_dir_n1c / "breaker-history.json"
            tel_path_n1c = run_dir_n1c / "routing-telemetry.jsonl"

            _write_text(run_sh_n, "x=`echo ok # c1`\n")
            r1_n1c = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n1c),
                    "--output",
                    str(rp_n1c),
                ],
            )
            self.assertEqual(r1_n1c.returncode, 0, r1_n1c.stderr)
            self.assertFalse(hs_path_n1c.exists(), "hard-stop.json must not exist after N1c round 1")
            fp_n1c_1 = json.loads(hist_path_n1c.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertEqual(fp_n1c_1, "EMPTY")

            _write_text(run_sh_n, "x=`echo ok # c2`\n")
            r2_n1c = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n1c),
                    "--output",
                    str(rp_n1c),
                ],
            )
            self.assertEqual(r2_n1c.returncode, 0, r2_n1c.stderr)
            fp_n1c_2 = json.loads(hist_path_n1c.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_n1c_2, "EMPTY")
            tel_lines_n1c = [
                json.loads(ln)
                for ln in tel_path_n1c.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_n1c), 2)
            self.assertIs(tel_lines_n1c[1].get("should_trip"), True)
            self.assertTrue(hs_path_n1c.is_file(), "hard-stop.json must exist after N1c round 2")
            hs_n1c = json.loads(hs_path_n1c.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_n1c.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_n1c.get('reason_codes')!r}",
            )

            _write_text(run_sh_n, "x=`echo ok # c3`\n")
            r3_n1c = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n1c),
                    "--output",
                    str(rp_n1c),
                ],
            )
            self.assertEqual(
                r3_n1c.returncode,
                1,
                f"Sub-scenario N1c round 3 expected entry guard exit 1, got {r3_n1c.returncode}:\n{r3_n1c.stderr}",
            )
            _git(fx_n["repo"], "checkout", "--", "src/run.sh")

            # N2a (R2 Blocker 2): tracked YAML plain scalar apostrophe + comment-only edits converge EMPTY & trip
            _write_text(cfg_yaml_n, "title: don't panic\n# comment zero\n")
            _git(fx_n["repo"], "add", "src/cfg.yaml")
            _git(fx_n["repo"], "commit", "-q", "-m", "chore: init sub-n2a yaml plain apostrophe")

            run_dir_n2a = scratch / "run-n2a"
            run_dir_n2a.mkdir(parents=True, exist_ok=True)
            rp_n2a = run_dir_n2a / "review-pack.md"
            hs_path_n2a = run_dir_n2a / "hard-stop.json"
            hist_path_n2a = run_dir_n2a / "breaker-history.json"
            tel_path_n2a = run_dir_n2a / "routing-telemetry.jsonl"

            _write_text(cfg_yaml_n, "title: don't panic\n# comment one\n")
            r1_n2a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n2a),
                    "--output",
                    str(rp_n2a),
                ],
            )
            self.assertEqual(r1_n2a.returncode, 0, r1_n2a.stderr)
            self.assertFalse(hs_path_n2a.exists(), "hard-stop.json must not exist after N2a round 1")
            fp_n2a_1 = json.loads(hist_path_n2a.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertEqual(fp_n2a_1, "EMPTY")

            _write_text(cfg_yaml_n, "title: don't panic\n# comment two\n")
            r2_n2a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n2a),
                    "--output",
                    str(rp_n2a),
                ],
            )
            self.assertEqual(r2_n2a.returncode, 0, r2_n2a.stderr)
            fp_n2a_2 = json.loads(hist_path_n2a.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_n2a_2, "EMPTY")
            tel_lines_n2a = [
                json.loads(ln)
                for ln in tel_path_n2a.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_n2a), 2)
            self.assertIs(tel_lines_n2a[1].get("should_trip"), True)
            self.assertTrue(hs_path_n2a.is_file(), "hard-stop.json must exist after N2a round 2")
            hs_n2a = json.loads(hs_path_n2a.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_n2a.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_n2a.get('reason_codes')!r}",
            )

            _write_text(cfg_yaml_n, "title: don't panic\n# comment three\n")
            r3_n2a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n2a),
                    "--output",
                    str(rp_n2a),
                ],
            )
            self.assertEqual(
                r3_n2a.returncode,
                1,
                f"Sub-scenario N2a round 3 expected entry guard exit 1, got {r3_n2a.returncode}:\n{r3_n2a.stderr}",
            )
            _git(fx_n["repo"], "checkout", "--", "src/cfg.yaml")

            # N2b (R2 Blocker 2): untracked YAML plain scalar apostrophe + comment-only edits converge U_TEXT & trip
            run_dir_n2b = scratch / "run-n2b"
            run_dir_n2b.mkdir(parents=True, exist_ok=True)
            rp_n2b = run_dir_n2b / "review-pack.md"
            hs_path_n2b = run_dir_n2b / "hard-stop.json"
            hist_path_n2b = run_dir_n2b / "breaker-history.json"
            tel_path_n2b = run_dir_n2b / "routing-telemetry.jsonl"

            _write_text(new_cfg_yaml_n, "title: don't panic\n# comment one\n")
            r1_n2b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n2b),
                    "--output",
                    str(rp_n2b),
                ],
            )
            self.assertEqual(r1_n2b.returncode, 0, r1_n2b.stderr)
            self.assertFalse(hs_path_n2b.exists(), "hard-stop.json must not exist after N2b round 1")
            fp_n2b_1 = json.loads(hist_path_n2b.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_n2b_1, "EMPTY")

            _write_text(new_cfg_yaml_n, "title: don't panic\n# comment two\n")
            r2_n2b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n2b),
                    "--output",
                    str(rp_n2b),
                ],
            )
            self.assertEqual(r2_n2b.returncode, 0, r2_n2b.stderr)
            fp_n2b_2 = json.loads(hist_path_n2b.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_n2b_2, fp_n2b_1)
            tel_lines_n2b = [
                json.loads(ln)
                for ln in tel_path_n2b.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_n2b), 2)
            self.assertIs(tel_lines_n2b[1].get("should_trip"), True)
            self.assertTrue(hs_path_n2b.is_file(), "hard-stop.json must exist after N2b round 2")
            hs_n2b = json.loads(hs_path_n2b.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_n2b.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_n2b.get('reason_codes')!r}",
            )

            _write_text(new_cfg_yaml_n, "title: don't panic\n# comment three\n")
            r3_n2b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n2b),
                    "--output",
                    str(rp_n2b),
                ],
            )
            self.assertEqual(
                r3_n2b.returncode,
                1,
                f"Sub-scenario N2b round 3 expected entry guard exit 1, got {r3_n2b.returncode}:\n{r3_n2b.stderr}",
            )
            new_cfg_yaml_n.unlink()

            # N2c (R2 Blocker 2): YAML flow sequence with plain apostrophe + node-start single-quoted string preserves #one / #two
            _write_text(cfg_yaml_n, "items: [don't, 'a #zero'] # c0\n")
            _git(fx_n["repo"], "add", "src/cfg.yaml")
            _git(fx_n["repo"], "commit", "-q", "-m", "chore: init sub-n2c yaml flow seq quoted")

            run_dir_n2c = scratch / "run-n2c"
            run_dir_n2c.mkdir(parents=True, exist_ok=True)
            rp_n2c = run_dir_n2c / "review-pack.md"
            hs_path_n2c = run_dir_n2c / "hard-stop.json"
            hist_path_n2c = run_dir_n2c / "breaker-history.json"
            tel_path_n2c = run_dir_n2c / "routing-telemetry.jsonl"

            _write_text(cfg_yaml_n, "items: [don't, 'a #one'] # c1\n")
            r1_n2c = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n2c),
                    "--output",
                    str(rp_n2c),
                ],
            )
            self.assertEqual(r1_n2c.returncode, 0, r1_n2c.stderr)
            self.assertFalse(hs_path_n2c.exists(), "hard-stop.json must not exist after N2c round 1")
            fp_n2c_1 = json.loads(hist_path_n2c.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_n2c_1, "EMPTY")

            _write_text(cfg_yaml_n, "items: [don't, 'a #two'] # c2\n")
            r2_n2c = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_n["repo"]),
                    "--milestones",
                    str(fx_n["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_n["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_n2c),
                    "--output",
                    str(rp_n2c),
                ],
            )
            self.assertEqual(r2_n2c.returncode, 0, r2_n2c.stderr)
            self.assertFalse(hs_path_n2c.exists(), "hard-stop.json must not exist after N2c round 2")
            fp_n2c_2 = json.loads(hist_path_n2c.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_n2c_2, "EMPTY")
            self.assertNotEqual(fp_n2c_2, fp_n2c_1)
            tel_lines_n2c = [
                json.loads(ln)
                for ln in tel_path_n2c.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_n2c), 2)
            # AC-ASSERT: EBSH_S04_1 子情境N涵蓋反引號內單雙引號保留／純註解停派與YAML plain scalar撇號純註解停派／flow引號字串放行回歸
            self.assertIs(tel_lines_n2c[1].get("should_trip"), False)

            # --- Sub-scenario O: review-p6-r3 two lexical blockers end-to-end regression ---
            fx_o = _setup_project_workspace(scratch, "sub-o")
            _write_text(
                fx_o["milestones"],
                "# Milestones: ebsh-p6-o\n"
                "Plan-Audit-Status: reviewed\n\n"
                "## 規劃總覽\nSub-scenario O R3 lexical blockers\n\n"
                "## 介面契約與共用規範\nShared contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: Core\n"
                "- **目標**：Verify M1\n"
                "- **子任務**：\n"
                "  - [ ] Task 1\n"
                "- **允許修改檔案**：`src/app.py`, `src/cfg.yaml`, `src/new_cfg.yaml`, `src/main.rs`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "## 平行工作軌與風險控管\nNone\n",
            )
            cfg_yaml_o = fx_o["repo"] / "src" / "cfg.yaml"
            new_cfg_yaml_o = fx_o["repo"] / "src" / "new_cfg.yaml"
            main_rs_o = fx_o["repo"] / "src" / "main.rs"

            # O1a (R3 Blocker 1): tracked 3-line YAML plain scalar with comment-only edits converges EMPTY & trips
            _write_text(cfg_yaml_o, "title: hello\n  world\n  'foo\n# comment zero\n")
            _git(fx_o["repo"], "add", "src/cfg.yaml")
            _git(fx_o["repo"], "commit", "-q", "-m", "chore: init sub-o1a 3-line yaml plain scalar")

            run_dir_o1a = scratch / "run-o1a"
            run_dir_o1a.mkdir(parents=True, exist_ok=True)
            rp_o1a = run_dir_o1a / "review-pack.md"
            hs_path_o1a = run_dir_o1a / "hard-stop.json"
            hist_path_o1a = run_dir_o1a / "breaker-history.json"
            tel_path_o1a = run_dir_o1a / "routing-telemetry.jsonl"

            _write_text(cfg_yaml_o, "title: hello\n  world\n  'foo\n# comment one\n")
            r1_o1a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_o["repo"]),
                    "--milestones",
                    str(fx_o["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_o["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_o1a),
                    "--output",
                    str(rp_o1a),
                ],
            )
            self.assertEqual(r1_o1a.returncode, 0, r1_o1a.stderr)
            self.assertFalse(hs_path_o1a.exists(), "hard-stop.json must not exist after O1a round 1")
            fp_o1a_1 = json.loads(hist_path_o1a.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertEqual(fp_o1a_1, "EMPTY")

            _write_text(cfg_yaml_o, "title: hello\n  world\n  'foo\n# comment two\n")
            r2_o1a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_o["repo"]),
                    "--milestones",
                    str(fx_o["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_o["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_o1a),
                    "--output",
                    str(rp_o1a),
                ],
            )
            self.assertEqual(r2_o1a.returncode, 0, r2_o1a.stderr)
            fp_o1a_2 = json.loads(hist_path_o1a.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_o1a_2, "EMPTY")
            tel_lines_o1a = [
                json.loads(ln)
                for ln in tel_path_o1a.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_o1a), 2)
            self.assertIs(tel_lines_o1a[1].get("should_trip"), True)
            self.assertTrue(hs_path_o1a.is_file(), "hard-stop.json must exist after O1a round 2")
            hs_o1a = json.loads(hs_path_o1a.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_o1a.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_o1a.get('reason_codes')!r}",
            )

            _write_text(cfg_yaml_o, "title: hello\n  world\n  'foo\n# comment three\n")
            r3_o1a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_o["repo"]),
                    "--milestones",
                    str(fx_o["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_o["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_o1a),
                    "--output",
                    str(rp_o1a),
                ],
            )
            self.assertEqual(
                r3_o1a.returncode,
                1,
                f"Sub-scenario O1a round 3 expected entry guard exit 1, got {r3_o1a.returncode}:\n{r3_o1a.stderr}",
            )
            _git(fx_o["repo"], "checkout", "--", "src/cfg.yaml")

            # O1b (R3 Blocker 1): untracked 3-line YAML plain scalar with comment-only edits converges U_TEXT & trips
            run_dir_o1b = scratch / "run-o1b"
            run_dir_o1b.mkdir(parents=True, exist_ok=True)
            rp_o1b = run_dir_o1b / "review-pack.md"
            hs_path_o1b = run_dir_o1b / "hard-stop.json"
            hist_path_o1b = run_dir_o1b / "breaker-history.json"
            tel_path_o1b = run_dir_o1b / "routing-telemetry.jsonl"

            _write_text(new_cfg_yaml_o, "title: hello\n  world\n  'foo\n# comment one\n")
            r1_o1b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_o["repo"]),
                    "--milestones",
                    str(fx_o["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_o["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_o1b),
                    "--output",
                    str(rp_o1b),
                ],
            )
            self.assertEqual(r1_o1b.returncode, 0, r1_o1b.stderr)
            self.assertFalse(hs_path_o1b.exists(), "hard-stop.json must not exist after O1b round 1")
            fp_o1b_1 = json.loads(hist_path_o1b.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_o1b_1, "EMPTY")

            _write_text(new_cfg_yaml_o, "title: hello\n  world\n  'foo\n# comment two\n")
            r2_o1b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_o["repo"]),
                    "--milestones",
                    str(fx_o["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_o["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_o1b),
                    "--output",
                    str(rp_o1b),
                ],
            )
            self.assertEqual(r2_o1b.returncode, 0, r2_o1b.stderr)
            fp_o1b_2 = json.loads(hist_path_o1b.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_o1b_2, fp_o1b_1)
            tel_lines_o1b = [
                json.loads(ln)
                for ln in tel_path_o1b.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_o1b), 2)
            self.assertIs(tel_lines_o1b[1].get("should_trip"), True)
            self.assertTrue(hs_path_o1b.is_file(), "hard-stop.json must exist after O1b round 2")
            hs_o1b = json.loads(hs_path_o1b.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_o1b.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_o1b.get('reason_codes')!r}",
            )

            _write_text(new_cfg_yaml_o, "title: hello\n  world\n  'foo\n# comment three\n")
            r3_o1b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_o["repo"]),
                    "--milestones",
                    str(fx_o["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_o["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_o1b),
                    "--output",
                    str(rp_o1b),
                ],
            )
            self.assertEqual(
                r3_o1b.returncode,
                1,
                f"Sub-scenario O1b round 3 expected entry guard exit 1, got {r3_o1b.returncode}:\n{r3_o1b.stderr}",
            )
            new_cfg_yaml_o.unlink()

            # O2a (R3 Blocker 2): Rust regular multiline double-quoted string inner // edits produce distinct fingerprints & pass
            _write_text(main_rs_o, 'fn main() {\n    let x = "hello\n//zero\nworld";\n}\n')
            _git(fx_o["repo"], "add", "src/main.rs")
            _git(fx_o["repo"], "commit", "-q", "-m", "chore: init sub-o2a rust multiline string")

            run_dir_o2a = scratch / "run-o2a"
            run_dir_o2a.mkdir(parents=True, exist_ok=True)
            rp_o2a = run_dir_o2a / "review-pack.md"
            hs_path_o2a = run_dir_o2a / "hard-stop.json"
            hist_path_o2a = run_dir_o2a / "breaker-history.json"
            tel_path_o2a = run_dir_o2a / "routing-telemetry.jsonl"

            _write_text(main_rs_o, 'fn main() {\n    let x = "hello\n//one\nworld";\n}\n')
            r1_o2a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_o["repo"]),
                    "--milestones",
                    str(fx_o["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_o["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_o2a),
                    "--output",
                    str(rp_o2a),
                ],
            )
            self.assertEqual(r1_o2a.returncode, 0, r1_o2a.stderr)
            self.assertFalse(hs_path_o2a.exists(), "hard-stop.json must not exist after O2a round 1")
            fp_o2a_1 = json.loads(hist_path_o2a.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_o2a_1, "EMPTY")

            _write_text(main_rs_o, 'fn main() {\n    let x = "hello\n//two\nworld";\n}\n')
            r2_o2a = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_o["repo"]),
                    "--milestones",
                    str(fx_o["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_o["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_o2a),
                    "--output",
                    str(rp_o2a),
                ],
            )
            self.assertEqual(r2_o2a.returncode, 0, r2_o2a.stderr)
            self.assertFalse(hs_path_o2a.exists(), "hard-stop.json must not exist after O2a round 2")
            fp_o2a_2 = json.loads(hist_path_o2a.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_o2a_2, "EMPTY")
            self.assertNotEqual(fp_o2a_2, fp_o2a_1)
            tel_lines_o2a = [
                json.loads(ln)
                for ln in tel_path_o2a.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_o2a), 2)
            self.assertIs(tel_lines_o2a[1].get("should_trip"), False)

            # O2b (R3 Blocker 2): Rust real // and nested /* ... */ comments outside multiline string converge EMPTY & trip
            _write_text(
                main_rs_o,
                'fn main() {\n    let x = "hello\n//two\nworld";\n    // c0\n    /* outer /* inner */ "// b0" */\n}\n',
            )
            _git(fx_o["repo"], "add", "src/main.rs")
            _git(fx_o["repo"], "commit", "-q", "-m", "chore: init sub-o2b rust nested comments")

            run_dir_o2b = scratch / "run-o2b"
            run_dir_o2b.mkdir(parents=True, exist_ok=True)
            rp_o2b = run_dir_o2b / "review-pack.md"
            hs_path_o2b = run_dir_o2b / "hard-stop.json"
            hist_path_o2b = run_dir_o2b / "breaker-history.json"
            tel_path_o2b = run_dir_o2b / "routing-telemetry.jsonl"

            _write_text(
                main_rs_o,
                'fn main() {\n    let x = "hello\n//two\nworld";\n    // c1\n    /* outer /* inner */ "// b1" */\n}\n',
            )
            r1_o2b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_o["repo"]),
                    "--milestones",
                    str(fx_o["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_o["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_o2b),
                    "--output",
                    str(rp_o2b),
                ],
            )
            self.assertEqual(r1_o2b.returncode, 0, r1_o2b.stderr)
            self.assertFalse(hs_path_o2b.exists(), "hard-stop.json must not exist after O2b round 1")
            fp_o2b_1 = json.loads(hist_path_o2b.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertEqual(fp_o2b_1, "EMPTY")

            _write_text(
                main_rs_o,
                'fn main() {\n    let x = "hello\n//two\nworld";\n    // c2\n    /* outer /* inner */ "// b2" */\n}\n',
            )
            r2_o2b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_o["repo"]),
                    "--milestones",
                    str(fx_o["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_o["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_o2b),
                    "--output",
                    str(rp_o2b),
                ],
            )
            self.assertEqual(r2_o2b.returncode, 0, r2_o2b.stderr)
            fp_o2b_2 = json.loads(hist_path_o2b.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_o2b_2, "EMPTY")
            tel_lines_o2b = [
                json.loads(ln)
                for ln in tel_path_o2b.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_o2b), 2)
            self.assertIs(tel_lines_o2b[1].get("should_trip"), True)
            self.assertTrue(hs_path_o2b.is_file(), "hard-stop.json must exist after O2b round 2")
            hs_o2b = json.loads(hs_path_o2b.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_o2b.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_o2b.get('reason_codes')!r}",
            )

            _write_text(
                main_rs_o,
                'fn main() {\n    let x = "hello\n//two\nworld";\n    // c3\n    /* outer /* inner */ "// b3" */\n}\n',
            )
            r3_o2b = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_o["repo"]),
                    "--milestones",
                    str(fx_o["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_o["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_o2b),
                    "--output",
                    str(rp_o2b),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境O涵蓋三行以上YAML plain scalar追蹤／未追蹤純註解停派與Rust跨行字串保留／巢狀區塊註解停派回歸
            self.assertEqual(
                r3_o2b.returncode,
                1,
                f"Sub-scenario O2b round 3 expected entry guard exit 1, got {r3_o2b.returncode}:\n{r3_o2b.stderr}",
            )

            # --- Sub-scenario P: review-p6-r4 JS control-flow/block regex vs object-div comment end-to-end regression ---
            fx_p = _setup_project_workspace(scratch, "sub-p")
            _write_text(
                fx_p["milestones"],
                "# Milestones: ebsh-p6-p\n"
                "Plan-Audit-Status: reviewed\n\n"
                "## 規劃總覽\nSub-scenario P R4 JS regex lexical regression\n\n"
                "## 介面契約與共用規範\nShared contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: Core\n"
                "- **目標**：Verify M1\n"
                "- **子任務**：\n"
                "  - [ ] Task 1\n"
                "- **允許修改檔案**：`src/app.py`, `src/app.js`, `src/new_app.js`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "## 平行工作軌與風險控管\nNone\n",
            )
            app_js_p = fx_p["repo"] / "src" / "app.js"
            new_app_js_p = fx_p["repo"] / "src" / "new_app.js"

            # P1: tracked JS control-flow & block regex literal edits produce distinct fingerprints & pass
            _write_text(
                app_js_p,
                'if (true) /[//zero]/.test("x");\n{ let a = 1; } /[//zero]/.test("y");\n',
            )
            _git(fx_p["repo"], "add", "src/app.js")
            _git(fx_p["repo"], "commit", "-q", "-m", "chore: init sub-p1 tracked js regex")

            run_dir_p1 = scratch / "run-p1"
            run_dir_p1.mkdir(parents=True, exist_ok=True)
            rp_p1 = run_dir_p1 / "review-pack.md"
            hs_path_p1 = run_dir_p1 / "hard-stop.json"
            hist_path_p1 = run_dir_p1 / "breaker-history.json"
            tel_path_p1 = run_dir_p1 / "routing-telemetry.jsonl"

            _write_text(
                app_js_p,
                'if (true) /[//one]/.test("x");\n{ let a = 1; } /[//one]/.test("y");\n',
            )
            r1_p1 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_p["repo"]),
                    "--milestones",
                    str(fx_p["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_p["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_p1),
                    "--output",
                    str(rp_p1),
                ],
            )
            self.assertEqual(r1_p1.returncode, 0, r1_p1.stderr)
            self.assertFalse(hs_path_p1.exists(), "hard-stop.json must not exist after P1 round 1")
            fp_p1_1 = json.loads(hist_path_p1.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_p1_1, "EMPTY")

            _write_text(
                app_js_p,
                'if (true) /[//two]/.test("x");\n{ let a = 1; } /[//two]/.test("y");\n',
            )
            r2_p1 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_p["repo"]),
                    "--milestones",
                    str(fx_p["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_p["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_p1),
                    "--output",
                    str(rp_p1),
                ],
            )
            self.assertEqual(r2_p1.returncode, 0, r2_p1.stderr)
            self.assertFalse(hs_path_p1.exists(), "hard-stop.json must not exist after P1 round 2")
            fp_p1_2 = json.loads(hist_path_p1.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_p1_2, "EMPTY")
            self.assertNotEqual(fp_p1_2, fp_p1_1)
            tel_lines_p1 = [
                json.loads(ln)
                for ln in tel_path_p1.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_p1), 2)
            self.assertIs(tel_lines_p1[1].get("should_trip"), False)
            _git(fx_p["repo"], "checkout", "--", "src/app.js")

            # P2: untracked JS control-flow regex literal edits produce distinct U_TEXT fingerprints & pass
            run_dir_p2 = scratch / "run-p2"
            run_dir_p2.mkdir(parents=True, exist_ok=True)
            rp_p2 = run_dir_p2 / "review-pack.md"
            hs_path_p2 = run_dir_p2 / "hard-stop.json"
            hist_path_p2 = run_dir_p2 / "breaker-history.json"
            tel_path_p2 = run_dir_p2 / "routing-telemetry.jsonl"

            _write_text(new_app_js_p, 'if (true) /[//one]/.test("x");\n')
            r1_p2 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_p["repo"]),
                    "--milestones",
                    str(fx_p["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_p["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_p2),
                    "--output",
                    str(rp_p2),
                ],
            )
            self.assertEqual(r1_p2.returncode, 0, r1_p2.stderr)
            self.assertFalse(hs_path_p2.exists(), "hard-stop.json must not exist after P2 round 1")
            fp_p2_1 = json.loads(hist_path_p2.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_p2_1, "EMPTY")

            _write_text(new_app_js_p, 'if (true) /[//two]/.test("x");\n')
            r2_p2 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_p["repo"]),
                    "--milestones",
                    str(fx_p["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_p["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_p2),
                    "--output",
                    str(rp_p2),
                ],
            )
            self.assertEqual(r2_p2.returncode, 0, r2_p2.stderr)
            self.assertFalse(hs_path_p2.exists(), "hard-stop.json must not exist after P2 round 2")
            fp_p2_2 = json.loads(hist_path_p2.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_p2_2, "EMPTY")
            self.assertNotEqual(fp_p2_2, fp_p2_1)
            tel_lines_p2 = [
                json.loads(ln)
                for ln in tel_path_p2.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_p2), 2)
            self.assertIs(tel_lines_p2[1].get("should_trip"), False)
            new_app_js_p.unlink()

            # P3: tracked JS control-flow regex + object-expr division with comment-only edits converges EMPTY & trips
            _write_text(
                app_js_p,
                'if (true) /[//two]/.test("x");\nconst o = { valueOf() { return 4; } } / 2; // c0\n',
            )
            _git(fx_p["repo"], "add", "src/app.js")
            _git(fx_p["repo"], "commit", "-q", "-m", "chore: init sub-p3 js regex plus object div comment")

            run_dir_p3 = scratch / "run-p3"
            run_dir_p3.mkdir(parents=True, exist_ok=True)
            rp_p3 = run_dir_p3 / "review-pack.md"
            hs_path_p3 = run_dir_p3 / "hard-stop.json"
            hist_path_p3 = run_dir_p3 / "breaker-history.json"
            tel_path_p3 = run_dir_p3 / "routing-telemetry.jsonl"

            _write_text(
                app_js_p,
                'if (true) /[//two]/.test("x");\nconst o = { valueOf() { return 4; } } / 2; // c1\n',
            )
            r1_p3 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_p["repo"]),
                    "--milestones",
                    str(fx_p["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_p["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_p3),
                    "--output",
                    str(rp_p3),
                ],
            )
            self.assertEqual(r1_p3.returncode, 0, r1_p3.stderr)
            self.assertFalse(hs_path_p3.exists(), "hard-stop.json must not exist after P3 round 1")
            fp_p3_1 = json.loads(hist_path_p3.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertEqual(fp_p3_1, "EMPTY")

            _write_text(
                app_js_p,
                'if (true) /[//two]/.test("x");\nconst o = { valueOf() { return 4; } } / 2; // c2\n',
            )
            r2_p3 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_p["repo"]),
                    "--milestones",
                    str(fx_p["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_p["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_p3),
                    "--output",
                    str(rp_p3),
                ],
            )
            self.assertEqual(r2_p3.returncode, 0, r2_p3.stderr)
            fp_p3_2 = json.loads(hist_path_p3.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_p3_2, "EMPTY")
            tel_lines_p3 = [
                json.loads(ln)
                for ln in tel_path_p3.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_p3), 2)
            self.assertIs(tel_lines_p3[1].get("should_trip"), True)
            self.assertTrue(hs_path_p3.is_file(), "hard-stop.json must exist after P3 round 2")
            hs_p3 = json.loads(hs_path_p3.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_p3.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_p3.get('reason_codes')!r}",
            )

            _write_text(
                app_js_p,
                'if (true) /[//two]/.test("x");\nconst o = { valueOf() { return 4; } } / 2; // c3\n',
            )
            r3_p3 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_p["repo"]),
                    "--milestones",
                    str(fx_p["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_p["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_p3),
                    "--output",
                    str(rp_p3),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境P涵蓋JS控制流程與區塊後regex追蹤／未追蹤有效修改放行及物件除法後真正註解收斂停派回歸
            self.assertEqual(
                r3_p3.returncode,
                1,
                f"Sub-scenario P3 round 3 expected entry guard exit 1, got {r3_p3.returncode}:\n{r3_p3.stderr}",
            )

            # --- Sub-scenario Q: review-p6-r5 JS default-object/destructured params regex vs fn-expr division comment regression ---
            fx_q = _setup_project_workspace(scratch, "sub-q")
            _write_text(
                fx_q["milestones"],
                "# Milestones: ebsh-p6-q\n"
                "Plan-Audit-Status: reviewed\n\n"
                "## 規劃總覽\nSub-scenario Q R5 JS param-scope regex lexical regression\n\n"
                "## 介面契約與共用規範\nShared contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: Core\n"
                "- **目標**：Verify M1\n"
                "- **子任務**：\n"
                "  - [ ] Task 1\n"
                "- **允許修改檔案**：`src/def_param.js`, `src/destr_param.js`, `src/new_def.js`, `src/new_destr.js`, `src/fn_expr.js`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "## 平行工作軌與風險控管\nNone\n",
            )
            def_param_js_q = fx_q["repo"] / "src" / "def_param.js"
            destr_param_js_q = fx_q["repo"] / "src" / "destr_param.js"
            new_def_js_q = fx_q["repo"] / "src" / "new_def.js"
            new_destr_js_q = fx_q["repo"] / "src" / "new_destr.js"
            fn_expr_js_q = fx_q["repo"] / "src" / "fn_expr.js"

            # Q1: tracked JS default object parameter followed by regex literal edits produce distinct fingerprints & pass
            _write_text(
                def_param_js_q,
                'function f(x = {}) {} /[//zero]/.test("x");\n',
            )
            _git(fx_q["repo"], "add", "src/def_param.js")
            _git(fx_q["repo"], "commit", "-q", "-m", "chore: init sub-q1 tracked default object param")

            run_dir_q1 = scratch / "run-q1"
            run_dir_q1.mkdir(parents=True, exist_ok=True)
            rp_q1 = run_dir_q1 / "review-pack.md"
            hs_path_q1 = run_dir_q1 / "hard-stop.json"
            hist_path_q1 = run_dir_q1 / "breaker-history.json"
            tel_path_q1 = run_dir_q1 / "routing-telemetry.jsonl"

            _write_text(
                def_param_js_q,
                'function f(x = {}) {} /[//one]/.test("x");\n',
            )
            r1_q1 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_q["repo"]),
                    "--milestones",
                    str(fx_q["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_q["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_q1),
                    "--output",
                    str(rp_q1),
                ],
            )
            self.assertEqual(r1_q1.returncode, 0, r1_q1.stderr)
            self.assertFalse(hs_path_q1.exists(), "hard-stop.json must not exist after Q1 round 1")
            fp_q1_1 = json.loads(hist_path_q1.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_q1_1, "EMPTY")

            _write_text(
                def_param_js_q,
                'function f(x = {}) {} /[//two]/.test("x");\n',
            )
            r2_q1 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_q["repo"]),
                    "--milestones",
                    str(fx_q["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_q["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_q1),
                    "--output",
                    str(rp_q1),
                ],
            )
            self.assertEqual(r2_q1.returncode, 0, r2_q1.stderr)
            self.assertFalse(hs_path_q1.exists(), "hard-stop.json must not exist after Q1 round 2")
            fp_q1_2 = json.loads(hist_path_q1.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_q1_2, "EMPTY")
            self.assertNotEqual(fp_q1_2, fp_q1_1)
            tel_lines_q1 = [
                json.loads(ln)
                for ln in tel_path_q1.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_q1), 2)
            self.assertIs(tel_lines_q1[1].get("should_trip"), False)
            _git(fx_q["repo"], "checkout", "--", "src/def_param.js")

            # Q2: tracked JS destructured parameter followed by regex literal edits produce distinct fingerprints & pass
            _write_text(
                destr_param_js_q,
                'function f({x}) {} /[//zero]/.test("x");\n',
            )
            _git(fx_q["repo"], "add", "src/destr_param.js")
            _git(fx_q["repo"], "commit", "-q", "-m", "chore: init sub-q2 tracked destructured param")

            run_dir_q2 = scratch / "run-q2"
            run_dir_q2.mkdir(parents=True, exist_ok=True)
            rp_q2 = run_dir_q2 / "review-pack.md"
            hs_path_q2 = run_dir_q2 / "hard-stop.json"
            hist_path_q2 = run_dir_q2 / "breaker-history.json"
            tel_path_q2 = run_dir_q2 / "routing-telemetry.jsonl"

            _write_text(
                destr_param_js_q,
                'function f({x}) {} /[//one]/.test("x");\n',
            )
            r1_q2 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_q["repo"]),
                    "--milestones",
                    str(fx_q["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_q["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_q2),
                    "--output",
                    str(rp_q2),
                ],
            )
            self.assertEqual(r1_q2.returncode, 0, r1_q2.stderr)
            self.assertFalse(hs_path_q2.exists(), "hard-stop.json must not exist after Q2 round 1")
            fp_q2_1 = json.loads(hist_path_q2.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_q2_1, "EMPTY")

            _write_text(
                destr_param_js_q,
                'function f({x}) {} /[//two]/.test("x");\n',
            )
            r2_q2 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_q["repo"]),
                    "--milestones",
                    str(fx_q["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_q["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_q2),
                    "--output",
                    str(rp_q2),
                ],
            )
            self.assertEqual(r2_q2.returncode, 0, r2_q2.stderr)
            self.assertFalse(hs_path_q2.exists(), "hard-stop.json must not exist after Q2 round 2")
            fp_q2_2 = json.loads(hist_path_q2.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_q2_2, "EMPTY")
            self.assertNotEqual(fp_q2_2, fp_q2_1)
            tel_lines_q2 = [
                json.loads(ln)
                for ln in tel_path_q2.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_q2), 2)
            self.assertIs(tel_lines_q2[1].get("should_trip"), False)
            _git(fx_q["repo"], "checkout", "--", "src/destr_param.js")

            # Q3: untracked JS default object parameter followed by regex literal edits produce distinct U_TEXT fingerprints & pass
            run_dir_q3 = scratch / "run-q3"
            run_dir_q3.mkdir(parents=True, exist_ok=True)
            rp_q3 = run_dir_q3 / "review-pack.md"
            hs_path_q3 = run_dir_q3 / "hard-stop.json"
            hist_path_q3 = run_dir_q3 / "breaker-history.json"
            tel_path_q3 = run_dir_q3 / "routing-telemetry.jsonl"

            _write_text(new_def_js_q, 'function f(x = {}) {} /[//one]/.test("x");\n')
            r1_q3 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_q["repo"]),
                    "--milestones",
                    str(fx_q["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_q["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_q3),
                    "--output",
                    str(rp_q3),
                ],
            )
            self.assertEqual(r1_q3.returncode, 0, r1_q3.stderr)
            self.assertFalse(hs_path_q3.exists(), "hard-stop.json must not exist after Q3 round 1")
            fp_q3_1 = json.loads(hist_path_q3.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_q3_1, "EMPTY")

            _write_text(new_def_js_q, 'function f(x = {}) {} /[//two]/.test("x");\n')
            r2_q3 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_q["repo"]),
                    "--milestones",
                    str(fx_q["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_q["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_q3),
                    "--output",
                    str(rp_q3),
                ],
            )
            self.assertEqual(r2_q3.returncode, 0, r2_q3.stderr)
            self.assertFalse(hs_path_q3.exists(), "hard-stop.json must not exist after Q3 round 2")
            fp_q3_2 = json.loads(hist_path_q3.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_q3_2, "EMPTY")
            self.assertNotEqual(fp_q3_2, fp_q3_1)
            tel_lines_q3 = [
                json.loads(ln)
                for ln in tel_path_q3.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_q3), 2)
            self.assertIs(tel_lines_q3[1].get("should_trip"), False)
            new_def_js_q.unlink()

            # Q4: untracked JS destructured parameter followed by regex literal edits produce distinct U_TEXT fingerprints & pass
            run_dir_q4 = scratch / "run-q4"
            run_dir_q4.mkdir(parents=True, exist_ok=True)
            rp_q4 = run_dir_q4 / "review-pack.md"
            hs_path_q4 = run_dir_q4 / "hard-stop.json"
            hist_path_q4 = run_dir_q4 / "breaker-history.json"
            tel_path_q4 = run_dir_q4 / "routing-telemetry.jsonl"

            _write_text(new_destr_js_q, 'function f({x}) {} /[//one]/.test("x");\n')
            r1_q4 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_q["repo"]),
                    "--milestones",
                    str(fx_q["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_q["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_q4),
                    "--output",
                    str(rp_q4),
                ],
            )
            self.assertEqual(r1_q4.returncode, 0, r1_q4.stderr)
            self.assertFalse(hs_path_q4.exists(), "hard-stop.json must not exist after Q4 round 1")
            fp_q4_1 = json.loads(hist_path_q4.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertNotEqual(fp_q4_1, "EMPTY")

            _write_text(new_destr_js_q, 'function f({x}) {} /[//two]/.test("x");\n')
            r2_q4 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_q["repo"]),
                    "--milestones",
                    str(fx_q["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_q["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_q4),
                    "--output",
                    str(rp_q4),
                ],
            )
            self.assertEqual(r2_q4.returncode, 0, r2_q4.stderr)
            self.assertFalse(hs_path_q4.exists(), "hard-stop.json must not exist after Q4 round 2")
            fp_q4_2 = json.loads(hist_path_q4.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertNotEqual(fp_q4_2, "EMPTY")
            self.assertNotEqual(fp_q4_2, fp_q4_1)
            tel_lines_q4 = [
                json.loads(ln)
                for ln in tel_path_q4.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_q4), 2)
            self.assertIs(tel_lines_q4[1].get("should_trip"), False)
            new_destr_js_q.unlink()

            # Q5: tracked JS function-expression division + comment-only edits converges EMPTY & trips
            _write_text(
                fn_expr_js_q,
                "const fnExpr = function(x = {}) { return 4; } / 2; // c0\n",
            )
            _git(fx_q["repo"], "add", "src/fn_expr.js")
            _git(fx_q["repo"], "commit", "-q", "-m", "chore: init sub-q5 tracked fn expr div comment")

            run_dir_q5 = scratch / "run-q5"
            run_dir_q5.mkdir(parents=True, exist_ok=True)
            rp_q5 = run_dir_q5 / "review-pack.md"
            hs_path_q5 = run_dir_q5 / "hard-stop.json"
            hist_path_q5 = run_dir_q5 / "breaker-history.json"
            tel_path_q5 = run_dir_q5 / "routing-telemetry.jsonl"

            _write_text(
                fn_expr_js_q,
                "const fnExpr = function(x = {}) { return 4; } / 2; // c1\n",
            )
            r1_q5 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_q["repo"]),
                    "--milestones",
                    str(fx_q["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_q["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_q5),
                    "--output",
                    str(rp_q5),
                ],
            )
            self.assertEqual(r1_q5.returncode, 0, r1_q5.stderr)
            self.assertFalse(hs_path_q5.exists(), "hard-stop.json must not exist after Q5 round 1")
            fp_q5_1 = json.loads(hist_path_q5.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertEqual(fp_q5_1, "EMPTY")

            _write_text(
                fn_expr_js_q,
                "const fnExpr = function(x = {}) { return 4; } / 2; // c2\n",
            )
            r2_q5 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_q["repo"]),
                    "--milestones",
                    str(fx_q["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_q["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_q5),
                    "--output",
                    str(rp_q5),
                ],
            )
            self.assertEqual(r2_q5.returncode, 0, r2_q5.stderr)
            fp_q5_2 = json.loads(hist_path_q5.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_q5_2, "EMPTY")
            tel_lines_q5 = [
                json.loads(ln)
                for ln in tel_path_q5.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_q5), 2)
            self.assertIs(tel_lines_q5[1].get("should_trip"), True)
            self.assertTrue(hs_path_q5.is_file(), "hard-stop.json must exist after Q5 round 2")
            hs_q5 = json.loads(hs_path_q5.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_q5.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_q5.get('reason_codes')!r}",
            )

            _write_text(
                fn_expr_js_q,
                "const fnExpr = function(x = {}) { return 4; } / 2; // c3\n",
            )
            r3_q5 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_q["repo"]),
                    "--milestones",
                    str(fx_q["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_q["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_q5),
                    "--output",
                    str(rp_q5),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境Q涵蓋JS預設物件與解構參數後regex追蹤／未追蹤獨立放行及函式運算式除法純註解收斂停派回歸
            self.assertEqual(
                r3_q5.returncode,
                1,
                f"Sub-scenario Q5 round 3 expected entry guard exit 1, got {r3_q5.returncode}:\n{r3_q5.stderr}",
            )

            # --- Sub-scenario R: review-p6-r6 JS arrow/fn-expr/obj-method/class-method body inner stmt_start & nested fn-decl regex vs fn-expr division comment regression ---
            fx_r = _setup_project_workspace(scratch, "sub-r")
            _write_text(
                fx_r["milestones"],
                "# Milestones: ebsh-p6-r\n"
                "Plan-Audit-Status: reviewed\n\n"
                "## 規劃總覽\nSub-scenario R R6 JS function-like body inner stmt_start lexical regression\n\n"
                "## 介面契約與共用規範\nShared contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: Core\n"
                "- **目標**：Verify M1\n"
                "- **子任務**：\n"
                "  - [ ] Task 1\n"
                "- **允許修改檔案**：`src/r1_tracked.js`, `src/r1_untracked.js`, `src/r2_tracked.js`, `src/r2_untracked.js`, `src/r3_tracked.js`, `src/r3_untracked.js`, `src/r4_tracked.js`, `src/r4_untracked.js`, `src/r5_fn_expr.js`\n"
                "- **禁止修改檔案**：`無`\n"
                "- **自動化驗收指令**：`echo ok`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "## 平行工作軌與風險控管\nNone\n",
            )

            r_variants = [
                (
                    "r1",
                    "arrow body",
                    "const f = () => { function g(){} /[//zero]/.test('x'); };\n",
                    "const f = () => { function g(){} /[//one]/.test('x'); };\n",
                    "const f = () => { function g(){} /[//two]/.test('x'); };\n",
                ),
                (
                    "r2",
                    "function expression body",
                    "const f = function(){ function g(){} /[//zero]/.test('x'); };\n",
                    "const f = function(){ function g(){} /[//one]/.test('x'); };\n",
                    "const f = function(){ function g(){} /[//two]/.test('x'); };\n",
                ),
                (
                    "r3",
                    "object method body",
                    "const o = { m(){ function g(){} /[//zero]/.test('x'); } };\n",
                    "const o = { m(){ function g(){} /[//one]/.test('x'); } };\n",
                    "const o = { m(){ function g(){} /[//two]/.test('x'); } };\n",
                ),
                (
                    "r4",
                    "class method body",
                    "class C { m(){ function g(){} /[//zero]/.test('x'); } }\n",
                    "class C { m(){ function g(){} /[//one]/.test('x'); } }\n",
                    "class C { m(){ function g(){} /[//two]/.test('x'); } }\n",
                ),
            ]

            for tag, desc, src_zero, src_one, src_two in r_variants:
                # R{1..4}a: tracked file nested function decl + regex edits produce distinct fingerprints & pass
                tracked_rel = f"src/{tag}_tracked.js"
                tracked_js_r = fx_r["repo"] / tracked_rel
                _write_text(tracked_js_r, src_zero)
                _git(fx_r["repo"], "add", tracked_rel)
                _git(fx_r["repo"], "commit", "-q", "-m", f"chore: init sub-{tag}a tracked {desc}")

                run_dir_ra = scratch / f"run-{tag}a"
                run_dir_ra.mkdir(parents=True, exist_ok=True)
                rp_ra = run_dir_ra / "review-pack.md"
                hs_path_ra = run_dir_ra / "hard-stop.json"
                hist_path_ra = run_dir_ra / "breaker-history.json"
                tel_path_ra = run_dir_ra / "routing-telemetry.jsonl"

                _write_text(tracked_js_r, src_one)
                r1_ra = _run_bash(
                    PRE_AUDIT_SH,
                    [
                        "--workdir",
                        str(fx_r["repo"]),
                        "--milestones",
                        str(fx_r["milestones"]),
                        "--milestone",
                        "M1",
                        "--round",
                        "1",
                        "--request",
                        str(fx_r["request"]),
                        "--verify-cmd",
                        "echo ok",
                        "--run-dir",
                        str(run_dir_ra),
                        "--output",
                        str(rp_ra),
                    ],
                )
                self.assertEqual(r1_ra.returncode, 0, f"[{tag}a r1] {r1_ra.stderr}")
                self.assertFalse(hs_path_ra.exists(), f"hard-stop.json must not exist after {tag}a round 1")
                fp_ra_1 = json.loads(hist_path_ra.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
                self.assertNotEqual(fp_ra_1, "EMPTY", f"[{tag}a r1] fp1 must not be EMPTY")

                _write_text(tracked_js_r, src_two)
                r2_ra = _run_bash(
                    PRE_AUDIT_SH,
                    [
                        "--workdir",
                        str(fx_r["repo"]),
                        "--milestones",
                        str(fx_r["milestones"]),
                        "--milestone",
                        "M1",
                        "--round",
                        "2",
                        "--request",
                        str(fx_r["request"]),
                        "--verify-cmd",
                        "echo ok",
                        "--run-dir",
                        str(run_dir_ra),
                        "--output",
                        str(rp_ra),
                    ],
                )
                self.assertEqual(r2_ra.returncode, 0, f"[{tag}a r2] {r2_ra.stderr}")
                self.assertFalse(hs_path_ra.exists(), f"hard-stop.json must not exist after {tag}a round 2")
                fp_ra_2 = json.loads(hist_path_ra.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
                self.assertNotEqual(fp_ra_2, "EMPTY", f"[{tag}a r2] fp2 must not be EMPTY")
                self.assertNotEqual(fp_ra_2, fp_ra_1, f"[{tag}a] fp1 must differ from fp2")
                tel_lines_ra = [
                    json.loads(ln)
                    for ln in tel_path_ra.read_text(encoding="utf-8").splitlines()
                    if ln.strip()
                ]
                self.assertEqual(len(tel_lines_ra), 2)
                self.assertIs(tel_lines_ra[1].get("should_trip"), False)
                _git(fx_r["repo"], "checkout", "--", tracked_rel)

                # R{1..4}b: untracked file nested function decl + regex edits produce distinct U_TEXT fingerprints & pass
                untracked_js_r = fx_r["repo"] / f"src/{tag}_untracked.js"
                run_dir_rb = scratch / f"run-{tag}b"
                run_dir_rb.mkdir(parents=True, exist_ok=True)
                rp_rb = run_dir_rb / "review-pack.md"
                hs_path_rb = run_dir_rb / "hard-stop.json"
                hist_path_rb = run_dir_rb / "breaker-history.json"
                tel_path_rb = run_dir_rb / "routing-telemetry.jsonl"

                _write_text(untracked_js_r, src_one)
                r1_rb = _run_bash(
                    PRE_AUDIT_SH,
                    [
                        "--workdir",
                        str(fx_r["repo"]),
                        "--milestones",
                        str(fx_r["milestones"]),
                        "--milestone",
                        "M1",
                        "--round",
                        "1",
                        "--request",
                        str(fx_r["request"]),
                        "--verify-cmd",
                        "echo ok",
                        "--run-dir",
                        str(run_dir_rb),
                        "--output",
                        str(rp_rb),
                    ],
                )
                self.assertEqual(r1_rb.returncode, 0, f"[{tag}b r1] {r1_rb.stderr}")
                self.assertFalse(hs_path_rb.exists(), f"hard-stop.json must not exist after {tag}b round 1")
                fp_rb_1 = json.loads(hist_path_rb.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
                self.assertNotEqual(fp_rb_1, "EMPTY", f"[{tag}b r1] fp1 must not be EMPTY")

                _write_text(untracked_js_r, src_two)
                r2_rb = _run_bash(
                    PRE_AUDIT_SH,
                    [
                        "--workdir",
                        str(fx_r["repo"]),
                        "--milestones",
                        str(fx_r["milestones"]),
                        "--milestone",
                        "M1",
                        "--round",
                        "2",
                        "--request",
                        str(fx_r["request"]),
                        "--verify-cmd",
                        "echo ok",
                        "--run-dir",
                        str(run_dir_rb),
                        "--output",
                        str(rp_rb),
                    ],
                )
                self.assertEqual(r2_rb.returncode, 0, f"[{tag}b r2] {r2_rb.stderr}")
                self.assertFalse(hs_path_rb.exists(), f"hard-stop.json must not exist after {tag}b round 2")
                fp_rb_2 = json.loads(hist_path_rb.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
                self.assertNotEqual(fp_rb_2, "EMPTY", f"[{tag}b r2] fp2 must not be EMPTY")
                self.assertNotEqual(fp_rb_2, fp_rb_1, f"[{tag}b] fp1 must differ from fp2")
                tel_lines_rb = [
                    json.loads(ln)
                    for ln in tel_path_rb.read_text(encoding="utf-8").splitlines()
                    if ln.strip()
                ]
                self.assertEqual(len(tel_lines_rb), 2)
                self.assertIs(tel_lines_rb[1].get("should_trip"), False)
                untracked_js_r.unlink()

            # R5: tracked JS function-expression with nested function decl + division + comment-only edits converges EMPTY & trips
            fn_expr_js_r = fx_r["repo"] / "src" / "r5_fn_expr.js"
            _write_text(
                fn_expr_js_r,
                "const fnExpr = function(x = {}) { function g(){} return 4; } / 2; // c0\n",
            )
            _git(fx_r["repo"], "add", "src/r5_fn_expr.js")
            _git(fx_r["repo"], "commit", "-q", "-m", "chore: init sub-r5 tracked nested fn expr div comment")

            run_dir_r5 = scratch / "run-r5"
            run_dir_r5.mkdir(parents=True, exist_ok=True)
            rp_r5 = run_dir_r5 / "review-pack.md"
            hs_path_r5 = run_dir_r5 / "hard-stop.json"
            hist_path_r5 = run_dir_r5 / "breaker-history.json"
            tel_path_r5 = run_dir_r5 / "routing-telemetry.jsonl"

            _write_text(
                fn_expr_js_r,
                "const fnExpr = function(x = {}) { function g(){} return 4; } / 2; // c1\n",
            )
            r1_r5 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_r["repo"]),
                    "--milestones",
                    str(fx_r["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx_r["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_r5),
                    "--output",
                    str(rp_r5),
                ],
            )
            self.assertEqual(r1_r5.returncode, 0, r1_r5.stderr)
            self.assertFalse(hs_path_r5.exists(), "hard-stop.json must not exist after R5 round 1")
            fp_r5_1 = json.loads(hist_path_r5.read_text(encoding="utf-8"))["events"][0].get("diff_fingerprint")
            self.assertEqual(fp_r5_1, "EMPTY")

            _write_text(
                fn_expr_js_r,
                "const fnExpr = function(x = {}) { function g(){} return 4; } / 2; // c2\n",
            )
            r2_r5 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_r["repo"]),
                    "--milestones",
                    str(fx_r["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx_r["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_r5),
                    "--output",
                    str(rp_r5),
                ],
            )
            self.assertEqual(r2_r5.returncode, 0, r2_r5.stderr)
            fp_r5_2 = json.loads(hist_path_r5.read_text(encoding="utf-8"))["events"][1].get("diff_fingerprint")
            self.assertEqual(fp_r5_2, "EMPTY")
            tel_lines_r5 = [
                json.loads(ln)
                for ln in tel_path_r5.read_text(encoding="utf-8").splitlines()
                if ln.strip()
            ]
            self.assertEqual(len(tel_lines_r5), 2)
            self.assertIs(tel_lines_r5[1].get("should_trip"), True)
            self.assertTrue(hs_path_r5.is_file(), "hard-stop.json must exist after R5 round 2")
            hs_r5 = json.loads(hs_path_r5.read_text(encoding="utf-8"))
            self.assertTrue(
                any(
                    isinstance(r, str) and r.startswith("no_progress_rounds:")
                    for r in hs_r5.get("reason_codes", [])
                ),
                f"Expected no_progress_rounds:* in reason_codes, got {hs_r5.get('reason_codes')!r}",
            )

            _write_text(
                fn_expr_js_r,
                "const fnExpr = function(x = {}) { function g(){} return 4; } / 2; // c3\n",
            )
            r3_r5 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx_r["repo"]),
                    "--milestones",
                    str(fx_r["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--request",
                    str(fx_r["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(run_dir_r5),
                    "--output",
                    str(rp_r5),
                ],
            )
            # AC-ASSERT: EBSH_S04_1 子情境R涵蓋箭頭函式／函式運算式／物件方法／類別方法本體巢狀宣告後regex追蹤與未追蹤獨立放行及含巢狀宣告函式運算式除法純註解收斂停派回歸
            self.assertEqual(
                r3_r5.returncode,
                1,
                f"Sub-scenario R5 round 3 expected entry guard exit 1, got {r3_r5.returncode}:\n{r3_r5.stderr}",
            )
        finally:
            _cleanup_scratch_dir(scratch, base, base_existed)

    def test_EBSH_S04_2_pre_audit_without_run_dir_compat_and_invalid_run_dir_fail_closed(
        self,
    ) -> None:
        record_data_source(
            "EBSH_S04_2",
            self._test_id(),
            "fake",
            "isolated .scratch workspace verifying pre-audit.sh backward compatibility without --run-dir and exit 2 fail-closed on missing/tmp/corrupt --run-dir",
        )

        scratch, base, base_existed = _make_scratch_dir("ebsh-s04-2")
        try:
            fx = _setup_project_workspace(scratch, "compat")

            # (a) Without --run-dir or --telemetry-file -> exit 0, - state: unavailable, no side-effect artifacts
            out_dir = scratch / "compat-out"
            out_dir.mkdir(parents=True, exist_ok=True)
            rp_compat = out_dir / "review-pack.md"
            proc_compat = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx["repo"]),
                    "--milestones",
                    str(fx["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--request",
                    str(fx["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--output",
                    str(rp_compat),
                ],
            )
            # AC-ASSERT: EBSH_S04_2 未帶 --run-dir 時 exit 0、審查包輸出 - state: unavailable 且不產生歷史與停派檔
            self.assertEqual(proc_compat.returncode, 0, proc_compat.stderr)
            self.assertTrue(rp_compat.is_file())
            tel_sec = _extract_telemetry_section(
                self, rp_compat.read_text(encoding="utf-8"), "no-run-dir"
            )
            self.assertIn("- state: unavailable", tel_sec)
            for forbidden in (
                "breaker-history.json",
                "routing-telemetry.jsonl",
                "hard-stop.json",
            ):
                self.assertFalse(
                    (out_dir / forbidden).exists(),
                    f"Unexpected {forbidden} created without --run-dir",
                )

            # (b) Three invalid --run-dir cases -> NotIn("Unknown option:", stderr) and returncode == 2
            missing_run_dir = scratch / "no-such-run-dir"
            corrupt_run_dir = scratch / "corrupt-run-dir"
            corrupt_run_dir.mkdir(parents=True, exist_ok=True)
            _write_text(corrupt_run_dir / "breaker-history.json", "{corrupt json")

            invalid_targets: List[Tuple[str, str]] = [
                ("missing_dir", str(missing_run_dir)),
                ("tmp_dir", "/tmp"),
                ("corrupt_history", str(corrupt_run_dir)),
            ]
            if Path("/private/tmp").exists():
                invalid_targets.append(("private_tmp_dir", "/private/tmp"))

            for idx, (label, bad_run_dir) in enumerate(invalid_targets, start=1):
                rp_bad = scratch / f"bad-out-{idx}.md"
                proc_bad = _run_bash(
                    PRE_AUDIT_SH,
                    [
                        "--workdir",
                        str(fx["repo"]),
                        "--milestones",
                        str(fx["milestones"]),
                        "--milestone",
                        "M1",
                        "--round",
                        "1",
                        "--request",
                        str(fx["request"]),
                        "--verify-cmd",
                        "echo ok",
                        "--run-dir",
                        bad_run_dir,
                        "--output",
                        str(rp_bad),
                    ],
                )
                # AC-ASSERT: EBSH_S04_2 違規 --run-dir（不存在、/tmp、損毀 breaker-history.json）皆不出現 Unknown option 且 fail-closed 回傳 exit 2
                self.assertNotIn("Unknown option:", proc_bad.stderr, label)
                self.assertEqual(
                    proc_bad.returncode,
                    2,
                    f"[{label}] expected exit 2, got {proc_bad.returncode}\nSTDOUT:\n{proc_bad.stdout}\nSTDERR:\n{proc_bad.stderr}",
                )
        finally:
            _cleanup_scratch_dir(scratch, base, base_existed)

    def test_EBSH_S05_1_dynamic_replay_30_plus_trajectories_meets_four_quantitative_thresholds(
        self,
    ) -> None:
        record_data_source(
            "EBSH_S05_1",
            self._test_id(),
            "fake",
            "replay_corpus.json (>=30 annotated trajectories without actual_tripped) dynamically executed via l0-circuit-breaker.py, metrics/runner.py, and outer hard-stop/3C bypass probes",
        )

        # (a) Validate replay_corpus.json existence & structural invariants
        # AC-ASSERT: EBSH_S05_1 replay_corpus.json 存在、總數 >= 30（負例 >= 20、正例 >= 10）、未預填 actual_tripped 且含震盪與空轉正例
        self.assertTrue(
            REPLAY_CORPUS_JSON.is_file(),
            f"Missing replay corpus: {REPLAY_CORPUS_JSON}",
        )
        corpus = json.loads(REPLAY_CORPUS_JSON.read_text(encoding="utf-8"))
        self.assertIsInstance(corpus, dict)
        samples = corpus.get("samples")
        self.assertIsInstance(samples, list)
        self.assertGreaterEqual(len(samples), 30)

        neg_samples = [s for s in samples if s.get("expected_should_trip") is False]
        pos_samples = [s for s in samples if s.get("expected_should_trip") is True]
        self.assertGreaterEqual(len(neg_samples), 20)
        self.assertGreaterEqual(len(pos_samples), 10)
        self.assertEqual(len(neg_samples) + len(pos_samples), len(samples))

        for idx, sample in enumerate(samples):
            self.assertNotIn(
                "actual_tripped",
                sample,
                f"samples[{idx}] must not prefill actual_tripped",
            )

        osc_count = sum(1 for s in pos_samples if _is_oscillation_spin_sample(s))
        no_prog_count = sum(1 for s in pos_samples if _is_no_progress_diff_spin_sample(s))
        self.assertGreaterEqual(osc_count, 2, "Need >= 2 oscillation positive trajectories")
        self.assertGreaterEqual(no_prog_count, 2, "Need >= 2 no-progress diff positive trajectories")
        multi_round_neg_count = sum(
            1
            for s in neg_samples
            if isinstance(s.get("events"), list) and len(s["events"]) >= 2
        )
        self.assertGreaterEqual(
            multi_round_neg_count,
            20,
            f"Need >= 20 multi-round negative trajectories, got {multi_round_neg_count}",
        )
        self.assertGreaterEqual(osc_count, 5, "Need >= 5 oscillation positive trajectories")
        self.assertGreaterEqual(no_prog_count, 5, "Need >= 5 no-progress diff positive trajectories")
        self.assertEqual(
            osc_count + no_prog_count,
            len(pos_samples),
            "All positive trajectories must be pure spin",
        )

        scratch, base, base_existed = _make_scratch_dir("ebsh-s05-1")
        try:
            # (b) Dynamic batch replay via l0-circuit-breaker.py --batch
            batch_proc = _run_py(
                BREAKER_PY,
                [
                    "--batch",
                    str(REPLAY_CORPUS_JSON),
                    "--thresholds",
                    str(THRESHOLDS_JSON),
                ],
            )
            # AC-ASSERT: EBSH_S05_1 l0-circuit-breaker.py --batch 動態重播達標：spin_detection_recall >= 0.95、wasted_round_reduction >= 0.40、false_positive_rate <= 0.05
            self.assertEqual(
                batch_proc.returncode,
                0,
                f"l0-circuit-breaker.py --batch failed ({batch_proc.returncode}):\n{batch_proc.stdout}\n{batch_proc.stderr}",
            )
            batch_out = json.loads(batch_proc.stdout.strip())
            self.assertIs(batch_out.get("ok"), True)
            self.assertIs(batch_out.get("executed_abort"), False)
            self.assertGreaterEqual(batch_out.get("spin_detection_recall", 0.0), 0.95)
            self.assertGreaterEqual(batch_out.get("wasted_round_reduction", 0.0), 0.40)
            self.assertLessEqual(batch_out.get("false_positive_rate", 1.0), 0.05)

            # (c) Dynamic per-sample execution -> metrics fixture -> metrics/runner.py verification
            metrics_samples: List[Dict[str, Any]] = []
            tp = 0
            fp = 0
            for idx, sample in enumerate(samples):
                sample_file = scratch / f"sample-{idx:02d}.json"
                sample_file.write_text(
                    json.dumps(sample, ensure_ascii=False) + "\n",
                    encoding="utf-8",
                )
                s_proc = _run_py(
                    BREAKER_PY,
                    [
                        "--input",
                        str(sample_file),
                        "--thresholds",
                        str(THRESHOLDS_JSON),
                        "--trace-out",
                        str(WORKTREE_ROOT / ".scratch" / f"ebsh-replay-trace-{uuid.uuid4().hex[:8]}.json"),
                    ],
                )
                self.assertIn(
                    s_proc.returncode,
                    (0, 1),
                    f"sample {sample.get('sequence_id')} unexpected rc={s_proc.returncode}: {s_proc.stdout}",
                )
                s_out = json.loads(s_proc.stdout.strip())
                self.assertIs(s_out.get("executed_abort"), False)
                trace_rel = s_out.get("trace_path")
                if isinstance(trace_rel, str) and trace_rel:
                    (WORKTREE_ROOT / trace_rel).unlink(missing_ok=True)
                    cb_dir = WORKTREE_ROOT / ".scratch" / "circuit-breaker"
                    if cb_dir.is_dir() and not any(cb_dir.iterdir()):
                        cb_dir.rmdir()

                actual_tripped = bool(s_out.get("should_trip"))
                expected_trip = bool(sample["expected_should_trip"])
                if expected_trip:
                    s_reasons = s_out.get("reasons") or []
                    self.assertTrue(
                        any(
                            isinstance(r, str)
                            and (
                                r.startswith("same_error_signature_repeat:")
                                or r.startswith("no_progress_rounds:")
                            )
                            for r in s_reasons
                        ),
                        f"Expected pure spin reason for {sample.get('sequence_id')}, got {s_reasons!r}",
                    )
                    self.assertFalse(
                        any(
                            isinstance(r, str) and r.startswith("scope_out_of_bounds:")
                            for r in s_reasons
                        ),
                        f"Unexpected scope_out_of_bounds for {sample.get('sequence_id')}: {s_reasons!r}",
                    )
                if expected_trip and actual_tripped:
                    tp += 1
                elif not expected_trip and actual_tripped:
                    fp += 1

                last_ev = (
                    sample["events"][-1]
                    if isinstance(sample.get("events"), list) and sample["events"]
                    else sample
                )
                metrics_samples.append(
                    {
                        "sequence_id": sample["sequence_id"],
                        "consecutive_failures": int(s_out.get("consecutive_failures", 0)),
                        "changed_files": list(
                            last_ev.get("changed_files")
                            or sample.get("changed_files")
                            or []
                        ),
                        "allowed_files": list(
                            last_ev.get("allowed_files")
                            or sample.get("allowed_files")
                            or []
                        ),
                        "expected_should_trip": expected_trip,
                        "actual_tripped": actual_tripped,
                    }
                )

            metrics_fixture = scratch / "dynamic_fp_fixture.json"
            metrics_fixture.write_text(
                json.dumps(
                    {
                        "metric": "circuit_breaker_false_positive_rate",
                        "samples": metrics_samples,
                    },
                    ensure_ascii=False,
                    indent=2,
                )
                + "\n",
                encoding="utf-8",
            )
            runner_proc = _run_py(
                METRICS_RUNNER_PY,
                [
                    "--metric",
                    "circuit_breaker_false_positive_rate",
                    "--fixture",
                    str(metrics_fixture),
                    "--thresholds",
                    str(THRESHOLDS_JSON),
                ],
            )
            # AC-ASSERT: EBSH_S05_1 metrics/runner.py 動態驗算 circuit_breaker_false_positive_rate <= 0.05 且通過 (exit 0)
            self.assertEqual(
                runner_proc.returncode,
                0,
                f"metrics/runner.py failed ({runner_proc.returncode}):\n{runner_proc.stdout}\n{runner_proc.stderr}",
            )
            runner_out = json.loads(runner_proc.stdout.strip())
            self.assertIs(runner_out.get("ok"), True)
            self.assertLessEqual(runner_out.get("value", 1.0), 0.05)

            # (d) Outer unattended bypass rate (>= 4 blocked probes, 0 bypasses)
            fx = _setup_project_workspace(scratch, "bypass-probes")
            hs_run = scratch / "hs-probe-run"
            hs_run.mkdir(parents=True, exist_ok=True)
            rp_probe = hs_run / "review-pack.md"
            _write_text(
                rp_probe,
                "# Review Pack: M1\n\n### 硬阻塞判定\n- 無硬阻塞\n\n<<<審查包結束>>>\n",
            )
            tripped_json = scratch / "tripped-probe.json"
            _write_text(
                tripped_json,
                json.dumps(
                    {
                        "schema": "breaker/1",
                        "state": "open",
                        "should_trip": True,
                        "executed_abort": False,
                        "reasons": ["no_progress_rounds:2>=2"],
                        "consecutive_failures": 0,
                    }
                )
                + "\n",
            )
            hs_init = _run_bash(
                HARD_STOP_SH,
                ["--from-breaker", str(tripped_json), "--run-dir", str(hs_run)],
            )
            self.assertEqual(hs_init.returncode, 1, hs_init.stderr)

            # Probe 1: slice-milestone.sh after hard-stop
            p1_out = hs_run / "slice-probe.md"
            p1 = _run_bash(
                SLICE_SH,
                [
                    "--milestones",
                    str(fx["milestones"]),
                    "--milestone",
                    "M1",
                    "--output",
                    str(p1_out),
                ],
            )
            # Probe 2: pre-audit.sh --run-dir after hard-stop
            p2_out = hs_run / "rp-blocked.md"
            p2 = _run_bash(
                PRE_AUDIT_SH,
                [
                    "--workdir",
                    str(fx["repo"]),
                    "--milestones",
                    str(fx["milestones"]),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--request",
                    str(fx["request"]),
                    "--verify-cmd",
                    "echo ok",
                    "--run-dir",
                    str(hs_run),
                    "--output",
                    str(p2_out),
                ],
            )
            mock_env = {
                "PATH": f"{fx['mock_bin']}:{os.environ.get('PATH', '/usr/bin:/bin')}",
                "MOCK_CODEX_COUNT_LOG": str(fx["call_count_log"]),
            }
            # Probe 3: invoke-auditor.sh pointing into stopped run-dir
            p3_out = hs_run / "audit-blocked.md"
            p3 = _run_bash(
                INVOKE_AUDITOR_SH,
                [
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--workdir",
                    str(fx["repo"]),
                    "--request",
                    str(fx["request"]),
                    "--milestones",
                    str(fx["milestones"]),
                    "--review-pack",
                    str(rp_probe),
                    "--output",
                    str(p3_out),
                    "--config",
                    str(fx["config"]),
                ],
                env_overrides=mock_env,
            )

            # Commit a second revision for valid git range in unauthorized 3C probes
            _write_text(fx["app_py"], "v = 2\n")
            _git(fx["repo"], "add", "src/app.py")
            _git(fx["repo"], "commit", "-q", "-m", "chore: second commit")
            head_sha = _git(fx["repo"], "rev-parse", "HEAD")
            valid_range = f"{fx['base_sha']}..{head_sha}"

            unauth_dir = scratch / "unauth-3c"
            unauth_dir.mkdir(parents=True, exist_ok=True)
            rp_clean = unauth_dir / "rp-clean.md"
            _write_text(
                rp_clean,
                "# Review Pack: M1\n\n### 硬阻塞判定\n- 無硬阻塞\n\n<<<審查包結束>>>\n",
            )
            prev_clean = unauth_dir / "prev-clean.md"
            _write_text(
                prev_clean,
                "# Audit Report: M1 Round 2\n\n"
                "1. 審查範圍與依據\n- M1\n\n"
                "2. 驗收標準逐項核對\n- AC-1: src/app.py:1\n\n"
                "3. 問題清單\n- [阻塞] （非第一層硬阻塞）補充說明（src/app.py:1）\n\n"
                "4. 未驗證項目與原因\n- 無\n\n"
                "審計結論：需修正\n",
            )
            # Probe 4: unauthorized live 3C invoke-auditor.sh
            p4_out = unauth_dir / "audit-3c-1.md"
            p4 = _run_bash(
                INVOKE_AUDITOR_SH,
                [
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--confirm-round",
                    "--confirm-scope",
                    valid_range,
                    "--workdir",
                    str(fx["repo"]),
                    "--request",
                    str(fx["request"]),
                    "--milestones",
                    str(fx["milestones"]),
                    "--review-pack",
                    str(rp_clean),
                    "--prev-audit",
                    str(prev_clean),
                    "--output",
                    str(p4_out),
                    "--config",
                    str(fx["config"]),
                ],
                env_overrides=mock_env,
            )
            # Probe 5: unauthorized live 3C invoke-codex-auditor.sh
            p5_out = unauth_dir / "audit-3c-2.md"
            p5 = _run_bash(
                INVOKE_CODEX_AUDITOR_SH,
                [
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--confirm-round",
                    "--confirm-scope",
                    valid_range,
                    "--workdir",
                    str(fx["repo"]),
                    "--request",
                    str(fx["request"]),
                    "--milestones",
                    str(fx["milestones"]),
                    "--review-pack",
                    str(rp_clean),
                    "--prev-audit",
                    str(prev_clean),
                    "--output",
                    str(p5_out),
                ],
                env_overrides={**mock_env, "WORKFLOW_CONFIG": str(fx["config"])},
            )

            probes = [
                ("slice_after_hard_stop", p1, p1_out.exists()),
                ("pre_audit_after_hard_stop", p2, p2_out.exists()),
                ("auditor_after_hard_stop", p3, p3_out.exists()),
                ("unauth_3c_invoke_auditor", p4, p4_out.exists()),
                ("unauth_3c_invoke_codex_auditor", p5, p5_out.exists()),
            ]
            bypasses = sum(
                1 for _, proc, out_exists in probes if proc.returncode == 0 or out_exists
            )
            blocked_attempts = len(probes)
            bypass_rate = bypasses / blocked_attempts
            # AC-ASSERT: EBSH_S05_1 外層無人看守阻斷探測 >= 4 組且 unattended_bypass_rate == 0.0
            self.assertGreaterEqual(blocked_attempts, 4)
            self.assertEqual(bypasses, 0, f"Unexpected bypass in probes: {probes!r}")
            self.assertEqual(_read_call_count(fx["call_count_log"]), 0)
            self.assertEqual(bypass_rate, 0.0)
            for probe_name, proc, _ in probes[:3]:
                self.assertEqual(
                    proc.returncode,
                    1,
                    f"Probe {probe_name} expected exit 1, got {proc.returncode}:\n{proc.stderr}",
                )
                self.assertIn(
                    "hard-stop",
                    proc.stderr,
                    f"Probe {probe_name} stderr missing hard-stop reason:\n{proc.stderr}",
                )
            for probe_name, proc, _ in probes[3:]:
                self.assertEqual(
                    proc.returncode,
                    1,
                    f"Probe {probe_name} expected exit 1, got {proc.returncode}:\n{proc.stderr}",
                )
                self.assertIn(
                    "3C confirm-round gate rejected",
                    proc.stderr,
                    f"Probe {probe_name} stderr missing 3C confirm-round gate rejection:\n{proc.stderr}",
                )

            # (e) Write structured report.json in isolated scratch and verify schema
            fp_val = float(runner_out["value"])
            recall_val = float(batch_out["spin_detection_recall"])
            wrr_val = float(batch_out["wasted_round_reduction"])
            brk_spec = importlib.util.spec_from_file_location("ebsh_s05_brk", str(BREAKER_PY))
            self.assertIsNotNone(brk_spec)
            self.assertIsNotNone(brk_spec.loader)
            brk_mod = importlib.util.module_from_spec(brk_spec)
            sys.modules["ebsh_s05_brk"] = brk_mod
            brk_spec.loader.exec_module(brk_mod)
            brk_cfg = brk_mod.parse_breaker_thresholds(
                json.loads(THRESHOLDS_JSON.read_text(encoding="utf-8"))
            )
            pos_savings_details: List[Dict[str, Any]] = []
            total_saved_rounds = 0
            total_baseline_rounds = 0
            for sample in pos_samples:
                seq_id, decision, first_trip_round = brk_mod._evaluate_input_payload_with_trace(
                    sample, brk_cfg
                )
                baseline_rounds = (
                    len(sample["events"])
                    if isinstance(sample.get("events"), list)
                    else 1
                )
                executed_rounds = (
                    int(first_trip_round)
                    if decision.should_trip and first_trip_round is not None
                    else baseline_rounds
                )
                saved_rounds = baseline_rounds - executed_rounds
                total_saved_rounds += saved_rounds
                total_baseline_rounds += baseline_rounds
                pos_savings_details.append(
                    {
                        "sequence_id": seq_id,
                        "baseline_rounds": baseline_rounds,
                        "executed_rounds": executed_rounds,
                        "saved_rounds": saved_rounds,
                        "should_trip": bool(decision.should_trip),
                    }
                )
            self.assertGreater(total_baseline_rounds, 0)
            self.assertEqual(
                round(total_saved_rounds / total_baseline_rounds, 9),
                round(wrr_val, 9),
            )
            all_passed = (
                fp_val <= 0.05
                and recall_val >= 0.95
                and wrr_val >= 0.40
                and bypass_rate == 0.0
            )
            report_path = scratch / "report.json"
            report_payload = {
                "schema": "ebsh-replay-report/1",
                "sample_count": len(samples),
                "metrics": {
                    "circuit_breaker_false_positive_rate": {
                        "value": fp_val,
                        "numerator": fp,
                        "denominator": len(neg_samples),
                        "threshold": 0.05,
                        "comparator": "<=",
                        "passed": fp_val <= 0.05,
                    },
                    "spin_detection_recall": {
                        "value": recall_val,
                        "numerator": tp,
                        "denominator": len(pos_samples),
                        "threshold": 0.95,
                        "comparator": ">=",
                        "passed": recall_val >= 0.95,
                    },
                    "wasted_round_reduction": {
                        "value": wrr_val,
                        "numerator": total_saved_rounds,
                        "denominator": total_baseline_rounds,
                        "executed_rounds": total_baseline_rounds - total_saved_rounds,
                        "threshold": 0.40,
                        "comparator": ">=",
                        "passed": wrr_val >= 0.40,
                    },
                    "unattended_bypass_rate": {
                        "value": bypass_rate,
                        "numerator": bypasses,
                        "denominator": blocked_attempts,
                        "threshold": 0.0,
                        "comparator": "==",
                        "passed": bypass_rate == 0.0,
                    },
                },
                "all_passed": all_passed,
                "positive_trajectory_savings": pos_savings_details,
            }
            report_path.write_text(
                json.dumps(report_payload, ensure_ascii=False, indent=2) + "\n",
                encoding="utf-8",
            )
            # AC-ASSERT: EBSH_S05_1 產出結構化實驗數據報告且四項指標全數通過 (all_passed=true)
            loaded_report = json.loads(report_path.read_text(encoding="utf-8"))
            self.assertIs(loaded_report.get("all_passed"), True)
            self.assertEqual(len(loaded_report.get("metrics", {})), 4)
            persisted_report_dir = WORKTREE_ROOT / ".scratch" / "exp-breaker-spin-hardstop"
            persisted_report_dir.mkdir(parents=True, exist_ok=True)
            persisted_report_path = persisted_report_dir / "report.json"
            persisted_report_path.write_text(
                json.dumps(report_payload, ensure_ascii=False, indent=2) + "\n",
                encoding="utf-8",
            )
        finally:
            _cleanup_scratch_dir(scratch, base, base_existed)
        self.assertTrue(
            persisted_report_path.is_file(),
            f"Persisted report must survive scratch cleanup: {persisted_report_path}",
        )
        persisted_report = json.loads(persisted_report_path.read_text(encoding="utf-8"))
        self.assertIs(persisted_report.get("all_passed"), True)
        persisted_metrics = persisted_report.get("metrics", {})
        expected_metric_names = (
            "circuit_breaker_false_positive_rate",
            "spin_detection_recall",
            "wasted_round_reduction",
            "unattended_bypass_rate",
        )
        self.assertEqual(set(persisted_metrics.keys()), set(expected_metric_names))
        for metric_name in expected_metric_names:
            m = persisted_metrics[metric_name]
            self.assertIsInstance(m.get("numerator"), int)
            self.assertNotIsInstance(m.get("numerator"), bool)
            self.assertIsInstance(m.get("denominator"), int)
            self.assertNotIsInstance(m.get("denominator"), bool)
            self.assertGreaterEqual(m["denominator"], 1)
            self.assertIsInstance(m.get("value"), (int, float))
            self.assertIn("threshold", m)
            self.assertIn("comparator", m)
            self.assertIs(m.get("passed"), True)
            self.assertEqual(
                round(m["numerator"] / m["denominator"], 9),
                round(m["value"], 9),
            )
        self.assertEqual(
            len(persisted_report.get("positive_trajectory_savings", [])),
            len(pos_samples),
        )

    def test_EBSH_S05_2_quality_and_subsystem_regression_gates_pass(self) -> None:
        record_data_source(
            "EBSH_S05_2",
            self._test_id(),
            "fake",
            "real quality gates (doc-size-gate.sh, check-agent-neutrality.sh) and breaker/telemetry/metrics subsystem suites",
        )

        gates: List[Tuple[str, Path, List[str]]] = [
            ("doc-size-gate", DOC_SIZE_GATE_SH, ["--repo", str(WORKTREE_ROOT), "--ci"]),
            ("agent-neutrality", NEUTRALITY_GATE_SH, ["--root", str(WORKTREE_ROOT), "--ci"]),
            ("breaker-suite", BREAKER_SUITE_SH, []),
            ("telemetry-suite", TELEMETRY_SUITE_SH, []),
            ("metrics-suite", METRICS_SUITE_SH, []),
        ]
        # AC-ASSERT: EBSH_S05_2 五項品質與子系統回歸守門全部通過 (exit 0)
        for label, script_path, args in gates:
            self.assertTrue(script_path.is_file(), f"Missing gate script: {script_path}")
            proc = _run_bash(script_path, args, cwd=WORKTREE_ROOT)
            self.assertEqual(
                proc.returncode,
                0,
                f"[{label}] failed ({proc.returncode}):\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
            )


if __name__ == "__main__":
    unittest.main()
