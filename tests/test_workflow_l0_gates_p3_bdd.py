#!/usr/bin/env python3
"""BDD acceptance tests for workflow-l0-gates Phase 3 (WFL0_S05..S06)."""

from __future__ import annotations

import hashlib
import json
import os
import shlex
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
CHECK_ARTIFACTS = TW_SCRIPTS / "check-artifacts.sh"
L0_STATE_GATE = TW_SCRIPTS / "l0-state-gate.py"
L0_AUDIT_GATES = TW_SCRIPTS / "l0-audit-gates.py"
VERIFY_TRAILERS = (
    REPO_ROOT / "git-branch-workflow" / "skill" / "scripts" / "verify-trailers.sh"
)
AC_TRACE = REPO_ROOT / "bdd-acceptance" / "tools" / "ac_trace.py"
JUNIT_RUNNER = REPO_ROOT / "bdd-acceptance" / "tools" / "junit_runner.py"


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


def _run_audit_gate(
    args: List[str],
    cwd: Optional[Path] = None,
) -> subprocess.CompletedProcess:
    return _run_cmd(
        [sys.executable, "-B", str(L0_AUDIT_GATES), *args],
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
        raise AssertionError(
            f"{label}: expected JSON object, got {type(data).__name__}"
        )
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


def _init_git_repo(repo: Path, branch: str = "main") -> None:
    repo.mkdir(parents=True, exist_ok=True)
    _git(repo, "init", "-q")
    _git(repo, "checkout", "-q", "-b", branch)
    _git(repo, "config", "user.name", "Test User")
    _git(repo, "config", "user.email", "test@example.com")
    _git(repo, "config", "commit.gpgsign", "false")


def _make_skip_doc(files: List[str], reason: str = "純文件排版與圖片更新") -> str:
    lines = [
        "# Audit Skip Record: M1",
        "",
        "## 跳過理由",
        f"- {reason}",
        "",
        "## 變更檔案清單",
    ]
    lines.extend(files)
    lines.extend(
        [
            "",
            "## 自核證據",
            "- 僅更新文件與圖檔，markdown 檢查 exit 0",
            "",
        ]
    )
    return "\n".join(lines)


def _snapshot_tree(root: Path) -> Tuple[str, Dict[str, str]]:
    """Return (git_status_porcelain, {rel_path: sha256}) for a repo."""
    status = _git(root, "status", "--porcelain", "--untracked-files=all").stdout
    hashes: Dict[str, str] = {}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d != ".git")
        for fname in sorted(filenames):
            fpath = Path(dirpath) / fname
            rel = fpath.relative_to(root).as_posix()
            hashes[rel] = hashlib.sha256(fpath.read_bytes()).hexdigest()
    return status, hashes


def _setup_synthetic_ac_repo(tmp: Path) -> Tuple[Path, Path, str]:
    """Create a minimal synthetic repo for testing ac_trace.py --red --phase."""
    repo = tmp / "ac-repo"
    records = tmp / "ac-records"
    records.mkdir(parents=True, exist_ok=True)
    _init_git_repo(repo, branch="feat/e2e-demo")

    spec_text = (
        "# 驗收規格：端到端示範\n\n"
        "- 主題：端到端示範\n"
        "- ID 前綴：E2E\n\n"
        "## 案例展開檢查清單\n\n"
        "| 項目 | 是否適用 | 對應情境或不適用原因 |\n"
        "|---|---|---|\n"
        "| 正常流程 | 適用 | E2E_S01 |\n\n"
        "## E2E_S01 示範\n\n"
        "```gherkin\n"
        "Scenario: 示範\n"
        "  Given 合成環境\n"
        "  When 呼叫函式\n"
        "  Then 回傳正確值\n"
        "```\n\n"
        "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |\n"
        "|---|---|---|---|---|---|---|\n"
        "| E2E_S01_1 | 驗證示範函式 | 回傳 ok | 正常 | 新增 | unit | fake（暫存合成模組） |\n"
    )
    spec_rel = Path("docs/acceptance/e2e.md")
    _write_file(repo / spec_rel, spec_text)
    _git(repo, "add", str(spec_rel))
    _git(repo, "commit", "-q", "-m", "docs(e2e): add spec")
    spec_sha = _git(repo, "rev-parse", "HEAD").stdout.strip()
    spec_hash = _git(repo, "hash-object", str(spec_rel)).stdout.strip()

    diff_proc = _run_cmd(
        [sys.executable, "-B", str(AC_TRACE), "--diff", "--spec", str(spec_rel)],
        cwd=repo,
    )
    if diff_proc.returncode != 0:
        raise AssertionError(
            f"ac_trace --diff failed:\n{diff_proc.stdout}\n{diff_proc.stderr}"
        )

    approval_path = records / "approval-v1.md"
    _write_file(
        approval_path,
        (
            "# 核准紀錄：端到端示範 v1\n\n"
            "- 版本：v1\n"
            "- 規格路徑：docs/acceptance/e2e.md\n"
            f"- 規格 commit：{spec_sha}\n"
            f"- 規格雜湊：{spec_hash}\n"
            "- 核准日期：2026-12-13\n"
            f"- 使用者原話：「核准 v1（{spec_sha[:7]}）」\n"
            "- 核准範圍：新增 1、修改 0、移除 0、未變 0\n\n"
            "## 接受的例外\n\n"
            "| 案例 ID | 例外種類 | 剩餘風險 |\n"
            "|---|---|---|\n\n"
            f"{diff_proc.stdout}"
        ),
    )

    _write_file(repo / "demo_mod.py", "def run():\n    return 'not-ready'\n")
    _write_file(
        repo / "tests" / "test_e2e_demo.py",
        (
            "import json\n"
            "import os\n"
            "import sys\n"
            "import unittest\n"
            "from pathlib import Path\n\n"
            "sys.path.insert(0, str(Path(__file__).resolve().parent.parent))\n"
            "import demo_mod\n\n"
            "class DemoTests(unittest.TestCase):\n"
            "    def test_E2E_S01_1_ok(self):\n"
            "        run_dir = os.environ.get('AC_RUN_DIR')\n"
            "        if run_dir:\n"
            "            row = {'case': 'E2E_S01_1', 'test': 'test_e2e_demo.DemoTests::test_E2E_S01_1_ok', 'mode': 'fake', 'detail': 'synthetic'}\n"
            "            with (Path(run_dir) / 'data-sources.jsonl').open('a', encoding='utf-8', newline='\\n') as fh:\n"
            "                fh.write(json.dumps(row, ensure_ascii=False) + '\\n')\n"
            "        # AC-ASSERT: E2E_S01_1 must return ok\n"
            "        self.assertEqual(demo_mod.run(), 'ok')\n"
        ),
    )
    _write_file(
        repo / "docs" / "acceptance" / "e2e.tests.md",
        (
            "# 測試清單：e2e\n\n"
            "| 案例 ID | 測試識別 | 原始檔 |\n"
            "|---|---|---|\n"
            "| E2E_S01_1 | test_e2e_demo.DemoTests::test_E2E_S01_1_ok | tests/test_e2e_demo.py |\n"
        ),
    )
    _git(repo, "add", "demo_mod.py", "tests/test_e2e_demo.py", "docs/acceptance/e2e.tests.md")
    _git(
        repo,
        "commit",
        "-q",
        "-m",
        "test(e2e): add red test\n\nPhase: e2e-p1",
    )
    junit_cmd = (
        f"{shlex.quote(sys.executable)} -B {shlex.quote(str(JUNIT_RUNNER))} "
        "--out {junit_dir} --pattern 'test_e2e_*.py' tests"
    )
    return repo, approval_path, junit_cmd


