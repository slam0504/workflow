#!/usr/bin/env python3
"""BDD acceptance tests for workflow-l0-gates Phase 2 (WFL0_S03..S04)."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

from _wfl0_helpers import REPO_ROOT, clean_subprocess_env, record_data_source

TW_SCRIPTS = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts"
L0_STATE_GATE = TW_SCRIPTS / "l0-state-gate.py"
INVOKE_AUDITOR = TW_SCRIPTS / "invoke-auditor.sh"
CHECK_ARTIFACTS = TW_SCRIPTS / "check-artifacts.sh"


def _bash_bin() -> str:
    if os.name != "nt" and os.path.exists("/bin/bash"):
        return "/bin/bash"
    return shutil.which("bash") or "/bin/bash"


def _run_cmd(
    cmd: List[str],
    cwd: Path,
    env_overrides: Optional[Dict[str, str]] = None,
) -> subprocess.CompletedProcess:
    return subprocess.run(
        cmd,
        cwd=str(cwd),
        env=clean_subprocess_env(env_overrides),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _run_gate(
    args: List[str],
    cwd: Optional[Path] = None,
) -> subprocess.CompletedProcess:
    return _run_cmd(
        [sys.executable, "-B", str(L0_STATE_GATE), *args],
        cwd=cwd or REPO_ROOT,
    )


def _parse_json(proc: subprocess.CompletedProcess, label: str) -> Dict[str, Any]:
    try:
        data = json.loads(proc.stdout)
    except json.JSONDecodeError as exc:
        raise AssertionError(
            f"{label}: invalid JSON on stdout (rc={proc.returncode}): {exc}\n"
            f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        ) from exc
    if not isinstance(data, dict):
        raise AssertionError(f"{label}: expected JSON object, got {type(data).__name__}")
    return data


def _write_file(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(content.encode("utf-8"))


def _git(repo: Path, *args: str) -> subprocess.CompletedProcess:
    proc = _run_cmd(["git", *args], cwd=repo)
    if proc.returncode != 0:
        raise AssertionError(
            f"git {' '.join(args)} failed ({proc.returncode}):\n"
            f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc


def _init_git_repo(repo: Path) -> None:
    repo.mkdir(parents=True, exist_ok=True)
    _git(repo, "init", "-q")
    _git(repo, "checkout", "-q", "-b", "main")
    _git(repo, "config", "user.name", "Test User")
    _git(repo, "config", "user.email", "test@example.com")
    _git(repo, "config", "commit.gpgsign", "false")


def _write_mock_roles_conf(path: Path) -> None:
    _write_file(
        path,
        (
            "# workflow roles configuration\n"
            "version=1\n"
            f"repo_root={REPO_ROOT}\n"
            "agents=agy,claude,codex\n"
            "role.host=agy\n"
            "role.planner=claude\n"
            "role.auditor=codex\n"
            "skills=teamwork-workflow\n"
        ),
    )


def _make_milestones_md(items: List[Tuple[str, str, str]]) -> str:
    """Build a valid milestones.md from (id, title, deps_text) tuples."""
    lines = [
        "# Milestones: demo",
        "Plan-Audit-Status: reviewed",
        "",
        "## 規劃總覽",
        "Demo overview.",
        "",
        "## 介面契約與共用規範",
        "Demo contract.",
        "",
        "## 里程碑清單",
        "",
    ]
    for ms_id, title, deps in items:
        lines.extend(
            [
                f"### {ms_id}: {title}",
                f"- **目標**：{title}",
                f"- **前置依賴**：{deps}",
                "- **子任務**：",
                f"  - [ ] 實作 {ms_id}",
                "- **自動化驗收指令**：`echo ok`",
                "",
            ]
        )
    lines.extend(["## 平行工作軌與風險控管", "Demo risks.", ""])
    return "\n".join(lines)


def _make_progress_md(
    rows: List[Tuple[str, str, int, str]],
    dispatches: int = 0,
    gen: int = 1,
    status: str = "running",
) -> str:
    """Build a valid progress.md from (id, status, round, tier) rows."""
    lines = [
        "# Progress: demo",
        "",
        "- **Updated-At**: 2026-12-13 09:00:00",
        f"- **Current-Orchestrator-Gen**: {gen}",
        f"- **Subagent-Dispatches-In-Gen**: {dispatches}",
        f"- **Status**: {status}",
        "- **Plan-Audit-Status**: reviewed",
        "",
        "## 里程碑狀態",
        "| Milestone | 狀態 | 當前輪次 | Builder Tier | 審計報告 | 備註 |",
        "|---|---|---|---|---|---|",
    ]
    for ms_id, st, rnd, tier in rows:
        lines.append(f"| {ms_id} | {st} | {rnd} | {tier} | - | - |")
    lines.append("")
    return "\n".join(lines)


def _setup_auditor_fixtures(tmp: Path) -> Dict[str, Path]:
    repo = tmp / "work"
    _init_git_repo(repo)
    _write_file(repo / "src" / "app.py", "def run() -> int:\n    return 1\n")
    _git(repo, "add", "src/app.py")
    _git(repo, "commit", "-q", "-m", "chore: base")

    req = tmp / "request.md"
    _write_file(
        req,
        (
            "# Request: demo\n\n"
            "## 目標\n- demo\n\n"
            "## 非目標\n- none\n\n"
            "## 邊界條件與限制\n- none\n\n"
            "## 可驗證驗收標準\n- [ ] AC-1: ok\n"
        ),
    )

    ms = tmp / "milestones.md"
    _write_file(
        ms,
        _make_milestones_md(
            [
                ("M1", "Docs 1", "無"),
                ("M2", "Docs 2", "M1"),
                ("M3", "Core", "M2"),
            ]
        ),
    )

    cfg = tmp / "roles.conf"
    _write_mock_roles_conf(cfg)

    return {
        "repo": repo,
        "request": req,
        "milestones": ms,
        "config": cfg,
        "output": tmp / "out" / "audit.md",
    }


class WorkflowL0GatesP2BddTests(unittest.TestCase):
    """BDD acceptance tests for WFL0_S03 and WFL0_S04."""

    def _test_id(self) -> str:
        return (
            "test_workflow_l0_gates_p2_bdd."
            f"WorkflowL0GatesP2BddTests::{self._testMethodName}"
        )

    def test_WFL0_S03_1_route_plan_milestone_count_and_dag_parallel_tracks(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S03_1",
            self._test_id(),
            "fake",
            "synthetic temp milestones.md files covering 2-linear, 2-parallel, 3-linear, --high-coupling, and 5-milestone DAG",
        )
        self.assertTrue(
            L0_STATE_GATE.is_file(),
            f"missing script: {L0_STATE_GATE}",
        )
        self.assertTrue(
            os.access(L0_STATE_GATE, os.X_OK),
            f"script not executable: {L0_STATE_GATE}",
        )

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)

            ms_2_lin = tmp / "ms-2-linear.md"
            _write_file(
                ms_2_lin,
                _make_milestones_md([("M1", "Init", "無"), ("M2", "Build", "M1")]),
            )
            p_2_lin = _run_gate(["route-plan", "--milestones", str(ms_2_lin)])
            self.assertEqual(p_2_lin.returncode, 0, p_2_lin.stderr)
            d_2_lin = _parse_json(p_2_lin, "2-linear")

            ms_2_par = tmp / "ms-2-parallel.md"
            _write_file(
                ms_2_par,
                _make_milestones_md([("M1", "Track A", "無"), ("M2", "Track B", "none")]),
            )
            p_2_par = _run_gate(["route-plan", "--milestones", str(ms_2_par)])
            self.assertEqual(p_2_par.returncode, 0, p_2_par.stderr)
            d_2_par = _parse_json(p_2_par, "2-parallel")

            ms_3_lin = tmp / "ms-3-linear.md"
            _write_file(
                ms_3_lin,
                _make_milestones_md(
                    [
                        ("M1", "Base", "無"),
                        ("M2", "Mid", "M1"),
                        ("M2.5", "Insert", "M2"),
                    ]
                ),
            )
            p_3_lin = _run_gate(["route-plan", "--milestones", str(ms_3_lin)])
            self.assertEqual(p_3_lin.returncode, 0, p_3_lin.stderr)
            d_3_lin = _parse_json(p_3_lin, "3-linear")

            p_3_hc = _run_gate(
                ["route-plan", "--milestones", str(ms_3_lin), "--high-coupling"]
            )
            self.assertEqual(p_3_hc.returncode, 0, p_3_hc.stderr)
            d_3_hc = _parse_json(p_3_hc, "3-high-coupling")

            ms_5 = tmp / "ms-5.md"
            _write_file(
                ms_5,
                _make_milestones_md(
                    [
                        ("M1", "Foundation", "無"),
                        ("M2", "Backend", "M1"),
                        ("M3", "Frontend", "M1"),
                        ("M4", "Integrate", "M2、M3"),
                        ("M5", "Release", "M4"),
                    ]
                ),
            )
            p_5 = _run_gate(["route-plan", "--milestones", str(ms_5)])
            self.assertEqual(p_5.returncode, 0, p_5.stderr)
            d_5 = _parse_json(p_5, "5-milestones")

            # AC-ASSERT: WFL0_S03_1 2 個線性回傳 sentinel_inline；2 個平行或 3 個以上回傳 orchestrator（default）；5 個或 --high-coupling 回傳 high
            self.assertEqual(d_2_lin["gate"], "route-plan")
            self.assertTrue(d_2_lin["ok"])
            self.assertEqual(d_2_lin["milestone_count"], 2)
            self.assertFalse(d_2_lin["has_parallel_tracks"])
            self.assertEqual(d_2_lin["parallel_groups"], [["M1"], ["M2"]])
            self.assertEqual(d_2_lin["orchestrator_mode"], "sentinel_inline")

            self.assertTrue(d_2_par["ok"])
            self.assertEqual(d_2_par["milestone_count"], 2)
            self.assertTrue(d_2_par["has_parallel_tracks"])
            self.assertEqual(d_2_par["parallel_groups"], [["M1", "M2"]])
            self.assertEqual(d_2_par["orchestrator_mode"], "orchestrator")
            self.assertEqual(d_2_par["orchestrator_tier"], "default")

            self.assertTrue(d_3_lin["ok"])
            self.assertEqual(d_3_lin["milestone_count"], 3)
            self.assertFalse(d_3_lin["has_parallel_tracks"])
            self.assertEqual(d_3_lin["parallel_groups"], [["M1"], ["M2"], ["M2.5"]])
            self.assertEqual(d_3_lin["orchestrator_mode"], "orchestrator")
            self.assertEqual(d_3_lin["orchestrator_tier"], "default")

            self.assertEqual(d_3_hc["orchestrator_mode"], "orchestrator")
            self.assertEqual(d_3_hc["orchestrator_tier"], "high")

            self.assertTrue(d_5["ok"])
            self.assertEqual(d_5["milestone_count"], 5)
            self.assertTrue(d_5["has_parallel_tracks"])
            self.assertEqual(
                d_5["parallel_groups"], [["M1"], ["M2", "M3"], ["M4"], ["M5"]]
            )
            self.assertEqual(d_5["orchestrator_mode"], "orchestrator")
            self.assertEqual(d_5["orchestrator_tier"], "high")

    def test_WFL0_S03_2_single_non_skip_milestone_routes_to_final_and_blocks_milestone_mode(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S03_2",
            self._test_id(),
            "fake",
            "synthetic temp milestones.md, progress.md (1 vs 2 non-skip), and invoke-auditor.sh --dry-run",
        )
        self.assertTrue(L0_STATE_GATE.is_file(), f"missing script: {L0_STATE_GATE}")

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            fx = _setup_auditor_fixtures(tmp)

            prog_single = tmp / "progress-single.md"
            _write_file(
                prog_single,
                _make_progress_md(
                    [
                        ("M1", "skipped-audit", 0, "fast"),
                        ("M2", "skipped-audit", 0, "fast"),
                        ("M3", "running", 1, "fast"),
                    ]
                ),
            )
            prog_multi = tmp / "progress-multi.md"
            _write_file(
                prog_multi,
                _make_progress_md(
                    [
                        ("M1", "skipped-audit", 0, "fast"),
                        ("M2", "passed", 1, "fast"),
                        ("M3", "running", 1, "fast"),
                    ]
                ),
            )

            p_route_single = _run_gate(
                [
                    "audit-route",
                    "--milestones",
                    str(fx["milestones"]),
                    "--progress",
                    str(prog_single),
                ]
            )
            self.assertEqual(p_route_single.returncode, 0, p_route_single.stderr)
            d_single = _parse_json(p_route_single, "audit-route-single")

            p_route_multi = _run_gate(
                [
                    "audit-route",
                    "--milestones",
                    str(fx["milestones"]),
                    "--progress",
                    str(prog_multi),
                ]
            )
            self.assertEqual(p_route_multi.returncode, 0, p_route_multi.stderr)
            d_multi = _parse_json(p_route_multi, "audit-route-multi")

            common_auditor = [
                _bash_bin(),
                str(INVOKE_AUDITOR),
                "--mode",
                "milestone",
                "--milestone",
                "M3",
                "--round",
                "1",
                "--workdir",
                str(fx["repo"]),
                "--request",
                str(fx["request"]),
                "--milestones",
                str(fx["milestones"]),
                "--output",
                str(fx["output"]),
                "--config",
                str(fx["config"]),
                "--dry-run",
            ]
            p_aud_block = _run_cmd(
                [*common_auditor, "--progress", str(prog_single)], cwd=REPO_ROOT
            )
            p_aud_allow = _run_cmd(
                [*common_auditor, "--progress", str(prog_multi)], cwd=REPO_ROOT
            )

            # AC-ASSERT: WFL0_S03_2 僅剩 1 個非 skip 時 audit-route 回傳 final 且 invoke-auditor.sh --mode milestone --progress 阻斷提示改走 --mode final；大於 1 個時回傳 milestone 並放行
            self.assertEqual(d_single["gate"], "audit-route")
            self.assertTrue(d_single["ok"])
            self.assertEqual(d_single["non_skip_milestones"], ["M3"])
            self.assertEqual(d_single["audit_mode"], "final")
            self.assertTrue(d_single["skip_milestone_audit"])

            self.assertEqual(
                p_aud_block.returncode,
                1,
                f"expected block exit 1:\nSTDOUT:\n{p_aud_block.stdout}\nSTDERR:\n{p_aud_block.stderr}",
            )
            self.assertIn("--mode final", p_aud_block.stderr)
            self.assertNotIn("[DRY-RUN]", p_aud_block.stdout)

            self.assertTrue(d_multi["ok"])
            self.assertEqual(d_multi["non_skip_milestones"], ["M2", "M3"])
            self.assertEqual(d_multi["audit_mode"], "milestone")
            self.assertFalse(d_multi["skip_milestone_audit"])

            self.assertEqual(
                p_aud_allow.returncode,
                0,
                f"expected allow exit 0:\nSTDOUT:\n{p_aud_allow.stdout}\nSTDERR:\n{p_aud_allow.stderr}",
            )
            self.assertIn("[DRY-RUN] mode:       milestone", p_aud_allow.stdout)

    def test_WFL0_S03_3_escalation_ladder_fast_default_high_and_round3_flag(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S03_3",
            self._test_id(),
            "fake",
            "synthetic temp progress.md files testing escalation across round=1/2/3 and fast/default/high",
        )
        self.assertTrue(L0_STATE_GATE.is_file(), f"missing script: {L0_STATE_GATE}")

        cases = [
            ("r1-fast", 1, "fast", "fast", False, False),
            ("r2-fast", 2, "fast", "default", True, False),
            ("r2-default", 2, "default", "high", True, False),
            ("r3-high", 3, "high", "high", False, True),
        ]
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            # AC-ASSERT: WFL0_S03_3 round=1 維持 fast；round=2 依 fast -> default -> high 升級；high 不再升且 round >= 3 標記 confirm_round_eligible_round: true
            for label, rnd, cur_tier, exp_tier, exp_esc, exp_3c in cases:
                prog = tmp / f"progress-{label}.md"
                _write_file(prog, _make_progress_md([("M1", "running", rnd, cur_tier)]))
                proc = _run_gate(
                    ["escalation", "--progress", str(prog), "--milestone", "M1"]
                )
                self.assertEqual(proc.returncode, 0, f"{label}: {proc.stderr}")
                data = _parse_json(proc, label)
                self.assertEqual(data["gate"], "escalation")
                self.assertTrue(data["ok"])
                self.assertEqual(data["milestone"], "M1")
                self.assertEqual(data["round"], rnd)
                self.assertEqual(data["current_tier"], cur_tier)
                self.assertEqual(data["recommended_tier"], exp_tier, label)
                self.assertEqual(data["escalated"], exp_esc, label)
                self.assertEqual(
                    data["confirm_round_eligible_round"], exp_3c, label
                )

    def test_WFL0_S04_1_succession_four_thresholds_and_handover_skeleton(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S04_1",
            self._test_id(),
            "fake",
            "synthetic temp progress.md files exercising below-threshold, all 4 succession thresholds, and --skeleton",
        )
        self.assertTrue(L0_STATE_GATE.is_file(), f"missing script: {L0_STATE_GATE}")

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)

            p_none_f = tmp / "prog-none.md"
            _write_file(
                p_none_f,
                _make_progress_md(
                    [
                        ("M1", "passed", 1, "fast"),
                        ("M2", "skipped-audit", 0, "fast"),
                        ("M3", "running", 1, "fast"),
                    ],
                    dispatches=8,
                ),
            )
            r_none = _run_gate(
                ["succession", "--progress", str(p_none_f), "--context-pct", "55.0"]
            )
            self.assertEqual(r_none.returncode, 0, r_none.stderr)
            d_none = _parse_json(r_none, "below-thresholds")

            p_light_f = tmp / "prog-light.md"
            _write_file(
                p_light_f,
                _make_progress_md(
                    [
                        ("M1", "passed", 1, "fast"),
                        ("M2", "passed", 1, "fast"),
                        ("M3", "skipped-audit", 0, "fast"),
                        ("M4", "running", 1, "fast"),
                    ],
                    dispatches=4,
                ),
            )
            r_light = _run_gate(["succession", "--progress", str(p_light_f)])
            self.assertEqual(r_light.returncode, 0, r_light.stderr)
            d_light = _parse_json(r_light, "light-3-completed")

            r_heavy = _run_gate(
                [
                    "succession",
                    "--progress",
                    str(p_none_f),
                    "--milestone-weight",
                    "heavy",
                ]
            )
            self.assertEqual(r_heavy.returncode, 0, r_heavy.stderr)
            d_heavy = _parse_json(r_heavy, "heavy-2-completed")

            p_disp_f = tmp / "prog-dispatches.md"
            _write_file(
                p_disp_f,
                _make_progress_md(
                    [("M1", "passed", 1, "fast"), ("M2", "running", 1, "fast")],
                    dispatches=9,
                ),
            )
            r_disp = _run_gate(["succession", "--progress", str(p_disp_f)])
            self.assertEqual(r_disp.returncode, 0, r_disp.stderr)
            d_disp = _parse_json(r_disp, "dispatches-9")

            p_rej_f = tmp / "prog-rejected.md"
            _write_file(
                p_rej_f,
                _make_progress_md(
                    [("M1", "passed", 1, "fast"), ("M2", "running", 2, "default")],
                    dispatches=3,
                ),
            )
            r_rej = _run_gate(["succession", "--progress", str(p_rej_f)])
            self.assertEqual(r_rej.returncode, 0, r_rej.stderr)
            d_rej = _parse_json(r_rej, "rejected-ge-2")

            p_ctx_f = tmp / "prog-ctx.md"
            _write_file(
                p_ctx_f,
                _make_progress_md(
                    [("M1", "running", 1, "fast")],
                    dispatches=2,
                    gen=2,
                ),
            )
            r_ctx = _run_gate(
                [
                    "succession",
                    "--progress",
                    str(p_ctx_f),
                    "--context-pct",
                    "56",
                    "--skeleton",
                ]
            )
            self.assertEqual(r_ctx.returncode, 0, r_ctx.stderr)
            d_ctx = _parse_json(r_ctx, "context-56-skeleton")

            # AC-ASSERT: WFL0_S04_1 未達標回傳 should_handover: false；四項各自觸發皆回傳 should_handover: true 與精確原因清單，且 --skeleton 產出合法 handover.md 骨架
            self.assertEqual(d_none["gate"], "succession")
            self.assertFalse(d_none["should_handover"])
            self.assertEqual(d_none["triggered_reasons"], [])

            self.assertTrue(d_light["should_handover"])
            self.assertEqual(
                d_light["triggered_reasons"], ["completed_milestones_threshold"]
            )

            self.assertTrue(d_heavy["should_handover"])
            self.assertEqual(
                d_heavy["triggered_reasons"], ["completed_milestones_threshold"]
            )

            self.assertTrue(d_disp["should_handover"])
            self.assertEqual(
                d_disp["triggered_reasons"], ["subagent_dispatches_over_8"]
            )

            self.assertTrue(d_rej["should_handover"])
            self.assertEqual(
                d_rej["triggered_reasons"], ["milestone_rejected_ge_2"]
            )

            self.assertTrue(d_ctx["should_handover"])
            self.assertEqual(
                d_ctx["triggered_reasons"], ["context_pct_over_55"]
            )
            skeleton = d_ctx.get("handover_skeleton", "")
            self.assertIn("# Handover: Generation 2 -> 3", skeleton)
            for heading in (
                "## 已完成里程碑與證據",
                "## 未完成里程碑",
                "## 當前工作樹與環境狀態",
                "## 已知地雷與決策紀錄",
                "## 下一步精確指令",
            ):
                self.assertIn(heading, skeleton)

            handover_file = tmp / "handover.md"
            _write_file(handover_file, skeleton)
            chk = _run_cmd(
                [_bash_bin(), str(CHECK_ARTIFACTS), "handover", str(handover_file)],
                cwd=REPO_ROOT,
            )
            self.assertEqual(chk.returncode, 0, f"{chk.stdout}\n{chk.stderr}")

    def test_WFL0_S04_2_confirm_gate_and_invoke_auditor_enforce_3c_four_conditions(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S04_2",
            self._test_id(),
            "fake",
            "synthetic temp git repo, review-pack, prev-audit, confirm-gate, and invoke-auditor.sh --enforce-3c-gate",
        )
        self.assertTrue(L0_STATE_GATE.is_file(), f"missing script: {L0_STATE_GATE}")

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            fx = _setup_auditor_fixtures(tmp)
            repo = fx["repo"]
            base_sha = _git(repo, "rev-parse", "HEAD").stdout.strip()
            _write_file(repo / "src" / "app.py", "def run() -> int:\n    return 2\n")
            _git(repo, "add", "src/app.py")
            _git(repo, "commit", "-q", "-m", "fix: round 3 patch")
            head_sha = _git(repo, "rev-parse", "HEAD").stdout.strip()
            valid_range = f"{base_sha}..{head_sha}"

            rp_ok = tmp / "review-pack-ok.md"
            _write_file(
                rp_ok,
                (
                    "# Review Pack: M3 (Round 3)\n\n"
                    "## 審查範圍\n- 目標里程碑：M3（第 3 輪）\n\n"
                    "## 純事實清單\n### 硬阻塞判定\n- 無硬阻塞\n\n"
                    "<<<審查包結束>>>\n"
                ),
            )
            rp_bad = tmp / "review-pack-blocked.md"
            _write_file(
                rp_bad,
                (
                    "# Review Pack: M3 (Round 3)\n\n"
                    "## 審查範圍\n- 目標里程碑：M3（第 3 輪）\n\n"
                    "## 純事實清單\n### 硬阻塞判定\n"
                    "- [硬阻塞:驗收指令失敗] `pytest` exit 1\n\n"
                    "<<<審查包結束>>>\n"
                ),
            )

            prev_ok = tmp / "audit-m3-r2-tier2.md"
            _write_file(
                prev_ok,
                (
                    "# Audit Report: M3 Round 2\n\n"
                    "## 問題清單\n"
                    "- [阻塞] （第二層）錯誤提示文字未列出建議指令（src/app.py:1）\n\n"
                    "審計結論：需修正\n"
                ),
            )
            prev_t1 = tmp / "audit-m3-r2-tier1.md"
            _write_file(
                prev_t1,
                (
                    "# Audit Report: M3 Round 2\n\n"
                    "## 問題清單\n"
                    "- [阻塞] 測試失敗：自動化單元測試未通過（證據：`pytest` exit 1）\n\n"
                    "審計結論：需修正\n"
                ),
            )

            # Direct confirm-gate checks
            g_pass = _run_gate(
                [
                    "confirm-gate",
                    "--round",
                    "3",
                    "--review-pack",
                    str(rp_ok),
                    "--prev-audit",
                    str(prev_ok),
                    "--confirm-scope",
                    valid_range,
                    "--workdir",
                    str(repo),
                    "--user-authorized",
                ]
            )
            self.assertEqual(g_pass.returncode, 0, f"{g_pass.stdout}\n{g_pass.stderr}")
            d_pass = _parse_json(g_pass, "confirm-gate-pass")

            g_file_scope = _run_gate(
                [
                    "confirm-gate",
                    "--round",
                    "3",
                    "--review-pack",
                    str(rp_ok),
                    "--prev-audit",
                    str(prev_ok),
                    "--confirm-scope",
                    "src/app.py",
                    "--workdir",
                    str(repo),
                    "--user-authorized",
                ]
            )
            self.assertEqual(
                g_file_scope.returncode, 0, f"{g_file_scope.stdout}\n{g_file_scope.stderr}"
            )

            gate_failures = [
                (
                    "missing-user-auth",
                    "user_authorized",
                    [
                        "confirm-gate",
                        "--round",
                        "3",
                        "--review-pack",
                        str(rp_ok),
                        "--prev-audit",
                        str(prev_ok),
                        "--confirm-scope",
                        valid_range,
                        "--workdir",
                        str(repo),
                    ],
                ),
                (
                    "blocked-review-pack",
                    "review_pack_clean",
                    [
                        "confirm-gate",
                        "--round",
                        "3",
                        "--review-pack",
                        str(rp_bad),
                        "--prev-audit",
                        str(prev_ok),
                        "--confirm-scope",
                        valid_range,
                        "--workdir",
                        str(repo),
                        "--user-authorized",
                    ],
                ),
                (
                    "tier1-prev-audit",
                    "prev_audit_no_tier1_blocker",
                    [
                        "confirm-gate",
                        "--round",
                        "3",
                        "--review-pack",
                        str(rp_ok),
                        "--prev-audit",
                        str(prev_t1),
                        "--confirm-scope",
                        valid_range,
                        "--workdir",
                        str(repo),
                        "--user-authorized",
                    ],
                ),
                (
                    "wrong-round",
                    "round_is_3",
                    [
                        "confirm-gate",
                        "--round",
                        "2",
                        "--review-pack",
                        str(rp_ok),
                        "--prev-audit",
                        str(prev_ok),
                        "--confirm-scope",
                        valid_range,
                        "--workdir",
                        str(repo),
                        "--user-authorized",
                    ],
                ),
                (
                    "invalid-scope",
                    "confirm_scope_valid",
                    [
                        "confirm-gate",
                        "--round",
                        "3",
                        "--review-pack",
                        str(rp_ok),
                        "--prev-audit",
                        str(prev_ok),
                        "--confirm-scope",
                        "deadbeef..cafebabe",
                        "--workdir",
                        str(repo),
                        "--user-authorized",
                    ],
                ),
            ]

            # AC-ASSERT: WFL0_S04_2 confirm-gate 四項資格全齊回傳 exit 0；任一缺失或違規回傳 exit 1 並列出 failed_checks
            self.assertEqual(d_pass["gate"], "confirm-gate")
            self.assertTrue(d_pass["ok"])
            self.assertEqual(d_pass["failed_checks"], [])

            for label, exp_check, args in gate_failures:
                proc = _run_gate(args)
                self.assertEqual(
                    proc.returncode,
                    1,
                    f"{label} expected exit 1:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )
                data = _parse_json(proc, label)
                self.assertFalse(data["ok"], label)
                self.assertIn(exp_check, data["failed_checks"], label)

            # invoke-auditor.sh --confirm-round --enforce-3c-gate checks
            def _auditor_3c(
                round_val: str = "3",
                review_pack: Optional[Path] = rp_ok,
                prev_audit: Optional[Path] = prev_ok,
                scope: str = valid_range,
                user_auth: bool = True,
            ) -> subprocess.CompletedProcess:
                cmd = [
                    _bash_bin(),
                    str(INVOKE_AUDITOR),
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M3",
                    "--round",
                    round_val,
                    "--confirm-round",
                    "--confirm-scope",
                    scope,
                    "--enforce-3c-gate",
                    "--workdir",
                    str(repo),
                    "--request",
                    str(fx["request"]),
                    "--milestones",
                    str(fx["milestones"]),
                    "--output",
                    str(fx["output"]),
                    "--config",
                    str(fx["config"]),
                    "--dry-run",
                ]
                if review_pack is not None:
                    cmd.extend(["--review-pack", str(review_pack)])
                if prev_audit is not None:
                    cmd.extend(["--prev-audit", str(prev_audit)])
                if user_auth:
                    cmd.append("--user-authorized")
                return _run_cmd(cmd, cwd=REPO_ROOT)

            aud_ok = _auditor_3c()
            # AC-ASSERT: WFL0_S04_2 invoke-auditor.sh --confirm-round --enforce-3c-gate 四項齊全於 --dry-run 回傳 exit 0；任一不符皆阻斷回傳非 0
            self.assertEqual(
                aud_ok.returncode,
                0,
                f"expected 3C pass:\nSTDOUT:\n{aud_ok.stdout}\nSTDERR:\n{aud_ok.stderr}",
            )
            self.assertIn("[DRY-RUN] confirm-round: 1", aud_ok.stdout)

            aud_fail_cases = [
                ("no-user-auth", _auditor_3c(user_auth=False)),
                ("blocked-rp", _auditor_3c(review_pack=rp_bad)),
                ("tier1-prev", _auditor_3c(prev_audit=prev_t1)),
                ("round-2", _auditor_3c(round_val="2")),
                ("bad-scope", _auditor_3c(scope="deadbeef..cafebabe")),
            ]
            for label, proc in aud_fail_cases:
                self.assertNotEqual(
                    proc.returncode,
                    0,
                    f"{label} should be blocked:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )
                self.assertNotIn("[DRY-RUN]", proc.stdout, label)

    def test_WFL0_S04_3_invoke_auditor_compat_without_enforce_and_invalid_round_rejected(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S04_3",
            self._test_id(),
            "fake",
            "synthetic temp workdir and mock config verifying backward-compat 3C without --enforce-3c-gate and invalid round rejection",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            fx = _setup_auditor_fixtures(tmp)

            base = [
                _bash_bin(),
                str(INVOKE_AUDITOR),
                "--mode",
                "milestone",
                "--milestone",
                "M1",
                "--workdir",
                str(fx["repo"]),
                "--request",
                str(fx["request"]),
                "--milestones",
                str(fx["milestones"]),
                "--output",
                str(fx["output"]),
                "--config",
                str(fx["config"]),
                "--dry-run",
            ]

            p_compat = _run_cmd(
                [
                    *base,
                    "--round",
                    "3",
                    "--confirm-round",
                    "--confirm-scope",
                    "abc..def",
                ],
                cwd=REPO_ROOT,
            )
            # AC-ASSERT: WFL0_S04_3 不帶 --enforce-3c-gate 且 --round 3 維持與既有 test-entries.sh 相容回傳 exit 0
            self.assertEqual(
                p_compat.returncode,
                0,
                f"compat 3C failed:\nSTDOUT:\n{p_compat.stdout}\nSTDERR:\n{p_compat.stderr}",
            )
            self.assertIn("[DRY-RUN] confirm-round: 1", p_compat.stdout)
            self.assertIn("[DRY-RUN] confirm-scope: abc..def", p_compat.stdout)

            bad_round_cases = [
                (
                    "confirm-round-2",
                    ["--round", "2", "--confirm-round", "--confirm-scope", "abc..def"],
                ),
                (
                    "confirm-round-4",
                    ["--round", "4", "--confirm-round", "--confirm-scope", "abc..def"],
                ),
                ("round-0", ["--round", "0"]),
                ("round-negative", ["--round", "-1"]),
                ("round-alpha", ["--round", "abc"]),
                ("round-leading-zero", ["--round", "01"]),
            ]
            # AC-ASSERT: WFL0_S04_3 --round 2 配 --confirm-round 或非正整數輪次一律攔截回傳 exit 1
            for label, extra in bad_round_cases:
                proc = _run_cmd([*base, *extra], cwd=REPO_ROOT)
                self.assertEqual(
                    proc.returncode,
                    1,
                    f"{label} expected exit 1, got {proc.returncode}:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )
                self.assertTrue(proc.stderr.strip(), f"{label} expected stderr error")
                self.assertNotIn("[DRY-RUN]", proc.stdout, label)


class WorkflowL0GatesP2Regressions(unittest.TestCase):
    """Boundary and fail-closed regression tests for l0-state-gate.py and invoke-auditor.sh."""

    def test_route_plan_detects_cycles_and_unknown_deps(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)

            ms_cycle = tmp / "cycle.md"
            _write_file(
                ms_cycle,
                _make_milestones_md(
                    [
                        ("M1", "Init", "無"),
                        ("M2", "A", "M3"),
                        ("M3", "B", "M2"),
                    ]
                ),
            )
            p_cyc = _run_gate(["route-plan", "--milestones", str(ms_cycle)])
            self.assertEqual(p_cyc.returncode, 1, p_cyc.stderr)
            d_cyc = _parse_json(p_cyc, "cycle")
            self.assertFalse(d_cyc["ok"])
            self.assertTrue(d_cyc["has_cycle"])
            self.assertEqual(d_cyc["cycle_nodes"], ["M2", "M3"])

            ms_self = tmp / "self-cycle.md"
            _write_file(ms_self, _make_milestones_md([("M1", "Self", "M1")]))
            p_self = _run_gate(["route-plan", "--milestones", str(ms_self)])
            self.assertEqual(p_self.returncode, 1, p_self.stderr)
            self.assertFalse(_parse_json(p_self, "self-cycle")["ok"])

            ms_unknown = tmp / "unknown-dep.md"
            _write_file(ms_unknown, _make_milestones_md([("M1", "Bad", "M99")]))
            p_unk = _run_gate(["route-plan", "--milestones", str(ms_unknown)])
            self.assertEqual(p_unk.returncode, 2)
            self.assertEqual(p_unk.stdout, "")
            self.assertTrue(p_unk.stderr.strip())
            self.assertNotIn("Traceback", p_unk.stderr)

    def test_state_gate_invalid_inputs_exit_2_without_traceback(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            a_dir = tmp / "a-dir"
            a_dir.mkdir()
            bad_utf8 = tmp / "bad-utf8.md"
            bad_utf8.write_bytes(b"\xff\xfe\x00\x80invalid")
            no_ms = tmp / "no-ms.md"
            _write_file(no_ms, "# Milestones\n\nNo milestones here.\n")
            bad_prog = tmp / "bad-prog.md"
            _write_file(bad_prog, "# Progress\n\nMissing table.\n")
            good_prog = tmp / "good-prog.md"
            _write_file(
                good_prog,
                _make_progress_md([("M1", "running", 1, "fast")], dispatches=1),
            )
            bad_tier_prog = tmp / "bad-tier.md"
            _write_file(
                bad_tier_prog,
                _make_progress_md([("M1", "running", 1, "ultra")], dispatches=1),
            )

            cases = [
                ("no-subcommand", []),
                ("unknown-subcommand", ["bogus"]),
                ("route-missing-file", ["route-plan", "--milestones", str(tmp / "nope.md")]),
                ("route-dir-as-file", ["route-plan", "--milestones", str(a_dir)]),
                ("route-bad-utf8", ["route-plan", "--milestones", str(bad_utf8)]),
                ("route-no-milestones", ["route-plan", "--milestones", str(no_ms)]),
                ("audit-bad-progress", ["audit-route", "--milestones", str(no_ms), "--progress", str(bad_prog)]),
                ("esc-missing-ms", ["escalation", "--progress", str(good_prog), "--milestone", "M9"]),
                ("esc-bad-tier", ["escalation", "--progress", str(bad_tier_prog), "--milestone", "M1"]),
                ("succ-bad-pct-high", ["succession", "--progress", str(good_prog), "--context-pct", "100.5"]),
                ("succ-bad-pct-neg", ["succession", "--progress", str(good_prog), "--context-pct", "-1"]),
                ("succ-bad-pct-nan", ["succession", "--progress", str(good_prog), "--context-pct", "nan"]),
                ("succ-bad-threshold", ["succession", "--progress", str(good_prog), "--completed-threshold", "0"]),
                ("confirm-bad-round", ["confirm-gate", "--round", "abc"]),
                ("confirm-rp-dir", ["confirm-gate", "--round", "3", "--review-pack", str(a_dir)]),
                ("confirm-rp-bad-utf8", ["confirm-gate", "--round", "3", "--review-pack", str(bad_utf8)]),
                ("confirm-missing-workdir", ["confirm-gate", "--round", "3", "--workdir", str(tmp / "no-wd")]),
            ]
            for label, args in cases:
                proc = _run_gate(args)
                self.assertEqual(
                    proc.returncode,
                    2,
                    f"{label} expected exit 2, got {proc.returncode}:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )
                self.assertEqual(proc.stdout, "", f"{label} expected empty stdout")
                self.assertTrue(proc.stderr.strip(), f"{label} expected stderr diagnostic")
                self.assertNotIn("Traceback", proc.stderr, label)

    def test_succession_threshold_override_and_completed_round2_not_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            prog = tmp / "prog.md"
            _write_file(
                prog,
                _make_progress_md(
                    [
                        ("M1", "passed", 2, "default"),
                        ("M2", "running", 1, "fast"),
                    ],
                    dispatches=4,
                ),
            )
            p_def = _run_gate(["succession", "--progress", str(prog)])
            self.assertEqual(p_def.returncode, 0, p_def.stderr)
            d_def = _parse_json(p_def, "completed-r2-not-rejected")
            self.assertFalse(d_def["should_handover"])
            self.assertEqual(d_def["triggered_reasons"], [])

            p_ov = _run_gate(
                ["succession", "--progress", str(prog), "--completed-threshold", "1"]
            )
            self.assertEqual(p_ov.returncode, 0, p_ov.stderr)
            d_ov = _parse_json(p_ov, "threshold-override-1")
            self.assertTrue(d_ov["should_handover"])
            self.assertEqual(d_ov["completed_threshold"], 1)
            self.assertEqual(
                d_ov["triggered_reasons"], ["completed_milestones_threshold"]
            )

    def test_confirm_gate_negated_tier1_triple_dot_escape_and_auditor_flags(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            fx = _setup_auditor_fixtures(tmp)
            repo = fx["repo"]
            base_sha = _git(repo, "rev-parse", "HEAD").stdout.strip()
            _write_file(repo / "src" / "app.py", "def run() -> int:\n    return 3\n")
            _git(repo, "add", "src/app.py")
            _git(repo, "commit", "-q", "-m", "fix: triple dot test")
            head_sha = _git(repo, "rev-parse", "HEAD").stdout.strip()

            outside = tmp / "outside.txt"
            _write_file(outside, "secret\n")

            rp_ok = tmp / "rp.md"
            _write_file(rp_ok, "# Review Pack\n\n## 純事實清單\n- 無硬阻塞\n<<<審查包結束>>>\n")
            prev_neg = tmp / "prev-neg.md"
            _write_file(
                prev_neg,
                (
                    "# Audit Report\n\n"
                    "已無第一層硬阻塞。\n"
                    "- [阻塞] （非第一層硬阻塞）補充文件說明（src/app.py:1）\n\n"
                    "審計結論：需修正\n"
                ),
            )

            p_triple = _run_gate(
                [
                    "confirm-gate",
                    "--round", "3",
                    "--review-pack", str(rp_ok),
                    "--prev-audit", str(prev_neg),
                    "--confirm-scope", f"{base_sha}...{head_sha}",
                    "--workdir", str(repo),
                    "--user-authorized",
                ]
            )
            self.assertEqual(p_triple.returncode, 0, f"{p_triple.stdout}\n{p_triple.stderr}")
            self.assertTrue(_parse_json(p_triple, "triple-dot")["ok"])

            p_esc = _run_gate(
                [
                    "confirm-gate",
                    "--round", "3",
                    "--review-pack", str(rp_ok),
                    "--prev-audit", str(prev_neg),
                    "--confirm-scope", "../outside.txt",
                    "--workdir", str(repo),
                    "--user-authorized",
                ]
            )
            self.assertEqual(p_esc.returncode, 1)
            self.assertIn(
                "confirm_scope_valid",
                _parse_json(p_esc, "scope-escape")["failed_checks"],
            )

            p_help = _run_cmd([_bash_bin(), str(INVOKE_AUDITOR), "--help"], cwd=REPO_ROOT)
            self.assertEqual(p_help.returncode, 0)
            for flag in ("--progress", "--enforce-3c-gate", "--user-authorized"):
                self.assertIn(flag, p_help.stdout)

            p_no_confirm = _run_cmd(
                [
                    _bash_bin(),
                    str(INVOKE_AUDITOR),
                    "--mode", "milestone",
                    "--milestone", "M1",
                    "--round", "3",
                    "--enforce-3c-gate",
                    "--workdir", str(repo),
                    "--request", str(fx["request"]),
                    "--milestones", str(fx["milestones"]),
                    "--output", str(fx["output"]),
                    "--config", str(fx["config"]),
                    "--dry-run",
                ],
                cwd=REPO_ROOT,
            )
            self.assertEqual(p_no_confirm.returncode, 1)
            self.assertIn("--confirm-round", p_no_confirm.stderr)

    def test_r1_heading_blocker_section_tier1_detected_and_suggestions_ignored(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            fx = _setup_auditor_fixtures(tmp)
            repo = fx["repo"]
            rp_ok = tmp / "rp.md"
            _write_file(
                rp_ok,
                "# Review Pack\n\n## 純事實清單\n- 無硬阻塞\n<<<審查包結束>>>\n",
            )

            cases = [
                (
                    "h2-blocker-tier1-list",
                    (
                        "# Audit Report: M3 Round 2\n\n"
                        "## [阻塞] 驗收結果\n"
                        "- 第一層硬阻塞：測試失敗（tests/a.py:1）\n\n"
                        "審計結論：需修正\n"
                    ),
                    False,
                ),
                (
                    "h3-blocker-scope",
                    (
                        "# Audit Report: M3 Round 2\n\n"
                        "### [阻塞] 範圍問題\n"
                        "- 越界修改了禁止檔案\n\n"
                        "審計結論：需修正\n"
                    ),
                    False,
                ),
                (
                    "h2-blocker-tier2-no-tier1",
                    (
                        "# Audit Report: M3 Round 2\n\n"
                        "## [阻塞] 第二層設計疑慮\n"
                        "- 僅跨模組設計討論，無測試失敗\n\n"
                        "審計結論：需修正\n"
                    ),
                    True,
                ),
                (
                    "h2-suggestion-ignored",
                    (
                        "# Audit Report: M3 Round 2\n\n"
                        "## [建議] 改善項目\n"
                        "- 測試失敗範例僅為說明\n\n"
                        "## [阻塞] 第二層命名建議\n"
                        "- 變數命名可再精簡（src/app.py:1）\n\n"
                        "審計結論：需修正\n"
                    ),
                    True,
                ),
                (
                    "fenced-fake-blocker-ignored",
                    (
                        "# Audit Report: M3 Round 2\n\n"
                        "## 審查範圍與範例\n"
                        "```markdown\n"
                        "## [阻塞] 假標題\n"
                        "- 第一層硬阻塞：測試失敗（tests/a.py:1）\n"
                        "```\n\n"
                        "- [阻塞] （第二層）文件排版微調（src/app.py:1）\n\n"
                        "審計結論：需修正\n"
                    ),
                    True,
                ),
                (
                    "list-blocker-subitem-tier1",
                    (
                        "# Audit Report: M3 Round 2\n\n"
                        "## 問題清單\n"
                        "- [阻塞] （第二層）外層摘要（src/app.py:1）\n"
                        "  - 子項：驗證失敗（證據：`pytest` exit 1）\n"
                        "- [建議] 一般建議測試失敗範例\n\n"
                        "審計結論：需修正\n"
                    ),
                    False,
                ),
            ]

            for label, content, expect_ok in cases:
                prev_file = tmp / f"{label}.md"
                _write_file(prev_file, content)
                proc = _run_gate(
                    [
                        "confirm-gate",
                        "--round",
                        "3",
                        "--review-pack",
                        str(rp_ok),
                        "--prev-audit",
                        str(prev_file),
                        "--confirm-scope",
                        "src/app.py",
                        "--workdir",
                        str(repo),
                        "--user-authorized",
                    ]
                )
                data = _parse_json(proc, label)
                if expect_ok:
                    self.assertEqual(
                        proc.returncode,
                        0,
                        f"{label} expected pass:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                    )
                    self.assertTrue(data["ok"], label)
                    self.assertEqual(data["failed_checks"], [], label)
                else:
                    self.assertEqual(
                        proc.returncode,
                        1,
                        f"{label} expected reject:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                    )
                    self.assertFalse(data["ok"], label)
                    self.assertIn("prev_audit_no_tier1_blocker", data["failed_checks"], label)

            # Verify invoke-auditor.sh audit_mode=none rejection via pure Bash case
            ms_2 = tmp / "ms-2.md"
            _write_file(
                ms_2,
                _make_milestones_md([("M1", "Doc A", "無"), ("M2", "Doc B", "M1")]),
            )
            prog_none = tmp / "prog-none.md"
            _write_file(
                prog_none,
                _make_progress_md(
                    [("M1", "skipped-audit", 0, "fast"), ("M2", "skipped-audit", 0, "fast")]
                ),
            )
            p_none = _run_cmd(
                [
                    _bash_bin(),
                    str(INVOKE_AUDITOR),
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M2",
                    "--round",
                    "1",
                    "--progress",
                    str(prog_none),
                    "--workdir",
                    str(repo),
                    "--request",
                    str(fx["request"]),
                    "--milestones",
                    str(ms_2),
                    "--output",
                    str(fx["output"]),
                    "--config",
                    str(fx["config"]),
                    "--dry-run",
                ],
                cwd=REPO_ROOT,
            )
            self.assertEqual(p_none.returncode, 1)
            self.assertIn("--mode final", p_none.stderr)
            self.assertNotIn("[DRY-RUN]", p_none.stdout)


if __name__ == "__main__":
    unittest.main()
