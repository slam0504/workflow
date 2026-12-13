#!/usr/bin/env python3
"""BDD acceptance tests for workflow-l0-gates Phase 1 (WFL0_S01..S02)."""

from __future__ import annotations

import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Dict, List, Optional, Tuple

TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

from _wfl0_helpers import REPO_ROOT, clean_subprocess_env, record_data_source

AC_TRACE = REPO_ROOT / "bdd-acceptance" / "tools" / "ac_trace.py"
JUNIT_RUNNER = REPO_ROOT / "bdd-acceptance" / "tools" / "junit_runner.py"
BDD_SKILL_DOC = REPO_ROOT / "bdd-acceptance" / "skill" / "SKILL.md"
VERIFY_TRAILERS = (
    REPO_ROOT / "git-branch-workflow" / "skill" / "scripts" / "verify-trailers.sh"
)
DOC_SIZE_GATE = REPO_ROOT / "workflow-qa" / "doc-size-gate.sh"
NEUTRALITY_GATE = REPO_ROOT / "workflow-qa" / "check-agent-neutrality.sh"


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


def _git(repo: Path, *args: str, check: bool = True) -> subprocess.CompletedProcess:
    proc = _run_cmd(["git", *args], cwd=repo)
    if check and proc.returncode != 0:
        raise AssertionError(
            f"git {' '.join(args)} failed ({proc.returncode}):\n"
            f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc


def _init_git_repo(repo: Path, branch: str = "feat/demo") -> None:
    repo.mkdir(parents=True, exist_ok=True)
    _git(repo, "init", "-q")
    _git(repo, "checkout", "-q", "-b", branch)
    _git(repo, "config", "user.name", "Test User")
    _git(repo, "config", "user.email", "test@example.com")
    _git(repo, "config", "commit.gpgsign", "false")


def _write_file(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(content.encode("utf-8"))


def _setup_synthetic_bdd_repo(tmp: Path) -> Tuple[Path, Path, str]:
    """Create a synthetic repo with committed v1 spec and valid approval record.

    Returns (repo_dir, approval_path, junit_cmd).
    """
    repo = tmp / "repo"
    records = tmp / "records"
    records.mkdir(parents=True, exist_ok=True)
    _init_git_repo(repo, branch="feat/demo")

    spec_text = (
        "# 驗收規格：示範功能\n\n"
        "- 主題：示範紅燈與跨 squash 追溯\n"
        "- ID 前綴：DEMO\n\n"
        "## 案例展開檢查清單\n\n"
        "| 項目 | 是否適用 | 對應情境或不適用原因 |\n"
        "|---|---|---|\n"
        "| 正常流程 | 適用 | DEMO_S01 |\n\n"
        "## DEMO_S01 示範情境\n\n"
        "```gherkin\n"
        "Scenario: 示範核心行為\n"
        "  Given 合成模組\n"
        "  When 呼叫 feature\n"
        "  Then 回傳 ok\n"
        "```\n\n"
        "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |\n"
        "|---|---|---|---|---|---|---|\n"
        "| DEMO_S01_1 | 呼叫 feature | 回傳 ok | 正常 | 新增 | unit | fake（合成暫存模組） |\n"
    )
    spec_rel = Path("docs/acceptance/demo.md")
    _write_file(repo / spec_rel, spec_text)
    _git(repo, "add", str(spec_rel))
    _git(repo, "commit", "-q", "-m", "docs(demo): 新增驗收規格 v1")

    spec_commit = _git(repo, "rev-parse", "HEAD").stdout.strip()
    spec_hash = _git(repo, "hash-object", str(spec_rel)).stdout.strip()

    diff_proc = _run_cmd(
        [sys.executable, "-B", str(AC_TRACE), "--diff", "--spec", str(spec_rel)],
        cwd=repo,
    )
    if diff_proc.returncode != 0:
        raise AssertionError(
            f"ac_trace --diff failed:\n{diff_proc.stdout}\n{diff_proc.stderr}"
        )

    approval_path = records / "acceptance-approval-v1.md"
    approval_text = (
        "# 核准紀錄：示範功能 v1\n\n"
        "- 版本：v1\n"
        "- 規格路徑：docs/acceptance/demo.md\n"
        f"- 規格 commit：{spec_commit}\n"
        f"- 規格雜湊：{spec_hash}\n"
        "- 核准日期：2026-12-13\n"
        f"- 使用者原話：「核准 v1（{spec_commit[:7]}）」\n"
        "- 核准範圍：新增 1、修改 0、移除 0、未變 0\n\n"
        "## 接受的例外\n\n"
        "| 案例 ID | 例外種類 | 剩餘風險 |\n"
        "|---|---|---|\n\n"
        f"{diff_proc.stdout}"
    )
    _write_file(approval_path, approval_text)

    junit_cmd = (
        f"{shlex.quote(sys.executable)} -B {shlex.quote(str(JUNIT_RUNNER))} "
        f"--out {{junit_dir}} --pattern 'test_demo.py' tests"
    )
    return repo, approval_path, junit_cmd


def _write_synthetic_red_files(repo: Path, passing: bool = False) -> None:
    ret_val = "ok" if passing else "not-ready"
    _write_file(
        repo / "app.py",
        f'def feature() -> str:\n    return "{ret_val}"\n',
    )
    _write_file(
        repo / "tests" / "test_demo.py",
        (
            "import json\n"
            "import os\n"
            "import sys\n"
            "import unittest\n"
            "from pathlib import Path\n\n"
            "sys.path.insert(0, str(Path(__file__).resolve().parent.parent))\n"
            "import app\n\n"
            "def _record(case_id: str, test_id: str) -> None:\n"
            "    run_dir = os.environ.get('AC_RUN_DIR')\n"
            "    if not run_dir:\n"
            "        return\n"
            "    row = {'case': case_id, 'test': test_id, 'mode': 'fake', 'detail': 'synthetic'}\n"
            "    with (Path(run_dir) / 'data-sources.jsonl').open('a', encoding='utf-8', newline='\\n') as fh:\n"
            "        fh.write(json.dumps(row, ensure_ascii=False) + '\\n')\n\n"
            "class DemoTests(unittest.TestCase):\n"
            "    def test_DEMO_S01_1_ok(self) -> None:\n"
            "        _record('DEMO_S01_1', 'test_demo.DemoTests::test_DEMO_S01_1_ok')\n"
            "        # AC-ASSERT: DEMO_S01_1 應回傳 ok\n"
            "        self.assertEqual(app.feature(), 'ok')\n"
        ),
    )
    _write_file(
        repo / "docs" / "acceptance" / "demo.tests.md",
        (
            "# 測試清單：示範功能（DEMO）\n\n"
            "| 案例 ID | 測試識別 | 原始檔 |\n"
            "|---|---|---|\n"
            "| DEMO_S01_1 | test_demo.DemoTests::test_DEMO_S01_1_ok | tests/test_demo.py |\n"
        ),
    )


def _extract_section(doc: str, heading_prefix: str, next_prefix: str) -> str:
    start = doc.find(heading_prefix)
    if start == -1:
        return ""
    end = doc.find(next_prefix, start + len(heading_prefix))
    return doc[start:] if end == -1 else doc[start:end]


class WorkflowL0GatesP1BddTests(unittest.TestCase):
    """BDD acceptance tests for WFL0_S01 and WFL0_S02."""

    def _test_id(self) -> str:
        return f"test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::{self._testMethodName}"

    def test_WFL0_S01_1_red_phase_trailer_and_cross_squash_trace_zero_exceptions(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S01_1",
            self._test_id(),
            "fake",
            "synthetic temporary git repo with stage branch, --red --phase, squash merge, and full --run",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            repo, approval_path, junit_cmd = _setup_synthetic_bdd_repo(tmp)
            red_report = tmp / "records" / "red-demo-p1.md"

            _git(repo, "checkout", "-q", "-b", "feat/demo-p1")
            _write_synthetic_red_files(repo, passing=False)
            _git(repo, "add", "app.py", "tests/test_demo.py", "docs/acceptance/demo.tests.md")
            _git(
                repo,
                "commit",
                "-q",
                "-m",
                "test(demo): 新增紅燈驗收測試\n\nPhase: demo-p1",
            )

            red_proc = _run_cmd(
                [
                    sys.executable,
                    "-B",
                    str(AC_TRACE),
                    "--red",
                    "DEMO_S01_1",
                    "--phase",
                    "demo-p1",
                    "--spec",
                    "docs/acceptance/demo.md",
                    "--approval",
                    str(approval_path),
                    "--manifest",
                    "docs/acceptance/demo.tests.md",
                    "--tests",
                    "tests",
                    "--cmd",
                    junit_cmd,
                    "--report",
                    str(red_report),
                ],
                cwd=repo,
            )
            # AC-ASSERT: WFL0_S01_1 --red --phase demo-p1 應回傳 exit 0 且產出通過之紅燈證據
            self.assertEqual(
                red_proc.returncode,
                0,
                f"--red --phase failed:\nSTDOUT:\n{red_proc.stdout}\nSTDERR:\n{red_proc.stderr}",
            )
            self.assertIn("結論：通過", red_proc.stdout)
            self.assertTrue(red_report.is_file())

            _write_file(repo / "app.py", 'def feature() -> str:\n    return "ok"\n')
            _git(repo, "add", "app.py")
            _git(repo, "commit", "-q", "-m", "feat(demo): 實作 feature")
            stage_head = _git(repo, "rev-parse", "HEAD").stdout.strip()

            _git(repo, "checkout", "-q", "feat/demo")
            _git(repo, "merge", "--squash", "-q", "feat/demo-p1")
            _git(
                repo,
                "commit",
                "-q",
                "-m",
                (
                    "feat(demo): 合併 demo-p1\n\n"
                    "Refs: demo-plan-v1\n"
                    "Phase: demo-p1\n"
                    f"Reviewed-SHA: {stage_head}"
                ),
            )

            run_proc = _run_cmd(
                [
                    sys.executable,
                    "-B",
                    str(AC_TRACE),
                    "--run",
                    "--spec",
                    "docs/acceptance/demo.md",
                    "--approval",
                    str(approval_path),
                    "--manifest",
                    "docs/acceptance/demo.tests.md",
                    "--tests",
                    "tests",
                    "--red-evidence",
                    str(red_report),
                    "--cmd",
                    junit_cmd,
                ],
                cwd=repo,
            )
            # AC-ASSERT: WFL0_S01_1 squash 合併後完整 --run 無需例外即可跨 squash 追溯通過（exit 0、結論：通過）
            self.assertEqual(
                run_proc.returncode,
                0,
                f"full --run after squash failed:\nSTDOUT:\n{run_proc.stdout}\nSTDERR:\n{run_proc.stderr}",
            )
            self.assertIn("結論：通過", run_proc.stdout)
            self.assertIn("經 squash commit", run_proc.stdout)
            self.assertIn("核准例外 0 個", run_proc.stdout)

    def test_WFL0_S01_2_red_phase_mismatch_blocks_and_omitted_phase_compat_warns(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S01_2",
            self._test_id(),
            "fake",
            "synthetic temporary git repo testing missing/mismatched/duplicate Phase trailers and omitted --phase compat",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            repo, approval_path, junit_cmd = _setup_synthetic_bdd_repo(tmp)
            _git(repo, "checkout", "-q", "-b", "feat/demo-p1")
            _write_synthetic_red_files(repo, passing=False)
            _git(repo, "add", "app.py", "tests/test_demo.py", "docs/acceptance/demo.tests.md")
            _git(repo, "commit", "-q", "-m", "test(demo): 缺少 Phase trailer 的紅燈 commit")

            base_args = [
                sys.executable,
                "-B",
                str(AC_TRACE),
                "--red",
                "DEMO_S01_1",
                "--spec",
                "docs/acceptance/demo.md",
                "--approval",
                str(approval_path),
                "--manifest",
                "docs/acceptance/demo.tests.md",
                "--tests",
                "tests",
                "--cmd",
                junit_cmd,
            ]

            missing_proc = _run_cmd([*base_args, "--phase", "demo-p1"], cwd=repo)
            # AC-ASSERT: WFL0_S01_2 帶 --phase 但 HEAD 缺 Phase trailer 時應阻斷（exit 1）並提示正確 trailer
            self.assertEqual(
                missing_proc.returncode,
                1,
                f"expected exit 1 on missing Phase:\nSTDOUT:\n{missing_proc.stdout}\nSTDERR:\n{missing_proc.stderr}",
            )
            self.assertIn("結論：不通過", missing_proc.stdout)
            self.assertIn("Phase: demo-p1", missing_proc.stdout)
            self.assertNotIn("```json ac-trace-evidence", missing_proc.stdout)

            compat_proc = _run_cmd(base_args, cwd=repo)
            # AC-ASSERT: WFL0_S01_2 不帶 --phase 時對無 Phase trailer 之 HEAD 維持 exit 0 相容並印出提醒
            self.assertEqual(
                compat_proc.returncode,
                0,
                f"expected exit 0 when --phase omitted:\nSTDOUT:\n{compat_proc.stdout}\nSTDERR:\n{compat_proc.stderr}",
            )
            self.assertIn("結論：通過", compat_proc.stdout)
            self.assertIn("提醒", compat_proc.stdout)
            self.assertIn("Phase", compat_proc.stdout)
            self.assertIn("--phase", compat_proc.stdout)
            self.assertIn("```json ac-trace-evidence", compat_proc.stdout)

            _git(
                repo,
                "commit",
                "--amend",
                "-q",
                "-m",
                "test(demo): Phase 不符的紅燈 commit\n\nPhase: demo-p2",
            )
            mismatch_proc = _run_cmd([*base_args, "--phase", "demo-p1"], cwd=repo)
            # AC-ASSERT: WFL0_S01_2 帶 --phase 但 HEAD 為 demo-p2 時應阻斷（exit 1）並提示正確 trailer
            self.assertEqual(
                mismatch_proc.returncode,
                1,
                f"expected exit 1 on mismatched Phase:\nSTDOUT:\n{mismatch_proc.stdout}\nSTDERR:\n{mismatch_proc.stderr}",
            )
            self.assertIn("結論：不通過", mismatch_proc.stdout)
            self.assertIn("demo-p2", mismatch_proc.stdout)
            self.assertIn("Phase: demo-p1", mismatch_proc.stdout)

            _git(
                repo,
                "commit",
                "--amend",
                "-q",
                "-m",
                "test(demo): 重複 Phase 的紅燈 commit\n\nPhase: demo-p1\nPhase: demo-p2",
            )
            dup_proc = _run_cmd([*base_args, "--phase", "demo-p1"], cwd=repo)
            self.assertEqual(
                dup_proc.returncode,
                1,
                f"expected exit 1 on duplicate Phase:\nSTDOUT:\n{dup_proc.stdout}\nSTDERR:\n{dup_proc.stderr}",
            )
            self.assertIn("結論：不通過", dup_proc.stdout)
            self.assertIn("Phase: demo-p1", dup_proc.stdout)

    def test_WFL0_S01_3_bdd_skill_documents_phase_trailer_and_passes_qa_gates(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S01_3",
            self._test_id(),
            "fake",
            "inspect bdd-acceptance/skill/SKILL.md sections 3 & 9 and execute real QA gates",
        )
        doc_bytes = BDD_SKILL_DOC.read_bytes()
        doc_text = doc_bytes.decode("utf-8")
        sec3 = _extract_section(doc_text, "## 3.", "## 4.")
        sec9 = _extract_section(doc_text, "## 9.", "## 10.")

        # AC-ASSERT: WFL0_S01_3 bdd-acceptance/skill/SKILL.md 第 3 與第 9 節須明確載明 Phase: trailer 與 --phase 檢核用法
        self.assertIn("Phase:", sec3, "Section 3 must document Phase: trailer")
        self.assertIn("--phase", sec3, "Section 3 must document --phase flag")
        self.assertIn("Phase:", sec9, "Section 9 must document Phase: trailer")
        self.assertIn("--phase", sec9, "Section 9 must document --phase flag")
        self.assertLessEqual(len(doc_bytes), 36000)

        size_proc = _run_cmd([_bash_bin(), str(DOC_SIZE_GATE), "--ci"], cwd=REPO_ROOT)
        neut_proc = _run_cmd([_bash_bin(), str(NEUTRALITY_GATE), "--ci"], cwd=REPO_ROOT)
        # AC-ASSERT: WFL0_S01_3 doc-size-gate.sh --ci 與 check-agent-neutrality.sh --ci 皆須回傳 exit 0
        self.assertEqual(
            size_proc.returncode,
            0,
            f"doc-size-gate failed:\n{size_proc.stdout}\n{size_proc.stderr}",
        )
        self.assertEqual(
            neut_proc.returncode,
            0,
            f"check-agent-neutrality failed:\n{neut_proc.stdout}\n{neut_proc.stderr}",
        )

    def test_WFL0_S02_1_verify_trailers_accepts_valid_squash_skip_report_and_red_commit(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S02_1",
            self._test_id(),
            "fake",
            "synthetic temp squash messages, review reports, and git red commit for verify-trailers.sh",
        )
        self.assertTrue(
            VERIFY_TRAILERS.is_file(),
            f"missing script: {VERIFY_TRAILERS}",
        )
        self.assertTrue(
            os.access(VERIFY_TRAILERS, os.X_OK),
            f"script not executable: {VERIFY_TRAILERS}",
        )

        sha = "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678"
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)

            squash_msg = tmp / "squash-ok.txt"
            _write_file(
                squash_msg,
                (
                    "feat(demo): 合併 demo-p1\n\n"
                    "完成 p1 功能實作。\n\n"
                    "Refs: demo-plan-v1\n"
                    "Phase: demo-p1\n"
                    f"Reviewed-SHA: {sha}\n"
                ),
            )
            p_squash = _run_cmd(
                [
                    _bash_bin(),
                    str(VERIFY_TRAILERS),
                    "--msg-file",
                    str(squash_msg),
                    "--phase",
                    "demo-p1",
                    "--refs",
                    "demo-plan-v1",
                    "--reviewed-sha",
                    sha,
                ],
                cwd=REPO_ROOT,
            )

            skip_msg = tmp / "skip-ok.txt"
            _write_file(
                skip_msg,
                (
                    "docs(demo): 文件錯字修正\n\n"
                    "Refs: demo-plan-v1\n"
                    "Phase: demo-p1\n"
                    "Skip-Review: demo-p1 純文件錯字修正\n"
                    f"Skip-Reviewed-SHA: {sha}\n"
                ),
            )
            p_skip = _run_cmd(
                [
                    _bash_bin(),
                    str(VERIFY_TRAILERS),
                    "--msg-file",
                    str(skip_msg),
                    "--phase",
                    "demo-p1",
                    "--refs",
                    "demo-plan-v1",
                    "--skip-review",
                    "--skip-reviewed-sha",
                    sha,
                ],
                cwd=REPO_ROOT,
            )

            report_zh = tmp / "review-zh.md"
            _write_file(
                report_zh,
                (
                    "# 審查紀錄\n\n"
                    "- 基準 SHA：`1111111111111111111111111111111111111111`\n"
                    f"- 受審 SHA：`{sha}`\n\n"
                    "無阻塞問題。\n\n"
                    "審查結論：通過\n\n"
                ),
            )
            p_rep_zh = _run_cmd(
                [
                    _bash_bin(),
                    str(VERIFY_TRAILERS),
                    "--review-report",
                    str(report_zh),
                    "--expected-sha",
                    sha,
                ],
                cwd=REPO_ROOT,
            )

            report_en = tmp / "review-en.md"
            _write_file(
                report_en,
                (
                    "# Review\r\n"
                    f"Reviewed-SHA: {sha}\r\n"
                    "\r\n"
                    "審查結論：通過\r\n"
                ),
            )
            p_rep_en = _run_cmd(
                [
                    _bash_bin(),
                    str(VERIFY_TRAILERS),
                    "--review-report",
                    str(report_en),
                    "--expected-sha",
                    sha,
                ],
                cwd=REPO_ROOT,
            )

            repo = tmp / "red-repo"
            _init_git_repo(repo, branch="feat/demo-p1")
            _write_file(repo / "README.md", "hello\n")
            _git(repo, "add", "README.md")
            _git(repo, "commit", "-q", "-m", "test(demo): 紅燈\n\nPhase: demo-p1")
            p_red = _run_cmd(
                [
                    _bash_bin(),
                    str(VERIFY_TRAILERS),
                    "--red-commit",
                    "HEAD",
                    "--phase",
                    "demo-p1",
                    "--workdir",
                    str(repo),
                ],
                cwd=REPO_ROOT,
            )

            # AC-ASSERT: WFL0_S02_1 verify-trailers.sh 四種合規模式皆回傳 exit 0 並輸出通過摘要
            for label, proc in (
                ("squash-reviewed", p_squash),
                ("squash-skip-review", p_skip),
                ("review-report-zh", p_rep_zh),
                ("review-report-en", p_rep_en),
                ("red-commit", p_red),
            ):
                self.assertEqual(
                    proc.returncode,
                    0,
                    f"{label} failed ({proc.returncode}):\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )
                self.assertTrue(proc.stdout.strip(), f"{label} expected pass summary on stdout")

    def test_WFL0_S02_2_verify_trailers_rejects_broken_trailers_mismatch_and_bad_args(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S02_2",
            self._test_id(),
            "fake",
            "synthetic temp broken trailers, mismatched review reports, red commits, and invalid CLI args",
        )
        self.assertTrue(
            VERIFY_TRAILERS.is_file(),
            f"missing script: {VERIFY_TRAILERS}",
        )

        sha1 = "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678"
        sha2 = "b2c3d4e5f60718293a4b5c6d7e8f901234567890"
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)

            # 1. Blank line splitting trailers
            split_msg = tmp / "split.txt"
            _write_file(
                split_msg,
                f"feat: split\n\nRefs: demo-plan-v1\nPhase: demo-p1\n\nReviewed-SHA: {sha1}\n",
            )
            # 2. Mixing Reviewed-SHA and Skip-Review
            mixed_msg = tmp / "mixed.txt"
            _write_file(
                mixed_msg,
                (
                    "feat: mixed\n\n"
                    "Refs: demo-plan-v1\n"
                    "Phase: demo-p1\n"
                    f"Reviewed-SHA: {sha1}\n"
                    "Skip-Review: demo-p1 docs only\n"
                    f"Skip-Reviewed-SHA: {sha1}\n"
                ),
            )
            # 3. Skip-Review missing non-empty reason
            no_reason_msg = tmp / "no-reason.txt"
            _write_file(
                no_reason_msg,
                (
                    "docs: no reason\n\n"
                    "Refs: demo-plan-v1\n"
                    "Phase: demo-p1\n"
                    "Skip-Review: demo-p1   \n"
                    f"Skip-Reviewed-SHA: {sha1}\n"
                ),
            )
            # 4. Duplicate conflicting Phase
            dup_phase_msg = tmp / "dup-phase.txt"
            _write_file(
                dup_phase_msg,
                (
                    "feat: dup phase\n\n"
                    "Refs: demo-plan-v1\n"
                    "Phase: demo-p1\n"
                    "Phase: demo-p2\n"
                    f"Reviewed-SHA: {sha1}\n"
                ),
            )
            # 5. Review report bad verdict (extra punctuation / needs fix)
            bad_verdict_1 = tmp / "rep-punct.md"
            _write_file(
                bad_verdict_1,
                f"- 受審 SHA：`{sha1}`\n\n審查結論：通過。\n",
            )
            bad_verdict_2 = tmp / "rep-fail.md"
            _write_file(
                bad_verdict_2,
                f"- 受審 SHA：`{sha1}`\n\n審查結論：需修正\n",
            )
            # 6. Review report SHA mismatch & missing SHA
            bad_sha_rep = tmp / "rep-bad-sha.md"
            _write_file(
                bad_sha_rep,
                f"- 受審 SHA：`{sha2}`\n\n審查結論：通過\n",
            )
            no_sha_rep = tmp / "rep-no-sha.md"
            _write_file(no_sha_rep, "# 審查紀錄\n\n無問題。\n\n審查結論：通過\n")
            conflict_sha_rep = tmp / "rep-conflict-sha.md"
            _write_file(
                conflict_sha_rep,
                f"- 受審 SHA：`{sha1}`\nReviewed-SHA: {sha2}\n\n審查結論：通過\n",
            )

            # 7. Red commits missing Phase / mismatched Phase
            repo = tmp / "bad-red-repo"
            _init_git_repo(repo, branch="feat/demo-p1")
            _write_file(repo / "a.txt", "1\n")
            _git(repo, "add", "a.txt")
            _git(repo, "commit", "-q", "-m", "test: no phase")
            no_phase_sha = _git(repo, "rev-parse", "HEAD").stdout.strip()
            _write_file(repo / "b.txt", "2\n")
            _git(repo, "add", "b.txt")
            _git(repo, "commit", "-q", "-m", "test: wrong phase\n\nPhase: demo-p2")
            wrong_phase_sha = _git(repo, "rev-parse", "HEAD").stdout.strip()

            violation_cases = [
                (
                    "blank-line-split",
                    [
                        "--msg-file", str(split_msg),
                        "--phase", "demo-p1",
                        "--refs", "demo-plan-v1",
                        "--reviewed-sha", sha1,
                    ],
                ),
                (
                    "mixed-in-reviewed-mode",
                    [
                        "--msg-file", str(mixed_msg),
                        "--phase", "demo-p1",
                        "--refs", "demo-plan-v1",
                        "--reviewed-sha", sha1,
                    ],
                ),
                (
                    "mixed-in-skip-mode",
                    [
                        "--msg-file", str(mixed_msg),
                        "--phase", "demo-p1",
                        "--refs", "demo-plan-v1",
                        "--skip-review",
                        "--skip-reviewed-sha", sha1,
                    ],
                ),
                (
                    "skip-review-empty-reason",
                    [
                        "--msg-file", str(no_reason_msg),
                        "--phase", "demo-p1",
                        "--refs", "demo-plan-v1",
                        "--skip-review",
                        "--skip-reviewed-sha", sha1,
                    ],
                ),
                (
                    "duplicate-phase",
                    [
                        "--msg-file", str(dup_phase_msg),
                        "--phase", "demo-p1",
                        "--refs", "demo-plan-v1",
                        "--reviewed-sha", sha1,
                    ],
                ),
                (
                    "report-extra-punctuation",
                    ["--review-report", str(bad_verdict_1), "--expected-sha", sha1],
                ),
                (
                    "report-verdict-needs-fix",
                    ["--review-report", str(bad_verdict_2), "--expected-sha", sha1],
                ),
                (
                    "report-sha-mismatch",
                    ["--review-report", str(bad_sha_rep), "--expected-sha", sha1],
                ),
                (
                    "report-sha-missing",
                    ["--review-report", str(no_sha_rep), "--expected-sha", sha1],
                ),
                (
                    "report-sha-conflict",
                    ["--review-report", str(conflict_sha_rep), "--expected-sha", sha1],
                ),
                (
                    "red-commit-missing-phase",
                    ["--red-commit", no_phase_sha, "--phase", "demo-p1", "--workdir", str(repo)],
                ),
                (
                    "red-commit-wrong-phase",
                    ["--red-commit", wrong_phase_sha, "--phase", "demo-p1", "--workdir", str(repo)],
                ),
            ]

            # AC-ASSERT: WFL0_S02_2 內容違規全數回傳 exit 1 並指出明確違規項
            for label, args in violation_cases:
                proc = _run_cmd([_bash_bin(), str(VERIFY_TRAILERS), *args], cwd=REPO_ROOT)
                self.assertEqual(
                    proc.returncode,
                    1,
                    f"{label} expected exit 1, got {proc.returncode}:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )
                self.assertTrue(proc.stderr.strip(), f"{label} expected diagnostic on stderr")

            non_git = tmp / "not-a-repo"
            non_git.mkdir()
            bad_arg_cases = [
                ("no-args", []),
                ("missing-refs", ["--msg-file", str(split_msg), "--phase", "demo-p1", "--reviewed-sha", sha1]),
                ("missing-msg-file", ["--msg-file", str(tmp / "nope.txt"), "--phase", "demo-p1", "--refs", "r1", "--reviewed-sha", sha1]),
                ("missing-report-file", ["--review-report", str(tmp / "nope.md"), "--expected-sha", sha1]),
                ("conflicting-modes", ["--msg-file", str(split_msg), "--review-report", str(bad_sha_rep), "--expected-sha", sha1]),
                ("conflicting-review-flags", ["--msg-file", str(split_msg), "--phase", "demo-p1", "--refs", "r1", "--reviewed-sha", sha1, "--skip-review", "--skip-reviewed-sha", sha1]),
                ("bad-sha-format", ["--review-report", str(bad_sha_rep), "--expected-sha", "abc1234"]),
                ("not-git-repo", ["--red-commit", "HEAD", "--phase", "demo-p1", "--workdir", str(non_git)]),
                ("invalid-rev", ["--red-commit", "nonexistent-rev-xyz", "--phase", "demo-p1", "--workdir", str(repo)]),
            ]

            # AC-ASSERT: WFL0_S02_2 無效參數、缺檔或非法模式一律回傳 exit 2 且 stdout 為空
            for label, args in bad_arg_cases:
                proc = _run_cmd([_bash_bin(), str(VERIFY_TRAILERS), *args], cwd=REPO_ROOT)
                self.assertEqual(
                    proc.returncode,
                    2,
                    f"{label} expected exit 2, got {proc.returncode}:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )
                self.assertEqual(proc.stdout, "", f"{label} expected empty stdout on exit 2")
                self.assertTrue(proc.stderr.strip(), f"{label} expected error message on stderr")


class WorkflowL0GatesP1Regressions(unittest.TestCase):
    """Boundary regression tests for ac_trace --phase and verify-trailers.sh."""

    def test_ac_trace_phase_flag_rejected_on_non_red_modes_and_blank_value(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            repo, approval_path, junit_cmd = _setup_synthetic_bdd_repo(tmp)
            _write_synthetic_red_files(repo, passing=False)
            _git(repo, "add", "app.py", "tests/test_demo.py", "docs/acceptance/demo.tests.md")
            _git(repo, "commit", "-q", "-m", "test: init\n\nPhase: demo-p1")

            common = [
                "--spec", "docs/acceptance/demo.md",
                "--approval", str(approval_path),
                "--manifest", "docs/acceptance/demo.tests.md",
                "--tests", "tests",
            ]
            bad_invocations = [
                ("run-with-phase", ["--run", *common, "--cmd", junit_cmd, "--phase", "demo-p1"]),
                ("diff-with-phase", ["--diff", "--spec", "docs/acceptance/demo.md", "--phase", "demo-p1"]),
                ("verify-chain-with-phase", ["--verify-chain", str(approval_path), "--phase", "demo-p1"]),
                ("coverage-with-phase", ["--coverage-only", *common, "--phase", "demo-p1"]),
                ("red-empty-phase", ["--red", "DEMO_S01_1", *common, "--cmd", junit_cmd, "--phase", ""]),
                ("red-blank-phase", ["--red", "DEMO_S01_1", *common, "--cmd", junit_cmd, "--phase", "   "]),
            ]
            for label, args in bad_invocations:
                proc = _run_cmd([sys.executable, "-B", str(AC_TRACE), *args], cwd=repo)
                self.assertEqual(
                    proc.returncode,
                    2,
                    f"{label} expected exit 2, got {proc.returncode}:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )

    def test_verify_trailers_spaces_duplicate_sha_and_edge_cases(self) -> None:
        sha1 = "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678"
        sha2 = "b2c3d4e5f60718293a4b5c6d7e8f901234567890"
        upper_sha = sha1.upper()
        with tempfile.TemporaryDirectory() as td:
            spaced = Path(td) / "dir with spaces"
            spaced.mkdir()

            msg_ok = spaced / "squash msg.txt"
            _write_file(
                msg_ok,
                f"feat: ok\n\nRefs: ref-1\nPhase: demo-p1\nReviewed-SHA: {sha1}\n",
            )
            p_ok = _run_cmd(
                [
                    _bash_bin(),
                    str(REPO_ROOT / "tests" / "scan-quiet.sh"),
                    _bash_bin(),
                    str(VERIFY_TRAILERS),
                    "--msg-file", str(msg_ok),
                    "--phase", "demo-p1",
                    "--refs", "ref-1",
                    "--reviewed-sha", sha1,
                ],
                cwd=REPO_ROOT,
            )
            self.assertEqual(p_ok.returncode, 0, f"{p_ok.stdout}\n{p_ok.stderr}")

            msg_dup_sha = spaced / "dup sha.txt"
            _write_file(
                msg_dup_sha,
                f"feat: dup\n\nRefs: ref-1\nPhase: demo-p1\nReviewed-SHA: {sha1}\nReviewed-SHA: {sha1}\n",
            )
            p_dup_sha = _run_cmd(
                [
                    _bash_bin(),
                    str(VERIFY_TRAILERS),
                    "--msg-file", str(msg_dup_sha),
                    "--phase", "demo-p1",
                    "--refs", "ref-1",
                    "--reviewed-sha", sha1,
                ],
                cwd=REPO_ROOT,
            )
            self.assertEqual(p_dup_sha.returncode, 1, f"{p_dup_sha.stdout}\n{p_dup_sha.stderr}")

            rep_table = spaced / "table report.md"
            _write_file(
                rep_table,
                (
                    "# Review\n\n"
                    "| 欄位 | 數值 |\n"
                    "|---|---|\n"
                    f"| **受審 SHA** | `{sha1}` |\n\n"
                    f"附註：提及 Skip-Reviewed-SHA: {sha2} 不應誤判為 Reviewed-SHA。\n\n"
                    "審查結論：通過\n"
                ),
            )
            p_tbl = _run_cmd(
                [
                    _bash_bin(),
                    str(VERIFY_TRAILERS),
                    "--review-report", str(rep_table),
                    "--expected-sha", sha1,
                ],
                cwd=REPO_ROOT,
            )
            self.assertEqual(p_tbl.returncode, 0, f"{p_tbl.stdout}\n{p_tbl.stderr}")

            rep_backtick = spaced / "backtick verdict.md"
            _write_file(rep_backtick, f"- 受審 SHA：`{sha1}`\n\n`審查結論：通過`\n")
            p_bt = _run_cmd(
                [
                    _bash_bin(),
                    str(VERIFY_TRAILERS),
                    "--review-report", str(rep_backtick),
                    "--expected-sha", sha1,
                ],
                cwd=REPO_ROOT,
            )
            self.assertEqual(p_bt.returncode, 1, f"{p_bt.stdout}\n{p_bt.stderr}")

            p_upper = _run_cmd(
                [
                    _bash_bin(),
                    str(VERIFY_TRAILERS),
                    "--review-report", str(rep_table),
                    "--expected-sha", upper_sha,
                ],
                cwd=REPO_ROOT,
            )
            self.assertEqual(p_upper.returncode, 2, f"{p_upper.stdout}\n{p_upper.stderr}")
            self.assertEqual(p_upper.stdout, "")

            repo = spaced / "repo with spaces"
            _init_git_repo(repo, branch="feat/demo-p1")
            _write_file(repo / "x.txt", "1\n")
            _git(repo, "add", "x.txt")
            _git(repo, "commit", "-q", "-m", "test: dup\n\nPhase: demo-p1\nPhase: demo-p1")
            p_red_dup = _run_cmd(
                [
                    _bash_bin(),
                    str(VERIFY_TRAILERS),
                    "--red-commit", "HEAD",
                    "--phase", "demo-p1",
                    "--workdir", str(repo),
                ],
                cwd=REPO_ROOT,
            )
            self.assertEqual(p_red_dup.returncode, 1, f"{p_red_dup.stdout}\n{p_red_dup.stderr}")


if __name__ == "__main__":
    unittest.main()
