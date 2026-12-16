#!/usr/bin/env python3
"""BDD acceptance tests for Teamwork Workflow Context Optimization Stage 2 (docs/acceptance/tw-ctx-opt-s2.md)."""

import json
import os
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
SCAFFOLD_SCRIPT = SCRIPTS_DIR / "scaffold-artifact.sh"
DISPATCH_SCRIPT = REPO_ROOT / "lib" / "wf-dispatch.sh"
MEMORY_RAG_DOC = REPO_ROOT / "teamwork-workflow" / "skill" / "references" / "memory-rag.md"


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
    """Build a subprocess environment free of ambient locale, home, RAG/AC, or tier overrides."""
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


def _init_constraints_repo(repo_dir: Path) -> None:
    """Initialize an isolated git repo with multi-module files for path-filtered constraint tests."""
    repo_dir.mkdir(parents=True, exist_ok=True)
    _run_git(repo_dir, "init")
    _run_git(repo_dir, "config", "user.name", "Test User")
    _run_git(repo_dir, "config", "user.email", "test@example.com")

    for rel, content in (
        ("src/auth.sh", "#!/usr/bin/env bash\necho auth\n"),
        ("lib/util.sh", "#!/usr/bin/env bash\necho util\n"),
        ("docs/guide.md", "# Guide\n"),
        ("billing/pay.sh", "#!/usr/bin/env bash\necho pay\n"),
    ):
        target = repo_dir / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(content.encode("utf-8"))

    _run_git(repo_dir, "add", ".")
    _run_git(repo_dir, "commit", "-m", "initial commit")


def _write_constraints_file(path: Path) -> None:
    """Write a constraints.md fixture with global (*), exact, glob, and unrelated path rules."""
    path.write_text(
        "# Constraints Cache: demo\n\n"
        "- [C-GLOBAL] (paths: `*`) 禁止使用 eval [source: rag#g1]\n"
        "- [C-AUTH] (paths: `src/auth.sh`, `src/auth/*`) 必驗權限 [ac:mem/auth.md]\n"
        "- [C-LIB] (paths: `lib/util.sh`) 工具函式不得變更簽名 [source: rag#l1]\n"
        "- [C-DOCS] (paths: `docs/*`) 僅更新文件 [source: rag#d1]\n"
        "- [C-UNRELATED] (paths: `billing/pay.sh`) 帳務規範 [source: rag#b1]\n",
        encoding="utf-8",
    )


def _write_s2_milestones(path: Path) -> None:
    """Write a milestones.md fixture where M1 allows modifying src/auth.sh and docs/guide.md."""
    path.write_text(
        "# Milestones: constraints-demo\n"
        "Plan-Audit-Status: reviewed\n\n"
        "## 規劃總覽\nConstraints filtering demo\n\n"
        "## 介面契約與共用規範\nShared contract\n\n"
        "## 里程碑清單\n\n"
        "### M1: Auth and Docs\n"
        "- **目標**：Update auth and docs\n"
        "- **子任務**：\n"
        "  - [ ] Update src/auth.sh and docs/guide.md\n"
        "- **允許修改檔案**：`src/auth.sh`, `docs/guide.md`\n"
        "- **禁止修改檔案**：`billing/pay.sh`\n"
        "- **自動化驗收指令**：`echo verify-ok`\n\n"
        "## 平行工作軌與風險控管\nNone\n",
        encoding="utf-8",
    )


