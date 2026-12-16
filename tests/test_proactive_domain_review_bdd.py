#!/usr/bin/env python3
"""BDD regression tests for Proactive Domain Review (M5: datacenter procurement scenario).

Covers AC-4 and mechanisms 1-4 in teamwork-workflow/skill/references/proactive-review.md:
- Mechanism 1: Task classification & trigger matrix (strict vs simple/legacy backward compat)
- Mechanism 2: Phase 1 Sentinel domain blind-spot gate & request.md decision markers
- Mechanism 3: Phase 1 Planner Need-Clarification (exit 6), read throttling, inline-budget 16384
- Mechanism 4: Phase 2 Auditor domain blind-spot check, decided-item respect, [領域提醒] & [阻塞]
"""

import os
import re
import shutil
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Dict, List, Optional

REPO_ROOT = Path(__file__).resolve().parent.parent
SCRIPTS_DIR = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts"
CHECK_ARTIFACTS_SCRIPT = SCRIPTS_DIR / "check-artifacts.sh"
INVOKE_PLANNER_SCRIPT = SCRIPTS_DIR / "invoke-planner.sh"
INVOKE_AUDITOR_SCRIPT = SCRIPTS_DIR / "invoke-auditor.sh"
FIXTURES_DIR = REPO_ROOT / "tests" / "fixtures" / "proactive-domain-review"

DOMAIN_HEADING = "## 領域隱性前提與盲點確認"


def _bash_bin() -> str:
    """Return /bin/bash on POSIX when present, otherwise resolve bash from PATH."""
    if os.name != "nt" and os.path.exists("/bin/bash"):
        return "/bin/bash"
    return shutil.which("bash") or "/bin/bash"


def _clean_env(overrides: Optional[Dict[str, str]] = None) -> Dict[str, str]:
    """Build an isolated subprocess environment free of ambient locale/workflow overrides."""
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
    for key in list(env):
        if key.startswith("WORKFLOW_SKILLS_DIR_"):
            env.pop(key, None)
    if overrides:
        env.update(overrides)
    return env


def _run_bash(
    args: List[str],
    cwd: Optional[Path] = None,
    env_overrides: Optional[Dict[str, str]] = None,
) -> subprocess.CompletedProcess:
    """Run a script via /bin/bash with captured text output."""
    return subprocess.run(
        [_bash_bin(), *args],
        cwd=str(cwd or REPO_ROOT),
        env=_clean_env(env_overrides),
        capture_output=True,
        text=True,
        check=False,
    )


def _run_git(repo: Path, *args: str) -> subprocess.CompletedProcess:
    """Run git against a temporary repository."""
    return subprocess.run(
        ["git", "-C", str(repo), *args],
        env=_clean_env(),
        capture_output=True,
        text=True,
        check=True,
    )


def _init_temp_git_repo(repo_dir: Path) -> None:
    """Initialize a minimal git repository for planner/auditor invocation tests."""
    repo_dir.mkdir(parents=True, exist_ok=True)
    _run_git(repo_dir, "init")
    _run_git(repo_dir, "config", "user.name", "Test User")
    _run_git(repo_dir, "config", "user.email", "test@example.com")
    (repo_dir / "README.md").write_text("# Temp Datacenter Spec Repo\n", encoding="utf-8")
    _run_git(repo_dir, "add", "README.md")
    _run_git(repo_dir, "commit", "-m", "init")


def _write_temp_roles_conf(cfg_path: Path) -> None:
    """Write an isolated roles.conf pointing to stubbed local CLI adapters."""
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


