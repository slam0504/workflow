#!/usr/bin/env python3
"""BDD acceptance tests for exp-breaker-spin-hardstop Phase 3 (EBSH_S03_1..S03_2)."""

from __future__ import annotations

import os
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
INVOKE_AUDITOR = WORKTREE_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-auditor.sh"
INVOKE_CODEX_AUDITOR = WORKTREE_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-codex-auditor.sh"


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
    cwd: Path,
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


def _git(repo: Path, *args: str) -> str:
    proc = _run_cmd(["git", *args], cwd=repo)
    if proc.returncode != 0:
        raise AssertionError(
            f"git {' '.join(args)} failed ({proc.returncode}):\n"
            f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc.stdout.strip()


def _write_text(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")


def _setup_auditor_workspace(scratch: Path) -> Dict[str, Any]:
    repo = scratch / "repo"
    repo.mkdir(parents=True, exist_ok=True)
    _git(repo, "init", "-q")
    _git(repo, "checkout", "-q", "-b", "main")
    _git(repo, "config", "user.name", "Test User")
    _git(repo, "config", "user.email", "test@example.com")
    _git(repo, "config", "commit.gpgsign", "false")

    _write_text(repo / "src" / "app.py", "def run() -> int:\n    return 1\n")
    _git(repo, "add", "src/app.py")
    _git(repo, "commit", "-q", "-m", "chore: base")
    base_sha = _git(repo, "rev-parse", "HEAD")

    _write_text(repo / "src" / "app.py", "def run() -> int:\n    return 2\n")
    _git(repo, "add", "src/app.py")
    _git(repo, "commit", "-q", "-m", "fix: round 3 update")
    head_sha = _git(repo, "rev-parse", "HEAD")

    req = scratch / "request.md"
    _write_text(
        req,
        "# Request: ebsh-p3\n\n"
        "## 目標\n- Verify default 3C confirm-gate enforcement\n\n"
        "## 非目標\n- None\n\n"
        "## 邊界條件與限制\n- Bash 3.2 compatible\n\n"
        "## 可驗證驗收標準\n- [ ] AC-1: ok\n",
    )

    ms = scratch / "milestones.md"
    _write_text(
        ms,
        "# Milestones: ebsh-p3\n"
        "Plan-Audit-Status: reviewed\n\n"
        "## 規劃總覽\nEBSH Phase 3 3C confirm-gate tests\n\n"
        "## 介面契約與共用規範\nShared contract v1\n\n"
        "## 里程碑清單\n\n"
        "### M1: Core\n"
        "- **目標**：Verify M1\n"
        "- **子任務**：\n"
        "  - [ ] Task 1\n"
        "- **自動化驗收指令**：`echo ok`\n\n"
        "## 平行工作軌與風險控管\nNone\n",
    )

    cfg = scratch / "roles.conf"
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

    mock_bin = scratch / "mock-bin"
    mock_bin.mkdir(parents=True, exist_ok=True)
    call_count_log = scratch / "call_count.log"
    prompt_log = scratch / "codex_prompt.log"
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
        'if [ -n "${MOCK_CODEX_PROMPT_LOG:-}" ]; then\n'
        '  cat > "$MOCK_CODEX_PROMPT_LOG"\n'
        "else\n"
        "  cat >/dev/null\n"
        "fi\n"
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
    mock_codex.chmod(mock_codex.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

    rp_clean = scratch / "review-pack-clean.md"
    _write_text(
        rp_clean,
        "# Review Pack: M1\n\n"
        "### 硬阻塞判定\n"
        "- 無硬阻塞\n\n"
        "### 總結\n"
        "- 硬阻塞數量: 0\n"
        "<<<審查包結束>>>\n",
    )

    rp_dirty = scratch / "review-pack-dirty.md"
    _write_text(
        rp_dirty,
        "# Review Pack: M1\n\n"
        "### 硬阻塞判定\n"
        "- [硬阻塞:驗收指令失敗] pytest exit 1\n\n"
        "<<<審查包結束>>>\n",
    )

    prev_clean = scratch / "prev-clean.md"
    _write_text(
        prev_clean,
        "# Audit Report: M1 Round 2\n\n"
        "1. 審查範圍與依據\n- M1\n\n"
        "2. 驗收標準逐項核對\n- AC-1: src/app.py:1\n\n"
        "3. 問題清單\n"
        "- [阻塞] （非第一層硬阻塞）補充命名說明（src/app.py:1）\n\n"
        "4. 未驗證項目與原因\n- 無\n\n"
        "審計結論：需修正\n",
    )

    prev_tier1 = scratch / "prev-tier1.md"
    _write_text(
        prev_tier1,
        "# Audit Report: M1 Round 2\n\n"
        "1. 審查範圍與依據\n- M1\n\n"
        "2. 驗收標準逐項核對\n- AC-1: src/app.py:1\n\n"
        "3. 問題清單\n"
        "- [阻塞] 第一層硬阻塞：測試失敗（src/app.py:1）\n\n"
        "4. 未驗證項目與原因\n- 無\n\n"
        "審計結論：需修正\n",
    )

    outside_file = scratch / "outside.txt"
    _write_text(outside_file, "outside secret\n")

    return {
        "repo": repo,
        "base_sha": base_sha,
        "head_sha": head_sha,
        "request": req,
        "milestones": ms,
        "config": cfg,
        "mock_bin": mock_bin,
        "call_count_log": call_count_log,
        "prompt_log": prompt_log,
        "rp_clean": rp_clean,
        "rp_dirty": rp_dirty,
        "prev_clean": prev_clean,
        "prev_tier1": prev_tier1,
    }


def _read_call_count(log_path: Path) -> int:
    if not log_path.exists():
        return 0
    return len([ln for ln in log_path.read_text(encoding="utf-8").splitlines() if ln.strip()])


class ExpBreakerSpinHardstopP3BddTests(unittest.TestCase):
    """BDD acceptance tests for EBSH_S03 invoke-auditor.sh live 3C confirm-gate enforcement."""

    def _test_id(self) -> str:
        return (
            "test_exp_breaker_spin_hardstop_p3_bdd.ExpBreakerSpinHardstopP3BddTests"
            f"::{self._testMethodName}"
        )

    def test_EBSH_S03_1_live_confirm_round_enforces_confirm_gate_by_default_with_opt_out(
        self,
    ) -> None:
        record_data_source(
            "EBSH_S03_1",
            self._test_id(),
            "fake",
            "synthetic git repo, request/milestones/roles.conf, review-pack/prev-audit fixtures, and counting mock codex CLI",
        )

        scratch, base, base_existed = _make_scratch_dir("ebsh-s03-1")
        try:
            fx = _setup_auditor_workspace(scratch)
            valid_range = f"{fx['base_sha']}..{fx['head_sha']}"
            count_log = fx["call_count_log"]
            prompt_log = fx["prompt_log"]
            mock_env = {
                "PATH": f"{fx['mock_bin']}:{os.environ.get('PATH', '/usr/bin:/bin')}",
                "MOCK_CODEX_COUNT_LOG": str(count_log),
                "MOCK_CODEX_PROMPT_LOG": str(prompt_log),
            }

            def _run_live(
                *,
                output_path: Path,
                scope: str,
                review_pack: Optional[Path] = None,
                prev_audit: Optional[Path] = None,
                user_authorized: bool = False,
                extra_flags: Optional[List[str]] = None,
            ) -> subprocess.CompletedProcess:
                cmd = [
                    _bash_bin(),
                    str(INVOKE_AUDITOR),
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--confirm-round",
                    "--confirm-scope",
                    scope,
                    "--workdir",
                    str(fx["repo"]),
                    "--request",
                    str(fx["request"]),
                    "--milestones",
                    str(fx["milestones"]),
                    "--output",
                    str(output_path),
                    "--config",
                    str(fx["config"]),
                ]
                if review_pack is not None:
                    cmd.extend(["--review-pack", str(review_pack)])
                if prev_audit is not None:
                    cmd.extend(["--prev-audit", str(prev_audit)])
                if user_authorized:
                    cmd.append("--user-authorized")
                if extra_flags:
                    cmd.extend(extra_flags)
                return _run_cmd(cmd, cwd=WORKTREE_ROOT, env_overrides=mock_env)

            # (a) Missing --user-authorized in default live mode -> exit 1, 0 codex calls, no output
            out_a = scratch / "out-a.md"
            res_a = _run_live(
                output_path=out_a,
                scope=valid_range,
                review_pack=fx["rp_clean"],
                prev_audit=fx["prev_clean"],
                user_authorized=False,
            )
            # AC-ASSERT: EBSH_S03_1 非 --dry-run 預設缺 --user-authorized 必被 confirm-gate 攔截回 exit 1 且零下游呼叫
            self.assertEqual(res_a.returncode, 1, f"a stderr: {res_a.stderr}\nstdout: {res_a.stdout}")
            self.assertEqual(_read_call_count(count_log), 0)
            self.assertFalse(out_a.exists())

            # (b) Dirty review-pack with hard blocker -> exit 1, 0 codex calls
            out_b = scratch / "out-b.md"
            res_b = _run_live(
                output_path=out_b,
                scope=valid_range,
                review_pack=fx["rp_dirty"],
                prev_audit=fx["prev_clean"],
                user_authorized=True,
            )
            # AC-ASSERT: EBSH_S03_1 非 --dry-run 預設 review-pack 含硬阻塞必回 exit 1 且零下游呼叫
            self.assertEqual(res_b.returncode, 1, f"b stderr: {res_b.stderr}\nstdout: {res_b.stdout}")
            self.assertEqual(_read_call_count(count_log), 0)
            self.assertFalse(out_b.exists())

            # (c) prev-audit with Tier-1 hard blocker -> exit 1, 0 codex calls
            out_c = scratch / "out-c.md"
            res_c = _run_live(
                output_path=out_c,
                scope=valid_range,
                review_pack=fx["rp_clean"],
                prev_audit=fx["prev_tier1"],
                user_authorized=True,
            )
            # AC-ASSERT: EBSH_S03_1 非 --dry-run 預設前輪報告含第一層硬阻塞必回 exit 1 且零下游呼叫
            self.assertEqual(res_c.returncode, 1, f"c stderr: {res_c.stderr}\nstdout: {res_c.stdout}")
            self.assertEqual(_read_call_count(count_log), 0)
            self.assertFalse(out_c.exists())

            # (d) Invalid --confirm-scope (nonexistent git range & workdir escape) -> exit 1, 0 codex calls
            for label, bad_scope in (
                ("nonexistent-range", "nonexistent_ref_111..nonexistent_ref_222"),
                ("escape-path", "../outside.txt"),
            ):
                out_d = scratch / f"out-d-{label}.md"
                res_d = _run_live(
                    output_path=out_d,
                    scope=bad_scope,
                    review_pack=fx["rp_clean"],
                    prev_audit=fx["prev_clean"],
                    user_authorized=True,
                )
                # AC-ASSERT: EBSH_S03_1 非 --dry-run 預設非法 --confirm-scope 必回 exit 1 且零下游呼叫
                self.assertEqual(
                    res_d.returncode,
                    1,
                    f"d ({label}) stderr: {res_d.stderr}\nstdout: {res_d.stdout}",
                )
                self.assertEqual(_read_call_count(count_log), 0, label)
                self.assertFalse(out_d.exists(), label)

            # (e) All 5 qualifications satisfied in default live mode -> exit 0, 1 codex call, report + prompt verified
            out_e = scratch / "out-e.md"
            res_e = _run_live(
                output_path=out_e,
                scope=valid_range,
                review_pack=fx["rp_clean"],
                prev_audit=fx["prev_clean"],
                user_authorized=True,
            )
            # AC-ASSERT: EBSH_S03_1 五項資格齊全於非 --dry-run 預設通過回 exit 0，呼叫 mock codex 1 次且提示詞含確認輪 3C 與範圍
            self.assertEqual(res_e.returncode, 0, f"e stderr: {res_e.stderr}\nstdout: {res_e.stdout}")
            self.assertEqual(_read_call_count(count_log), 1)
            self.assertTrue(out_e.is_file())
            self.assertIn("審計結論：通過", out_e.read_text(encoding="utf-8"))
            prompt_e = prompt_log.read_text(encoding="utf-8")
            self.assertIn("確認輪 3C", prompt_e)
            self.assertIn(valid_range, prompt_e)

            # (f) Explicit --no-enforce-3c-gate allows fake range without auth/review-pack/prev-audit -> exit 0, +1 call
            out_f = scratch / "out-f.md"
            res_f = _run_live(
                output_path=out_f,
                scope="abc123..def456",
                review_pack=None,
                prev_audit=None,
                user_authorized=False,
                extra_flags=["--no-enforce-3c-gate"],
            )
            # AC-ASSERT: EBSH_S03_1 顯式 --no-enforce-3c-gate 允許略過閘門與假 range 測試，回 exit 0 並增加 1 次呼叫
            self.assertEqual(res_f.returncode, 0, f"f stderr: {res_f.stderr}\nstdout: {res_f.stdout}")
            self.assertEqual(_read_call_count(count_log), 2)
            self.assertTrue(out_f.is_file())
            prompt_f = prompt_log.read_text(encoding="utf-8")
            self.assertIn("abc123..def456", prompt_f)

            wrapper_env = {**mock_env, "WORKFLOW_CONFIG": str(fx["config"])}

            def _run_wrapper_live(
                *,
                output_path: Path,
                scope: str,
                review_pack: Optional[Path] = None,
                prev_audit: Optional[Path] = None,
                user_authorized: bool = False,
                extra_flags: Optional[List[str]] = None,
            ) -> subprocess.CompletedProcess:
                cmd = [
                    _bash_bin(),
                    str(INVOKE_CODEX_AUDITOR),
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M1",
                    "--round",
                    "3",
                    "--confirm-round",
                    "--confirm-scope",
                    scope,
                    "--workdir",
                    str(fx["repo"]),
                    "--request",
                    str(fx["request"]),
                    "--milestones",
                    str(fx["milestones"]),
                    "--output",
                    str(output_path),
                ]
                if review_pack is not None:
                    cmd.extend(["--review-pack", str(review_pack)])
                if prev_audit is not None:
                    cmd.extend(["--prev-audit", str(prev_audit)])
                if user_authorized:
                    cmd.append("--user-authorized")
                if extra_flags:
                    cmd.extend(extra_flags)
                return _run_cmd(cmd, cwd=WORKTREE_ROOT, env_overrides=wrapper_env)

            # (g1) Legacy wrapper live --confirm-round missing --user-authorized -> exit 1, 0 additional codex calls, no output
            out_g1 = scratch / "out-g1.md"
            res_g1 = _run_wrapper_live(
                output_path=out_g1,
                scope=valid_range,
                review_pack=fx["rp_clean"],
                prev_audit=fx["prev_clean"],
                user_authorized=False,
            )
            # AC-ASSERT: EBSH_S03_1 invoke-codex-auditor.sh 實戰缺 --user-authorized 必被 confirm-gate 攔截回 exit 1 且不增加呼叫
            self.assertEqual(res_g1.returncode, 1, f"g1 stderr: {res_g1.stderr}\nstdout: {res_g1.stdout}")
            self.assertEqual(_read_call_count(count_log), 2)
            self.assertFalse(out_g1.exists())

            # (g2) Legacy wrapper live --confirm-round with all 5 qualifications (no --no-enforce-3c-gate) -> exit 0, +1 codex call
            out_g2 = scratch / "out-g2.md"
            res_g2 = _run_wrapper_live(
                output_path=out_g2,
                scope=valid_range,
                review_pack=fx["rp_clean"],
                prev_audit=fx["prev_clean"],
                user_authorized=True,
            )
            # AC-ASSERT: EBSH_S03_1 invoke-codex-auditor.sh 實戰五項資格齊全預設通過回 exit 0，呼叫次數 +1 且產出報告
            self.assertEqual(res_g2.returncode, 0, f"g2 stderr: {res_g2.stderr}\nstdout: {res_g2.stdout}")
            self.assertEqual(_read_call_count(count_log), 3)
            self.assertTrue(out_g2.is_file())
            self.assertIn("審計結論：通過", out_g2.read_text(encoding="utf-8"))
            prompt_g2 = prompt_log.read_text(encoding="utf-8")
            self.assertIn("確認輪 3C", prompt_g2)
            self.assertIn(valid_range, prompt_g2)

            # (g3) Legacy wrapper live --confirm-round with --no-enforce-3c-gate & fake range -> exit 0, +1 codex call
            out_g3 = scratch / "out-g3.md"
            res_g3 = _run_wrapper_live(
                output_path=out_g3,
                scope="abc123..def456",
                review_pack=None,
                prev_audit=None,
                user_authorized=False,
                extra_flags=["--no-enforce-3c-gate"],
            )
            # AC-ASSERT: EBSH_S03_1 invoke-codex-auditor.sh 實戰 --no-enforce-3c-gate 放行假 range 回 exit 0 且呼叫次數 +1
            self.assertEqual(res_g3.returncode, 0, f"g3 stderr: {res_g3.stderr}\nstdout: {res_g3.stdout}")
            self.assertEqual(_read_call_count(count_log), 4)
            self.assertTrue(out_g3.is_file())
            prompt_g3 = prompt_log.read_text(encoding="utf-8")
            self.assertIn("abc123..def456", prompt_g3)
        finally:
            _cleanup_scratch_dir(scratch, base, base_existed)

    def test_EBSH_S03_2_dry_run_quadrants_and_mutually_exclusive_3c_flags(self) -> None:
        record_data_source(
            "EBSH_S03_2",
            self._test_id(),
            "fake",
            "isolated .scratch workspace verifying --dry-run 3C quadrants, standalone --no-enforce-3c-gate, mutually exclusive flags, and --help",
        )

        scratch, base, base_existed = _make_scratch_dir("ebsh-s03-2")
        try:
            fx = _setup_auditor_workspace(scratch)
            base_args = [
                _bash_bin(),
                str(INVOKE_AUDITOR),
                "--mode",
                "milestone",
                "--milestone",
                "M1",
                "--round",
                "3",
                "--workdir",
                str(fx["repo"]),
                "--request",
                str(fx["request"]),
                "--milestones",
                str(fx["milestones"]),
                "--output",
                str(scratch / "dry-out.md"),
                "--config",
                str(fx["config"]),
            ]

            # (a) --dry-run --confirm-round --confirm-scope "abc..def" without --enforce-3c-gate -> exit 0
            res_a = _run_cmd(
                [*base_args, "--dry-run", "--confirm-round", "--confirm-scope", "abc..def"],
                cwd=WORKTREE_ROOT,
            )
            # AC-ASSERT: EBSH_S03_2 --dry-run 未帶 --enforce-3c-gate 保留相容預設放行回傳 exit 0 且輸出 [DRY-RUN]
            self.assertEqual(res_a.returncode, 0, f"a stderr: {res_a.stderr}\nstdout: {res_a.stdout}")
            self.assertIn("[DRY-RUN]", res_a.stdout)
            self.assertIn("[DRY-RUN] confirm-round: 1", res_a.stdout)

            # (b) --dry-run --confirm-round --confirm-scope "abc..def" --enforce-3c-gate (no auth) -> exit 1
            res_b = _run_cmd(
                [
                    *base_args,
                    "--dry-run",
                    "--confirm-round",
                    "--confirm-scope",
                    "abc..def",
                    "--enforce-3c-gate",
                ],
                cwd=WORKTREE_ROOT,
            )
            # AC-ASSERT: EBSH_S03_2 --dry-run 顯式帶 --enforce-3c-gate 缺授權必回 exit 1 且不輸出 [DRY-RUN]
            self.assertEqual(res_b.returncode, 1, f"b stderr: {res_b.stderr}\nstdout: {res_b.stdout}")
            self.assertTrue(
                "3c" in res_b.stderr.lower() or "confirm" in res_b.stderr.lower(),
                f"expected 3C/confirm error in stderr: {res_b.stderr}",
            )
            self.assertNotIn("[DRY-RUN]", res_b.stdout)

            # (c) Standalone --no-enforce-3c-gate without --confirm-round (live & --dry-run) -> exit 1, stderr mentions --confirm-round
            for label, extra in (
                ("live", ["--no-enforce-3c-gate"]),
                ("dry-run", ["--dry-run", "--no-enforce-3c-gate"]),
            ):
                res_c = _run_cmd([*base_args, *extra], cwd=WORKTREE_ROOT)
                # AC-ASSERT: EBSH_S03_2 單獨傳入 --no-enforce-3c-gate（無 --confirm-round）一律回 exit 1 並指明需 --confirm-round
                self.assertEqual(
                    res_c.returncode,
                    1,
                    f"c ({label}) stderr: {res_c.stderr}\nstdout: {res_c.stdout}",
                )
                self.assertNotIn("Unknown option:", res_c.stderr, label)
                self.assertIn("requires --confirm-round", res_c.stderr, label)
                self.assertNotIn("[DRY-RUN]", res_c.stdout, label)

            # (d) Both --enforce-3c-gate and --no-enforce-3c-gate (both orders) -> exit 1, stderr mutual-exclusion error
            for label, flags in (
                ("enforce-first", ["--enforce-3c-gate", "--no-enforce-3c-gate"]),
                ("no-enforce-first", ["--no-enforce-3c-gate", "--enforce-3c-gate"]),
            ):
                res_d = _run_cmd(
                    [
                        *base_args,
                        "--confirm-round",
                        "--confirm-scope",
                        "abc..def",
                        *flags,
                    ],
                    cwd=WORKTREE_ROOT,
                )
                # AC-ASSERT: EBSH_S03_2 同時傳入 --enforce-3c-gate 與 --no-enforce-3c-gate 雙向順序皆回 exit 1 並輸出互斥錯誤訊息
                self.assertEqual(
                    res_d.returncode,
                    1,
                    f"d ({label}) stderr: {res_d.stderr}\nstdout: {res_d.stdout}",
                )
                self.assertNotIn("Unknown option:", res_d.stderr, label)
                self.assertIn("--enforce-3c-gate", res_d.stderr, label)
                self.assertIn("--no-enforce-3c-gate", res_d.stderr, label)
                self.assertTrue(
                    "mutually exclusive" in res_d.stderr.lower() or "互斥" in res_d.stderr,
                    f"d ({label}) expected mutual exclusion error in stderr: {res_d.stderr}",
                )

            # (e) invoke-auditor.sh --help -> exit 0 and contains all 3 flags
            res_help = _run_cmd([_bash_bin(), str(INVOKE_AUDITOR), "--help"], cwd=WORKTREE_ROOT)
            # AC-ASSERT: EBSH_S03_2 invoke-auditor.sh --help 回 exit 0 且包含 --no-enforce-3c-gate、--enforce-3c-gate 與 --user-authorized
            self.assertEqual(res_help.returncode, 0, res_help.stderr)
            for flag in ("--no-enforce-3c-gate", "--enforce-3c-gate", "--user-authorized"):
                self.assertIn(flag, res_help.stdout)

            wrapper_env = {"WORKFLOW_CONFIG": str(fx["config"])}
            wrapper_base_args = [
                _bash_bin(),
                str(INVOKE_CODEX_AUDITOR),
                "--mode",
                "milestone",
                "--milestone",
                "M1",
                "--round",
                "3",
                "--workdir",
                str(fx["repo"]),
                "--request",
                str(fx["request"]),
                "--milestones",
                str(fx["milestones"]),
                "--output",
                str(scratch / "dry-out-wrapper.md"),
            ]
            for label, extra in (
                ("wrapper-standalone-live", ["--no-enforce-3c-gate"]),
                ("wrapper-standalone-dry-run", ["--dry-run", "--no-enforce-3c-gate"]),
                (
                    "wrapper-mutex-enforce-first",
                    [
                        "--confirm-round",
                        "--confirm-scope",
                        "abc..def",
                        "--enforce-3c-gate",
                        "--no-enforce-3c-gate",
                    ],
                ),
                (
                    "wrapper-mutex-no-enforce-first",
                    [
                        "--confirm-round",
                        "--confirm-scope",
                        "abc..def",
                        "--no-enforce-3c-gate",
                        "--enforce-3c-gate",
                    ],
                ),
            ):
                res_w = _run_cmd(
                    [*wrapper_base_args, *extra],
                    cwd=WORKTREE_ROOT,
                    env_overrides=wrapper_env,
                )
                # AC-ASSERT: EBSH_S03_2 invoke-codex-auditor.sh 互斥與單獨 --no-enforce-3c-gate 一律回 exit 1 並輸出清楚錯誤
                self.assertEqual(
                    res_w.returncode,
                    1,
                    f"{label} stderr: {res_w.stderr}\nstdout: {res_w.stdout}",
                )
                self.assertNotIn("Unknown option:", res_w.stderr, label)
                self.assertNotIn("[DRY-RUN]", res_w.stdout, label)
                if "standalone" in label:
                    self.assertIn("requires --confirm-round", res_w.stderr, label)
                else:
                    self.assertIn("--enforce-3c-gate", res_w.stderr, label)
                    self.assertIn("--no-enforce-3c-gate", res_w.stderr, label)
                    self.assertTrue(
                        "mutually exclusive" in res_w.stderr.lower() or "互斥" in res_w.stderr,
                        f"{label} expected mutual exclusion error in stderr: {res_w.stderr}",
                    )
        finally:
            _cleanup_scratch_dir(scratch, base, base_existed)


if __name__ == "__main__":
    unittest.main()