class WorkflowL0GatesP3BddTests(unittest.TestCase):
    """BDD acceptance tests for WFL0_S05 and WFL0_S06."""

    def _test_id(self) -> str:
        return (
            "test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::"
            f"{self._testMethodName}"
        )

    def test_WFL0_S05_1_check_artifacts_skip_workdir_matches_real_git_changes_and_compat(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S05_1",
            self._test_id(),
            "fake",
            "synthetic git repo with staged/unstaged/untracked doc-only changes and audit-m1-skip.md",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            repo = tmp / "repo"
            run_dir = tmp / "run"
            _init_git_repo(repo)
            _write_file(repo / "docs" / "guide.md", "# Guide\nInitial\n")
            _write_file(repo / "README.txt", "Initial readme\n")
            _write_file(repo / "src" / "app.py", "def main():\n    return 1\n")
            _git(repo, "add", ".")
            _git(repo, "commit", "-q", "-m", "chore: initial")
            base_sha = _git(repo, "rev-parse", "HEAD").stdout.strip()

            # Staged .md edit, unstaged .txt edit, untracked .png image
            _write_file(repo / "docs" / "guide.md", "# Guide\nUpdated\n")
            _git(repo, "add", "docs/guide.md")
            _write_file(repo / "README.txt", "Updated readme\n")
            _write_file(repo / "assets" / "diagram.png", "PNG-PLACEHOLDER")

            skip_doc = run_dir / "audit-m1-skip.md"
            _write_file(
                skip_doc,
                _make_skip_doc(
                    [
                        "- `docs/guide.md`（排版微調）",
                        "- `README.txt`",
                        "- `assets/diagram.png`",
                    ]
                ),
            )

            proc_wd = _run_cmd(
                [
                    _bash_bin(),
                    str(CHECK_ARTIFACTS),
                    "skip",
                    str(skip_doc),
                    "--workdir",
                    str(repo),
                ],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S05_1 工作樹僅變更與新增白名單文件檔且自報清單完全吻合時，帶 --workdir 應回傳 exit 0
            self.assertEqual(
                proc_wd.returncode,
                0,
                f"skip --workdir failed:\nSTDOUT:\n{proc_wd.stdout}\nSTDERR:\n{proc_wd.stderr}",
            )

            # Commit staged doc change and verify --base-ref compares against base_sha + untracked
            _git(repo, "commit", "-q", "-m", "docs: update guide")
            proc_base = _run_cmd(
                [
                    _bash_bin(),
                    str(CHECK_ARTIFACTS),
                    "skip",
                    str(skip_doc),
                    "--workdir",
                    str(repo),
                    "--base-ref",
                    base_sha,
                ],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S05_1 搭配 --workdir 與 --base-ref 比對自基準點以來的真實變更與未追蹤集合應回傳 exit 0
            self.assertEqual(
                proc_base.returncode,
                0,
                f"skip --workdir --base-ref failed:\nSTDOUT:\n{proc_base.stdout}\nSTDERR:\n{proc_base.stderr}",
            )

            # Legacy 2-arg invocation without --workdir remains backward compatible
            proc_compat = _run_cmd(
                [_bash_bin(), str(CHECK_ARTIFACTS), "skip", str(skip_doc)],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S05_1 不帶 --workdir 的既有 2 參數呼叫應維持完全相容回傳 exit 0
            self.assertEqual(
                proc_compat.returncode,
                0,
                f"legacy 2-arg skip failed:\nSTDOUT:\n{proc_compat.stdout}\nSTDERR:\n{proc_compat.stderr}",
            )

    def test_WFL0_S05_2_check_artifacts_skip_workdir_blocks_unreported_code_and_drift(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S05_2",
            self._test_id(),
            "fake",
            "synthetic git repo with unreported .py/.sh code modifications and over-reported extra path",
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            repo = tmp / "repo"
            run_dir = tmp / "run"
            _init_git_repo(repo)
            _write_file(repo / "docs" / "guide.md", "# Guide\nInitial\n")
            _write_file(repo / "src" / "app.py", "def main():\n    return 1\n")
            _git(repo, "add", ".")
            _git(repo, "commit", "-q", "-m", "chore: initial")

            # Case 1: real .py code edit not reported in skip doc
            _write_file(repo / "docs" / "guide.md", "# Guide\nUpdated\n")
            _write_file(repo / "src" / "app.py", "def main():\n    return 2\n")
            skip_only_doc = run_dir / "audit-m1-skip-only-doc.md"
            _write_file(skip_only_doc, _make_skip_doc(["- `docs/guide.md`"]))

            proc_py = _run_cmd(
                [
                    _bash_bin(),
                    str(CHECK_ARTIFACTS),
                    "skip",
                    str(skip_only_doc),
                    "--workdir",
                    str(repo),
                ],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S05_2 工作樹實際修改 .py 卻漏報於 skip 清單時應回傳 exit 1 並於 stderr 列出 src/app.py
            self.assertEqual(proc_py.returncode, 1, proc_py.stderr)
            self.assertIn("src/app.py", proc_py.stderr)

            # Case 2: revert .py, add untracked .sh file not reported
            _git(repo, "checkout", "--", "src/app.py")
            _write_file(repo / "scripts" / "helper.sh", "#!/usr/bin/env bash\necho hi\n")
            proc_sh = _run_cmd(
                [
                    _bash_bin(),
                    str(CHECK_ARTIFACTS),
                    "skip",
                    str(skip_only_doc),
                    "--workdir",
                    str(repo),
                ],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S05_2 工作樹存在未追蹤 .sh 卻漏報於 skip 清單時應回傳 exit 1 並於 stderr 列出 scripts/helper.sh
            self.assertEqual(proc_sh.returncode, 1, proc_sh.stderr)
            self.assertIn("scripts/helper.sh", proc_sh.stderr)

            # Case 3: remove untracked .sh, over-report extra untouched .md file
            (repo / "scripts" / "helper.sh").unlink()
            skip_extra = run_dir / "audit-m1-skip-extra.md"
            _write_file(
                skip_extra,
                _make_skip_doc(["- `docs/guide.md`", "- `docs/phantom.md`"]),
            )
            proc_extra = _run_cmd(
                [
                    _bash_bin(),
                    str(CHECK_ARTIFACTS),
                    "skip",
                    str(skip_extra),
                    "--workdir",
                    str(repo),
                ],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S05_2 自報清單多出未實際異動之檔案時應回傳 exit 1 並於 stderr 列出多報路徑
            self.assertEqual(proc_extra.returncode, 1, proc_extra.stderr)
            self.assertIn("docs/phantom.md", proc_extra.stderr)

    def test_WFL0_S06_1_verify_refs_accepts_valid_anchors_window_symbols_and_cmd_evidence(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S06_1",
            self._test_id(),
            "fake",
            "synthetic source file and compliant audit report with file:line, #L anchor, window symbols, and command evidence",
        )
        self.assertTrue(
            L0_AUDIT_GATES.is_file(), f"missing script: {L0_AUDIT_GATES}"
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            workdir = tmp / "work"
            src_lines = [
                '"""Calculator module."""',
                "",
                "DEFAULT_RATE = 0.05",
                "",
                "",
                "def calculate_total(amount, rate=DEFAULT_RATE):",
                "    if amount < 0:",
                "        raise ValueError('negative')",
                "    subtotal = amount",
                "    tax = subtotal * rate",
                "    return subtotal + tax",
                "",
                "",
                "class TaxRate:",
                "    def __init__(self, rate):",
                "        self.rate = rate",
                "",
                "    def apply(self, amount):",
                "        return amount * self.rate",
                "",
            ]
            _write_file(workdir / "src" / "calculator.py", "\n".join(src_lines))

            report = tmp / "audit-ok.md"
            _write_file(
                report,
                (
                    "# Audit Report: M1\n\n"
                    "## 問題清單\n\n"
                    "- [阻塞] `src/calculator.py:10-11` 的 `calculate_total` 與 `DEFAULT_RATE`（位於視窗內）未處理捨入誤差。\n"
                    "- [阻塞] `src/calculator.py#L18` 中 `TaxRate.apply()` 缺少負數檢查。\n"
                    "- [阻塞] 驗證失敗，實測：`python3 -m unittest` 結束碼 exit 1。\n"
                    "- [建議] 可再補充型別註解（`nonexistent_in_suggestion` 屬建議項，不應受阻）。\n\n"
                    "```markdown\n"
                    "- [阻塞] fenced/fake.py:999 這個在程式碼區塊內的假阻塞必須被忽略\n"
                    "```\n\n"
                    "審計結論：需修正\n"
                ),
            )

            proc = _run_audit_gate(
                [
                    "verify-refs",
                    "--report",
                    str(report),
                    "--workdir",
                    str(workdir),
                    "--window",
                    "5",
                ],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S06_1 合規審計報告通過 verify-refs 應回傳 exit 0、ok: true 且 finding_count: 0
            self.assertEqual(
                proc.returncode,
                0,
                f"verify-refs expected exit 0:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
            )
            data = _parse_json(proc, "verify-refs ok")
            self.assertEqual(data.get("gate"), "verify-refs")
            self.assertTrue(data.get("ok"))
            self.assertEqual(data.get("finding_count"), 0)
            self.assertEqual(data.get("findings"), [])

    def test_WFL0_S06_2_verify_refs_blocks_missing_escape_oob_symbol_and_no_evidence(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S06_2",
            self._test_id(),
            "fake",
            "synthetic source tree and audit report containing all five verify-refs violation classes",
        )
        self.assertTrue(
            L0_AUDIT_GATES.is_file(), f"missing script: {L0_AUDIT_GATES}"
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            workdir = tmp / "work"
            _write_file(tmp / "outside_secret.txt", "TOP_SECRET_LINE\n")
            _write_file(
                workdir / "src" / "app.py",
                (
                    "def real_handler(req):\n"
                    "    return {'ok': True}\n"
                    "\n"
                    "def another_fn():\n"
                    "    return 42\n"
                ),
            )

            report = tmp / "audit-violations.md"
            _write_file(
                report,
                (
                    "# Audit Report: M1\n\n"
                    "## 問題清單\n\n"
                    "1. [阻塞] `src/missing_module.py:5` 缺少初始化檢查。\n"
                    "2. [阻塞] `../outside_secret.txt:1` 含敏感設定。\n"
                    "3. [阻塞] `src/app.py:99` 的回傳值不正確。\n"
                    "4. [阻塞] `src/app.py:1` 的 `ghost_symbol` 未定義卻被呼叫。\n"
                    "5. [阻塞] 整體模組架構不夠清楚，請重新整理。\n\n"
                    "審計結論：需修正\n"
                ),
            )

            proc = _run_audit_gate(
                [
                    "verify-refs",
                    "--report",
                    str(report),
                    "--workdir",
                    str(workdir),
                    "--window",
                    "2",
                ],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S06_2 五類引用違規應全數被攔截回傳 exit 1 並列出對應 rule_id
            self.assertEqual(
                proc.returncode,
                1,
                f"verify-refs expected exit 1:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
            )
            data = _parse_json(proc, "verify-refs violations")
            self.assertEqual(data.get("gate"), "verify-refs")
            self.assertFalse(data.get("ok"))
            findings = data.get("findings", [])
            self.assertEqual(data.get("finding_count"), len(findings))
            rule_ids = {f.get("rule_id") for f in findings if isinstance(f, dict)}
            expected_rules = {
                "REF_PATH_MISSING",
                "REF_PATH_ESCAPE",
                "REF_LINE_OUT_OF_RANGE",
                "REF_SYMBOL_NOT_IN_WINDOW",
                "REF_BLOCKER_NO_EVIDENCE",
            }
            self.assertTrue(
                expected_rules.issubset(rule_ids),
                f"missing expected rule_ids: {expected_rules - rule_ids}; got {rule_ids}",
            )

    def test_WFL0_S06_3_audit_preflight_checks_ac_refs_hash_mismatch_draft_and_writeback(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S06_3",
            self._test_id(),
            "fake",
            "synthetic context-map.md, rulings JSON, and audit report texts for compliant and 4 violation cases",
        )
        self.assertTrue(
            L0_AUDIT_GATES.is_file(), f"missing script: {L0_AUDIT_GATES}"
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            workdir = tmp / "work"
            workdir.mkdir(parents=True, exist_ok=True)

            context_map = tmp / "context-map.md"
            _write_file(
                context_map,
                (
                    "# Context Map\n\n"
                    "| SRC_ID | REL_PATH | 用途 |\n"
                    "|---|---|---|\n"
                    "| SRC_SPEC | docs/spec.md | 規格 |\n"
                    "| SRC_API | api/schema.json | 契約 |\n\n"
                    "- 亦登記：[ac:SRC_EXTRA/notes/design.md]\n"
                ),
            )

            rulings_ok = tmp / "rulings-ok.json"
            _write_file(
                rulings_ok,
                json.dumps(
                    {
                        "rulings": [
                            {
                                "id": "R-001",
                                "status": "approved",
                                "review_impact": "class_c",
                                "verification": {"state": "VERIFIED"},
                            }
                        ]
                    },
                    ensure_ascii=False,
                    indent=2,
                )
                + "\n",
            )

            report_ok = tmp / "report-ok.md"
            _write_file(
                report_ok,
                (
                    "# Audit Report\n\n"
                    "- 參考 [ac:SRC_SPEC/docs/spec.md] 與 [ac:SRC_EXTRA/notes/design.md]。\n"
                    "- 僅執行唯讀檢查 `git status` 與 `git diff --name-only`。\n"
                    "審計結論：通過\n"
                ),
            )

            proc_ok = _run_audit_gate(
                [
                    "audit-preflight",
                    "--workdir",
                    str(workdir),
                    "--context-map",
                    str(context_map),
                    "--report",
                    str(report_ok),
                    "--rulings-json",
                    str(rulings_ok),
                ],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S06_3 合規 [ac:...]、核准裁示與唯讀指令應通過 audit-preflight 回傳 exit 0
            self.assertEqual(
                proc_ok.returncode,
                0,
                f"audit-preflight ok failed:\nSTDOUT:\n{proc_ok.stdout}\nSTDERR:\n{proc_ok.stderr}",
            )
            ok_data = _parse_json(proc_ok, "audit-preflight ok")
            self.assertEqual(ok_data.get("gate"), "audit-preflight")
            self.assertTrue(ok_data.get("ok"))
            self.assertEqual(ok_data.get("finding_count"), 0)

            # Violation 1: Unregistered [ac:...]
            report_unreg = tmp / "report-unreg.md"
            _write_file(
                report_unreg,
                "- 引用未登記來源 [ac:SRC_GHOST/secret/plan.md]。\n",
            )
            proc_unreg = _run_audit_gate(
                [
                    "audit-preflight",
                    "--workdir",
                    str(workdir),
                    "--context-map",
                    str(context_map),
                    "--report",
                    str(report_unreg),
                ],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S06_3 未登記 [ac:...] 應回傳 exit 1 並標記 AC_REF_UNREGISTERED
            self.assertEqual(proc_unreg.returncode, 1, proc_unreg.stdout)
            unreg_rules = {
                f.get("rule_id")
                for f in _parse_json(proc_unreg, "unreg").get("findings", [])
            }
            self.assertIn("AC_REF_UNREGISTERED", unreg_rules)

            # Violation 2: SOURCE_HASH_MISMATCH
            rulings_mismatch = tmp / "rulings-mismatch.json"
            _write_file(
                rulings_mismatch,
                json.dumps(
                    {
                        "entries": [
                            {
                                "id": "R-002",
                                "status": "approved",
                                "verification": {"state": "SOURCE_HASH_MISMATCH"},
                            }
                        ]
                    }
                )
                + "\n",
            )
            proc_mismatch = _run_audit_gate(
                [
                    "audit-preflight",
                    "--workdir",
                    str(workdir),
                    "--rulings-json",
                    str(rulings_mismatch),
                ],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S06_3 SOURCE_HASH_MISMATCH 應回傳 exit 1 並標記 RAG_SOURCE_HASH_MISMATCH
            self.assertEqual(proc_mismatch.returncode, 1, proc_mismatch.stdout)
            mismatch_rules = {
                f.get("rule_id")
                for f in _parse_json(proc_mismatch, "mismatch").get("findings", [])
            }
            self.assertIn("RAG_SOURCE_HASH_MISMATCH", mismatch_rules)

            # Violation 3: draft ruling used for Class C block
            rulings_draft = tmp / "rulings-draft.json"
            _write_file(
                rulings_draft,
                json.dumps(
                    [
                        {
                            "id": "R-003",
                            "status": "draft",
                            "review_impact": "class_c",
                            "verification": {"state": "VERIFIED"},
                        }
                    ]
                )
                + "\n",
            )
            proc_draft = _run_audit_gate(
                [
                    "audit-preflight",
                    "--workdir",
                    str(workdir),
                    "--rulings-json",
                    str(rulings_draft),
                ],
                cwd=tmp,
            )
            # AC-ASSERT: WFL0_S06_3 draft 裁示用於 C 類阻斷應回傳 exit 1 並標記 RAG_DRAFT_CLASS_C_BLOCK
            self.assertEqual(proc_draft.returncode, 1, proc_draft.stdout)
            draft_rules = {
                f.get("rule_id")
                for f in _parse_json(proc_draft, "draft").get("findings", [])
            }
            self.assertIn("RAG_DRAFT_CLASS_C_BLOCK", draft_rules)

            # Violation 4: readonly writeback commands
            for idx, cmd_text in enumerate(
                [
                    "請執行 `rag_draft --topic auth` 寫入草案。\n",
                    "執行 `stage_draft --id R-1` 提交。\n",
                    "呼叫 `rebuild --index all` 重建知識庫。\n",
                    "執行 `reconcile --apply` 同步狀態。\n",
                    "執行 `python3 tool.py --write out.json`。\n",
                    "直接執行 `git commit -m \"fix\"` 完成提交。\n",
                ]
            ):
                txt_file = tmp / f"writeback-{idx}.md"
                _write_file(txt_file, cmd_text)
                proc_wb = _run_audit_gate(
                    [
                        "audit-preflight",
                        "--workdir",
                        str(workdir),
                        "--text",
                        str(txt_file),
                    ],
                    cwd=tmp,
                )
                # AC-ASSERT: WFL0_S06_3 寫回指令應全數回傳 exit 1 並標記 READONLY_WRITEBACK_FORBIDDEN
                self.assertEqual(
                    proc_wb.returncode,
                    1,
                    f"writeback case {idx} expected exit 1: {cmd_text!r}\nSTDOUT:\n{proc_wb.stdout}",
                )
                wb_rules = {
                    f.get("rule_id")
                    for f in _parse_json(proc_wb, f"wb-{idx}").get("findings", [])
                }
                self.assertIn("READONLY_WRITEBACK_FORBIDDEN", wb_rules)

    def test_WFL0_S06_4_e2e_all_l0_clis_exit_codes_cross_cwd_and_readonly_zero_diff(
        self,
    ) -> None:
        record_data_source(
            "WFL0_S06_4",
            self._test_id(),
            "fake",
            "subprocess E2E invocation of all 5 L0 CLIs from external CWD verifying exit 0/1/2, zero traceback, and zero diff on target repo",
        )
        self.assertTrue(
            L0_AUDIT_GATES.is_file(), f"missing script: {L0_AUDIT_GATES}"
        )
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            caller_cwd = tmp / "caller-cwd"
            caller_cwd.mkdir(parents=True, exist_ok=True)

            # Target synthetic git repo that must remain 100% unmodified
            target_repo = tmp / "target-repo"
            _init_git_repo(target_repo)
            _write_file(target_repo / "docs" / "notes.md", "# Notes\nLine 2\n")
            _write_file(
                target_repo / "src" / "service.py",
                "def check_health():\n    return True\n",
            )
            _git(target_repo, "add", ".")
            _git(
                target_repo,
                "commit",
                "-q",
                "-m",
                "test(e2e): baseline commit\n\nPhase: e2e-target",
            )
            # Leave one whitelisted doc modification in working tree for skip check
            _write_file(
                target_repo / "docs" / "notes.md", "# Notes\nLine 2\nLine 3\n"
            )

            before_status, before_hashes = _snapshot_tree(target_repo)
            before_head = _git(target_repo, "rev-parse", "HEAD").stdout.strip()

            artifacts = tmp / "artifacts"
            skip_ok = artifacts / "skip-ok.md"
            _write_file(skip_ok, _make_skip_doc(["- `docs/notes.md`"]))
            skip_drift = artifacts / "skip-drift.md"
            _write_file(
                skip_drift,
                _make_skip_doc(["- `docs/notes.md`", "- `docs/other.md`"]),
            )
            ms_ok = artifacts / "milestones-ok.md"
            _write_file(
                ms_ok,
                (
                    "# Milestones: e2e\n\n"
                    "## 規劃總覽\nDemo\n\n"
                    "## 介面契約與共用規範\nDemo\n\n"
                    "## 里程碑清單\n\n"
                    "### M1: First\n"
                    "- **目標**：First\n"
                    "- **前置依賴**：無\n"
                    "- **自動化驗收指令**：`echo ok`\n\n"
                    "## 平行工作軌與風險控管\nDemo\n"
                ),
            )
            ms_cycle = artifacts / "milestones-cycle.md"
            _write_file(
                ms_cycle,
                (
                    "# Milestones: cycle\n\n"
                    "## 規劃總覽\nDemo\n\n"
                    "## 介面契約與共用規範\nDemo\n\n"
                    "## 里程碑清單\n\n"
                    "### M1: First\n"
                    "- **目標**：First\n"
                    "- **前置依賴**：M2\n"
                    "- **自動化驗收指令**：`echo ok`\n\n"
                    "### M2: Second\n"
                    "- **目標**：Second\n"
                    "- **前置依賴**：M1\n"
                    "- **自動化驗收指令**：`echo ok`\n\n"
                    "## 平行工作軌與風險控管\nDemo\n"
                ),
            )
            audit_ok = artifacts / "audit-ok.md"
            _write_file(
                audit_ok,
                (
                    "# Audit Report\n\n"
                    "- [阻塞] `src/service.py:1` 的 `check_health` 應記錄耗時。\n\n"
                    "審計結論：需修正\n"
                ),
            )
            audit_bad = artifacts / "audit-bad.md"
            _write_file(
                audit_bad,
                "# Audit Report\n\n- [阻塞] `src/missing.py:1` 不存在。\n\n審計結論：需修正\n",
            )

            all_procs: List[Tuple[str, subprocess.CompletedProcess, int]] = [
                # 1. verify-trailers.sh (0 / 1 / 2)
                (
                    "verify-trailers ok",
                    _run_cmd(
                        [
                            _bash_bin(),
                            str(VERIFY_TRAILERS),
                            "--red-commit",
                            "HEAD",
                            "--phase",
                            "e2e-target",
                            "--workdir",
                            str(target_repo),
                        ],
                        cwd=caller_cwd,
                    ),
                    0,
                ),
                (
                    "verify-trailers mismatch",
                    _run_cmd(
                        [
                            _bash_bin(),
                            str(VERIFY_TRAILERS),
                            "--red-commit",
                            "HEAD",
                            "--phase",
                            "wrong-phase",
                            "--workdir",
                            str(target_repo),
                        ],
                        cwd=caller_cwd,
                    ),
                    1,
                ),
                (
                    "verify-trailers bad args",
                    _run_cmd(
                        [_bash_bin(), str(VERIFY_TRAILERS), "--red-commit", "HEAD"],
                        cwd=caller_cwd,
                    ),
                    2,
                ),
                # 2. l0-state-gate.py (0 / 1 / 2)
                (
                    "l0-state-gate ok",
                    _run_cmd(
                        [
                            sys.executable,
                            "-B",
                            str(L0_STATE_GATE),
                            "route-plan",
                            "--milestones",
                            str(ms_ok),
                        ],
                        cwd=caller_cwd,
                    ),
                    0,
                ),
                (
                    "l0-state-gate cycle",
                    _run_cmd(
                        [
                            sys.executable,
                            "-B",
                            str(L0_STATE_GATE),
                            "route-plan",
                            "--milestones",
                            str(ms_cycle),
                        ],
                        cwd=caller_cwd,
                    ),
                    1,
                ),
                (
                    "l0-state-gate missing file",
                    _run_cmd(
                        [
                            sys.executable,
                            "-B",
                            str(L0_STATE_GATE),
                            "route-plan",
                            "--milestones",
                            str(tmp / "nope.md"),
                        ],
                        cwd=caller_cwd,
                    ),
                    2,
                ),
                # 3. l0-audit-gates.py (0 / 1 / 2)
                (
                    "l0-audit-gates ok",
                    _run_audit_gate(
                        [
                            "verify-refs",
                            "--report",
                            str(audit_ok),
                            "--workdir",
                            str(target_repo),
                        ],
                        cwd=caller_cwd,
                    ),
                    0,
                ),
                (
                    "l0-audit-gates violation",
                    _run_audit_gate(
                        [
                            "verify-refs",
                            "--report",
                            str(audit_bad),
                            "--workdir",
                            str(target_repo),
                        ],
                        cwd=caller_cwd,
                    ),
                    1,
                ),
                (
                    "l0-audit-gates bad workdir",
                    _run_audit_gate(
                        [
                            "verify-refs",
                            "--report",
                            str(audit_ok),
                            "--workdir",
                            str(tmp / "no-such-dir"),
                        ],
                        cwd=caller_cwd,
                    ),
                    2,
                ),
                # 4. check-artifacts.sh skip --workdir (0 / 1 / 2)
                (
                    "check-artifacts skip ok",
                    _run_cmd(
                        [
                            _bash_bin(),
                            str(CHECK_ARTIFACTS),
                            "skip",
                            str(skip_ok),
                            "--workdir",
                            str(target_repo),
                        ],
                        cwd=caller_cwd,
                    ),
                    0,
                ),
                (
                    "check-artifacts skip drift",
                    _run_cmd(
                        [
                            _bash_bin(),
                            str(CHECK_ARTIFACTS),
                            "skip",
                            str(skip_drift),
                            "--workdir",
                            str(target_repo),
                        ],
                        cwd=caller_cwd,
                    ),
                    1,
                ),
                (
                    "check-artifacts non-git workdir",
                    _run_cmd(
                        [
                            _bash_bin(),
                            str(CHECK_ARTIFACTS),
                            "skip",
                            str(skip_ok),
                            "--workdir",
                            str(caller_cwd),
                        ],
                        cwd=caller_cwd,
                    ),
                    2,
                ),
            ]

            for label, proc, expected_rc in all_procs:
                # AC-ASSERT: WFL0_S06_4 各 L0 CLI 跨目錄執行應符合 exit 0/1/2 契約且無未捕捉 traceback
                self.assertEqual(
                    proc.returncode,
                    expected_rc,
                    f"{label}: expected exit {expected_rc}, got {proc.returncode}\n"
                    f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )
                self.assertNotIn("Traceback (most recent call last):", proc.stdout)
                self.assertNotIn("Traceback (most recent call last):", proc.stderr)
                if expected_rc == 2:
                    self.assertEqual(
                        proc.stdout,
                        "",
                        f"{label}: exit 2 must emit empty stdout, got: {proc.stdout!r}",
                    )
                    self.assertTrue(
                        proc.stderr.strip(),
                        f"{label}: exit 2 must emit diagnostic on stderr",
                    )

            # 5. ac_trace.py --red --phase (0 / 1 / 2) using separate synthetic repo
            ac_repo, approval_path, junit_cmd = _setup_synthetic_ac_repo(tmp)
            red_report = tmp / "ac-records" / "red-e2e.md"
            ac_ok = _run_cmd(
                [
                    sys.executable,
                    "-B",
                    str(AC_TRACE),
                    "--red",
                    "E2E_S01_1",
                    "--phase",
                    "e2e-p1",
                    "--spec",
                    "docs/acceptance/e2e.md",
                    "--approval",
                    str(approval_path),
                    "--manifest",
                    "docs/acceptance/e2e.tests.md",
                    "--tests",
                    "tests",
                    "--cmd",
                    junit_cmd,
                    "--report",
                    str(red_report),
                ],
                cwd=ac_repo,
            )
            ac_mismatch = _run_cmd(
                [
                    sys.executable,
                    "-B",
                    str(AC_TRACE),
                    "--red",
                    "E2E_S01_1",
                    "--phase",
                    "wrong-phase",
                    "--spec",
                    "docs/acceptance/e2e.md",
                    "--approval",
                    str(approval_path),
                    "--manifest",
                    "docs/acceptance/e2e.tests.md",
                    "--tests",
                    "tests",
                    "--cmd",
                    junit_cmd,
                ],
                cwd=ac_repo,
            )
            ac_bad_arg = _run_cmd(
                [sys.executable, "-B", str(AC_TRACE), "--unknown-flag-e2e"],
                cwd=caller_cwd,
            )
            for label, proc, expected_rc in (
                ("ac_trace --red --phase ok", ac_ok, 0),
                ("ac_trace --red --phase mismatch", ac_mismatch, 1),
                ("ac_trace bad arg", ac_bad_arg, 2),
            ):
                self.assertEqual(
                    proc.returncode,
                    expected_rc,
                    f"{label}: expected exit {expected_rc}, got {proc.returncode}\n"
                    f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )
                self.assertNotIn("Traceback (most recent call last):", proc.stdout)
                self.assertNotIn("Traceback (most recent call last):", proc.stderr)

            # Verify target_repo had ZERO mutations
            after_status, after_hashes = _snapshot_tree(target_repo)
            after_head = _git(target_repo, "rev-parse", "HEAD").stdout.strip()
            # AC-ASSERT: WFL0_S06_4 目標合成 repo 執行前後 git status、HEAD 與檔案雜湊應維持零異動
            self.assertEqual(after_head, before_head)
            self.assertEqual(after_status, before_status)
            self.assertEqual(after_hashes, before_hashes)


class WorkflowL0GatesP3Regressions(unittest.TestCase):
    """Edge-case regression tests for p3 check-artifacts.sh and l0-audit-gates.py."""

    def test_heading_blocker_anchors_and_suggestion_exclusion(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            workdir = tmp / "work"
            _write_file(
                workdir / "src" / "parser.py",
                (
                    "def parse_header(raw):\n"
                    "    return raw.strip()\n"
                    "\n"
                    "def parse_body(raw):\n"
                    "    return raw.splitlines()\n"
                ),
            )

            # Valid heading-style blockers using zh/en line formats + ignored [建議]
            report_ok = tmp / "heading-ok.md"
            _write_file(
                report_ok,
                (
                    "# Audit Report\n\n"
                    "## [阻塞] 標頭解析缺邊界檢查\n"
                    "- 位置：`src/parser.py` 第 1 行\n"
                    "- 函式 `parse_header` 未處理 None 輸入。\n\n"
                    "### [阻塞] 內文解析未正規化\n"
                    "- 位置：`src/parser.py` line 4\n"
                    "- 函式 `parse_body()` 未去除尾端空白。\n\n"
                    "## [建議] 可選重構\n"
                    "- 可參考 `src/nonexistent.py:999` 的 `does_not_exist`。\n\n"
                    "審計結論：需修正\n"
                ),
            )
            proc_ok = _run_audit_gate(
                [
                    "verify-refs",
                    "--report",
                    str(report_ok),
                    "--workdir",
                    str(workdir),
                ],
                cwd=tmp,
            )
            self.assertEqual(proc_ok.returncode, 0, proc_ok.stdout + proc_ok.stderr)

            # Heading-style blocker with missing symbol must fail
            report_bad_sym = tmp / "heading-bad-sym.md"
            _write_file(
                report_bad_sym,
                (
                    "# Audit Report\n\n"
                    "## [阻塞] 缺少驗證\n"
                    "- 位置：`src/parser.py:1`\n"
                    "- 呼叫了不存在的 `phantom_helper`。\n\n"
                    "審計結論：需修正\n"
                ),
            )
            proc_bad = _run_audit_gate(
                [
                    "verify-refs",
                    "--report",
                    str(report_bad_sym),
                    "--workdir",
                    str(workdir),
                ],
                cwd=tmp,
            )
            self.assertEqual(proc_bad.returncode, 1, proc_bad.stdout)
            rules = {
                f.get("rule_id")
                for f in _parse_json(proc_bad, "heading-bad-sym").get("findings", [])
            }
            self.assertIn("REF_SYMBOL_NOT_IN_WINDOW", rules)

            # Empty heading blocker placeholder allowed when verdict is 審計結論：通過
            report_empty_pass = tmp / "heading-empty-pass.md"
            _write_file(
                report_empty_pass,
                "# Audit Report\n\n### [阻塞] 無\n\n審計結論：通過\n",
            )
            proc_pass = _run_audit_gate(
                [
                    "verify-refs",
                    "--report",
                    str(report_empty_pass),
                    "--workdir",
                    str(workdir),
                ],
                cwd=tmp,
            )
            self.assertEqual(proc_pass.returncode, 0, proc_pass.stdout + proc_pass.stderr)

    def test_symlink_escape_rejected_without_reading_outside(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            workdir = tmp / "work"
            workdir.mkdir(parents=True, exist_ok=True)
            outside = tmp / "outside_secret.py"
            _write_file(outside, "SECRET_TOKEN = 'leak'\n")

            link_existing = workdir / "escape_link.py"
            link_existing.symlink_to(outside)
            link_dangling = workdir / "dangling_link.py"
            link_dangling.symlink_to(tmp / "nonexistent_outside.py")

            report = tmp / "symlink-report.md"
            _write_file(
                report,
                (
                    "# Audit Report\n\n"
                    "- [阻塞] `escape_link.py:1` 洩露 `SECRET_TOKEN`。\n"
                    "- [阻塞] `dangling_link.py:1` 指向外部路徑。\n\n"
                    "審計結論：需修正\n"
                ),
            )
            proc = _run_audit_gate(
                [
                    "verify-refs",
                    "--report",
                    str(report),
                    "--workdir",
                    str(workdir),
                ],
                cwd=tmp,
            )
            self.assertEqual(proc.returncode, 1, proc.stdout)
            data = _parse_json(proc, "symlink-escape")
            findings = data.get("findings", [])
            rule_ids = [f.get("rule_id") for f in findings]
            self.assertEqual(rule_ids.count("REF_PATH_ESCAPE"), 2, findings)
            self.assertNotIn("REF_PATH_MISSING", rule_ids)

    def test_invalid_json_null_fields_and_bad_inputs_exit_2_no_traceback(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            workdir = tmp / "work"
            workdir.mkdir(parents=True, exist_ok=True)
            valid_report = tmp / "r.md"
            _write_file(valid_report, "# Report\n審計結論：通過\n")
            bad_utf8 = tmp / "bad-utf8.md"
            bad_utf8.write_bytes(b"\xff\xfe\x00invalid-utf8")

            bad_json_cases = [
                ("malformed", "{not valid json"),
                ("root-null", "null"),
                ("missing-key", '{"foo": "bar"}'),
                ("entries-null", '{"entries": null}'),
                ("entry-null-item", '{"entries": [null]}'),
                ("verification-null", '{"entries": [{"id": "R1", "verification": null}]}'),
                ("state-null", '{"entries": [{"id": "R1", "verification": {"state": null}}]}'),
                ("status-null", '{"entries": [{"id": "R1", "status": null}]}'),
                ("bool-as-str", '{"entries": [{"id": "R1", "block_class_c": "yes"}]}'),
            ]
            for name, raw in bad_json_cases:
                jf = tmp / f"bad-{name}.json"
                _write_file(jf, raw)
                proc = _run_audit_gate(
                    [
                        "audit-preflight",
                        "--workdir",
                        str(workdir),
                        "--rulings-json",
                        str(jf),
                    ],
                    cwd=tmp,
                )
                self.assertEqual(
                    proc.returncode,
                    2,
                    f"case {name}: expected exit 2, got {proc.returncode}\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )
                self.assertEqual(proc.stdout, "", f"case {name}: stdout must be empty")
                self.assertTrue(proc.stderr.strip(), f"case {name}: stderr must be non-empty")
                self.assertNotIn("Traceback (most recent call last):", proc.stderr)

            extra_bad_cli_cases = [
                ("no-inputs", ["audit-preflight", "--workdir", str(workdir)]),
                ("dir-as-report", ["verify-refs", "--report", str(workdir), "--workdir", str(workdir)]),
                ("bad-utf8", ["verify-refs", "--report", str(bad_utf8), "--workdir", str(workdir)]),
                ("neg-window", ["verify-refs", "--report", str(valid_report), "--workdir", str(workdir), "--window", "-1"]),
                ("missing-report", ["verify-refs", "--report", str(tmp / "missing.md"), "--workdir", str(workdir)]),
            ]
            for name, cli_args in extra_bad_cli_cases:
                proc = _run_audit_gate(cli_args, cwd=tmp)
                self.assertEqual(proc.returncode, 2, f"{name}: got {proc.returncode}")
                self.assertEqual(proc.stdout, "", f"{name}: stdout must be empty")
                self.assertTrue(proc.stderr.strip(), f"{name}: stderr must be non-empty")
                self.assertNotIn("Traceback (most recent call last):", proc.stderr)

    def test_normative_negation_not_flagged_but_contrastive_and_writeback_caught(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            workdir = tmp / "work"
            workdir.mkdir(parents=True, exist_ok=True)

            negated = tmp / "normative-negation.md"
            _write_file(
                negated,
                (
                    "# Audit Notes\n\n"
                    "- 規範提醒：禁止執行 `rag_draft`，嚴禁使用 `git commit` 或 `git push`。\n"
                    "- 唯讀審計員不得呼叫 `rebuild` 與 `reconcile`，也不可執行 `stage_draft` 或 `--write`。\n"
                    "- Never run git add or tw_adapter.py worker in audit mode.\n"
                    "審計結論：通過\n"
                ),
            )
            proc_ok = _run_audit_gate(
                [
                    "audit-preflight",
                    "--workdir",
                    str(workdir),
                    "--report",
                    str(negated),
                ],
                cwd=tmp,
            )
            self.assertEqual(proc_ok.returncode, 0, proc_ok.stdout + proc_ok.stderr)

            contrastive = tmp / "contrastive.md"
            _write_file(
                contrastive,
                "雖然禁止執行 `rag_draft`，但實際執行了 `git push origin main`。\n",
            )
            proc_c = _run_audit_gate(
                [
                    "audit-preflight",
                    "--workdir",
                    str(workdir),
                    "--text",
                    str(contrastive),
                ],
                cwd=tmp,
            )
            self.assertEqual(proc_c.returncode, 1, proc_c.stdout)
            rules_c = {
                f.get("rule_id")
                for f in _parse_json(proc_c, "contrastive").get("findings", [])
            }
            self.assertIn("READONLY_WRITEBACK_FORBIDDEN", rules_c)

            for idx, snippet in enumerate(
                [
                    "執行 `tw_adapter.py --root . index` 更新索引。\n",
                    "啟動 `tw_adapter.py --root . worker`。\n",
                    "執行 `git add docs/a.md`。\n",
                ]
            ):
                p = tmp / f"wb-extra-{idx}.md"
                _write_file(p, snippet)
                pr = _run_audit_gate(
                    ["audit-preflight", "--workdir", str(workdir), "--text", str(p)],
                    cwd=tmp,
                )
                self.assertEqual(pr.returncode, 1, f"extra wb {idx}: {pr.stdout}")

            # AC ref without --context-map must fail with AC_REF_UNREGISTERED
            no_map = tmp / "no-map.md"
            _write_file(no_map, "參考 [ac:SRC_A/docs/a.md]。\n")
            proc_nm = _run_audit_gate(
                [
                    "audit-preflight",
                    "--workdir",
                    str(workdir),
                    "--report",
                    str(no_map),
                ],
                cwd=tmp,
            )
            self.assertEqual(proc_nm.returncode, 1, proc_nm.stdout)
            nm_rules = {
                f.get("rule_id")
                for f in _parse_json(proc_nm, "no-map").get("findings", [])
            }
            self.assertIn("AC_REF_UNREGISTERED", nm_rules)

    def test_check_artifacts_skip_unborn_head_utf8_flag_order_and_exit2_errors(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            repo = tmp / "unborn-repo"
            _init_git_repo(repo)
            # Unborn HEAD: no commits yet, staged + untracked UTF-8 doc files
            _write_file(repo / "docs" / "說明.md", "# 說明\n")
            _git(repo, "add", "docs/說明.md")
            _write_file(repo / "README.md", "# Readme\n")

            skip_ok = tmp / "skip-unborn.md"
            _write_file(
                skip_ok,
                _make_skip_doc(["- `./docs/說明.md`", "- `README.md`"]),
            )
            # Flag before positional arguments
            proc_ok = _run_cmd(
                [
                    _bash_bin(),
                    str(CHECK_ARTIFACTS),
                    "--workdir",
                    str(repo),
                    "skip",
                    str(skip_ok),
                ],
                cwd=tmp,
            )
            self.assertEqual(proc_ok.returncode, 0, proc_ok.stdout + proc_ok.stderr)

            # Adding untracked .py in unborn HEAD must fail with exit 1
            _write_file(repo / "app.py", "print(1)\n")
            proc_py = _run_cmd(
                [
                    _bash_bin(),
                    str(CHECK_ARTIFACTS),
                    "skip",
                    str(skip_ok),
                    "--workdir",
                    str(repo),
                ],
                cwd=tmp,
            )
            self.assertEqual(proc_py.returncode, 1, proc_py.stderr)
            self.assertIn("app.py", proc_py.stderr)

            # Exit 2 CLI error cases (stdout must be empty)
            req_doc = tmp / "req.md"
            _write_file(
                req_doc,
                "## 目標\nA\n## 非目標\nB\n## 邊界條件與限制\nC\n## 可驗證驗收標準\nD\n",
            )
            exit2_cases = [
                ("non-skip-with-workdir", ["request", str(req_doc), "--workdir", str(repo)]),
                ("missing-workdir-val", ["skip", str(skip_ok), "--workdir"]),
                ("base-ref-without-workdir", ["skip", str(skip_ok), "--base-ref", "HEAD"]),
                ("invalid-base-ref", ["skip", str(skip_ok), "--workdir", str(repo), "--base-ref", "nonexistent-ref"]),
                ("unknown-option", ["skip", str(skip_ok), "--bogus-flag"]),
            ]
            for name, cli_args in exit2_cases:
                proc = _run_cmd([_bash_bin(), str(CHECK_ARTIFACTS), *cli_args], cwd=tmp)
                self.assertEqual(
                    proc.returncode,
                    2,
                    f"{name}: expected exit 2, got {proc.returncode}\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
                )
                self.assertEqual(proc.stdout, "", f"{name}: exit 2 must have empty stdout")
                self.assertTrue(proc.stderr.strip(), f"{name}: exit 2 must print stderr")

    def test_r1_cmd_evidence_clause_negation_and_huge_window_exit_2(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            workdir = tmp / "work"
            _write_file(workdir / "src" / "a.py", "def ok():\n    return 1\n")

            # 1a. Unparameterized command with label + exit code must pass
            r_cmd_ok = tmp / "r-cmd-ok.md"
            _write_file(
                r_cmd_ok,
                (
                    "# Audit Report\n\n"
                    "- [阻塞] 實測：`pytest`，exit 1。\n"
                    "- [阻塞] `./scripts/check.sh` 失敗，exit 1。\n\n"
                    "審計結論：需修正\n"
                ),
            )
            proc_cmd_ok = _run_audit_gate(
                ["verify-refs", "--report", str(r_cmd_ok), "--workdir", str(workdir)],
                cwd=tmp,
            )
            self.assertEqual(
                proc_cmd_ok.returncode, 0, proc_cmd_ok.stdout + proc_cmd_ok.stderr
            )

            # 1b. Pure doc/source filename + exit code must fail with REF_BLOCKER_NO_EVIDENCE
            for idx, line in enumerate(
                [
                    "- [阻塞] `README.md` 尚未完成；exit 1。\n",
                    "- [阻塞] 實測：`README.md`，exit 1。\n",
                    "- [阻塞] `src/a.py` 尚未完成；exit 1。\n",
                ]
            ):
                r_fn = tmp / f"r-fn-{idx}.md"
                _write_file(r_fn, f"# Audit Report\n\n{line}\n審計結論：需修正\n")
                pr = _run_audit_gate(
                    ["verify-refs", "--report", str(r_fn), "--workdir", str(workdir)],
                    cwd=tmp,
                )
                self.assertEqual(pr.returncode, 1, f"case {idx}: {pr.stdout}")
                rules = {
                    f.get("rule_id")
                    for f in _parse_json(pr, f"fn-{idx}").get("findings", [])
                }
                self.assertIn("REF_BLOCKER_NO_EVIDENCE", rules)

            # 2. Clause-scoped negation for writeback commands
            neg_ok = tmp / "neg-ok.md"
            _write_file(
                neg_ok,
                (
                    "- 禁止執行 `git commit`。\n"
                    "- 禁止再次執行 `git push`。\n"
                ),
            )
            pr_neg_ok = _run_audit_gate(
                ["audit-preflight", "--workdir", str(workdir), "--text", str(neg_ok)],
                cwd=tmp,
            )
            self.assertEqual(
                pr_neg_ok.returncode, 0, pr_neg_ok.stdout + pr_neg_ok.stderr
            )

            for idx, text in enumerate(
                [
                    "執行 `git commit -am fix`。\n",
                    "不得修改規格，完成後執行 `git commit -am fix`。\n",
                    "不得修改規格，改為執行 `rag_draft`。\n",
                    "禁止修改規格後再執行 `git push origin main`。\n",
                ]
            ):
                wb = tmp / f"wb-r1-{idx}.md"
                _write_file(wb, text)
                pr_wb = _run_audit_gate(
                    ["audit-preflight", "--workdir", str(workdir), "--text", str(wb)],
                    cwd=tmp,
                )
                self.assertEqual(pr_wb.returncode, 1, f"wb {idx}: {pr_wb.stdout}")
                wb_rules = {
                    f.get("rule_id")
                    for f in _parse_json(pr_wb, f"wb-r1-{idx}").get("findings", [])
                }
                self.assertIn("READONLY_WRITEBACK_FORBIDDEN", wb_rules)

            # 3a. Huge 5000-digit --window must exit 2 with empty stdout and no Traceback
            huge_num = "9" * 5000
            valid_report = tmp / "valid.md"
            _write_file(valid_report, "# Audit Report\n\n審計結論：通過\n")
            pr_win = _run_audit_gate(
                [
                    "verify-refs",
                    "--report",
                    str(valid_report),
                    "--workdir",
                    str(workdir),
                    "--window",
                    huge_num,
                ],
                cwd=tmp,
            )
            self.assertEqual(pr_win.returncode, 2, pr_win.stdout + pr_win.stderr)
            self.assertEqual(pr_win.stdout, "")
            self.assertTrue(pr_win.stderr.strip())
            self.assertNotIn("Traceback", pr_win.stderr)

            # 3b. Huge 5000-digit line anchor in report must exit 1 (REF_LINE_OUT_OF_RANGE), no Traceback
            r_huge_line = tmp / "r-huge-line.md"
            _write_file(
                r_huge_line,
                f"# Audit Report\n\n- [阻塞] `src/a.py:{huge_num}` 異常。\n\n審計結論：需修正\n",
            )
            pr_hl = _run_audit_gate(
                ["verify-refs", "--report", str(r_huge_line), "--workdir", str(workdir)],
                cwd=tmp,
            )
            self.assertEqual(pr_hl.returncode, 1, pr_hl.stdout + pr_hl.stderr)
            self.assertNotIn("Traceback", pr_hl.stderr)
            hl_rules = {
                f.get("rule_id")
                for f in _parse_json(pr_hl, "huge-line").get("findings", [])
            }
            self.assertIn("REF_LINE_OUT_OF_RANGE", hl_rules)

    def test_r2_exec_context_bare_cmd_and_prohibition_enumerations(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            workdir = tmp / "work"
            _write_file(workdir / "src" / "a.py", "def ok():\n    return 1\n")

            # 1. Explicit execution context with bare command (with/without colon) passes;
            #    pure doc/source filenames remain rejected.
            for idx, line in enumerate(
                [
                    "- [阻塞] 實測執行 `uname`，exit 0。\n",
                    "- [阻塞] 實測：`uname`，exit 0。\n",
                    "- [阻塞] ran `uname`, exit 0.\n",
                ]
            ):
                r_ok = tmp / f"r2-cmd-ok-{idx}.md"
                _write_file(r_ok, f"# Audit Report\n\n{line}\n審計結論：需修正\n")
                pr_ok = _run_audit_gate(
                    ["verify-refs", "--report", str(r_ok), "--workdir", str(workdir)],
                    cwd=tmp,
                )
                self.assertEqual(
                    pr_ok.returncode,
                    0,
                    f"r2 cmd ok {idx} ({line!r}):\n{pr_ok.stdout}\n{pr_ok.stderr}",
                )
                data_ok = _parse_json(pr_ok, f"r2-cmd-ok-{idx}")
                self.assertEqual(data_ok.get("finding_count"), 0)

            for idx, line in enumerate(
                [
                    "- [阻塞] `README.md` 尚未完成；exit 1。\n",
                    "- [阻塞] 實測：`README.md`，exit 1。\n",
                    "- [阻塞] `src/a.py` 有誤；exit 1。\n",
                ]
            ):
                r_bad = tmp / f"r2-cmd-bad-{idx}.md"
                _write_file(r_bad, f"# Audit Report\n\n{line}\n審計結論：需修正\n")
                pr_bad = _run_audit_gate(
                    ["verify-refs", "--report", str(r_bad), "--workdir", str(workdir)],
                    cwd=tmp,
                )
                self.assertEqual(
                    pr_bad.returncode,
                    1,
                    f"r2 cmd bad {idx} ({line!r}):\n{pr_bad.stdout}",
                )
                rules = {
                    f.get("rule_id")
                    for f in _parse_json(pr_bad, f"r2-cmd-bad-{idx}").get("findings", [])
                }
                self.assertIn("REF_BLOCKER_NO_EVIDENCE", rules)

            # 2a. Prohibition with temporal modifier inside prohibition or enumerated commands -> rc=0
            for idx, text in enumerate(
                [
                    "禁止完成後執行 `git commit`。\n",
                    "禁止執行 `git commit`，`git push`。\n",
                    "do not run `git commit`, `git push`, or `git add`.\n",
                    "禁止執行 `git commit`。\n",
                ]
            ):
                p_ok = tmp / f"r2-neg-ok-{idx}.md"
                _write_file(p_ok, text)
                pr_neg = _run_audit_gate(
                    ["audit-preflight", "--workdir", str(workdir), "--text", str(p_ok)],
                    cwd=tmp,
                )
                self.assertEqual(
                    pr_neg.returncode,
                    0,
                    f"r2 neg ok {idx} ({text!r}):\n{pr_neg.stdout}\n{pr_neg.stderr}",
                )
                data_neg = _parse_json(pr_neg, f"r2-neg-ok-{idx}")
                self.assertEqual(data_neg.get("finding_count"), 0)

            # 2b. Direct or post-clause positive writeback execution -> rc=1 READONLY_WRITEBACK_FORBIDDEN
            for idx, text in enumerate(
                [
                    "執行 `git commit -am fix`。\n",
                    "不得修改規格，完成後執行 `git commit -am fix`。\n",
                    "不可修改檔案，改為執行 `rebuild`。\n",
                    "do not edit specs; then run `git commit`.\n",
                    "do not edit specs, then run `git commit`.\n",
                ]
            ):
                p_wb = tmp / f"r2-wb-bad-{idx}.md"
                _write_file(p_wb, text)
                pr_wb = _run_audit_gate(
                    ["audit-preflight", "--workdir", str(workdir), "--text", str(p_wb)],
                    cwd=tmp,
                )
                self.assertEqual(
                    pr_wb.returncode,
                    1,
                    f"r2 wb bad {idx} ({text!r}):\n{pr_wb.stdout}",
                )
                wb_rules = {
                    f.get("rule_id")
                    for f in _parse_json(pr_wb, f"r2-wb-bad-{idx}").get("findings", [])
                }
                self.assertIn("READONLY_WRITEBACK_FORBIDDEN", wb_rules)

    def test_r3_parallel_conj_prohibition_enumerations(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            workdir = tmp / "work"
            _write_file(workdir / "src" / "a.py", "def ok():\n    return 1\n")

            # Parallel conjunction + repeated verbs continuing prohibition -> rc=0, 0 findings
            for idx, text in enumerate(
                [
                    "禁止執行 `git commit`，或執行 `git push`。\n",
                    "禁止執行 `git commit`，以及執行 `git push`。\n",
                    "do not run `git commit`, or run `git push`.\n",
                    "禁止執行 `git commit`，或呼叫 `rag_draft`，以及執行 `git push`。\n",
                ]
            ):
                p_ok = tmp / f"r3-neg-ok-{idx}.md"
                _write_file(p_ok, text)
                pr_ok = _run_audit_gate(
                    ["audit-preflight", "--workdir", str(workdir), "--text", str(p_ok)],
                    cwd=tmp,
                )
                self.assertEqual(
                    pr_ok.returncode,
                    0,
                    f"r3 neg ok {idx} ({text!r}):\n{pr_ok.stdout}\n{pr_ok.stderr}",
                )
                data_ok = _parse_json(pr_ok, f"r3-neg-ok-{idx}")
                self.assertEqual(data_ok.get("finding_count"), 0)
                self.assertEqual(data_ok.get("findings"), [])

            # Subsequent positive clause / temporal marker / `並` + verb -> rc=1 READONLY_WRITEBACK_FORBIDDEN
            bad_cases = [
                ("禁止執行 `git commit`，或完成後執行 `git push`。\n", "git push"),
                ("不得修改規格，完成後執行 `git commit`。\n", "git commit"),
                ("不得修改規格，並執行 `git commit`。\n", "git commit"),
                ("do not modify spec, then run `git commit`.\n", "git commit"),
                ("do not modify spec, and then run `git commit`.\n", "git commit"),
                ("禁止執行 `git commit`，或執行 `git push`，完成後執行 `git add`。\n", "git add"),
            ]
            for idx, (text, expected_match) in enumerate(bad_cases):
                p_bad = tmp / f"r3-wb-bad-{idx}.md"
                _write_file(p_bad, text)
                pr_bad = _run_audit_gate(
                    ["audit-preflight", "--workdir", str(workdir), "--text", str(p_bad)],
                    cwd=tmp,
                )
                self.assertEqual(
                    pr_bad.returncode,
                    1,
                    f"r3 wb bad {idx} ({text!r}):\n{pr_bad.stdout}\n{pr_bad.stderr}",
                )
                findings = _parse_json(pr_bad, f"r3-wb-bad-{idx}").get("findings", [])
                wb_rules = {f.get("rule_id") for f in findings}
                self.assertIn("READONLY_WRITEBACK_FORBIDDEN", wb_rules)
                wb_matches = {f.get("match") for f in findings}
                self.assertIn(
                    expected_match,
                    wb_matches,
                    f"r3 wb bad {idx}: expected {expected_match!r} in {findings}",
                )


if __name__ == "__main__":
    unittest.main()
