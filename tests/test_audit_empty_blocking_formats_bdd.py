#!/usr/bin/env python3
"""BDD acceptance tests for audit empty [阻塞] format exemptions & anti-bypass (docs/acceptance/audit-empty-blocking-formats.md)."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Dict, List, Optional

REPO_ROOT = Path(__file__).resolve().parent.parent
CHECK_ARTIFACTS_SCRIPT = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "check-artifacts.sh"
)
SELFTEST_SCRIPT = REPO_ROOT / "teamwork-workflow" / "tests" / "selftest.sh"


def record_data_source(case_id: str, test_id: str, mode: str, detail: str) -> None:
    """Append a data-source usage record to $AC_RUN_DIR/data-sources.jsonl if set."""
    run_dir = os.environ.get("AC_RUN_DIR")
    if not run_dir:
        return
    row = {"case": case_id, "test": test_id, "mode": mode, "detail": detail}
    with (Path(run_dir) / "data-sources.jsonl").open(
        "a", encoding="utf-8", newline="\n"
    ) as f:
        f.write(json.dumps(row, ensure_ascii=False) + "\n")


def _clean_env(overrides: Optional[Dict[str, str]] = None) -> Dict[str, str]:
    """Build a subprocess environment free of ambient locale or workflow overrides."""
    env = os.environ.copy()
    for key in (
        "WORKFLOW_LANG",
        "LC_ALL",
        "LC_MESSAGES",
        "LANG",
        "WORKFLOW_LOCALES_DIR",
        "WORKFLOW_HOME",
        "WORKFLOW_CONFIG",
        "XDG_CONFIG_HOME",
        "WORKFLOW_AGENTS_DIR",
    ):
        env.pop(key, None)
    for k in list(env):
        if k.startswith("WORKFLOW_SKILLS_DIR_"):
            env.pop(k, None)
    if overrides:
        env.update(overrides)
    return env


def _bash_bin() -> str:
    """Return /bin/bash on POSIX when present, otherwise resolve bash from PATH."""
    if os.name != "nt" and os.path.exists("/bin/bash"):
        return "/bin/bash"
    return shutil.which("bash") or "/bin/bash"


def _run_bash(
    args: List[str],
    cwd: Optional[Path] = None,
    env_overrides: Optional[Dict[str, str]] = None,
) -> subprocess.CompletedProcess:
    """Execute a command via /bin/bash with a clean environment."""
    return subprocess.run(
        [_bash_bin(), *args],
        cwd=str(cwd or REPO_ROOT),
        env=_clean_env(env_overrides),
        capture_output=True,
        text=True,
        check=False,
    )


def _run_cmd(
    cmd: List[str],
    cwd: Optional[Path] = None,
    env_overrides: Optional[Dict[str, str]] = None,
) -> subprocess.CompletedProcess:
    """Execute a binary directly with a clean environment."""
    return subprocess.run(
        cmd,
        cwd=str(cwd or REPO_ROOT),
        env=_clean_env(env_overrides),
        capture_output=True,
        text=True,
        check=False,
    )


def _build_audit_report(issues_body: str, verdict: str = "審計結論：通過") -> str:
    """Build a complete 4-section audit report with valid AC evidence."""
    return (
        "# 審計報告\n\n"
        "## 審查範圍與依據\n"
        "M1（docs/acceptance/audit-empty-blocking-formats.md）\n\n"
        "## 驗收標準逐項核對\n"
        "- AC-1 通過（`src/app.sh:10`）\n\n"
        "## 問題清單\n"
        f"{issues_body}\n\n"
        "## 未驗證項目與原因\n"
        "無\n\n"
        f"{verdict}\n"
    )


def _run_audit_check(tmpdir: Path, name: str, content: str) -> subprocess.CompletedProcess:
    """Write an audit fixture to tmpdir and invoke check-artifacts.sh audit."""
    path = tmpdir / f"{name}.md"
    path.write_text(content, encoding="utf-8")
    return _run_bash([str(CHECK_ARTIFACTS_SCRIPT), "audit", str(path)])


class AuditEmptyBlockingFormatsBddTests(unittest.TestCase):
    """BDD acceptance test suite for audit empty [阻塞] formats and anti-bypass."""

    def _test_id(self) -> str:
        return (
            "test_audit_empty_blocking_formats_bdd."
            f"AuditEmptyBlockingFormatsBddTests::{self._testMethodName}"
        )

    def test_AEBF_S01_1_list_category_empty_placeholders(self) -> None:
        record_data_source(
            "AEBF_S01_1",
            self._test_id(),
            "fake",
            "temp audit report fixtures with [阻塞] + optional category nouns + empty keyword under 審計結論：通過",
        )
        samples = [
            ("cat_problem", "- [阻塞] 問題：無"),
            ("cat_bold_item", "- **[阻塞] 項目**：無"),
            ("cat_blocking_item", "- [阻塞] 阻塞項目：無"),
            ("cat_list", "- [阻塞] 清單：無"),
            ("cat_xi", "- [阻塞] 項：無"),
            ("cat_standalone_bold", "**[阻塞] 問題：無**"),
            ("cat_colon_inside_bold", "- **[阻塞] 項目：** 無"),
            ("cat_ascii_colon_none", "- [阻塞] 阻塞問題: None"),
        ]
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            for label, line in samples:
                res = _run_audit_check(tmp, label, _build_audit_report(line))
                # AC-ASSERT: AEBF_S01_1 [阻塞] with optional category noun + empty keyword exits 0 under 審計結論：通過
                self.assertEqual(
                    res.returncode,
                    0,
                    f"{label} ({line!r}) failed: rc={res.returncode}, stderr={res.stderr!r}",
                )

    def test_AEBF_S01_2_parenthesized_empty_placeholders(self) -> None:
        record_data_source(
            "AEBF_S01_2",
            self._test_id(),
            "fake",
            "temp audit report fixtures with [阻塞] + fullwidth/halfwidth parenthesized empty keyword under 審計結論：通過",
        )
        samples = [
            ("paren_fw_wu", "- [阻塞]（無）"),
            ("paren_hw_wu", "- [阻塞](無)"),
            ("paren_bold_fw_wu", "- **[阻塞]**（無）"),
            ("paren_hw_none", "- [阻塞] (none)"),
            ("paren_fw_wuzuse", "- [阻塞]（無阻塞問題）"),
            ("paren_standalone_bold", "**[阻塞]（無）**"),
            ("paren_hw_na", "- [阻塞] (N/A)"),
            ("paren_fw_period", "- [阻塞]（無發現）。"),
        ]
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            for label, line in samples:
                res = _run_audit_check(tmp, label, _build_audit_report(line))
                # AC-ASSERT: AEBF_S01_2 [阻塞] followed by parenthesized empty keyword exits 0 under 審計結論：通過
                self.assertEqual(
                    res.returncode,
                    0,
                    f"{label} ({line!r}) failed: rc={res.returncode}, stderr={res.stderr!r}",
                )

    def test_AEBF_S02_1_markdown_table_empty_blocking_rows(self) -> None:
        record_data_source(
            "AEBF_S02_1",
            self._test_id(),
            "fake",
            "temp audit report fixtures with Section 3 Markdown table [阻塞] empty rows under 審計結論：通過",
        )
        tables = [
            (
                "tbl_basic_wu",
                "| 類別 | 說明 |\n|---|---|\n| [阻塞] | 無 |",
            ),
            (
                "tbl_bold_none",
                "| 嚴重度 | 問題 |\n|---|---|\n| **[阻塞]** | None |",
            ),
            (
                "tbl_paren_note",
                "| 標籤 | 內容 |\n|---|---|\n| [阻塞] | 無（本輪無阻塞） |",
            ),
            (
                "tbl_emdash",
                "| 類別 | 狀態 | 位置 |\n|---|---|---|\n| [阻塞] | 無 | — |",
            ),
            (
                "tbl_multi_row_with_suggestion",
                "| 類別 | 說明 | 位置 |\n|---|---|---|\n| [阻塞] | N/A | - |\n| [建議] | 可補充註解 | `src/app.sh:12` |",
            ),
            (
                "tbl_empty_followed_by_suggestion_row",
                "| 類別 | 說明 |\n|---|---|\n| [阻塞] | 無 |\n| [建議] | 可補充文件 |",
            ),
        ]
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            for label, body in tables:
                res = _run_audit_check(tmp, label, _build_audit_report(body))
                # AC-ASSERT: AEBF_S02_1 Section 3 Markdown table [阻塞] empty row exits 0 under 審計結論：通過
                self.assertEqual(
                    res.returncode,
                    0,
                    f"{label} failed: rc={res.returncode}, stderr={res.stderr!r}",
                )

    def test_AEBF_S02_2_section3_single_line_negation_statements(self) -> None:
        record_data_source(
            "AEBF_S02_2",
            self._test_id(),
            "fake",
            "temp audit report fixtures with Section 3 single-line negation statements under 審計結論：通過",
        )
        samples = [
            ("neg_benlun_wu", "本輪無 [阻塞] 項。"),
            ("neg_wu_wenti", "無 [阻塞] 問題。"),
            ("neg_weifaxian_xiangmu", "未發現 [阻塞] 項目。"),
            ("neg_benlun_weifaxian_renhe", "本輪未發現任何 [阻塞] 項。"),
            ("neg_bullet_benlun_wu", "- 本輪無 [阻塞] 項。"),
            ("neg_bold_tag", "本輪無 **[阻塞]** 項。"),
            ("neg_star_bullet", "* 未發現 [阻塞] 問題"),
        ]
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            for label, line in samples:
                res = _run_audit_check(tmp, label, _build_audit_report(line))
                # AC-ASSERT: AEBF_S02_2 Section 3 single-line negation statement exits 0 under 審計結論：通過
                self.assertEqual(
                    res.returncode,
                    0,
                    f"{label} ({line!r}) failed: rc={res.returncode}, stderr={res.stderr!r}",
                )

    def test_AEBF_S03_1_anti_bypass_rejects_substantive_blocking_and_body(self) -> None:
        record_data_source(
            "AEBF_S03_1",
            self._test_id(),
            "fake",
            "temp audit report fixtures testing anti-bypass rejection samples under 審計結論：通過",
        )
        bypass_samples = [
            ("cat_with_issue", "- [阻塞] 問題：缺少參數驗證"),
            ("paren_with_trailing_clause", "- [阻塞]（無）但缺整合測試"),
            (
                "table_with_issue",
                "| 類別 | 說明 |\n|---|---|\n| [阻塞] | 缺少參數驗證 |",
            ),
            (
                "table_col3_with_issue",
                "| 類別 | 狀態 | 備註 |\n|---|---|---|\n| [阻塞] | 無 | 缺少整合測試 |",
            ),
            ("neg_with_but_blocking", "本輪無 [阻塞] 項，但 [阻塞] 缺測試"),
            ("exist_one_blocking", "存在 1 個 [阻塞] 項"),
            ("cat_empty_followed_by_unindented", "- [阻塞] 問題：無\n缺少核心驗證"),
            ("paren_empty_followed_by_unindented", "- [阻塞]（無）\n缺少核心驗證"),
            ("neg_with_but_clause", "本輪無 [阻塞] 項，但存在 1 個問題。"),
            (
                "table_empty_followed_by_unindented",
                "| 類別 | 說明 |\n|---|---|\n| [阻塞] | 無 |\n缺少核心驗證",
            ),
            (
                "table_empty_followed_by_fence",
                "| 類別 | 說明 |\n|---|---|\n| [阻塞] | 無 |\n```text\n缺少核心驗證\n```",
            ),
            (
                "table_paren_with_issue",
                "| 類別 | 說明 |\n|---|---|\n| [阻塞] | 無（缺少核心驗證） |",
            ),
            ("cat_empty_period_trailing_issue", "- [阻塞] 問題：無。缺少核心驗證"),
            ("cat_paren_with_issue", "- [阻塞] 問題：無（缺少核心驗證）"),
        ]
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            for label, body in bypass_samples:
                res = _run_audit_check(tmp, label, _build_audit_report(body))
                # AC-ASSERT: AEBF_S03_1 anti-bypass sample exits non-zero with Error: on stderr
                self.assertNotEqual(
                    res.returncode,
                    0,
                    f"{label} unexpectedly passed (rc=0) for body:\n{body}",
                )
                self.assertIn(
                    "Error:",
                    res.stderr,
                    f"{label} missing 'Error:' in stderr: {res.stderr!r}",
                )

    def test_AEBF_S03_2_verdict_fix_rejects_empty_blocking_formats(self) -> None:
        record_data_source(
            "AEBF_S03_2",
            self._test_id(),
            "fake",
            "temp audit report fixtures with empty [阻塞] formats paired with 審計結論：需修正",
        )
        samples = [
            ("fix_cat_empty", "- [阻塞] 問題：無"),
            ("fix_paren_empty", "- [阻塞]（無）"),
        ]
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            for label, body in samples:
                res = _run_audit_check(
                    tmp,
                    label,
                    _build_audit_report(body, verdict="審計結論：需修正"),
                )
                # AC-ASSERT: AEBF_S03_2 empty [阻塞] format under 審計結論：需修正 exits non-zero with Error: on stderr
                self.assertNotEqual(
                    res.returncode,
                    0,
                    f"{label} unexpectedly passed under 審計結論：需修正",
                )
                self.assertIn(
                    "Error:",
                    res.stderr,
                    f"{label} missing 'Error:' in stderr: {res.stderr!r}",
                )

    def test_AEBF_S04_1_syntax_shellcheck_and_selftest_pass(self) -> None:
        record_data_source(
            "AEBF_S04_1",
            self._test_id(),
            "fake",
            "running /bin/bash -n, shellcheck -S warning (if installed), and /bin/bash teamwork-workflow/tests/selftest.sh",
        )
        tool_path = (
            os.environ.get("PATH", "")
            if os.name == "nt"
            else f"/opt/homebrew/bin:/usr/local/bin:{os.environ.get('PATH', '')}"
        )
        env_with_brew = {"PATH": tool_path}

        checks = [
            (
                "bash-n",
                _run_bash(
                    ["-n", str(CHECK_ARTIFACTS_SCRIPT)],
                    env_overrides=env_with_brew,
                ),
            ),
            (
                "selftest",
                _run_bash(
                    [str(SELFTEST_SCRIPT)],
                    env_overrides=env_with_brew,
                ),
            ),
        ]

        shellcheck_bin = shutil.which("shellcheck", path=tool_path)
        if shellcheck_bin:
            checks.append(
                (
                    "shellcheck",
                    _run_cmd(
                        [shellcheck_bin, "-S", "warning", str(CHECK_ARTIFACTS_SCRIPT)],
                        env_overrides=env_with_brew,
                    ),
                )
            )

        for label, res in checks:
            # AC-ASSERT: AEBF_S04_1 static check and regression suite exits 0
            self.assertEqual(
                res.returncode,
                0,
                f"{label} failed (rc={res.returncode}):\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}",
            )


if __name__ == "__main__":
    unittest.main()