def _create_stub_clis(mock_bin: Path) -> None:
    """Create stub claude/codex CLIs that capture prompts locally without network calls."""
    mock_bin.mkdir(parents=True, exist_ok=True)

    stub_claude = mock_bin / "claude"
    stub_claude.write_text(
        "#!/usr/bin/env bash\n"
        "set -euo pipefail\n"
        'if [ -n "${STUB_PLANNER_PROMPT_OUT:-}" ]; then\n'
        '  cat > "$STUB_PLANNER_PROMPT_OUT"\n'
        "else\n"
        "  cat >/dev/null\n"
        "fi\n"
        'mode="${STUB_PLANNER_MODE:-valid-milestones}"\n'
        'if [ "$mode" = "need-clarification" ]; then\n'
        '  printf "%s\\n" "Need-Clarification: yes" "" "## 缺漏項" '
        '"- 未確認 UPS/NUT 自動關機時間窗。" "" "## 建議問題" '
        '"1. 是否納入 UPS/NUT 斷電自動關機？（納入／列為非目標／略過）"\n'
        "else\n"
        '  printf "%s\\n" "# Milestones: datacenter" "" "## 規劃總覽" "Overview" "" '
        '"## 介面契約與共用規範" "Contracts" "" "## 里程碑清單" "" '
        '"### M1: Spec" "- **目標**：Spec" "- **子任務**：" "  - [ ] Task 1" '
        '"- **自動化驗收指令**：`echo ok`" "" "## 平行工作軌與風險控管" "None"\n'
        "fi\n",
        encoding="utf-8",
    )
    stub_claude.chmod(stub_claude.stat().st_mode | stat.S_IXUSR)

    stub_codex = mock_bin / "codex"
    stub_codex.write_text(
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
        'if [ -n "${STUB_AUDITOR_PROMPT_OUT:-}" ]; then\n'
        '  cat > "$STUB_AUDITOR_PROMPT_OUT"\n'
        "else\n"
        "  cat >/dev/null\n"
        "fi\n"
        'if [ -n "$out_file" ]; then\n'
        '  mkdir -p "$(dirname "$out_file")"\n'
        '  printf "%s\\n" "# Audit Report" "" "1. 審查範圍與依據：M1" "2. 驗收標準逐項核對：src/app.sh:1" '
        '"3. 問題清單" "- [領域提醒] 確認 0.85 負載安全緩衝。" "4. 未驗證項目與原因：無" '
        '"" "審計結論：通過" > "$out_file"\n'
        "fi\n",
        encoding="utf-8",
    )
    stub_codex.chmod(stub_codex.stat().st_mode | stat.S_IXUSR)


def _write_minimal_milestones(path: Path) -> None:
    """Write a minimal valid milestones.md for invoke-auditor.sh invocations."""
    path.write_text(
        "# Milestones: datacenter-procurement\n\n"
        "## 規劃總覽\nDatacenter procurement evaluation.\n\n"
        "## 介面契約與共用規範\nShared contracts.\n\n"
        "## 里程碑清單\n\n"
        "### M1: 採購規格盤點\n"
        "- **目標**：確認機房採購五類規格\n"
        "- **子任務**：\n"
        "  - [ ] 檢核規格文件\n"
        "- **自動化驗收指令**：`echo ok`\n\n"
        "## 平行工作軌與風險控管\nNone\n",
        encoding="utf-8",
    )


def _strip_decision_marker_for_line(content: str, line_keyword: str) -> str:
    """Remove decision markers ([納入]/[非目標]/[略過]/豁免：...) on the matching item line."""
    lines = content.splitlines()
    replaced = False
    new_lines: List[str] = []
    for line in lines:
        if line.startswith("- ") and line_keyword in line:
            cleaned = re.sub(r"\[(納入|非目標|略過)\]\s*", "", line)
            cleaned = re.sub(r"豁免：.*", "", cleaned).rstrip()
            if cleaned == line:
                raise AssertionError(f"Expected marker on line matching {line_keyword!r}: {line}")
            new_lines.append(cleaned)
            replaced = True
        else:
            new_lines.append(line)
    if not replaced:
        raise AssertionError(f"Did not find top-level item containing {line_keyword!r}")
    return "\n".join(new_lines) + "\n"


def _remove_domain_section(content: str) -> str:
    """Remove the domain review section heading and its body until the next ## heading."""
    lines = content.splitlines()
    kept: List[str] = []
    skipping = False
    for line in lines:
        if line == DOMAIN_HEADING:
            skipping = True
            continue
        if skipping and line.startswith("## "):
            skipping = False
        if not skipping:
            kept.append(line)
    return "\n".join(kept) + "\n"


def _empty_domain_section(content: str) -> str:
    """Keep the domain review heading while emptying all lines inside the section."""
    lines = content.splitlines()
    kept: List[str] = []
    skipping = False
    for line in lines:
        if line == DOMAIN_HEADING:
            kept.append(line)
            skipping = True
            continue
        if skipping and line.startswith("## "):
            skipping = False
        if not skipping:
            kept.append(line)
    return "\n".join(kept) + "\n"