def _write_s2_request(path: Path) -> None:
    """Write a minimal valid request.md fixture."""
    path.write_text(
        "# Request: demo\n\n"
        "## 目標\nDemo goal\n\n"
        "## 非目標（Out of Scope）\nNone\n\n"
        "## 邊界條件與限制\nBash 3.2\n\n"
        "## 可驗證驗收標準\n- [ ] AC-1: ok\n",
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


def _create_mock_rag_harness(rag_root: Path) -> None:
    """Create minimal readable files required by wf_rag_harness_ok."""
    rag_lib = rag_root / "setup" / "rag-lib"
    (rag_lib / "teamwork").mkdir(parents=True, exist_ok=True)
    (rag_lib / "rag_mcp.py").write_text("# mock rag mcp\n", encoding="utf-8")
    (rag_lib / "teamwork" / "tw_adapter.py").write_text(
        "# mock tw adapter\n", encoding="utf-8"
    )


def _create_mock_ac_runtime(base_dir: Path) -> Dict[str, str]:
    """Create mock agent-context root and executable python binary for AC activation."""
    ac_root = base_dir / "ac-root"
    (ac_root / "src" / "agent_context").mkdir(parents=True, exist_ok=True)
    ac_python = base_dir / "mock-python3"
    ac_python.write_bytes("#!/usr/bin/env bash\nexit 0\n".encode("utf-8"))
    ac_python.chmod(ac_python.stat().st_mode | stat.S_IXUSR)
    return {
        "WORKFLOW_AC_ROOT": str(ac_root),
        "WORKFLOW_AC_PYTHON": str(ac_python),
    }


def _extract_dry_run_command(stdout: str) -> str:
    """Return the '[DRY-RUN] command: ...' line from wf-dispatch / invoke-auditor dry-run output."""
    for line in stdout.splitlines():
        if line.startswith("[DRY-RUN] command:"):
            return line
    return ""


class TwCtxOptS2BddTests(unittest.TestCase):
    """BDD acceptance test suite for Teamwork Workflow Context Optimization Stage 2."""

    def _test_id(self) -> str:
        return f"test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::{self._testMethodName}"

    def test_TWS2_S01_1_slice_milestone_constraints_filter(self) -> None:
        record_data_source(
            "TWS2_S01_1",
            self._test_id(),
            "fake",
            "temp constraints.md (*, src/auth.sh, lib/util.sh, docs/*, billing/pay.sh) sliced for M1",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            constraints = tmp / "constraints.md"
            milestones = tmp / "milestones.md"
            out = tmp / "slice-m1.md"

            _write_constraints_file(constraints)
            _write_s2_milestones(milestones)

            res = _run_bash(
                [
                    str(SLICE_SCRIPT),
                    "--milestones",
                    str(milestones),
                    "--milestone",
                    "M1",
                    "--constraints",
                    str(constraints),
                    "--output",
                    str(out),
                ]
            )
            # AC-ASSERT: TWS2_S01_1 slice-milestone.sh --constraints exits 0
            self.assertEqual(res.returncode, 0, f"stderr: {res.stderr}")
            content = out.read_text(encoding="utf-8")
            # AC-ASSERT: TWS2_S01_1 slice contains matched constraints heading
            self.assertIn("## 命中約束摘要", content)
            # AC-ASSERT: TWS2_S01_1 slice includes global (*), src/auth.sh, and docs/* constraints
            self.assertIn("C-GLOBAL", content)
            self.assertIn("C-AUTH", content)
            self.assertIn("C-DOCS", content)
            # AC-ASSERT: TWS2_S01_1 slice excludes unrelated path constraints
            self.assertNotIn("C-UNRELATED", content)
            self.assertNotIn("C-LIB", content)
            non_empty_lines = [ln for ln in content.splitlines() if ln.strip()]
            # AC-ASSERT: TWS2_S01_1 slice ends with <<<切片結束>>>
            self.assertEqual(non_empty_lines[-1], "<<<切片結束>>>")

        with self.subTest("glob_prefix_intersection"):
            with tempfile.TemporaryDirectory() as tmpdir_intersect:
                tmp2 = Path(tmpdir_intersect)
                constraints2 = tmp2 / "constraints.md"
                milestones2 = tmp2 / "milestones.md"
                out2 = tmp2 / "slice-m1.md"

                constraints2.write_text(
                    "# Constraints Cache: intersect\n\n"
                    "- [C-INTERSECT] (paths: `src/*.sh`) auth shell rules [source: rag#i1]\n"
                    "- [C-DISJOINT-EXT] (paths: `scripts/*.sh`) scripts shell rules [source: rag#i2]\n"
                    "- [C-DISJOINT-DIR] (paths: `src/other/*`) other dir rules [source: rag#i3]\n",
                    encoding="utf-8",
                )
                milestones2.write_text(
                    "# Milestones: intersect-demo\n"
                    "Plan-Audit-Status: reviewed\n\n"
                    "## 規劃總覽\nGlob and prefix intersection demo\n\n"
                    "## 介面契約與共用規範\nShared contract\n\n"
                    "## 里程碑清單\n\n"
                    "### M1: Auth Dir and Python Scripts\n"
                    "- **目標**：Update src/auth/ and scripts/*.py\n"
                    "- **子任務**：\n"
                    "  - [ ] Update src/auth/ and scripts/*.py\n"
                    "- **允許修改檔案**：`src/auth/`, `scripts/*.py`\n"
                    "- **禁止修改檔案**：`src/other/*`\n"
                    "- **自動化驗收指令**：`echo verify-ok`\n\n"
                    "## 平行工作軌與風險控管\nNone\n",
                    encoding="utf-8",
                )

                res2 = _run_bash(
                    [
                        str(SLICE_SCRIPT),
                        "--milestones",
                        str(milestones2),
                        "--milestone",
                        "M1",
                        "--constraints",
                        str(constraints2),
                        "--output",
                        str(out2),
                    ]
                )
                # AC-ASSERT: TWS2_S01_1 intersection subtest slice-milestone.sh exits 0
                self.assertEqual(res2.returncode, 0, f"stderr: {res2.stderr}")
                content2 = out2.read_text(encoding="utf-8")
                # AC-ASSERT: TWS2_S01_1 slice includes intersecting prefix/glob constraint C-INTERSECT
                self.assertIn("C-INTERSECT", content2)
                # AC-ASSERT: TWS2_S01_1 slice excludes disjoint extension and directory constraints
                self.assertNotIn("C-DISJOINT-EXT", content2)
                self.assertNotIn("C-DISJOINT-DIR", content2)

        with self.subTest("charclass_glob_intersection"):
            with tempfile.TemporaryDirectory() as tmpdir_cc:
                tmp3 = Path(tmpdir_cc)
                constraints3 = tmp3 / "constraints.md"
                milestones3 = tmp3 / "milestones.md"
                out3 = tmp3 / "slice-m1.md"

                constraints3.write_text(
                    "# Constraints Cache: charclass\n\n"
                    "- [C-CHARCLASS-PREFIX] (paths: `src/[a]uth/*.sh`) auth charclass prefix rules [source: rag#c1]\n"
                    "- [C-CHARCLASS-OVERLAP] (paths: `src/[bc]*.sh`) overlapping charclass rules [source: rag#c2]\n"
                    "- [C-CHARCLASS-DISJOINT] (paths: `src/[cd]*.sh`) disjoint charclass rules [source: rag#c3]\n",
                    encoding="utf-8",
                )
                milestones3.write_text(
                    "# Milestones: charclass-demo\n"
                    "Plan-Audit-Status: reviewed\n\n"
                    "## 規劃總覽\nCharacter class glob intersection demo\n\n"
                    "## 介面契約與共用規範\nShared contract\n\n"
                    "## 里程碑清單\n\n"
                    "### M1: Auth Dir and Charclass Shell\n"
                    "- **目標**：Update src/auth/ and src/[ab]*.sh\n"
                    "- **子任務**：\n"
                    "  - [ ] Update src/auth/ and src/[ab]*.sh\n"
                    "- **允許修改檔案**：`src/auth/`, `src/[ab]*.sh`\n"
                    "- **禁止修改檔案**：`src/[cd]*.sh`\n"
                    "- **自動化驗收指令**：`echo verify-ok`\n\n"
                    "## 平行工作軌與風險控管\nNone\n",
                    encoding="utf-8",
                )

                res3 = _run_bash(
                    [
                        str(SLICE_SCRIPT),
                        "--milestones",
                        str(milestones3),
                        "--milestone",
                        "M1",
                        "--constraints",
                        str(constraints3),
                        "--output",
                        str(out3),
                    ]
                )
                # AC-ASSERT: TWS2_S01_1 charclass subtest slice-milestone.sh exits 0
                self.assertEqual(res3.returncode, 0, f"stderr: {res3.stderr}")
                content3 = out3.read_text(encoding="utf-8")
                # AC-ASSERT: TWS2_S01_1 slice includes charclass prefix and overlapping constraints
                self.assertIn("C-CHARCLASS-PREFIX", content3)
                self.assertIn("C-CHARCLASS-OVERLAP", content3)
                # AC-ASSERT: TWS2_S01_1 slice excludes disjoint charclass constraint
                self.assertNotIn("C-CHARCLASS-DISJOINT", content3)

        with self.subTest("posix_charclass_glob_intersection"):
            with tempfile.TemporaryDirectory() as tmpdir_posix:
                tmp4 = Path(tmpdir_posix)
                constraints4 = tmp4 / "constraints.md"
                milestones4 = tmp4 / "milestones.md"
                out4 = tmp4 / "slice-m1.md"

                constraints4.write_text(
                    "# Constraints Cache: posix-charclass\n\n"
                    "- [C-POSIX-ALPHA-PREFIX] (paths: `src/[[:alpha:]]uth/*.sh`) auth posix alpha prefix rules [source: rag#p1]\n"
                    "- [C-POSIX-DIGIT-RANGE] (paths: `num/[[:digit:]]*.sh`) num posix digit range rules [source: rag#p2]\n"
                    "- [C-POSIX-DISJOINT] (paths: `num/[[:alpha:]]*.sh`) disjoint posix alpha rules [source: rag#p3]\n",
                    encoding="utf-8",
                )
                milestones4.write_text(
                    "# Milestones: posix-charclass-demo\n"
                    "Plan-Audit-Status: reviewed\n\n"
                    "## 規劃總覽\nPOSIX character class glob intersection demo\n\n"
                    "## 介面契約與共用規範\nShared contract\n\n"
                    "## 里程碑清單\n\n"
                    "### M1: Auth Dir and Numeric Shell\n"
                    "- **目標**：Update src/auth/ and num/[0-9]*.sh\n"
                    "- **子任務**：\n"
                    "  - [ ] Update src/auth/ and num/[0-9]*.sh\n"
                    "- **允許修改檔案**：`src/auth/`, `num/[0-9]*.sh`\n"
                    "- **禁止修改檔案**：`num/[[:alpha:]]*.sh`\n"
                    "- **自動化驗收指令**：`echo verify-ok`\n\n"
                    "## 平行工作軌與風險控管\nNone\n",
                    encoding="utf-8",
                )

                res4 = _run_bash(
                    [
                        str(SLICE_SCRIPT),
                        "--milestones",
                        str(milestones4),
                        "--milestone",
                        "M1",
                        "--constraints",
                        str(constraints4),
                        "--output",
                        str(out4),
                    ]
                )
                # AC-ASSERT: TWS2_S01_1 posix charclass subtest slice-milestone.sh exits 0
                self.assertEqual(res4.returncode, 0, f"stderr: {res4.stderr}")
                content4 = out4.read_text(encoding="utf-8")
                # AC-ASSERT: TWS2_S01_1 slice includes matching POSIX charclass constraints
                self.assertIn("C-POSIX-ALPHA-PREFIX", content4)
                self.assertIn("C-POSIX-DIGIT-RANGE", content4)
                # AC-ASSERT: TWS2_S01_1 slice excludes disjoint POSIX charclass constraint
                self.assertNotIn("C-POSIX-DISJOINT", content4)

        with self.subTest("escaped_star_glob_intersection"):
            with tempfile.TemporaryDirectory() as tmpdir_escaped:
                tmp5 = Path(tmpdir_escaped)
                constraints5 = tmp5 / "constraints.md"
                milestones5 = tmp5 / "milestones.md"
                out5 = tmp5 / "slice-m1.md"

                constraints5.write_text(
                    "# Constraints Cache: escaped-star\n\n"
                    "- [C-ESCAPED-STAR-INTERSECT] (paths: `src/[*]x.sh`) escaped star intersect rules [source: rag#e1]\n"
                    "- [C-ESCAPED-STAR-DISJOINT] (paths: `src/a*.sh`) disjoint literal prefix rules [source: rag#e2]\n",
                    encoding="utf-8",
                )
                milestones5.write_text(
                    "# Milestones: escaped-star-demo\n"
                    "Plan-Audit-Status: reviewed\n\n"
                    "## 規劃總覽\nEscaped star glob intersection demo\n\n"
                    "## 介面契約與共用規範\nShared contract\n\n"
                    "## 里程碑清單\n\n"
                    "### M1: Escaped Star Shell\n"
                    "- **目標**：Update src/\\**.sh\n"
                    "- **子任務**：\n"
                    "  - [ ] Update src/\\**.sh\n"
                    "- **允許修改檔案**：`src/\\**.sh`\n"
                    "- **禁止修改檔案**：`src/a*.sh`\n"
                    "- **自動化驗收指令**：`echo verify-ok`\n\n"
                    "## 平行工作軌與風險控管\nNone\n",
                    encoding="utf-8",
                )

                res5 = _run_bash(
                    [
                        str(SLICE_SCRIPT),
                        "--milestones",
                        str(milestones5),
                        "--milestone",
                        "M1",
                        "--constraints",
                        str(constraints5),
                        "--output",
                        str(out5),
                    ]
                )
                # AC-ASSERT: TWS2_S01_1 escaped star subtest slice-milestone.sh exits 0
                self.assertEqual(res5.returncode, 0, f"stderr: {res5.stderr}")
                content5 = out5.read_text(encoding="utf-8")
                # AC-ASSERT: TWS2_S01_1 slice includes escaped star intersecting constraint C-ESCAPED-STAR-INTERSECT
                self.assertIn("C-ESCAPED-STAR-INTERSECT", content5)
                # AC-ASSERT: TWS2_S01_1 slice excludes disjoint literal prefix constraint C-ESCAPED-STAR-DISJOINT
                self.assertNotIn("C-ESCAPED-STAR-DISJOINT", content5)

    def test_TWS2_S01_2_pre_audit_constraints_filter_and_review_pack(self) -> None:
        record_data_source(
            "TWS2_S01_2",
            self._test_id(),
            "fake",
            "isolated git repo with modified src/auth.sh and constraints.md passed to pre-audit.sh",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            constraints = tmp / "constraints.md"
            milestones = tmp / "milestones.md"
            review_pack = tmp / "review-pack.md"

            _init_constraints_repo(repo)
            _write_constraints_file(constraints)
            _write_s2_milestones(milestones)

            # Modify only src/auth.sh inside M1 allowed scope
            (repo / "src" / "auth.sh").write_bytes(
                "#!/usr/bin/env bash\necho auth-updated\n".encode("utf-8")
            )

            res = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(milestones),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--constraints",
                    str(constraints),
                    "--output",
                    str(review_pack),
                    "--verify-cmd", "echo verify-ok",
                ]
            )
            # AC-ASSERT: TWS2_S01_2 pre-audit.sh --constraints exits 0
            self.assertEqual(
                res.returncode,
                0,
                f"stdout={res.stdout}\nstderr={res.stderr}",
            )

            chk = _run_bash(
                [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(review_pack)]
            )
            # AC-ASSERT: TWS2_S01_2 generated review-pack passes check-artifacts.sh review-pack
            self.assertEqual(chk.returncode, 0, f"check-artifacts stderr: {chk.stderr}")

            pack_text = review_pack.read_text(encoding="utf-8")
            # AC-ASSERT: TWS2_S01_2 review-pack contains matched constraints list heading
            self.assertIn("## 命中約束清單", pack_text)
            # AC-ASSERT: TWS2_S01_2 review-pack retains global and touched-file constraints with provenance tags
            self.assertIn("C-GLOBAL", pack_text)
            self.assertIn("C-AUTH", pack_text)
            self.assertIn("[source: rag#g1]", pack_text)
            self.assertIn("[ac:mem/auth.md]", pack_text)
            # AC-ASSERT: TWS2_S01_2 review-pack excludes untouched module constraints
            self.assertNotIn("C-DOCS", pack_text)
            self.assertNotIn("C-UNRELATED", pack_text)

    def test_TWS2_S01_3_missing_constraints_fails_safely(self) -> None:
        record_data_source(
            "TWS2_S01_3",
            self._test_id(),
            "fake",
            "nonexistent --constraints path passed to slice-milestone.sh and pre-audit.sh",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            milestones = tmp / "milestones.md"
            slice_out = tmp / "slice-out.md"
            rp_out = tmp / "review-pack-out.md"
            missing_c = "/nonexistent/c.md"

            _init_constraints_repo(repo)
            _write_s2_milestones(milestones)

            res_slice = _run_bash(
                [
                    str(SLICE_SCRIPT),
                    "--milestones",
                    str(milestones),
                    "--milestone",
                    "M1",
                    "--constraints",
                    missing_c,
                    "--output",
                    str(slice_out),
                ]
            )
            # AC-ASSERT: TWS2_S01_3 slice-milestone.sh exits 1 for missing --constraints
            self.assertEqual(res_slice.returncode, 1)
            # AC-ASSERT: TWS2_S01_3 slice-milestone.sh recognizes --constraints (does not report Unknown option)
            self.assertNotIn("Unknown option", res_slice.stderr)
            # AC-ASSERT: TWS2_S01_3 slice-milestone.sh prints constraints not found error
            self.assertIn("constraints", res_slice.stderr.lower())
            self.assertIn("not found", res_slice.stderr.lower())
            # AC-ASSERT: TWS2_S01_3 slice-milestone.sh leaves no output file on error
            self.assertFalse(slice_out.exists())

            res_pre = _run_bash(
                [
                    str(PRE_AUDIT_SCRIPT),
                    "--workdir",
                    str(repo),
                    "--milestones",
                    str(milestones),
                    "--milestone",
                    "M1",
                    "--round",
                    "1",
                    "--constraints",
                    missing_c,
                    "--output",
                    str(rp_out),
                ]
            )
            # AC-ASSERT: TWS2_S01_3 pre-audit.sh exits 1 for missing --constraints
            self.assertEqual(res_pre.returncode, 1)
            # AC-ASSERT: TWS2_S01_3 pre-audit.sh recognizes --constraints (does not report Unknown option)
            self.assertNotIn("Unknown option", res_pre.stderr)
            # AC-ASSERT: TWS2_S01_3 pre-audit.sh prints constraints not found error
            self.assertIn("constraints", res_pre.stderr.lower())
            self.assertIn("not found", res_pre.stderr.lower())
            # AC-ASSERT: TWS2_S01_3 pre-audit.sh leaves no review-pack output on error
            self.assertFalse(rp_out.exists())

    def test_TWS2_S02_1_mcp_isolation_toggles_with_rag_ac_and_env(self) -> None:
        record_data_source(
            "TWS2_S02_1",
            self._test_id(),
            "fake",
            "wf-dispatch.sh --dry-run with isolated roles.conf, mock RAG harness, mock AC runtime, and WORKFLOW_DISABLE_MCP_ISOLATION",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            prompt = tmp / "prompt.md"
            roles_conf = tmp / "roles.conf"
            out = tmp / "out.md"

            _init_constraints_repo(repo)
            prompt.write_text("# Prompt\nAudit readonly\n", encoding="utf-8")
            _write_mock_roles_conf(roles_conf)

            # (a) Without RAG or AC: MCP isolation flags must be present
            res_claude_iso = _run_bash(
                [
                    str(DISPATCH_SCRIPT),
                    "--role",
                    "auditor",
                    "--agent",
                    "claude",
                    "--config",
                    str(roles_conf),
                    "--workdir",
                    str(repo),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(out),
                    "--dry-run",
                ]
            )
            # AC-ASSERT: TWS2_S02_1 claude dry-run without RAG/AC exits 0
            self.assertEqual(res_claude_iso.returncode, 0, res_claude_iso.stderr)
            cmd_claude_iso = _extract_dry_run_command(res_claude_iso.stdout)
            # AC-ASSERT: TWS2_S02_1 claude without RAG/AC adds --strict-mcp-config
            self.assertIn("--strict-mcp-config", cmd_claude_iso)

            res_codex_iso = _run_bash(
                [
                    str(DISPATCH_SCRIPT),
                    "--role",
                    "auditor",
                    "--agent",
                    "codex",
                    "--config",
                    str(roles_conf),
                    "--workdir",
                    str(repo),
                    "--prompt-file",
                    str(prompt),
                    "--output",
                    str(out),
                    "--dry-run",
                ]
            )
            # AC-ASSERT: TWS2_S02_1 codex dry-run without RAG/AC exits 0
            self.assertEqual(res_codex_iso.returncode, 0, res_codex_iso.stderr)
            cmd_codex_iso = _extract_dry_run_command(res_codex_iso.stdout)
            # AC-ASSERT: TWS2_S02_1 codex without RAG/AC adds --ephemeral and --ignore-user-config
            self.assertIn("--ephemeral", cmd_codex_iso)
            self.assertIn("--ignore-user-config", cmd_codex_iso)

            # (b) With mock RAG harness, mock AC runtime, or WORKFLOW_DISABLE_MCP_ISOLATION=1
            rag_root = tmp / "rag-harness"
            _create_mock_rag_harness(rag_root)
            ac_env = _create_mock_ac_runtime(tmp)

            scenarios = [
                ("rag", ["--rag-harness-root", str(rag_root)], None),
                ("ac", [], ac_env),
                ("disable_env", [], {"WORKFLOW_DISABLE_MCP_ISOLATION": "1"}),
            ]
            for label, extra_args, env_ovr in scenarios:
                r_claude = _run_bash(
                    [
                        str(DISPATCH_SCRIPT),
                        "--role",
                        "auditor",
                        "--agent",
                        "claude",
                        "--config",
                        str(roles_conf),
                        "--workdir",
                        str(repo),
                        "--prompt-file",
                        str(prompt),
                        "--output",
                        str(out),
                        *extra_args,
                        "--dry-run",
                    ],
                    env_overrides=env_ovr,
                )
                # AC-ASSERT: TWS2_S02_1 claude dry-run with active context/disable flag exits 0
                self.assertEqual(r_claude.returncode, 0, f"{label}: {r_claude.stderr}")
                cmd_c = _extract_dry_run_command(r_claude.stdout)
                # AC-ASSERT: TWS2_S02_1 claude omits --strict-mcp-config when RAG/AC active or isolation disabled
                self.assertNotIn("--strict-mcp-config", cmd_c, f"{label}: {cmd_c}")

                r_codex = _run_bash(
                    [
                        str(DISPATCH_SCRIPT),
                        "--role",
                        "auditor",
                        "--agent",
                        "codex",
                        "--config",
                        str(roles_conf),
                        "--workdir",
                        str(repo),
                        "--prompt-file",
                        str(prompt),
                        "--output",
                        str(out),
                        *extra_args,
                        "--dry-run",
                    ],
                    env_overrides=env_ovr,
                )
                # AC-ASSERT: TWS2_S02_1 codex dry-run with active context/disable flag exits 0
                self.assertEqual(r_codex.returncode, 0, f"{label}: {r_codex.stderr}")
                cmd_x = _extract_dry_run_command(r_codex.stdout)
                # AC-ASSERT: TWS2_S02_1 codex omits --ignore-user-config when RAG/AC active or isolation disabled while preserving --ephemeral
                self.assertNotIn("--ignore-user-config", cmd_x, f"{label}: {cmd_x}")
                self.assertIn("--ephemeral", cmd_x, f"{label}: {cmd_x}")

    def test_TWS2_S02_2_codex_tier_env_mapping_and_guardrail(self) -> None:
        record_data_source(
            "TWS2_S02_2",
            self._test_id(),
            "fake",
            "wf-dispatch.sh --role auditor --agent codex --dry-run with WORKFLOW_CODEX_TIER_* env vars",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            prompt = tmp / "prompt.md"
            out = tmp / "out.md"

            _init_constraints_repo(repo)
            prompt.write_text("# Prompt\nCheck codex tier\n", encoding="utf-8")

            base_cmd = [
                str(DISPATCH_SCRIPT),
                "--role",
                "auditor",
                "--agent",
                "codex",
                "--workdir",
                str(repo),
                "--prompt-file",
                str(prompt),
                "--output",
                str(out),
                "--dry-run",
            ]

            # (a) Unset env + --tier high -> exit 0, no -m flag
            res_unset = _run_bash([*base_cmd, "--tier", "high"])
            # AC-ASSERT: TWS2_S02_2 codex with unset tier env exits 0
            self.assertEqual(res_unset.returncode, 0, res_unset.stderr)
            cmd_unset = _extract_dry_run_command(res_unset.stdout)
            # AC-ASSERT: TWS2_S02_2 codex omits -m when WORKFLOW_CODEX_TIER_HIGH is unset
            self.assertNotIn(" -m ", cmd_unset)

            # (b) WORKFLOW_CODEX_TIER_FAST=codex-mini + --tier fast -> exit 0, -m codex-mini
            res_fast = _run_bash(
                [*base_cmd, "--tier", "fast"],
                env_overrides={"WORKFLOW_CODEX_TIER_FAST": "codex-mini"},
            )
            # AC-ASSERT: TWS2_S02_2 codex with WORKFLOW_CODEX_TIER_FAST=codex-mini exits 0
            self.assertEqual(res_fast.returncode, 0, res_fast.stderr)
            cmd_fast = _extract_dry_run_command(res_fast.stdout)
            # AC-ASSERT: TWS2_S02_2 codex maps --tier fast to -m codex-mini
            self.assertIn("-m codex-mini", cmd_fast)

            # (c) WORKFLOW_CODEX_TIER_HIGH=-evil + --tier high -> guardrail exit 4
            res_evil = _run_bash(
                [*base_cmd, "--tier", "high"],
                env_overrides={"WORKFLOW_CODEX_TIER_HIGH": "-evil"},
            )
            # AC-ASSERT: TWS2_S02_2 codex rejects leading-dash model value via exit 4 guardrail
            self.assertEqual(res_evil.returncode, 4, f"stderr: {res_evil.stderr}")

    def test_TWS2_S02_3_confirm_round_3c_defaults_fast_with_overrides(self) -> None:
        record_data_source(
            "TWS2_S02_3",
            self._test_id(),
            "fake",
            "invoke-auditor.sh --confirm-round --dry-run with default, --tier high, and --model custom-m",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            repo = tmp / "repo"
            req = tmp / "request.md"
            ms = tmp / "milestones.md"
            out = tmp / "audit.md"

            _init_constraints_repo(repo)
            _write_s2_request(req)
            _write_s2_milestones(ms)

            base_args = [
                str(INVOKE_AUDITOR_SCRIPT),
                "--mode",
                "milestone",
                "--milestone",
                "M1",
                "--round",
                "3",
                "--confirm-round",
                "--confirm-scope",
                "HEAD~1..HEAD",
                "--workdir",
                str(repo),
                "--request",
                str(req),
                "--milestones",
                str(ms),
                "--output",
                str(out),
                "--agent",
                "claude",
                "--dry-run",
            ]

            # (a) No --tier/--model -> defaults to fast (claude -> --model sonnet)
            res_default = _run_bash(base_args)
            # AC-ASSERT: TWS2_S02_3 confirm-round dry-run without explicit tier/model exits 0
            self.assertEqual(res_default.returncode, 0, res_default.stderr)
            # AC-ASSERT: TWS2_S02_3 confirm-round defaults to fast tier (--model sonnet)
            self.assertIn("--model sonnet", res_default.stdout)

            # (b) Explicit --tier high -> --model opus
            res_high = _run_bash([*base_args, "--tier", "high"])
            # AC-ASSERT: TWS2_S02_3 explicit --tier high overrides 3C default to --model opus
            self.assertEqual(res_high.returncode, 0, res_high.stderr)
            self.assertIn("--model opus", res_high.stdout)

            # (c) Explicit --model custom-m -> --model custom-m
            res_custom = _run_bash([*base_args, "--model", "custom-m"])
            # AC-ASSERT: TWS2_S02_3 explicit --model custom-m overrides 3C default
            self.assertEqual(res_custom.returncode, 0, res_custom.stderr)
            self.assertIn("--model custom-m", res_custom.stdout)

    def test_TWS2_S03_1_scaffold_artifact_four_kinds_and_static_checks(self) -> None:
        record_data_source(
            "TWS2_S03_1",
            self._test_id(),
            "fake",
            "scaffold-artifact.sh generating handover, review-pack, skip, and constraints skeletons",
        )
        # AC-ASSERT: TWS2_S03_1 scaffold-artifact.sh exists and is executable
        self.assertTrue(SCAFFOLD_SCRIPT.is_file(), f"missing script: {SCAFFOLD_SCRIPT}")
        self.assertTrue(
            os.access(SCAFFOLD_SCRIPT, os.X_OK),
            f"script not executable: {SCAFFOLD_SCRIPT}",
        )

        script_src = SCAFFOLD_SCRIPT.read_text(encoding="utf-8")
        # AC-ASSERT: TWS2_S03_1 scaffold-artifact.sh contains no heredoc/herestring (<<)
        self.assertNotIn("<<", script_src)

        syntax_res = _run_bash(["-n", str(SCAFFOLD_SCRIPT)])
        # AC-ASSERT: TWS2_S03_1 scaffold-artifact.sh passes /bin/bash -n syntax check
        self.assertEqual(syntax_res.returncode, 0, syntax_res.stderr)

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            handover_out = tmp / "handover.md"
            rp_out = tmp / "review-pack.md"
            skip_out = tmp / "skip.md"
            constraints_out = tmp / "constraints.md"

            res_ho = _run_bash(
                [
                    str(SCAFFOLD_SCRIPT),
                    "--type",
                    "handover",
                    "--gen",
                    "2",
                    "--output",
                    str(handover_out),
                ]
            )
            # AC-ASSERT: TWS2_S03_1 handover scaffold exits 0 and passes check-artifacts.sh handover
            self.assertEqual(res_ho.returncode, 0, res_ho.stderr)
            chk_ho = _run_bash(
                [str(CHECK_ARTIFACTS_SCRIPT), "handover", str(handover_out)]
            )
            self.assertEqual(chk_ho.returncode, 0, chk_ho.stderr)

            res_rp = _run_bash(
                [
                    str(SCAFFOLD_SCRIPT),
                    "--type",
                    "review-pack",
                    "--milestone",
                    "M1",
                    "--output",
                    str(rp_out),
                ]
            )
            # AC-ASSERT: TWS2_S03_1 review-pack scaffold exits 0 and passes check-artifacts.sh review-pack
            self.assertEqual(res_rp.returncode, 0, res_rp.stderr)
            chk_rp = _run_bash(
                [str(CHECK_ARTIFACTS_SCRIPT), "review-pack", str(rp_out)]
            )
            self.assertEqual(chk_rp.returncode, 0, chk_rp.stderr)

            res_skip = _run_bash(
                [
                    str(SCAFFOLD_SCRIPT),
                    "--type",
                    "skip",
                    "--milestone",
                    "M2",
                    "--output",
                    str(skip_out),
                ]
            )
            # AC-ASSERT: TWS2_S03_1 skip scaffold exits 0 and contains required skip headings
            self.assertEqual(res_skip.returncode, 0, res_skip.stderr)
            skip_text = skip_out.read_text(encoding="utf-8")
            self.assertIn("## 跳過理由", skip_text)
            self.assertIn("## 變更檔案清單", skip_text)
            self.assertIn("## 自核證據", skip_text)

            res_c = _run_bash(
                [
                    str(SCAFFOLD_SCRIPT),
                    "--type",
                    "constraints",
                    "--topic",
                    "demo",
                    "--output",
                    str(constraints_out),
                ]
            )
            # AC-ASSERT: TWS2_S03_1 constraints scaffold exits 0 and includes Constraints Cache header and (paths: example
            self.assertEqual(res_c.returncode, 0, res_c.stderr)
            c_text = constraints_out.read_text(encoding="utf-8")
            self.assertIn("# Constraints Cache", c_text)
            self.assertIn("(paths:", c_text)

    def test_TWS2_S03_2_scaffold_artifact_overwrite_protection_and_errors(self) -> None:
        record_data_source(
            "TWS2_S03_2",
            self._test_id(),
            "fake",
            "scaffold-artifact.sh overwrite refusal, --force override, unknown type, and missing args",
        )
        # AC-ASSERT: TWS2_S03_2 scaffold-artifact.sh exists
        self.assertTrue(SCAFFOLD_SCRIPT.is_file(), f"missing script: {SCAFFOLD_SCRIPT}")

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            target = tmp / "existing-handover.md"
            original_bytes = b"ORIGINAL_CONTENT\n"
            target.write_bytes(original_bytes)

            # Without --force: must fail with exit 1, non-empty stderr, and leave original bytes untouched
            res_no_force = _run_bash(
                [
                    str(SCAFFOLD_SCRIPT),
                    "--type",
                    "handover",
                    "--gen",
                    "2",
                    "--output",
                    str(target),
                ]
            )
            # AC-ASSERT: TWS2_S03_2 refuses overwriting existing file without --force
            self.assertEqual(res_no_force.returncode, 1)
            self.assertTrue(res_no_force.stderr.strip(), "expected non-empty stderr")
            self.assertEqual(target.read_bytes(), original_bytes)

            # With --force: must overwrite into valid handover artifact
            res_force = _run_bash(
                [
                    str(SCAFFOLD_SCRIPT),
                    "--type",
                    "handover",
                    "--gen",
                    "2",
                    "--output",
                    str(target),
                    "--force",
                ]
            )
            # AC-ASSERT: TWS2_S03_2 overwrites existing file when --force is passed
            self.assertEqual(res_force.returncode, 0, res_force.stderr)
            self.assertNotEqual(target.read_bytes(), original_bytes)
            chk = _run_bash(
                [str(CHECK_ARTIFACTS_SCRIPT), "handover", str(target)]
            )
            self.assertEqual(chk.returncode, 0, chk.stderr)

            # Unknown artifact type -> exit 1 + non-empty stderr
            res_unknown = _run_bash(
                [
                    str(SCAFFOLD_SCRIPT),
                    "--type",
                    "unknown",
                    "--output",
                    str(tmp / "unknown.md"),
                ]
            )
            # AC-ASSERT: TWS2_S03_2 rejects unknown artifact type with exit 1
            self.assertEqual(res_unknown.returncode, 1)
            self.assertTrue(res_unknown.stderr.strip(), "expected non-empty stderr")

            # Missing required arguments -> exit 1 + non-empty stderr
            res_missing = _run_bash([str(SCAFFOLD_SCRIPT)])
            # AC-ASSERT: TWS2_S03_2 rejects missing arguments with exit 1
            self.assertEqual(res_missing.returncode, 1)
            self.assertTrue(res_missing.stderr.strip(), "expected non-empty stderr")

    def test_TWS2_S04_1_memory_rag_doc_links_and_neutrality_target(self) -> None:
        record_data_source(
            "TWS2_S04_1",
            self._test_id(),
            "fake",
            "reading memory-rag.md, SKILL.md, roles.md, artifacts.md, and neutrality-targets.conf",
        )
        # AC-ASSERT: TWS2_S04_1 references/memory-rag.md exists
        self.assertTrue(MEMORY_RAG_DOC.is_file(), f"missing doc: {MEMORY_RAG_DOC}")

        mem_text = MEMORY_RAG_DOC.read_text(encoding="utf-8")
        # AC-ASSERT: TWS2_S04_1 memory-rag.md documents constraints.md, --constraints, rag_verify, and [ac:SRC_ID/REL_PATH]
        self.assertIn("constraints.md", mem_text)
        self.assertIn("--constraints", mem_text)
        self.assertIn("rag_verify", mem_text)
        self.assertIn("[ac:SRC_ID/REL_PATH]", mem_text)

        linked_docs = [
            REPO_ROOT / "teamwork-workflow" / "skill" / "SKILL.md",
            REPO_ROOT / "teamwork-workflow" / "skill" / "references" / "roles.md",
            REPO_ROOT / "teamwork-workflow" / "skill" / "references" / "artifacts.md",
        ]
        for doc in linked_docs:
            text = doc.read_text(encoding="utf-8")
            # AC-ASSERT: TWS2_S04_1 core docs reference memory-rag.md and scaffold-artifact.sh
            self.assertIn("memory-rag.md", text, f"{doc.name} missing memory-rag.md")
            self.assertIn(
                "scaffold-artifact.sh", text, f"{doc.name} missing scaffold-artifact.sh"
            )

        targets_conf = (
            REPO_ROOT / "workflow-qa" / "neutrality-targets.conf"
        ).read_text(encoding="utf-8")
        # AC-ASSERT: TWS2_S04_1 neutrality-targets.conf includes teamwork-workflow/skill/references/memory-rag.md
        self.assertIn(
            "teamwork-workflow/skill/references/memory-rag.md", targets_conf
        )

    def test_TWS2_S04_2_doc_size_limits_covers_all_five_references(self) -> None:
        record_data_source(
            "TWS2_S04_2",
            self._test_id(),
            "fake",
            "checking workflow-qa/doc-size-limits.conf and running workflow-qa/doc-size-gate.sh --ci",
        )
        limits_text = (REPO_ROOT / "workflow-qa" / "doc-size-limits.conf").read_text(
            encoding="utf-8"
        )
        expected_prefixes = (
            "teamwork-workflow/skill/references/roles.md=",
            "teamwork-workflow/skill/references/artifacts.md=",
            "teamwork-workflow/skill/references/audit-checklist.md=",
            "teamwork-workflow/skill/references/runtime-adapters.md=",
            "teamwork-workflow/skill/references/memory-rag.md=",
        )
        for prefix in expected_prefixes:
            # AC-ASSERT: TWS2_S04_2 doc-size-limits.conf enforces byte limit for every reference doc
            self.assertIn(prefix, limits_text, f"missing size limit entry: {prefix}")

        gate_res = _run_bash([str(REPO_ROOT / "workflow-qa" / "doc-size-gate.sh"), "--ci"])
        # AC-ASSERT: TWS2_S04_2 doc-size-gate.sh --ci passes with exit 0
        self.assertEqual(
            gate_res.returncode,
            0,
            f"doc-size-gate failed:\n{gate_res.stdout}\n{gate_res.stderr}",
        )

    def test_TWS2_S04_3_existing_quality_gates_and_suites_pass(self) -> None:
        record_data_source(
            "TWS2_S04_3",
            self._test_id(),
            "fake",
            "running check-agent-neutrality.sh --ci, test-adapter.sh, selftest.sh, and test-entries.sh",
        )
        suites = [
            (
                "check-agent-neutrality",
                [str(REPO_ROOT / "workflow-qa" / "check-agent-neutrality.sh"), "--ci"],
            ),
            (
                "test-adapter",
                [str(REPO_ROOT / "tests" / "test-adapter.sh")],
            ),
            (
                "selftest",
                [str(REPO_ROOT / "teamwork-workflow" / "tests" / "selftest.sh")],
            ),
            (
                "test-entries",
                [str(REPO_ROOT / "teamwork-workflow" / "tests" / "test-entries.sh")],
            ),
        ]
        for label, cmd in suites:
            res = _run_bash(cmd)
            # AC-ASSERT: TWS2_S04_3 existing quality gate or regression suite exits 0
            self.assertEqual(
                res.returncode,
                0,
                f"{label} failed (rc={res.returncode}):\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}",
            )


if __name__ == "__main__":
    unittest.main()
