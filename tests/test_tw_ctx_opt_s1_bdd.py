#!/usr/bin/env python3
"""BDD acceptance tests for Teamwork Workflow Context Optimization Stage 1 (docs/acceptance/tw-ctx-opt-s1.md)."""

import json
import os
import re
import shlex
import shutil
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Dict, List, Optional

REPO_ROOT = Path(__file__).resolve().parent.parent
SCRIPTS_DIR = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts"
SLICE_SCRIPT = SCRIPTS_DIR / "slice-milestone.sh"
PRE_AUDIT_SCRIPT = SCRIPTS_DIR / "pre-audit.sh"
CHECK_ARTIFACTS_SCRIPT = SCRIPTS_DIR / "check-artifacts.sh"
INVOKE_AUDITOR_SCRIPT = SCRIPTS_DIR / "invoke-auditor.sh"
INVOKE_PLANNER_SCRIPT = SCRIPTS_DIR / "invoke-planner.sh"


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
    """Build a subprocess environment free of ambient locale or home overrides."""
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
        "WORKFLOW_RAG_DB",
        "WORKFLOW_RAG_HARNESS_ROOT",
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


def _run_git(repo: Path, *args: str) -> subprocess.CompletedProcess:
    """Run git in the isolated temporary repository."""
    return subprocess.run(
        ["git", "-C", str(repo), *args],
        env=_clean_env(),
        capture_output=True,
        text=True,
        check=True,
    )


def _init_temp_git_repo(repo_dir: Path) -> None:
    """Initialize an isolated git repo with baseline tracked files and commit."""
    repo_dir.mkdir(parents=True, exist_ok=True)
    _run_git(repo_dir, "init")
    _run_git(repo_dir, "config", "user.name", "Test User")
    _run_git(repo_dir, "config", "user.email", "test@example.com")

    (repo_dir / "src").mkdir(parents=True, exist_ok=True)
    (repo_dir / "config").mkdir(parents=True, exist_ok=True)
    (repo_dir / "other").mkdir(parents=True, exist_ok=True)

    (repo_dir / "src" / "app.sh").write_bytes(
        "#!/usr/bin/env bash\necho hello\n".encode("utf-8")
    )
    (repo_dir / "config" / "prod.conf").write_text(
        "mode=production\n", encoding="utf-8"
    )
    (repo_dir / "other" / "util.sh").write_bytes(
        "#!/usr/bin/env bash\necho util\n".encode("utf-8")
    )

    _run_git(repo_dir, "add", ".")
    _run_git(repo_dir, "commit", "-m", "initial commit")


def _write_boundary_milestones(path: Path) -> None:
    """Write a valid milestones.md with explicit allowed/forbidden files for M1."""
    path.write_text(
        "# Milestones: boundary-test\n\n"
        "## 規劃總覽\nBoundary test\n\n"
        "## 介面契約與共用規範\nShared contract\n\n"
        "## 里程碑清單\n\n"
        "### M1: Core\n"
        "- **目標**：Update src/app.sh only\n"
        "- **子任務**：\n"
        "  - [ ] Edit app.sh\n"
        "- **允許修改檔案**：`src/app.sh`\n"
        "- **禁止修改檔案**：`config/prod.conf`\n"
        "- **自動化驗收指令**：`echo verify-ok`\n\n"
        "## 平行工作軌與風險控管\nNone\n",
        encoding="utf-8",
    )


def _write_mock_roles_conf(cfg_path: Path) -> None:
    """Write an isolated roles.conf binding planner=claude and auditor=codex."""
    cfg_path.write_text(
        "version=1\n"
        f"repo_root={REPO_ROOT}\n"
        "agents=claude,codex\n"
        "role.host=claude\n"
        "role.planner=claude\n"
        "role.auditor=codex\n"
        "skills=teamwork-workflow\n",
        encoding="utf-8",
    )


def _create_mock_clis(mock_bin: Path) -> None:
    """Create executable mock codex and claude CLIs that capture prompts from stdin."""
    mock_bin.mkdir(parents=True, exist_ok=True)

    mock_codex = mock_bin / "codex"
    mock_codex.write_bytes(
        (
            "#!/usr/bin/env bash\n"
            "set -euo pipefail\n"
            'out_file=""\n'
            'while [ "$#" -gt 0 ]; do\n'
            '  if [ "$1" = "-o" ] && [ "$#" -ge 2 ]; then\n'
            '    out_file="$2"\n'
            "    shift 2\n"
            "    continue\n"
            "  fi\n"
            "  shift\n"
            "done\n"
            'if [ -n "${MOCK_CODEX_PROMPT_OUT:-}" ]; then\n'
            '  cat > "$MOCK_CODEX_PROMPT_OUT"\n'
            "fi\n"
            'if [ -n "$out_file" ]; then\n'
            '  mkdir -p "$(dirname "$out_file")"\n'
            '  printf "%s\\n" \\\n'
            '    "# Audit Report" "" "1. Scope: M1" "2. AC: src/app.sh:1" "3. Issues: none" "4. Unverified: none" "" "審計結論：通過" > "$out_file"\n'
            "fi\n"
        ).encode("utf-8")
    )
    mock_codex.chmod(mock_codex.stat().st_mode | stat.S_IXUSR)

    mock_claude = mock_bin / "claude"
    mock_claude.write_bytes(
        (
            "#!/usr/bin/env bash\n"
            "set -euo pipefail\n"
            'if [ -n "${MOCK_CLAUDE_PROMPT_OUT:-}" ]; then\n'
            '  cat > "$MOCK_CLAUDE_PROMPT_OUT"\n'
            "fi\n"
            'printf "%s\\n" \\\n'
            '  "# Milestones: mock" "" "## 規劃總覽" "Mock overview" "" '
            '"## 介面契約與共用規範" "Mock contract" "" "## 里程碑清單" "" '
            '"### M1: Mock" "- **目標**：Mock" "- **子任務**：" "  - [ ] Mock task" '
            '"- **自動化驗收指令**：echo ok" "" "## 平行工作軌與風險控管" "Mock risks"\n'
        ).encode("utf-8")
    )
    mock_claude.chmod(mock_claude.stat().st_mode | stat.S_IXUSR)


def _line_count(path: Path) -> int:
    """Return number of lines matching wc -l semantics."""
    return len(path.read_text(encoding="utf-8").splitlines())