class ProactiveDomainReviewBddTests(unittest.TestCase):
    """BDD regression suite for the enterprise datacenter procurement scenario (AC-4)."""

    def test_given_full_datacenter_request_when_checked_then_passes(self) -> None:
        """AC-4 / 機制 1, 2, 5: Baseline request-full.md with 5 marked categories passes."""
        req_full = FIXTURES_DIR / "request-full.md"
        self.assertTrue(req_full.is_file(), f"Missing fixture: {req_full}")

        res = _run_bash([str(CHECK_ARTIFACTS_SCRIPT), "request", str(req_full)])
        self.assertEqual(res.returncode, 0, f"stderr={res.stderr}\nstdout={res.stdout}")

    def test_given_each_datacenter_category_missing_marker_when_checked_then_fails_identifying_item(
        self,
    ) -> None:
        """AC-4 / 機制 2, 5: Removing decision marker from each of 5 categories fails and names it."""
        baseline = (FIXTURES_DIR / "request-full.md").read_text(encoding="utf-8")
        categories = (
            ("power-ups-nut", "UPS/NUT", ("UPS/NUT",)),
            ("network-dual-10gbe", "雙 10GbE", ("雙 10GbE",)),
            ("peripherals-split-nas-ipkvm", "RAID 10", ("RAID 10", "IP-KVM", "拆帳")),
            ("warranty-3y-sla", "3 年企業保固 SLA", ("3 年", "保固", "SLA")),
            ("residual-spof-085-buffer", "0.85 安全緩衝", ("殘餘 SPOF", "0.85")),
        )

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            for slug, keyword, expected_tokens in categories:
                with self.subTest(category=slug):
                    mutated = _strip_decision_marker_for_line(baseline, keyword)
                    req_path = tmp / f"request-missing-{slug}.md"
                    req_path.write_text(mutated, encoding="utf-8")

                    res = _run_bash([str(CHECK_ARTIFACTS_SCRIPT), "request", str(req_path)])
                    self.assertNotEqual(
                        res.returncode,
                        0,
                        f"Expected failure when {slug} lacks decision marker",
                    )
                    self.assertIn("missing decision marker", res.stderr)
                    for token in expected_tokens:
                        self.assertIn(token, res.stderr)

    def test_given_strict_request_variants_missing_valid_section_when_checked_then_fails(
        self,
    ) -> None:
        """AC-4 / 機制 1, 2: Deleted section, empty section, or type=採購 alone all fail."""
        baseline = (FIXTURES_DIR / "request-full.md").read_text(encoding="utf-8")

        procurement_only = _remove_domain_section(baseline)
        procurement_only = procurement_only.replace("任務類型：採購／架構評估", "任務類型：採購")
        procurement_only = procurement_only.replace("任務級別：複雜", "任務級別：TODO")

        cases = (
            ("deleted-section", _remove_domain_section(baseline), "missing required heading"),
            ("empty-section", _empty_domain_section(baseline), "must not be empty"),
            ("procurement-type-only", procurement_only, "missing required heading"),
        )

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            for slug, text, expected_err in cases:
                with self.subTest(case=slug):
                    req_path = tmp / f"request-{slug}.md"
                    req_path.write_text(text, encoding="utf-8")

                    res = _run_bash([str(CHECK_ARTIFACTS_SCRIPT), "request", str(req_path)])
                    self.assertNotEqual(res.returncode, 0, f"Expected failure for {slug}")
                    self.assertIn(expected_err, res.stderr)
                    self.assertIn(DOMAIN_HEADING, res.stderr)

    def test_given_legacy_or_simple_request_when_checked_then_passes(self) -> None:
        """AC-4 / 機制 1: Legacy 4-heading and simple request.md remain backward compatible."""
        for fixture_name in ("request-legacy.md", "request-simple.md"):
            with self.subTest(fixture=fixture_name):
                fixture = FIXTURES_DIR / fixture_name
                self.assertTrue(fixture.is_file(), f"Missing fixture: {fixture}")

                res = _run_bash([str(CHECK_ARTIFACTS_SCRIPT), "request", str(fixture)])
                self.assertEqual(res.returncode, 0, f"{fixture_name} stderr={res.stderr}")

    def test_given_invoke_planner_when_dry_run_and_prompt_generated_then_contains_contracts(
        self,
    ) -> None:
        """AC-4 / 機制 3: invoke-planner --dry-run (16384), prompt contracts, and exit 6."""
        req_full = FIXTURES_DIR / "request-full.md"

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            _init_temp_git_repo(repo)
            mock_bin = tmp / "mock-bin"
            _create_stub_clis(mock_bin)
            cfg = tmp / "roles.conf"
            _write_temp_roles_conf(cfg)

            captured_prompt = tmp / "planner-prompt.txt"
            out_file = tmp / "milestones.md"
            env_overrides = {
                "PATH": f"{mock_bin}{os.pathsep}{os.environ.get('PATH', '')}",
                "GIT_CEILING_DIRECTORIES": str(tmp),
                "STUB_PLANNER_PROMPT_OUT": str(captured_prompt),
            }

            dry = _run_bash(
                [
                    str(INVOKE_PLANNER_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req_full),
                    "--output",
                    str(out_file),
                    "--config",
                    str(cfg),
                    "--dry-run",
                ],
                env_overrides=env_overrides,
            )
            self.assertEqual(dry.returncode, 0, dry.stderr)
            self.assertIn("[DRY-RUN] inline-budget: 16384", dry.stdout)

            real = _run_bash(
                [
                    str(INVOKE_PLANNER_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req_full),
                    "--output",
                    str(out_file),
                    "--config",
                    str(cfg),
                ],
                env_overrides=env_overrides,
            )
            self.assertEqual(real.returncode, 0, f"stderr={real.stderr}\nstdout={real.stdout}")
            self.assertTrue(captured_prompt.is_file(), "Stub planner did not capture prompt")
            prompt_text = captured_prompt.read_text(encoding="utf-8")

            self.assertIn("Need-Clarification: yes", prompt_text)
            self.assertIn("## 缺漏項", prompt_text)
            self.assertIn("## 建議問題", prompt_text)
            self.assertIn("上限 1 輪", prompt_text)
            self.assertIn("超過 300 行", prompt_text)
            self.assertIn("Grep", prompt_text)
            self.assertIn("150 行", prompt_text)

            nc_out = tmp / "planner-nc.md"
            nc_env = dict(env_overrides)
            nc_env["STUB_PLANNER_MODE"] = "need-clarification"
            nc_res = _run_bash(
                [
                    str(INVOKE_PLANNER_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req_full),
                    "--output",
                    str(nc_out),
                    "--config",
                    str(cfg),
                ],
                env_overrides=nc_env,
            )
            self.assertEqual(nc_res.returncode, 6, f"stderr={nc_res.stderr}\nstdout={nc_res.stdout}")
            self.assertIn("Need-Clarification: yes", nc_res.stdout)

    def test_given_invoke_auditor_when_dry_run_and_prompt_generated_then_contains_domain_contracts(
        self,
    ) -> None:
        """AC-4 / 機制 4: invoke-auditor --dry-run (8192) and prompt domain blind-spot contracts."""
        req_full = FIXTURES_DIR / "request-full.md"

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            _init_temp_git_repo(repo)
            mock_bin = tmp / "mock-bin"
            _create_stub_clis(mock_bin)
            cfg = tmp / "roles.conf"
            _write_temp_roles_conf(cfg)

            ms_file = tmp / "milestones.md"
            _write_minimal_milestones(ms_file)
            out_file = tmp / "audit-final.md"
            captured_prompt = tmp / "auditor-prompt.txt"
            env_overrides = {
                "PATH": f"{mock_bin}{os.pathsep}{os.environ.get('PATH', '')}",
                "GIT_CEILING_DIRECTORIES": str(tmp),
                "STUB_AUDITOR_PROMPT_OUT": str(captured_prompt),
            }

            dry = _run_bash(
                [
                    str(INVOKE_AUDITOR_SCRIPT),
                    "--mode",
                    "final",
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req_full),
                    "--milestones",
                    str(ms_file),
                    "--output",
                    str(out_file),
                    "--config",
                    str(cfg),
                    "--dry-run",
                ],
                env_overrides=env_overrides,
            )
            self.assertEqual(dry.returncode, 0, dry.stderr)
            self.assertIn("[DRY-RUN] inline-budget: 8192", dry.stdout)

            real = _run_bash(
                [
                    str(INVOKE_AUDITOR_SCRIPT),
                    "--mode",
                    "final",
                    "--workdir",
                    str(repo),
                    "--request",
                    str(req_full),
                    "--milestones",
                    str(ms_file),
                    "--output",
                    str(out_file),
                    "--config",
                    str(cfg),
                ],
                env_overrides=env_overrides,
            )
            self.assertEqual(real.returncode, 0, f"stderr={real.stderr}\nstdout={real.stdout}")
            self.assertTrue(captured_prompt.is_file(), "Stub auditor did not capture prompt")
            prompt_text = captured_prompt.read_text(encoding="utf-8")

            self.assertIn("領域盲點檢查", prompt_text)
            self.assertIn("[非目標]", prompt_text)
            self.assertIn("[略過]", prompt_text)
            self.assertIn("豁免：", prompt_text)
            self.assertIn("不得列為 [阻塞]", prompt_text)
            self.assertIn("重大三條件", prompt_text)
            self.assertIn("[領域提醒]", prompt_text)

    def test_given_domain_audit_fixtures_when_checked_then_pass_and_unbacked_blocker_fails(
        self,
    ) -> None:
        """AC-4 / 機制 4, 5: Both audit fixtures pass check-artifacts.sh audit; unbacked blocker fails."""
        for fixture_name in ("audit-with-domain-reminder.md", "audit-blocker-undecided.md"):
            with self.subTest(fixture=fixture_name):
                fixture = FIXTURES_DIR / fixture_name
                self.assertTrue(fixture.is_file(), f"Missing fixture: {fixture}")

                res = _run_bash([str(CHECK_ARTIFACTS_SCRIPT), "audit", str(fixture)])
                self.assertEqual(res.returncode, 0, f"{fixture_name} stderr={res.stderr}")

        blocker_text = (FIXTURES_DIR / "audit-blocker-undecided.md").read_text(encoding="utf-8")
        with tempfile.TemporaryDirectory() as tmpdir:
            path = Path(tmpdir) / "invalid.md"
            valid = (FIXTURES_DIR / "audit-with-domain-reminder.md").read_text(encoding="utf-8")
            bold = "\n".join("**" + line + "**" if line.startswith(("1. ", "2. ", "3. ", "4. "))
                             else line for line in valid.splitlines())
            path.write_text(bold.replace("問題清單**", "問題清單與雙層阻塞判定**"), encoding="utf-8")
            self.assertEqual(_run_bash([str(CHECK_ARTIFACTS_SCRIPT), "audit", str(path)]).returncode, 0)
            for report in (valid.replace("3. 問題清單", "3. 問題清單：[阻塞] 無"),
                           valid.replace("3. 問題清單", "3. 問題清單：[阻塞] src/app.sh:42")
                                .replace("審計結論：通過", "審計結論：需修正")):
                with self.subTest(report=report):
                    path.write_text(report, encoding="utf-8")
                    self.assertEqual(_run_bash([str(CHECK_ARTIFACTS_SCRIPT), "audit", str(path)]).returncode, 0)
            for report in ("審計結論：通過\n", "# Audit\n\n審計結論：通過\n",
                           blocker_text.replace("審計結論：需修正", "審計結論：通過"),
                           valid.replace("- [建議]", "1. **[阻塞 B1]** src/app.sh:42"),
                           valid.replace("- [建議]", "| [阻塞] | src/app.sh:42 |"),
                           valid.replace("3. 問題清單", "3. 問題清單：[阻塞] src/app.sh:42"),
                           valid.replace("- [建議]", "- **P1** [阻塞] src/app.sh:42"),
                           valid.replace("- [建議]", "  | [阻塞] | src/app.sh:42 |"),
                           valid.replace("- [建議]", "  - [阻塞 B1] src/app.sh:42"),
                           valid.replace("- [建議]", "+ [阻塞] src/app.sh:42"),
                           valid.replace("2. 驗收標準逐項核對", "缺少核對"),
                           valid.replace("實測：", "說明："),
                           "審計結論：需修正\n" + valid):
                with self.subTest(report=report):
                    path.write_text(report, encoding="utf-8")
                    self.assertEqual(_run_bash([str(CHECK_ARTIFACTS_SCRIPT), "audit", str(path)]).returncode, 1)
        unbacked_lines = [line for line in blocker_text.splitlines() if "證據：" not in line]
        with tempfile.TemporaryDirectory() as tmpdir:
            unbacked_path = Path(tmpdir) / "audit-unbacked-blocker.md"
            unbacked_path.write_text("\n".join(unbacked_lines) + "\n", encoding="utf-8")

            res = _run_bash([str(CHECK_ARTIFACTS_SCRIPT), "audit", str(unbacked_path)])
            self.assertNotEqual(res.returncode, 0, "Expected unbacked [阻塞] item to fail")
            self.assertIn("missing structured evidence", res.stderr)


if __name__ == "__main__":
    unittest.main()