class TwCtxOptS1BddTests(unittest.TestCase):
    """BDD acceptance test suite for Teamwork Workflow Context Optimization Stage 1."""

    def _test_id(self) -> str:
        return f"test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::{self._testMethodName}"

    def test_TWS1_S01_1_slice_milestone_normal(self) -> None:
        record_data_source(
            "TWS1_S01_1",
            self._test_id(),
            "fake",
            "temp milestones.md (M1/M2/M3) and request.md (AC-1..3) sliced for M2",
        )
        # AC-ASSERT: TWS1_S01_1 slice-milestone.sh exists
        self.assertTrue(SLICE_SCRIPT.is_file(), f"missing script: {SLICE_SCRIPT}")

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            req = tmp / "request.md"
            ms = tmp / "milestones.md"
            out = tmp / "slice-m2.md"

            req.write_text(
                "# Request: demo-topic\n\n"
                "## 目標\nBuild demo\n\n"
                "## 非目標\nNone\n\n"
                "## 邊界條件與限制\n- Must support bash 3.2\n- Keep read-only checks\n\n"
                "## 可驗證驗收標準\n"
                "- [ ] AC-1: M1 requirement\n"
                "  - M1 nested detail\n"
                "- [ ] AC-2: M2 requirement\n"
                "  - Reject negative amounts\n"
                "\n"
                "  Indented M2 continuation note\n"
                "- [ ] AC-3: M3 requirement\n"
                "  - M3 nested detail\n",
                encoding="utf-8",
            )
            ms.write_text(
                "# Milestones: demo-topic\n\n"
                "## 規劃總覽\nOverall plan\n\n"
                "## 介面契約與共用規範\nShared interface contract v1\n\n"
                "## 里程碑清單\n\n"
                "### M1: First\n"
                "- **目標**：M1 goal\n"
                "- **子任務**：\n"
                "  - [ ] M1 task\n"
                "- **自動化驗收指令**：`echo m1`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "### M2: Second\n"
                "- **目標**：M2 goal\n"
                "- **允許修改檔案**：`src/m2.sh`\n"
                "- **子任務**：\n"
                "  - [ ] M2 task\n"
                "- **自動化驗收指令**：`echo m2`\n"
                "- **對應驗收標準**：AC-2\n\n"
                "### M3: Third\n"
                "- **目標**：M3 goal\n"
                "- **子任務**：\n"
                "  - [ ] M3 task\n"
                "- **自動化驗收指令**：`echo m3`\n"
                "- **對應驗收標準**：AC-3\n\n"
                "## 平行工作軌與風險控管\nRisks\n",
                encoding="utf-8",
            )

            res = _run_bash(
                [
                    str(SLICE_SCRIPT),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M2",
                    "--request",
                    str(req),
                    "--output",
                    str(out),
                ]
            )
            # AC-ASSERT: TWS1_S01_1 slice-milestone.sh exits 0 on valid M2 slice
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertTrue(out.is_file(), "slice output file was not created")

            content = out.read_text(encoding="utf-8")
            non_empty_lines = [ln for ln in content.splitlines() if ln.strip()]

            # AC-ASSERT: TWS1_S01_1 output starts with milestone header and embeds source paths with line counts
            self.assertIn("# Milestone Slice: M2", content)
            self.assertIn(str(ms.resolve()), content)
            self.assertRegex(content, r"\(\d+\s*行\)")

            # AC-ASSERT: TWS1_S01_1 output includes shared contract, M2 details, AC-2, and boundary limits
            self.assertIn("## 介面契約與共用規範", content)
            self.assertIn("Shared interface contract v1", content)
            self.assertIn("### M2: Second", content)
            self.assertIn("M2 goal", content)
            self.assertIn("AC-2", content)
            self.assertIn("## 邊界條件與限制", content)
            self.assertIn("Must support bash 3.2", content)

            # AC-ASSERT: TWS1_S01_1 output ends strictly with <<<切片結束>>>
            self.assertEqual(non_empty_lines[-1].strip(), "<<<切片結束>>>")

            # AC-ASSERT: TWS1_S01_1 output excludes unrelated M1/M3 sections and AC-1/AC-3
            self.assertNotIn("### M1:", content)
            self.assertNotIn("### M3:", content)
            self.assertNotIn("AC-1", content)
            self.assertNotIn("AC-3", content)

            # AC-ASSERT: TWS1_S01_1 output retains nested sub-items and indented continuations of AC-2 while excluding AC-1/AC-3 sub-items
            self.assertIn("Reject negative amounts", content)
            self.assertIn("Indented M2 continuation note", content)
            self.assertNotIn("M1 nested detail", content)
            self.assertNotIn("M3 nested detail", content)

    def test_TWS1_S01_2_prefix_half_number_and_ac_fallback(self) -> None:
        record_data_source(
            "TWS1_S01_2",
            self._test_id(),
            "fake",
            "temp milestones.md with M1, M1.5, M2.5 (no AC tag), M10 and request.md",
        )
        # AC-ASSERT: TWS1_S01_2 slice-milestone.sh exists
        self.assertTrue(SLICE_SCRIPT.is_file(), f"missing script: {SLICE_SCRIPT}")

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            req = tmp / "request.md"
            ms = tmp / "milestones.md"
            out_m1 = tmp / "slice-m1.md"
            out_m25 = tmp / "slice-m2.5.md"

            req.write_text(
                "# Request: prefix-test\n\n"
                "## 目標\nTest prefix matching\n\n"
                "## 非目標\nNone\n\n"
                "## 邊界條件與限制\n- Boundary rule\n\n"
                "## 可驗證驗收標準\n"
                "- [ ] AC-1: First criterion\n"
                "- [ ] AC-2: Second criterion\n",
                encoding="utf-8",
            )
            ms.write_text(
                "# Milestones: prefix-test\n\n"
                "## 規劃總覽\nPlan\n\n"
                "## 介面契約與共用規範\nContract\n\n"
                "## 里程碑清單\n\n"
                "### M1: Base\n"
                "- **目標**：Base goal\n"
                "- **子任務**：\n"
                "  - [ ] Base task\n"
                "- **自動化驗收指令**：`echo m1`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "### M1.5: HalfOne\n"
                "- **目標**：Half one goal\n"
                "- **子任務**：\n"
                "  - [ ] Half one task\n"
                "- **自動化驗收指令**：`echo m1.5`\n"
                "- **對應驗收標準**：AC-1\n\n"
                "### M2.5: HalfTwo\n"
                "- **目標**：Half two goal\n"
                "- **子任務**：\n"
                "  - [ ] Half two task\n"
                "- **自動化驗收指令**：`echo m2.5`\n\n"
                "### M10: Tenth\n"
                "- **目標**：Tenth goal\n"
                "- **子任務**：\n"
                "  - [ ] Tenth task\n"
                "- **自動化驗收指令**：`echo m10`\n"
                "- **對應驗收標準**：AC-2\n\n"
                "## 平行工作軌與風險控管\nNone\n",
                encoding="utf-8",
            )

            res1 = _run_bash(
                [
                    str(SLICE_SCRIPT),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--request",
                    str(req),
                    "--output",
                    str(out_m1),
                ]
            )
            # AC-ASSERT: TWS1_S01_2 M1 slice succeeds and does not false-match M10 or M1.5
            self.assertEqual(res1.returncode, 0, res1.stderr)
            m1_text = out_m1.read_text(encoding="utf-8")
            self.assertIn("### M1: Base", m1_text)
            self.assertNotIn("### M10:", m1_text)
            self.assertNotIn("### M1.5:", m1_text)

            res2 = _run_bash(
                [
                    str(SLICE_SCRIPT),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M2.5",
                    "--request",
                    str(req),
                    "--output",
                    str(out_m25),
                ]
            )
            # AC-ASSERT: TWS1_S01_2 M2.5 half-number slice extracts M2.5 and falls back to full AC section
            self.assertEqual(res2.returncode, 0, res2.stderr)
            m25_text = out_m25.read_text(encoding="utf-8")
            self.assertIn("### M2.5: HalfTwo", m25_text)
            self.assertNotIn("### M1:", m25_text)
            self.assertNotIn("### M1.5:", m25_text)
            self.assertNotIn("### M10:", m25_text)
            self.assertIn("## 可驗證驗收標準", m25_text)
            self.assertIn("AC-1", m25_text)
            self.assertIn("AC-2", m25_text)

    def test_TWS1_S01_3_invalid_args_missing_file_and_unknown_id(self) -> None:
        record_data_source(
            "TWS1_S01_3",
            self._test_id(),
            "fake",
            "temp invalid flags, missing input file, and nonexistent milestone M99",
        )
        # AC-ASSERT: TWS1_S01_3 slice-milestone.sh exists (avoids exit 127 false red)
        self.assertTrue(SLICE_SCRIPT.is_file(), f"missing script: {SLICE_SCRIPT}")

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            ms = tmp / "milestones.md"
            _write_boundary_milestones(ms)

            res_no_out = _run_bash(
                [
                    str(SLICE_SCRIPT),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                ]
            )
            # AC-ASSERT: TWS1_S01_3 missing --output returns exit 1 with stderr error
            self.assertEqual(res_no_out.returncode, 1, res_no_out.stderr)
            self.assertTrue(res_no_out.stderr.strip())

            out_missing = tmp / "out-missing.md"
            res_missing_file = _run_bash(
                [
                    str(SLICE_SCRIPT),
                    "--milestones",
                    str(tmp / "nonexistent.md"),
                    "--milestone",
                    "M1",
                    "--output",
                    str(out_missing),
                ]
            )
            # AC-ASSERT: TWS1_S01_3 missing input file returns exit 1 with stderr and leaves no output file
            self.assertEqual(res_missing_file.returncode, 1, res_missing_file.stderr)
            self.assertTrue(res_missing_file.stderr.strip())
            self.assertFalse(out_missing.exists())

            out_m99 = tmp / "out-m99.md"
            res_m99 = _run_bash(
                [
                    str(SLICE_SCRIPT),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M99",
                    "--output",
                    str(out_m99),
                ]
            )
            # AC-ASSERT: TWS1_S01_3 unknown milestone M99 returns exit 1 with stderr and leaves no output file
            self.assertEqual(res_m99.returncode, 1, res_m99.stderr)
            self.assertTrue(res_m99.stderr.strip())
            self.assertFalse(out_m99.exists())

    def test_pre_audit_conditions_and_utf8(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            _init_temp_git_repo(repo)
            ms, pack, marker = tmp / "ms.md", tmp / "pack.md", tmp / "ran"
            _write_boundary_milestones(ms)
            plan = ms.read_text(encoding="utf-8")
            cmd = [str(PRE_AUDIT_SCRIPT), "--workdir", str(repo), "--milestones", str(ms),
                   "--milestone", "M1", "--round", "1", "--output", str(pack)]
            (repo / "src/app.sh").write_text("TODO " + "字"*42 + "\nFIXME " + "😀"*34 + "\n",
                                             encoding="utf-8")
            for scope in ("其他欄位", "允許修改檔案"):
                ms.write_text(plan.replace("允許修改檔案", scope).replace("`src/app.sh`", "other/"),
                              encoding="utf-8")
                result = _run_bash(cmd + ["--verify-cmd", "touch " + shlex.quote(str(marker))])
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertFalse(marker.exists())
                self.assertIn("已跳過", pack.read_text(encoding="utf-8"))
            ms.write_text(plan, encoding="utf-8")
            for opts in ([], ["--verify-cmd", "  "], ["--verify-cmd", "false | cat"]):
                result = _run_bash(cmd + opts)
                self.assertEqual(result.returncode, 2, result.stderr)
                text = pack.read_text(encoding="utf-8")
                self.assertIn("[硬阻塞:", text)
                self.assertIn("字"*37 + "...", text)
                self.assertIn("😀"*27 + "...", text)
            self.assertIn("exit 1", text)
            self.assertEqual(_run_bash(cmd + ["--verify-cmd", "true | cat"]).returncode, 0)

    def test_TWS1_S02_1_pre_audit_pass_and_review_pack(self) -> None:
        record_data_source(
            "TWS1_S02_1",
            self._test_id(),
            "fake",
            "isolated temp git repo with allowed src/app.sh edit and passing verify-cmd",
        )
        # AC-ASSERT: TWS1_S02_1 pre-audit.sh exists
        self.assertTrue(PRE_AUDIT_SCRIPT.is_file(), f"missing script: {PRE_AUDIT_SCRIPT}")

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            _init_temp_git_repo(repo)
            ms = tmp / "milestones.md"
            _write_boundary_milestones(ms)
            rp = tmp / "review-pack.md"
            log_dir = tmp / "logs"

            with (repo / "src" / "app.sh").open("ab") as f:
                f.write("echo updated\n".encode("utf-8"))

            res = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "echo verify-ok",
                ]
            )
            # AC-ASSERT: TWS1_S02_1 pre-audit.sh returns exit 0 for compliant changes and passing verify-cmd
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertTrue(rp.is_file(), "review-pack.md was not created")

            chk = _run_bash([str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp)])
            # AC-ASSERT: TWS1_S02_1 review-pack.md passes check-artifacts.sh review-pack
            self.assertEqual(chk.returncode, 0, chk.stderr)

            rp_text = rp.read_text(encoding="utf-8")
            non_empty = [ln for ln in rp_text.splitlines() if ln.strip()]
            # AC-ASSERT: TWS1_S02_1 review-pack includes required sections, changed file with line count, diff stat, verify exit 0, log path, and sentinel
            self.assertIn("## 審查範圍", rp_text)
            self.assertIn("## 純事實清單", rp_text)
            self.assertIn("src/app.sh", rp_text)
            self.assertRegex(rp_text, r"\d+\s*行")
            self.assertRegex(rp_text, r"(file changed|files changed|src/app\.sh\s*\|)")
            self.assertIn("exit 0", rp_text)
            self.assertIn("m1-r1-verify.log", rp_text)
            self.assertEqual(non_empty[-1].strip(), "<<<審查包結束>>>")

    def test_TWS1_S02_2_pre_audit_blocks_boundary_and_untracked(self) -> None:
        record_data_source(
            "TWS1_S02_2",
            self._test_id(),
            "fake",
            "isolated temp git repo testing forbidden file edit, out-of-scope edit, and untracked file",
        )
        # AC-ASSERT: TWS1_S02_2 pre-audit.sh exists
        self.assertTrue(PRE_AUDIT_SCRIPT.is_file(), f"missing script: {PRE_AUDIT_SCRIPT}")

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            _init_temp_git_repo(repo)
            ms = tmp / "milestones.md"
            _write_boundary_milestones(ms)
            log_dir = tmp / "logs"

            # (a) Forbidden file modification
            (repo / "config" / "prod.conf").write_text(
                "mode=hacked\n", encoding="utf-8"
            )
            rp_a = tmp / "rp-a.md"
            res_a = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp_a),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "echo ok",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 modifying forbidden file exits 2 with valid review-pack and [硬阻塞:越界修改]
            self.assertEqual(res_a.returncode, 2, res_a.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_a)]
                ).returncode,
                0,
            )
            rp_a_text = rp_a.read_text(encoding="utf-8")
            self.assertIn("[硬阻塞:越界修改]", rp_a_text)
            self.assertIn("config/prod.conf", rp_a_text)
            _run_git(repo, "checkout", "--", "config/prod.conf")

            # (b) Out-of-allowlist tracked file modification
            (repo / "other" / "util.sh").write_bytes(
                "#!/usr/bin/env bash\necho changed\n".encode("utf-8")
            )
            rp_b = tmp / "rp-b.md"
            res_b = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp_b),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "echo ok",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 modifying out-of-scope tracked file exits 2 with valid review-pack and [硬阻塞:越界修改]
            self.assertEqual(res_b.returncode, 2, res_b.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_b)]
                ).returncode,
                0,
            )
            rp_b_text = rp_b.read_text(encoding="utf-8")
            self.assertIn("[硬阻塞:越界修改]", rp_b_text)
            self.assertIn("other/util.sh", rp_b_text)
            _run_git(repo, "checkout", "--", "other/util.sh")

            # (c) Untracked stray file outside scope
            (repo / "stray.tmp").write_text("leftover\n", encoding="utf-8")
            rp_c = tmp / "rp-c.md"
            res_c = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp_c),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "echo ok",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 untracked stray file exits 2 with valid review-pack and [硬阻塞:未追蹤殘留檔]
            self.assertEqual(res_c.returncode, 2, res_c.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_c)]
                ).returncode,
                0,
            )
            rp_c_text = rp_c.read_text(encoding="utf-8")
            self.assertIn("[硬阻塞:未追蹤殘留檔]", rp_c_text)
            self.assertIn("stray.tmp", rp_c_text)
            (repo / "stray.tmp").unlink()

            # (d) Explicit empty/none allowlist ("允許修改檔案：無") forbids any tracked edit
            ms_none = tmp / "milestones-none.md"
            ms_none.write_text(
                "# Milestones: none-allowlist-test\n\n"
                "## 規劃總覽\nNone allowlist test\n\n"
                "## 介面契約與共用規範\nShared contract\n\n"
                "## 里程碑清單\n\n"
                "### M1: ReadOnly\n"
                "- **目標**：Must not edit any file\n"
                "- **子任務**：\n"
                "  - [ ] Verify only\n"
                "- **允許修改檔案**：無\n"
                "- **自動化驗收指令**：`echo ok`\n\n"
                "## 平行工作軌與風險控管\nNone\n",
                encoding="utf-8",
            )
            (repo / "src" / "app.sh").write_bytes(
                "#!/usr/bin/env bash\necho illegal-edit\n".encode("utf-8")
            )
            rp_d = tmp / "rp-d.md"
            res_d = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(ms_none),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp_d),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "echo ok",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 explicit empty/none allowlist blocks any tracked file edit with exit 2 and [硬阻塞:越界修改]
            self.assertEqual(res_d.returncode, 2, res_d.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_d)]
                ).returncode,
                0,
            )
            rp_d_text = rp_d.read_text(encoding="utf-8")
            self.assertIn("[硬阻塞:越界修改]", rp_d_text)
            self.assertIn("src/app.sh", rp_d_text)
            _run_git(repo, "checkout", "--", "src/app.sh")

            # (e) Output or log-dir inside target repo must fail with exit 1 without writing to workdir
            inside_rp = repo / "inside-review-pack.md"
            res_e1 = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(inside_rp),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "echo ok",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 --output inside workdir exits 1 without creating file
            self.assertEqual(res_e1.returncode, 1, res_e1.stderr)
            self.assertTrue(res_e1.stderr.strip())
            self.assertFalse(inside_rp.exists())
            self.assertEqual(_run_git(repo, "status", "--porcelain").stdout, "")

            inside_log_dir = repo / "inside-logs"
            rp_e2 = tmp / "rp-e2.md"
            res_e2 = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp_e2),
                    "--log-dir",
                    str(inside_log_dir),
                    "--verify-cmd",
                    "echo ok",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 --log-dir inside workdir exits 1 without creating log dir or review-pack
            self.assertEqual(res_e2.returncode, 1, res_e2.stderr)
            self.assertTrue(res_e2.stderr.strip())
            self.assertFalse(inside_log_dir.exists())
            self.assertFalse(rp_e2.exists())
            self.assertEqual(_run_git(repo, "status", "--porcelain").stdout, "")

            # (f) --verify-cmd returning exit 0 but polluting repo is caught by post-verify re-scan
            orig_prod_bytes = (repo / "config" / "prod.conf").read_bytes()
            rp_f = tmp / "rp-f.md"
            res_f = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp_f),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "echo leak > stray-from-verify.tmp && echo 'mode=dirty' > config/prod.conf",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 verify-cmd exit 0 that pollutes workdir or edits forbidden file exits 2 with hard blocks
            self.assertEqual(res_f.returncode, 2, res_f.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_f)]
                ).returncode,
                0,
            )
            rp_f_text = rp_f.read_text(encoding="utf-8")
            self.assertIn("[硬阻塞:越界修改]", rp_f_text)
            self.assertIn("[硬阻塞:未追蹤殘留檔]", rp_f_text)
            self.assertIn("[硬阻塞:驗收指令污染工作樹]", rp_f_text)
            self.assertIn("config/prod.conf", rp_f_text)
            self.assertIn("stray-from-verify.tmp", rp_f_text)
            # AC-ASSERT: TWS1_S02_2 original repo files stay byte-identical and stray file is absent from original worktree
            self.assertEqual((repo / "config" / "prod.conf").read_bytes(), orig_prod_bytes)
            self.assertFalse((repo / "stray-from-verify.tmp").exists())
            self.assertEqual(_run_git(repo, "status", "--porcelain").stdout, "")

            # (g) Rewriting an already-modified allowed file during --verify-cmd (same git status string) is caught and isolated
            content_a = b"#!/usr/bin/env bash\necho content-A\n"
            (repo / "src" / "app.sh").write_bytes(content_a)
            self.assertEqual(
                _run_git(repo, "status", "--porcelain").stdout.strip(), "M src/app.sh"
            )
            rp_g = tmp / "rp-g.md"
            res_g = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp_g),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "printf '#!/usr/bin/env bash\\necho content-B\\n' > src/app.sh",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 verify-cmd rewriting already-modified allowed file exits 2 with pollution block and preserves original content A
            self.assertEqual(res_g.returncode, 2, res_g.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_g)]
                ).returncode,
                0,
            )
            rp_g_text = rp_g.read_text(encoding="utf-8")
            self.assertIn("[硬阻塞:驗收指令污染工作樹]", rp_g_text)
            self.assertEqual((repo / "src" / "app.sh").read_bytes(), content_a)
            _run_git(repo, "checkout", "--", "src/app.sh")

            # (h) Absolute symlink pointing back to original repo is blocked before --verify-cmd runs
            sym_repo = tmp / "sym-repo"
            _init_temp_git_repo(sym_repo)
            sym_content_a = b"A\n"
            (sym_repo / "src" / "app.sh").write_bytes(sym_content_a)
            (sym_repo / "src" / "app-link.sh").symlink_to(sym_repo / "src" / "app.sh")
            _run_git(sym_repo, "add", "src/app.sh", "src/app-link.sh")
            _run_git(sym_repo, "commit", "-m", "add app symlink")
            ms_sym = tmp / "milestones-sym.md"
            ms_sym.write_text(
                "# Milestones: symlink-escape-test\n\n"
                "## 規劃總覽\nSymlink escape test\n\n"
                "## 介面契約與共用規範\nShared contract\n\n"
                "## 里程碑清單\n\n"
                "### M1: Core\n"
                "- **目標**：Update src/app.sh and src/app-link.sh\n"
                "- **子任務**：\n"
                "  - [ ] Verify symlink isolation\n"
                "- **允許修改檔案**：`src/app.sh`, `src/app-link.sh`\n"
                "- **禁止修改檔案**：`config/prod.conf`\n"
                "- **自動化驗收指令**：`echo ok`\n\n"
                "## 平行工作軌與風險控管\nNone\n",
                encoding="utf-8",
            )
            rp_h = tmp / "rp-h.md"
            res_h = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(sym_repo),
                    "--milestones",
                    str(ms_sym),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp_h),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "printf 'B\\n' > src/app-link.sh",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 escaping symlink blocks verify-cmd with exit 2 and preserves original file bytes
            self.assertEqual(res_h.returncode, 2, res_h.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_h)]
                ).returncode,
                0,
            )
            rp_h_text = rp_h.read_text(encoding="utf-8")
            self.assertIn("[硬阻塞:驗收沙盒符號連結逃逸]", rp_h_text)
            self.assertIn("src/app-link.sh", rp_h_text)
            self.assertEqual((sym_repo / "src" / "app.sh").read_bytes(), sym_content_a)
            self.assertEqual(_run_git(sym_repo, "status", "--porcelain").stdout, "")

            # (i) Real linked git worktree (.git is a file) passes clean verify-cmd and isolates polluting verify-cmd
            wt_dir = tmp / "linked-wt"
            _run_git(repo, "worktree", "add", "-b", "wt-branch", str(wt_dir))
            self.assertTrue((wt_dir / ".git").is_file(), "linked worktree .git must be a file")
            self.assertFalse((wt_dir / ".git").is_dir(), "linked worktree .git must not be a directory")
            main_app_bytes = (repo / "src" / "app.sh").read_bytes()
            wt_app_bytes = b"#!/usr/bin/env bash\necho wt-allowed\n"
            (wt_dir / "src" / "app.sh").write_bytes(wt_app_bytes)

            rp_i1 = tmp / "rp-i1.md"
            res_i1 = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(wt_dir),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp_i1),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "echo wt-ok",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 linked git worktree passes compliant edit and clean verify-cmd with exit 0
            self.assertEqual(res_i1.returncode, 0, res_i1.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_i1)]
                ).returncode,
                0,
            )
            rp_i1_text = rp_i1.read_text(encoding="utf-8")
            self.assertIn("src/app.sh", rp_i1_text)
            self.assertIn("exit 0", rp_i1_text)

            rp_i2 = tmp / "rp-i2.md"
            res_i2 = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(wt_dir),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "2",
                    "--output",
                    str(rp_i2),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "printf 'HACK\\n' > src/app.sh && touch wt-stray.tmp",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 linked git worktree catches polluting verify-cmd with exit 2 without mutating worktree or main repo
            self.assertEqual(res_i2.returncode, 2, res_i2.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_i2)]
                ).returncode,
                0,
            )
            rp_i2_text = rp_i2.read_text(encoding="utf-8")
            self.assertIn("[硬阻塞:驗收指令污染工作樹]", rp_i2_text)
            self.assertEqual((wt_dir / "src" / "app.sh").read_bytes(), wt_app_bytes)
            self.assertFalse((wt_dir / "wt-stray.tmp").exists())
            self.assertEqual((repo / "src" / "app.sh").read_bytes(), main_app_bytes)
            self.assertEqual(_run_git(repo, "status", "--porcelain").stdout, "")
            self.assertEqual(
                _run_git(wt_dir, "status", "--porcelain").stdout.strip(), "M src/app.sh"
            )

            # (j1) Repo whose .git is a symlink to an external git dir is safely rebuilt in isolation
            ext_sym_repo = tmp / "ext-sym-git-repo"
            _init_temp_git_repo(ext_sym_repo)
            with tempfile.TemporaryDirectory() as ext_tmpdir:
                ext_git_dir = Path(ext_tmpdir) / "external-git-dir"
                shutil.move(str(ext_sym_repo / ".git"), str(ext_git_dir))
                (ext_sym_repo / ".git").symlink_to(ext_git_dir)
                self.assertTrue((ext_sym_repo / ".git").is_symlink())
                ext_app_bytes = b"#!/usr/bin/env bash\necho allowed-edit\n"
                (ext_sym_repo / "src" / "app.sh").write_bytes(ext_app_bytes)
                rp_j1 = tmp / "rp-j1.md"
                res_j1 = _run_bash(
                    [
                        str(PRE_AUDIT_SCRIPT),
                        "--workdir",
                        str(ext_sym_repo),
                        "--milestones",
                        str(ms),
                        "--milestone",
                        "M1",
                        "--round",
                        "1",
                        "--output",
                        str(rp_j1),
                        "--log-dir",
                        str(log_dir),
                        "--verify-cmd",
                        "printf 'STAGE_HACK\\n' > src/app.sh && git add src/app.sh",
                    ]
                )
                # AC-ASSERT: TWS1_S02_2 symlinked .git repo isolates verify-cmd pollution with exit 2 and leaves original index and file untouched
                self.assertEqual(res_j1.returncode, 2, res_j1.stderr)
                self.assertEqual(
                    _run_bash(
                        [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_j1)]
                    ).returncode,
                    0,
                )
                rp_j1_text = rp_j1.read_text(encoding="utf-8")
                self.assertIn("[硬阻塞:驗收指令污染工作樹]", rp_j1_text)
                self.assertEqual(_run_git(ext_sym_repo, "diff", "--cached").stdout, "")
                self.assertEqual(
                    (ext_sym_repo / "src" / "app.sh").read_bytes(), ext_app_bytes
                )

            # (j2) Symlink inside .git/ is blocked before --verify-cmd runs
            git_inner_sym_repo = tmp / "git-inner-sym-repo"
            _init_temp_git_repo(git_inner_sym_repo)
            inner_app_bytes = (git_inner_sym_repo / "src" / "app.sh").read_bytes()
            (git_inner_sym_repo / ".git" / "info").mkdir(parents=True, exist_ok=True)
            (git_inner_sym_repo / ".git" / "info" / "escape-link").symlink_to(
                git_inner_sym_repo / "src" / "app.sh"
            )
            rp_j2 = tmp / "rp-j2.md"
            res_j2 = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(git_inner_sym_repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp_j2),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "printf 'SHOULD_NOT_RUN\\n' > src/app.sh",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 symlink inside .git/ blocks verify-cmd with exit 2 and preserves original file bytes
            self.assertEqual(res_j2.returncode, 2, res_j2.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_j2)]
                ).returncode,
                0,
            )
            rp_j2_text = rp_j2.read_text(encoding="utf-8")
            self.assertIn("[硬阻塞:驗收沙盒符號連結逃逸]", rp_j2_text)
            self.assertIn(".git/info/escape-link", rp_j2_text)
            self.assertEqual(
                (git_inner_sym_repo / "src" / "app.sh").read_bytes(), inner_app_bytes
            )

            # (k) Repo with core.worktree pointing to original repo must not restore original file during verify-cmd
            core_wt_repo = tmp / "core-worktree-repo"
            _init_temp_git_repo(core_wt_repo)
            _run_git(
                core_wt_repo,
                "config",
                "--local",
                "core.worktree",
                str(core_wt_repo.resolve()),
            )
            uncommitted_wt_bytes = b"UNCOMMITTED_WORKTREE_A\n"
            (core_wt_repo / "src" / "app.sh").write_bytes(uncommitted_wt_bytes)
            rp_k = tmp / "rp-k.md"
            res_k = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(core_wt_repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp_k),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "git restore -- src/app.sh",
                ]
            )
            # AC-ASSERT: TWS1_S02_2 core.worktree repo isolates git restore in sandbox with exit 2 and preserves original file bytes
            self.assertEqual(res_k.returncode, 2, res_k.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_k)]
                ).returncode,
                0,
            )
            rp_k_text = rp_k.read_text(encoding="utf-8")
            self.assertIn("[硬阻塞:驗收指令污染工作樹]", rp_k_text)
            self.assertEqual(
                (core_wt_repo / "src" / "app.sh").read_bytes(),
                uncommitted_wt_bytes,
            )

    def test_TWS1_S02_3_pre_audit_verify_fail_and_log_truncation(self) -> None:
        record_data_source(
            "TWS1_S02_3",
            self._test_id(),
            "fake",
            "isolated temp git repo with 80-line failing verify-cmd and --max-log-lines 10",
        )
        # AC-ASSERT: TWS1_S02_3 pre-audit.sh exists
        self.assertTrue(PRE_AUDIT_SCRIPT.is_file(), f"missing script: {PRE_AUDIT_SCRIPT}")

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            _init_temp_git_repo(repo)
            ms = tmp / "milestones.md"
            _write_boundary_milestones(ms)
            rp = tmp / "review-pack.md"
            log_dir = tmp / "logs"

            with (repo / "src" / "app.sh").open("ab") as f:
                f.write("echo change\n".encode("utf-8"))

            fail_script = tmp / "fail80.sh"
            fail_script.write_bytes(
                (
                    "#!/usr/bin/env bash\n"
                    "awk 'BEGIN { for (i = 1; i <= 80; i++) printf \"LINE-%03d\\n\", i; exit 1 }'\n"
                ).encode("utf-8")
            )
            fail_script.chmod(fail_script.stat().st_mode | stat.S_IXUSR)

            res = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp),
                    "--log-dir",
                    str(log_dir),
                    "--max-log-lines",
                    "10",
                    "--verify-cmd",
                    (
                        f"{shlex.quote(Path(_bash_bin()).as_posix())} '{fail_script}'"
                        if os.name == "nt"
                        else f"{_bash_bin()} '{fail_script}'"
                    ),
                ]
            )
            # AC-ASSERT: TWS1_S02_3 failing verify-cmd returns exit 2
            self.assertEqual(res.returncode, 2, res.stderr)

            verify_log = log_dir / "m1-r1-verify.log"
            # AC-ASSERT: TWS1_S02_3 full 80-line output is saved to m1-r1-verify.log
            self.assertTrue(verify_log.is_file(), f"missing verify log: {verify_log}")
            log_lines = verify_log.read_text(encoding="utf-8").splitlines()
            self.assertEqual(len(log_lines), 80)
            self.assertEqual(log_lines[0], "LINE-001")
            self.assertEqual(log_lines[-1], "LINE-080")

            # AC-ASSERT: TWS1_S02_3 review-pack passes check-artifacts, marks failure blocker, links log, and truncates snippet to <= 10 lines
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp)]
                ).returncode,
                0,
            )
            rp_text = rp.read_text(encoding="utf-8")
            self.assertIn("[硬阻塞:驗收指令失敗]", rp_text)
            self.assertIn(str(verify_log.resolve()), rp_text)
            self.assertNotIn("LINE-001", rp_text)
            self.assertIn("LINE-080", rp_text)
            embedded_line_hits = [ln for ln in rp_text.splitlines() if "LINE-" in ln]
            self.assertLessEqual(len(embedded_line_hits), 10)

    def test_TWS1_S02_4_pre_audit_red_flags_and_readonly_worktree(self) -> None:
        record_data_source(
            "TWS1_S02_4",
            self._test_id(),
            "fake",
            "isolated temp git repo with git stash and diff lines containing TODO, not implemented, pytest.mark.skip",
        )
        # AC-ASSERT: TWS1_S02_4 pre-audit.sh exists
        self.assertTrue(PRE_AUDIT_SCRIPT.is_file(), f"missing script: {PRE_AUDIT_SCRIPT}")

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            _init_temp_git_repo(repo)
            ms = tmp / "milestones.md"
            _write_boundary_milestones(ms)
            rp = tmp / "review-pack.md"
            log_dir = tmp / "logs"

            # Create a stash entry
            with (repo / "src" / "app.sh").open("ab") as f:
                f.write("# stashed wip\n".encode("utf-8"))
            _run_git(repo, "stash", "push", "-m", "wip")

            # Add allowed change containing anti-laziness red-flag keywords
            with (repo / "src" / "app.sh").open("ab") as f:
                f.write(
                    (
                        "# TODO: refine later\n"
                        "# not implemented placeholder\n"
                        "# pytest.mark.skip example\n"
                    ).encode("utf-8")
                )

            before_status = _run_git(repo, "status", "--porcelain").stdout

            res = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(ms),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--output",
                    str(rp),
                    "--log-dir",
                    str(log_dir),
                    "--verify-cmd",
                    "echo verify-ok",
                ]
            )
            after_status = _run_git(repo, "status", "--porcelain").stdout

            # AC-ASSERT: TWS1_S02_4 pre-audit returns exit 0 (red flags are advisory, not hard block)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertEqual(
                _run_bash(
                    [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp)]
                ).returncode,
                0,
            )
            rp_text = rp.read_text(encoding="utf-8")

            # AC-ASSERT: TWS1_S02_4 review-pack records mechanical red flags with file:line and stash warning
            self.assertIn("## 機械檢查紅旗", rp_text)
            self.assertRegex(rp_text, r"src/app\.sh:\d+")
            self.assertRegex(rp_text, r"(?i)stash")

            # AC-ASSERT: TWS1_S02_4 pre-audit leaves target git status --porcelain unchanged
            self.assertEqual(after_status, before_status)

    def test_TWS1_S03_1_auditor_attachments_and_safe_inlining(self) -> None:
        record_data_source(
            "TWS1_S03_1",
            self._test_id(),
            "fake",
            "isolated roles.conf and mock codex CLI capturing invoke-auditor.sh prompt and dry-run output",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            _init_temp_git_repo(repo)
            mock_bin = tmp / "mock-bin"
            _create_mock_clis(mock_bin)
            cfg = tmp / "roles.conf"
            _write_mock_roles_conf(cfg)

            req = tmp / "request.md"
            req.write_text("# Request\nREQ_CONTENT\n", encoding="utf-8")
            ms = tmp / "milestones.md"
            _write_boundary_milestones(ms)
            slc = tmp / "slice-m1.md"
            slc.write_text(
                "# Milestone Slice: M1\nSLICE_UNIQUE_MARKER_01\n<<<切片結束>>>\n",
                encoding="utf-8",
            )
            rp = tmp / "review-pack.md"
            rp.write_text(
                "## 審查範圍\nM1\n## 純事實清單\nRP_UNIQUE_MARKER_02\n<<<審查包結束>>>\n",
                encoding="utf-8",
            )
            prev = tmp / "audit-m1-r0.md"
            prev.write_text(
                "# Prev Audit\nPREV_UNIQUE_MARKER_03\n審計結論：需修正\n",
                encoding="utf-8",
            )
            out = tmp / "audit-m1-r1.md"
            captured_prompt = tmp / "captured-auditor-prompt.txt"

            env_overrides = {
                "PATH": f"{mock_bin}{os.pathsep}{os.environ.get('PATH', '')}",
                "MOCK_CODEX_PROMPT_OUT": str(captured_prompt),
            }

            dry = _run_bash(
                [
                    str(INVOKE_AUDITOR_SCRIPT),
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req),
                    "--milestones",
                    str(ms),
                    "--slice",
                    str(slc),
                    "--review-pack",
                    str(rp),
                    "--prev-audit",
                    str(prev),
                    "--inline-budget",
                    "8192",
                    "--output",
                    str(out),
                    "--config",
                    str(cfg),
                    "--dry-run",
                ],
                env_overrides=env_overrides,
            )
            # AC-ASSERT: TWS1_S03_1 invoke-auditor.sh --dry-run exits 0 and prints new attachment/budget fields
            self.assertEqual(dry.returncode, 0, dry.stderr)
            self.assertIn("review-pack:", dry.stdout)
            self.assertIn("slice:", dry.stdout)
            self.assertIn("prev-audit:", dry.stdout)
            self.assertIn("inline-budget:", dry.stdout)

            real = _run_bash(
                [
                    str(INVOKE_AUDITOR_SCRIPT),
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req),
                    "--milestones",
                    str(ms),
                    "--slice",
                    str(slc),
                    "--review-pack",
                    str(rp),
                    "--prev-audit",
                    str(prev),
                    "--inline-budget",
                    "8192",
                    "--output",
                    str(out),
                    "--config",
                    str(cfg),
                ],
                env_overrides=env_overrides,
            )
            # AC-ASSERT: TWS1_S03_1 invoke-auditor.sh executes mock codex and embeds paths, line counts, and inline markers
            self.assertEqual(real.returncode, 0, real.stderr)
            self.assertTrue(captured_prompt.is_file(), "mock codex did not capture prompt")
            prompt_text = captured_prompt.read_text(encoding="utf-8")

            for p, marker in (
                (slc, "SLICE_UNIQUE_MARKER_01"),
                (rp, "RP_UNIQUE_MARKER_02"),
                (prev, "PREV_UNIQUE_MARKER_03"),
            ):
                self.assertIn(str(p.resolve()), prompt_text)
                self.assertIn(f"({_line_count(p)} 行)", prompt_text)
                self.assertIn(marker, prompt_text)
            self.assertIn("--- BEGIN", prompt_text)

        # AC-ASSERT: TWS1_S03_1 invoke-auditor.sh and invoke-planner.sh contain no << here-doc/here-string
        self.assertNotIn("<<", INVOKE_AUDITOR_SCRIPT.read_text(encoding="utf-8"))
        self.assertNotIn("<<", INVOKE_PLANNER_SCRIPT.read_text(encoding="utf-8"))

    def test_TWS1_S03_2_inline_budget_zero_and_overflow_degradation(self) -> None:
        record_data_source(
            "TWS1_S03_2",
            self._test_id(),
            "fake",
            "mock codex/claude CLIs testing --inline-budget 0 and >200 byte overflow fallback",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            _init_temp_git_repo(repo)
            mock_bin = tmp / "mock-bin"
            _create_mock_clis(mock_bin)
            cfg = tmp / "roles.conf"
            _write_mock_roles_conf(cfg)

            req = tmp / "request.md"
            req.write_text("# Request\nPLAN_REQ_MARKER_AA\n", encoding="utf-8")
            ctx = tmp / "context-map.md"
            ctx.write_text("# Context\nPLAN_CTX_MARKER_BB\n", encoding="utf-8")
            ms = tmp / "milestones.md"
            _write_boundary_milestones(ms)

            large_rp = tmp / "large-review-pack.md"
            large_rp.write_text(
                "## 審查範圍\nM1\n## 純事實清單\nLARGE_RP_MARKER_999\n"
                + ("padding line for byte budget overflow\n" * 20)
                + "<<<審查包結束>>>\n",
                encoding="utf-8",
            )
            small_slc = tmp / "small-slice.md"
            small_slc.write_text("SMALL_SLICE_MARKER_111\n", encoding="utf-8")
            small_prev = tmp / "small-prev.md"
            small_prev.write_text("SMALL_PREV_MARKER_222\n", encoding="utf-8")

            auditor_prompt_0 = tmp / "auditor-prompt-0.txt"
            auditor_prompt_200 = tmp / "auditor-prompt-200.txt"
            out_a0 = tmp / "audit-0.md"
            out_a200 = tmp / "audit-200.md"

            env_base = {"PATH": f"{mock_bin}{os.pathsep}{os.environ.get('PATH', '')}"}

            res_a0 = _run_bash(
                [
                    str(INVOKE_AUDITOR_SCRIPT),
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req),
                    "--milestones",
                    str(ms),
                    "--slice",
                    str(small_slc),
                    "--review-pack",
                    str(large_rp),
                    "--prev-audit",
                    str(small_prev),
                    "--inline-budget",
                    "0",
                    "--output",
                    str(out_a0),
                    "--config",
                    str(cfg),
                ],
                env_overrides={**env_base, "MOCK_CODEX_PROMPT_OUT": str(auditor_prompt_0)},
            )
            # AC-ASSERT: TWS1_S03_2 invoke-auditor.sh with --inline-budget 0 omits file bodies and keeps path + line count
            self.assertEqual(res_a0.returncode, 0, res_a0.stderr)
            p_a0 = auditor_prompt_0.read_text(encoding="utf-8")
            self.assertNotIn("LARGE_RP_MARKER_999", p_a0)
            self.assertNotIn("SMALL_SLICE_MARKER_111", p_a0)
            self.assertNotIn("SMALL_PREV_MARKER_222", p_a0)
            self.assertIn(str(large_rp.resolve()), p_a0)
            self.assertIn(f"({_line_count(large_rp)} 行)", p_a0)

            res_a200 = _run_bash(
                [
                    str(INVOKE_AUDITOR_SCRIPT),
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req),
                    "--milestones",
                    str(ms),
                    "--review-pack",
                    str(large_rp),
                    "--inline-budget",
                    "200",
                    "--output",
                    str(out_a200),
                    "--config",
                    str(cfg),
                ],
                env_overrides={
                    **env_base,
                    "MOCK_CODEX_PROMPT_OUT": str(auditor_prompt_200),
                },
            )
            # AC-ASSERT: TWS1_S03_2 invoke-auditor.sh omits >200B file body under --inline-budget 200 and falls back to path + line count
            self.assertEqual(res_a200.returncode, 0, res_a200.stderr)
            p_a200 = auditor_prompt_200.read_text(encoding="utf-8")
            self.assertNotIn("LARGE_RP_MARKER_999", p_a200)
            self.assertIn(str(large_rp.resolve()), p_a200)
            self.assertIn(f"({_line_count(large_rp)} 行)", p_a200)

            # (b) invoke-planner.sh default inline vs --inline-budget 0 degradation
            planner_prompt_def = tmp / "planner-prompt-def.txt"
            planner_prompt_0 = tmp / "planner-prompt-0.txt"
            out_p_def = tmp / "plan-def.md"
            out_p0 = tmp / "plan-0.md"

            res_p_def = _run_bash(
                [
                    str(INVOKE_PLANNER_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req),
                    "--context",
                    str(ctx),
                    "--output",
                    str(out_p_def),
                    "--config",
                    str(cfg),
                ],
                env_overrides={
                    **env_base,
                    "MOCK_CLAUDE_PROMPT_OUT": str(planner_prompt_def),
                },
            )
            # AC-ASSERT: TWS1_S03_2 invoke-planner.sh inlines small request and context by default with --- BEGIN marker
            self.assertEqual(res_p_def.returncode, 0, res_p_def.stderr)
            p_def = planner_prompt_def.read_text(encoding="utf-8")
            self.assertIn("--- BEGIN", p_def)
            self.assertIn("PLAN_REQ_MARKER_AA", p_def)
            self.assertIn("PLAN_CTX_MARKER_BB", p_def)

            res_p0 = _run_bash(
                [
                    str(INVOKE_PLANNER_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req),
                    "--context",
                    str(ctx),
                    "--inline-budget",
                    "0",
                    "--output",
                    str(out_p0),
                    "--config",
                    str(cfg),
                ],
                env_overrides={**env_base, "MOCK_CLAUDE_PROMPT_OUT": str(planner_prompt_0)},
            )
            # AC-ASSERT: TWS1_S03_2 invoke-planner.sh with --inline-budget 0 omits file bodies and prints paths + line counts
            self.assertEqual(res_p0.returncode, 0, res_p0.stderr)
            p_zero = planner_prompt_0.read_text(encoding="utf-8")
            self.assertNotIn("PLAN_REQ_MARKER_AA", p_zero)
            self.assertNotIn("PLAN_CTX_MARKER_BB", p_zero)
            self.assertIn(str(req.resolve()), p_zero)
            self.assertIn(f"({_line_count(req)} 行)", p_zero)
            self.assertIn(str(ctx.resolve()), p_zero)
            self.assertIn(f"({_line_count(ctx)} 行)", p_zero)

    def test_TWS1_S03_3_invalid_attachment_or_budget_and_compat(self) -> None:
        record_data_source(
            "TWS1_S03_3",
            self._test_id(),
            "fake",
            "invalid attachment paths, invalid --inline-budget values, and backward-compatible dry-run",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            _init_temp_git_repo(repo)
            cfg = tmp / "roles.conf"
            _write_mock_roles_conf(cfg)
            req = tmp / "request.md"
            req.write_text("# Request\n", encoding="utf-8")
            ms = tmp / "milestones.md"
            _write_boundary_milestones(ms)
            out = tmp / "out.md"

            for flag in ("--review-pack", "--slice", "--prev-audit"):
                res = _run_bash(
                    [
                        str(INVOKE_AUDITOR_SCRIPT),
                        "--mode",
                        "milestone",
                        "--milestone",
                        "M1",
                        "--round",
                        "1",
                        "--workdir",
                        str(repo),
                        "--request",
                        str(req),
                        "--milestones",
                        str(ms),
                        flag,
                        str(tmp / "missing.md"),
                        "--output",
                        str(out),
                        "--config",
                        str(cfg),
                    ]
                )
                # AC-ASSERT: TWS1_S03_3 nonexistent attachment flag returns exit 1 with file-not-found error (not Unknown option)
                self.assertEqual(res.returncode, 1, f"{flag}: {res.stderr}")
                self.assertNotIn("Unknown option", res.stderr)
                self.assertRegex(
                    res.stderr,
                    r"(not found|does not exist|missing|找不到|不存在)",
                    f"{flag}: {res.stderr}",
                )

            for bad_budget in ("abc", "-1"):
                res_a = _run_bash(
                    [
                        str(INVOKE_AUDITOR_SCRIPT),
                        "--mode",
                        "milestone",
                        "--milestone",
                        "M1",
                        "--round",
                        "1",
                        "--workdir",
                        str(repo),
                        "--request",
                        str(req),
                        "--milestones",
                        str(ms),
                        "--inline-budget",
                        bad_budget,
                        "--output",
                        str(out),
                        "--config",
                        str(cfg),
                    ]
                )
                # AC-ASSERT: TWS1_S03_3 invoke-auditor.sh rejects invalid --inline-budget without Unknown option
                self.assertEqual(res_a.returncode, 1, f"auditor {bad_budget}: {res_a.stderr}")
                self.assertNotIn("Unknown option", res_a.stderr)
                self.assertRegex(
                    res_a.stderr,
                    r"(inline-budget|budget|integer|invalid|非負|整數|無效)",
                    f"auditor {bad_budget}: {res_a.stderr}",
                )

            res_p = _run_bash(
                [
                    str(INVOKE_PLANNER_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req),
                    "--inline-budget",
                    "abc",
                    "--output",
                    str(out),
                    "--config",
                    str(cfg),
                ]
            )
            # AC-ASSERT: TWS1_S03_3 invoke-planner.sh rejects invalid --inline-budget without Unknown option
            self.assertEqual(res_p.returncode, 1, res_p.stderr)
            self.assertNotIn("Unknown option", res_p.stderr)
            self.assertRegex(
                res_p.stderr,
                r"(inline-budget|budget|integer|invalid|非負|整數|無效)",
                res_p.stderr,
            )

            # Backward compatibility without new flags
            compat_a = _run_bash(
                [
                    str(INVOKE_AUDITOR_SCRIPT),
                    "--mode",
                    "milestone",
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req),
                    "--milestones",
                    str(ms),
                    "--output",
                    str(out),
                    "--config",
                    str(cfg),
                    "--dry-run",
                ]
            )
            compat_p = _run_bash(
                [
                    str(INVOKE_PLANNER_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req),
                    "--output",
                    str(out),
                    "--config",
                    str(cfg),
                    "--dry-run",
                ]
            )
            # AC-ASSERT: TWS1_S03_3 legacy calls without new flags still exit 0 in --dry-run
            self.assertEqual(compat_a.returncode, 0, compat_a.stderr)
            self.assertEqual(compat_p.returncode, 0, compat_p.stderr)

    def test_TWS1_S03_4_bilingual_help_includes_new_flags(self) -> None:
        record_data_source(
            "TWS1_S03_4",
            self._test_id(),
            "fake",
            "subprocess invoke-auditor.sh --help and invoke-planner.sh --help under WORKFLOW_LANG=en and zh-TW",
        )
        cjk_re = re.compile(r"[\u4e00-\u9fff]")

        aud_en = _run_bash(
            [str(INVOKE_AUDITOR_SCRIPT), "--help"], env_overrides={"WORKFLOW_LANG": "en"}
        )
        pln_en = _run_bash(
            [str(INVOKE_PLANNER_SCRIPT), "--help"], env_overrides={"WORKFLOW_LANG": "en"}
        )
        # AC-ASSERT: TWS1_S03_4 en --help exits 0, lists all new flags, and has no CJK characters
        self.assertEqual(aud_en.returncode, 0, aud_en.stderr)
        self.assertEqual(pln_en.returncode, 0, pln_en.stderr)
        for flag in ("--review-pack", "--slice", "--prev-audit", "--inline-budget"):
            self.assertIn(flag, aud_en.stdout)
        self.assertIn("--inline-budget", pln_en.stdout)
        self.assertIsNone(cjk_re.search(aud_en.stdout), aud_en.stdout)
        self.assertIsNone(cjk_re.search(pln_en.stdout), pln_en.stdout)

        aud_zh = _run_bash(
            [str(INVOKE_AUDITOR_SCRIPT), "--help"],
            env_overrides={"WORKFLOW_LANG": "zh-TW"},
        )
        pln_zh = _run_bash(
            [str(INVOKE_PLANNER_SCRIPT), "--help"],
            env_overrides={"WORKFLOW_LANG": "zh-TW"},
        )
        # AC-ASSERT: TWS1_S03_4 zh-TW --help exits 0, lists all new flags with zh-TW descriptions
        self.assertEqual(aud_zh.returncode, 0, aud_zh.stderr)
        self.assertEqual(pln_zh.returncode, 0, pln_zh.stderr)
        for flag in ("--review-pack", "--slice", "--prev-audit", "--inline-budget"):
            matching_lines = [ln for ln in aud_zh.stdout.splitlines() if flag in ln]
            self.assertTrue(matching_lines, f"missing {flag} in zh-TW auditor --help")
            self.assertTrue(
                any(cjk_re.search(ln) for ln in matching_lines),
                f"{flag} line missing zh-TW translation: {matching_lines}",
            )
        pln_matching = [ln for ln in pln_zh.stdout.splitlines() if "--inline-budget" in ln]
        self.assertTrue(pln_matching, "missing --inline-budget in zh-TW planner --help")
        self.assertTrue(
            any(cjk_re.search(ln) for ln in pln_matching),
            f"--inline-budget line missing zh-TW translation: {pln_matching}",
        )

    def test_TWS1_S04_1_sop_docs_synced_and_anti_self_review_preserved(self) -> None:
        record_data_source(
            "TWS1_S04_1",
            self._test_id(),
            "fake",
            "reading SKILL.md, references/roles.md, and teamwork-spec.md in repo",
        )
        docs = [
            REPO_ROOT / "teamwork-workflow" / "skill" / "SKILL.md",
            REPO_ROOT / "teamwork-workflow" / "skill" / "references" / "roles.md",
            REPO_ROOT / "teamwork-workflow" / "teamwork-spec.md",
        ]
        for doc in docs:
            text = doc.read_text(encoding="utf-8")
            # AC-ASSERT: TWS1_S04_1 doc contains slice-milestone.sh, pre-audit.sh, and --review-pack
            self.assertIn("slice-milestone.sh", text, f"{doc.name} missing slice-milestone.sh")
            self.assertIn("pre-audit.sh", text, f"{doc.name} missing pre-audit.sh")
            self.assertIn("--review-pack", text, f"{doc.name} missing --review-pack")

            # AC-ASSERT: TWS1_S04_1 doc documents single-milestone --mode final merge rule
            self.assertIn("--mode final", text, f"{doc.name} missing --mode final")
            self.assertRegex(
                text,
                r"(單一?里程碑|1\s*個[^。\n]*里程碑)",
                f"{doc.name} missing single-milestone merge rule",
            )

            # AC-ASSERT: TWS1_S04_1 doc documents <=2 milestone Sentinel inline orchestration
            self.assertIn("Sentinel", text, f"{doc.name} missing Sentinel")
            self.assertRegex(
                text,
                r"(≤|<=)\s*2\s*個?里程碑|里程碑數?\s*(≤|<=)\s*2",
                f"{doc.name} missing <= 2 milestone inline orchestration rule",
            )

            # AC-ASSERT: TWS1_S04_1 doc preserves independent read-only and anti-self-review guardrails
            self.assertRegex(
                text,
                r"(獨立唯讀|嚴格唯讀)",
                f"{doc.name} missing independent readonly guardrail",
            )
            self.assertRegex(
                text,
                r"禁止同對話(自我審查|自審)",
                f"{doc.name} missing anti-self-review rule",
            )

    def test_TWS1_S04_2_project_gates_and_existing_tests_pass(self) -> None:
        record_data_source(
            "TWS1_S04_2",
            self._test_id(),
            "fake",
            "running project gates, bash -n, test-entries.sh, and selftest.sh",
        )
        gate_cmds = [
            (
                "doc-size-gate",
                [str(REPO_ROOT / "workflow-qa" / "doc-size-gate.sh"), "--ci"],
            ),
            (
                "agent-neutrality",
                [str(REPO_ROOT / "workflow-qa" / "check-agent-neutrality.sh"), "--ci"],
            ),
            (
                "test-entries",
                [str(REPO_ROOT / "teamwork-workflow" / "tests" / "test-entries.sh")],
            ),
            (
                "selftest",
                [str(REPO_ROOT / "teamwork-workflow" / "tests" / "selftest.sh")],
            ),
        ]

        for sh_file in sorted(SCRIPTS_DIR.glob("*.sh")):
            res_n = subprocess.run(
                [_bash_bin(), "-n", str(sh_file)],
                cwd=str(REPO_ROOT),
                env=_clean_env(),
                capture_output=True,
                text=True,
                check=False,
            )
            # AC-ASSERT: TWS1_S04_2 bash -n syntax check passes for every teamwork script
            self.assertEqual(res_n.returncode, 0, f"{sh_file.name}: {res_n.stderr}")

        for label, cmd in gate_cmds:
            res = _run_bash(cmd)
            # AC-ASSERT: TWS1_S04_2 existing quality gate or test suite passes with exit 0
            self.assertEqual(
                res.returncode,
                0,
                f"{label} failed (rc={res.returncode}):\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}",
            )


if __name__ == "__main__":
    unittest.main()
