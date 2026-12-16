#!/usr/bin/env python3
"""BDD acceptance tests for Teamwork Workflow Read-Only Research Swarm (docs/acceptance/swarm-research.md)."""

import json
import os
import re
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Dict, List, Optional

REPO_ROOT = Path(__file__).resolve().parent.parent
INVOKE_SWARM_SCRIPT = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-swarm.sh"
)
INVOKE_PLANNER_SCRIPT = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-planner.sh"
)
CHECK_ARTIFACTS_SCRIPT = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "check-artifacts.sh"
)
TEST_SWARM_SCRIPT = (
    REPO_ROOT / "teamwork-workflow" / "tests" / "test-swarm.sh"
)
RUN_ALL_SCRIPT = REPO_ROOT / "tests" / "run-all.sh"
SCAN_QUIET_SCRIPT = REPO_ROOT / "tests" / "scan-quiet.sh"
SELFTEST_SCRIPT = REPO_ROOT / "teamwork-workflow" / "tests" / "selftest.sh"
TEST_ENTRIES_SCRIPT = (
    REPO_ROOT / "teamwork-workflow" / "tests" / "test-entries.sh"
)
DOC_SIZE_GATE_SCRIPT = REPO_ROOT / "workflow-qa" / "doc-size-gate.sh"
NEUTRALITY_SCRIPT = REPO_ROOT / "workflow-qa" / "check-agent-neutrality.sh"

README_DOC = REPO_ROOT / "teamwork-workflow" / "README.md"
SKILL_DOC = REPO_ROOT / "teamwork-workflow" / "skill" / "SKILL.md"
SPEC_DOC = REPO_ROOT / "teamwork-workflow" / "teamwork-spec.md"
ARTIFACTS_DOC = (
    REPO_ROOT / "teamwork-workflow" / "skill" / "references" / "artifacts.md"
)

SYNTHESIS_HEADINGS = (
    "## 調研範圍與子任務清單",
    "## 客觀事實與程式碼證據",
    "## 技術方案比較與取捨",
    "## 未決風險與待 Planner 裁定事項",
)

CLEAN_ENV_KEYS = (
    "WORKFLOW_LANG",
    "LC_ALL",
    "LC_MESSAGES",
    "LANG",
    "WORKFLOW_LOCALES_DIR",
    "WORKFLOW_HOME",
    "WORKFLOW_CONFIG",
    "XDG_CONFIG_HOME",
    "WORKFLOW_AGENTS_DIR",
    "WORKFLOW_RAG_HARNESS_ROOT",
    "WORKFLOW_RAG_DB",
    "WORKFLOW_AC_ROOT",
    "WORKFLOW_AC_PYTHON",
    "WORKFLOW_AC_CONFIG_DIR",
    "WORKFLOW_AC_LOCAL_CONFIG",
)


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
    """Build a subprocess environment free of ambient locale, config, or workflow overrides."""
    env = os.environ.copy()
    for key in CLEAN_ENV_KEYS:
        env.pop(key, None)
    for k in list(env):
        if k.startswith("WORKFLOW_SKILLS_DIR_"):
            env.pop(k, None)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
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


def _init_git_workdir(path: Path) -> None:
    """Initialize a clean git working directory with an initial commit."""
    path.mkdir(parents=True, exist_ok=True)
    (path / "README.md").write_text("# Sample Project\n", encoding="utf-8")
    subprocess.run(["git", "-C", str(path), "init", "-q"], check=True)
    subprocess.run(
        [
            "git",
            "-C",
            str(path),
            "-c",
            "user.name=Test",
            "-c",
            "user.email=test@example.com",
            "add",
            "README.md",
        ],
        check=True,
    )
    subprocess.run(
        [
            "git",
            "-C",
            str(path),
            "-c",
            "user.name=Test",
            "-c",
            "user.email=test@example.com",
            "commit",
            "-q",
            "-m",
            "init",
        ],
        check=True,
    )


def _git_status_porcelain(path: Path) -> str:
    """Return stripped git status --porcelain --untracked-files=all output."""
    res = subprocess.run(
        ["git", "-C", str(path), "status", "--porcelain", "--untracked-files=all"],
        capture_output=True,
        text=True,
        check=True,
    )
    return res.stdout.strip()


def _write_roles_conf(
    path: Path, repo_root: Path, agent: str = "claude", agents: Optional[str] = None
) -> None:
    """Write a minimal valid roles.conf fixture."""
    agents_csv = agents or agent
    path.write_text(
        "\n".join(
            [
                "version=1",
                f"repo_root={repo_root}",
                f"agents={agents_csv}",
                f"role.host={agent}",
                f"role.planner={agent}",
                f"role.auditor={agent}",
                "skills=teamwork-workflow",
            ]
        )
        + "\n",
        encoding="utf-8",
    )


def _build_clean_bin(dest: Path) -> Path:
    """Populate a clean bin directory containing core POSIX tools without agent CLIs."""
    dest.mkdir(parents=True, exist_ok=True)
    tools = (
        "bash",
        "sh",
        "dirname",
        "basename",
        "readlink",
        "tr",
        "grep",
        "sed",
        "cat",
        "mkdir",
        "mktemp",
        "mv",
        "rm",
        "rmdir",
        "cp",
        "ln",
        "chmod",
        "git",
        "env",
        "awk",
        "tail",
        "head",
        "wc",
        "date",
        "sleep",
        "sort",
        "cut",
        "paste",
        "find",
        "printf",
        "python3",
        "python",
        "ps",
        "kill",
        "uname",
        "touch",
    )
    if os.name == "nt":
        bash_path = Path(_bash_bin())
        nt_dirs: List[str] = []
        for candidate_dir in (
            bash_path.parent,
            bash_path.parent.parent / "usr" / "bin",
            bash_path.parent.parent / "bin",
        ):
            if candidate_dir.is_dir() and str(candidate_dir) not in nt_dirs:
                nt_dirs.append(str(candidate_dir))
        orig_path = os.environ.get("PATH", "")
        nt_search_path = os.pathsep.join([*nt_dirs, orig_path]) if orig_path else os.pathsep.join(nt_dirs)
        py_exec = shlex.quote(Path(sys.executable).as_posix())
        for name in tools:
            target = dest / name
            if target.exists():
                continue
            if name in ("python3", "python"):
                target.write_bytes(
                    f"#!/usr/bin/env bash\nexec {py_exec} \"$@\"\n".encode("utf-8")
                )
                target.chmod(0o755)
                continue
            found = shutil.which(name, path=nt_search_path)
            if found:
                shebang = "#!/bin/sh" if name == "bash" else "#!/usr/bin/env bash"
                target.write_bytes(
                    f"{shebang}\nexec {shlex.quote(Path(found).as_posix())} \"$@\"\n".encode(
                        "utf-8"
                    )
                )
                target.chmod(0o755)
        return dest

    for name in tools:
        found = shutil.which(name)
        if found:
            target = dest / name
            if not target.exists():
                os.symlink(found, target)
    return dest


def _make_executable(path: Path, body: str) -> None:
    """Write an executable script."""
    path.write_bytes(body.encode("utf-8"))
    mode = path.stat().st_mode
    path.chmod(mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


def _write_mock_claude(
    bin_dir: Path,
    args_log: Path,
    concurrency_dir: Optional[Path] = None,
    sleep_sec: str = "0",
    capture_prompt_dir: Optional[Path] = None,
) -> Path:
    """Create a mock claude CLI that logs args, tracks concurrency, and writes markdown."""
    mock_path = bin_dir / "claude"
    conc_block = ""
    if concurrency_dir is not None:
        concurrency_dir.mkdir(parents=True, exist_ok=True)
        (concurrency_dir / "active").write_bytes("0\n".encode("utf-8"))
        (concurrency_dir / "max").write_bytes("0\n".encode("utf-8"))
        conc_block = f"""
CONC_DIR="{concurrency_dir}"
LOCK_DIR="${{CONC_DIR}}/lock"
acquire_lock() {{
  while ! mkdir "$LOCK_DIR" 2>/dev/null; do
    sleep 0.02
  done
}}
release_lock() {{
  rmdir "$LOCK_DIR" 2>/dev/null || true
}}
acquire_lock
cur=$(cat "${{CONC_DIR}}/active")
cur=$((cur + 1))
printf '%s\\n' "$cur" > "${{CONC_DIR}}/active"
prev_max=$(cat "${{CONC_DIR}}/max")
if [ "$cur" -gt "$prev_max" ]; then
  printf '%s\\n' "$cur" > "${{CONC_DIR}}/max"
fi
printf '%s\\n' "$*" >> "{args_log}"
release_lock
sleep {sleep_sec}
acquire_lock
cur=$(cat "${{CONC_DIR}}/active")
cur=$((cur - 1))
printf '%s\\n' "$cur" > "${{CONC_DIR}}/active"
release_lock
"""
    else:
        conc_block = f'printf \'%s\\n\' "$*" >> "{args_log}"\n'

    prompt_capture = ""
    if capture_prompt_dir is not None:
        capture_prompt_dir.mkdir(parents=True, exist_ok=True)
        prompt_capture = f"""
pfile=$(mktemp "{capture_prompt_dir}/prompt.XXXXXX")
printf '%s' "$PROMPT_TEXT" > "$pfile"
"""

    body = f"""#!/usr/bin/env bash
set -euo pipefail
PROMPT_TEXT=$(cat)
{prompt_capture}
{conc_block}
printf '## Finding\\n'
printf '%s\\n' "$PROMPT_TEXT" | head -n 5
printf '\\n- Evidence: mock-claude verified readonly inspection\\n'
"""
    _make_executable(mock_path, body)
    return mock_path


def _find_leftover_prompts(dirs: List[Path]) -> List[Path]:
    """Find any leftover temporary prompt files in the given directories."""
    leftovers: List[Path] = []
    for d in dirs:
        if not d.exists():
            continue
        for p in d.rglob("*"):
            if p.is_file() and (
                ".wf-prompt" in p.name or ".prompt." in p.name or "prompt" in p.name.lower()
            ):
                leftovers.append(p)
    return leftovers


class SwarmResearchBddTests(unittest.TestCase):
    """BDD acceptance test suite for Teamwork Workflow Read-Only Research Swarm."""

    def _test_id(self) -> str:
        return f"test_swarm_research_bdd.SwarmResearchBddTests::{self._testMethodName}"

    def test_SWARM_S01_1_plaintext_tasks_bounded_parallel_and_synthesis(self) -> None:
        record_data_source(
            "SWARM_S01_1",
            self._test_id(),
            "fake",
            "temp git workdir, plain-text task list with comments/blanks and 3 task formats, mock claude tracking concurrency with --max-parallel 2",
        )
        # AC-ASSERT: SWARM_S01_1 invoke-swarm.sh exists and is executable
        self.assertTrue(
            INVOKE_SWARM_SCRIPT.is_file(), f"missing script: {INVOKE_SWARM_SCRIPT}"
        )

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            workdir = tmp / "workdir"
            _init_git_workdir(workdir)
            clean_bin = _build_clean_bin(tmp / "bin")
            args_log = tmp / "claude-args.log"
            conc_dir = tmp / "conc"
            _write_mock_claude(clean_bin, args_log, conc_dir, sleep_sec="0.25")

            roles_conf = tmp / "roles.conf"
            _write_roles_conf(roles_conf, workdir, agent="claude")

            tasks_file = tmp / "tasks.txt"
            tasks_file.write_text(
                "\n".join(
                    [
                        "# Ignore comment line",
                        "",
                        "auth | Inspect auth module | src/auth",
                        "   # Indented comment",
                        "Inspect storage layer | src/storage",
                        "Check API routes",
                        "",
                    ]
                )
                + "\n",
                encoding="utf-8",
            )

            out_dir = tmp / "swarm-out"
            synthesis = tmp / "research-synthesis.md"
            res = _run_bash(
                [
                    str(INVOKE_SWARM_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--tasks",
                    str(tasks_file),
                    "--output-dir",
                    str(out_dir),
                    "--output",
                    str(synthesis),
                    "--max-parallel",
                    "2",
                    "--config",
                    str(roles_conf),
                ],
                env_overrides={"PATH": str(clean_bin)},
            )
            # AC-ASSERT: SWARM_S01_1 bounded parallel execution exits 0
            self.assertEqual(
                res.returncode,
                0,
                f"invoke-swarm.sh failed (rc={res.returncode}):\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}",
            )

            max_active = int((conc_dir / "max").read_text(encoding="utf-8").strip())
            # AC-ASSERT: SWARM_S01_1 concurrency stays within max-parallel=2 and actually runs in parallel
            self.assertLessEqual(max_active, 2, f"exceeded max-parallel=2: {max_active}")
            self.assertGreaterEqual(max_active, 2, f"did not run in parallel: {max_active}")

            logged_args = args_log.read_text(encoding="utf-8")
            # AC-ASSERT: SWARM_S01_1 default tier is fast (sonnet)
            self.assertIn("sonnet", logged_args)

            subreports = sorted(out_dir.glob("task-*.md"))
            # AC-ASSERT: SWARM_S01_1 produces 3 non-empty task-*.md subreports in output-dir
            self.assertEqual(len(subreports), 3, f"expected 3 subreports, got {subreports}")
            self.assertTrue((out_dir / "task-auth.md").is_file())
            for sr in subreports:
                self.assertTrue(sr.read_text(encoding="utf-8").strip(), f"empty subreport: {sr}")

            # AC-ASSERT: SWARM_S01_1 produces research-synthesis.md passing check-artifacts.sh
            self.assertTrue(synthesis.is_file(), f"missing synthesis: {synthesis}")
            chk = _run_bash(
                [str(CHECK_ARTIFACTS_SCRIPT), "research-synthesis", str(synthesis)]
            )
            self.assertEqual(
                chk.returncode,
                0,
                f"check-artifacts.sh failed: {chk.stdout}\n{chk.stderr}",
            )

            # AC-ASSERT: SWARM_S01_1 cleans temporary prompts and leaves git workdir untouched
            self.assertEqual(_find_leftover_prompts([out_dir, workdir]), [])
            self.assertEqual(_git_status_porcelain(workdir), "")

    def test_SWARM_S01_2_json_tasks_and_lite_tier_no_pycache(self) -> None:
        record_data_source(
            "SWARM_S01_2",
            self._test_id(),
            "fake",
            "temp JSON array and {tasks:[...]} fixtures run with --tier lite and mock claude",
        )
        # AC-ASSERT: SWARM_S01_2 invoke-swarm.sh exists
        self.assertTrue(
            INVOKE_SWARM_SCRIPT.is_file(), f"missing script: {INVOKE_SWARM_SCRIPT}"
        )

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            workdir = tmp / "workdir"
            _init_git_workdir(workdir)
            clean_bin = _build_clean_bin(tmp / "bin")
            args_log = tmp / "claude-args.log"
            _write_mock_claude(clean_bin, args_log)

            roles_conf = tmp / "roles.conf"
            _write_roles_conf(roles_conf, workdir, agent="claude")

            # Format A: top-level JSON array
            tasks_arr = tmp / "tasks-array.json"
            tasks_arr.write_text(
                json.dumps(
                    [
                        {"id": "api", "goal": "Inspect API endpoints", "scope": "api/"},
                        {"id": "db", "goal": "Inspect DB schema", "scope": "db/"},
                    ]
                ),
                encoding="utf-8",
            )
            out_a = tmp / "out-a"
            syn_a = tmp / "syn-a.md"
            res_a = _run_bash(
                [
                    str(INVOKE_SWARM_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--tasks",
                    str(tasks_arr),
                    "--output-dir",
                    str(out_a),
                    "--output",
                    str(syn_a),
                    "--tier",
                    "lite",
                    "--config",
                    str(roles_conf),
                ],
                env_overrides={"PATH": str(clean_bin)},
            )
            # AC-ASSERT: SWARM_S01_2 top-level JSON array tasks succeed with exit 0
            self.assertEqual(res_a.returncode, 0, f"{res_a.stdout}\n{res_a.stderr}")
            self.assertTrue((out_a / "task-api.md").is_file())
            self.assertTrue((out_a / "task-db.md").is_file())
            syn_a_text = syn_a.read_text(encoding="utf-8")
            self.assertIn("api", syn_a_text)
            self.assertIn("db", syn_a_text)

            # Format B: object {"tasks": [...]}
            tasks_obj = tmp / "tasks-obj.json"
            tasks_obj.write_text(
                json.dumps(
                    {
                        "tasks": [
                            {"id": "ui", "goal": "Inspect UI shell", "scope": "ui/"},
                            {"id": "cfg", "goal": "Inspect config loader", "scope": "cfg/"},
                        ]
                    }
                ),
                encoding="utf-8",
            )
            out_b = tmp / "out-b"
            syn_b = tmp / "syn-b.md"
            res_b = _run_bash(
                [
                    str(INVOKE_SWARM_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--tasks",
                    str(tasks_obj),
                    "--output-dir",
                    str(out_b),
                    "--output",
                    str(syn_b),
                    "--tier",
                    "lite",
                    "--config",
                    str(roles_conf),
                ],
                env_overrides={"PATH": str(clean_bin)},
            )
            # AC-ASSERT: SWARM_S01_2 JSON object {tasks:[...]} succeeds with exit 0
            self.assertEqual(res_b.returncode, 0, f"{res_b.stdout}\n{res_b.stderr}")
            self.assertTrue((out_b / "task-ui.md").is_file())
            self.assertTrue((out_b / "task-cfg.md").is_file())
            syn_b_text = syn_b.read_text(encoding="utf-8")
            self.assertIn("ui", syn_b_text)
            self.assertIn("cfg", syn_b_text)

            # AC-ASSERT: SWARM_S01_2 --tier lite passes haiku model to mock claude
            self.assertIn("haiku", args_log.read_text(encoding="utf-8"))

            # AC-ASSERT: SWARM_S01_2 no __pycache__ created in workdir or repo root
            self.assertEqual(list(workdir.rglob("__pycache__")), [])
            self.assertEqual(list(REPO_ROOT.rglob("__pycache__")), [])

    def test_SWARM_S01_3_dry_run_zero_disk_and_error_exit_codes(self) -> None:
        record_data_source(
            "SWARM_S01_3",
            self._test_id(),
            "fake",
            "clean PATH without agent CLIs and invalid input/dependency fixtures for exit 0/1/2/3",
        )
        # AC-ASSERT: SWARM_S01_3 invoke-swarm.sh exists
        self.assertTrue(
            INVOKE_SWARM_SCRIPT.is_file(), f"missing script: {INVOKE_SWARM_SCRIPT}"
        )

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            workdir = tmp / "workdir"
            _init_git_workdir(workdir)
            clean_bin = _build_clean_bin(tmp / "clean-bin")
            roles_conf = tmp / "roles.conf"
            _write_roles_conf(roles_conf, workdir, agent="claude")

            valid_tasks = tmp / "tasks.txt"
            valid_tasks.write_text("t1 | Inspect core | src/\n", encoding="utf-8")

            dry_out_dir = tmp / "dry-out-never-created"
            dry_syn = tmp / "dry-syn-dir" / "synthesis.md"
            dry_res = _run_bash(
                [
                    str(INVOKE_SWARM_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--tasks",
                    str(valid_tasks),
                    "--output-dir",
                    str(dry_out_dir),
                    "--output",
                    str(dry_syn),
                    "--max-parallel",
                    "2",
                    "--tier",
                    "fast",
                    "--config",
                    str(roles_conf),
                    "--dry-run",
                ],
                env_overrides={"PATH": str(clean_bin)},
            )
            # AC-ASSERT: SWARM_S01_3 --dry-run exits 0 without external CLI and writes nothing to disk
            self.assertEqual(dry_res.returncode, 0, f"{dry_res.stdout}\n{dry_res.stderr}")
            self.assertIn("[DRY-RUN]", dry_res.stdout)
            self.assertFalse(dry_out_dir.exists(), "--dry-run must not create --output-dir")
            self.assertFalse(dry_syn.parent.exists(), "--dry-run must not create --output parent")

            # Two-column spaceless path goal <goal> | <scope> -> exit 0 under --dry-run
            two_col_path_tasks = tmp / "two-col-path-tasks.txt"
            two_col_path_tasks.write_text("src/auth | src/auth\n", encoding="utf-8")
            two_col_res = _run_bash(
                [
                    str(INVOKE_SWARM_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--tasks",
                    str(two_col_path_tasks),
                    "--output-dir",
                    str(dry_out_dir),
                    "--output",
                    str(dry_syn),
                    "--config",
                    str(roles_conf),
                    "--dry-run",
                ],
                env_overrides={"PATH": str(clean_bin)},
            )
            # AC-ASSERT: SWARM_S01_3 two-column spaceless path goal parses cleanly under --dry-run
            self.assertEqual(
                two_col_res.returncode,
                0,
                f"two-column spaceless path goal failed: {two_col_res.stdout}\n{two_col_res.stderr}",
            )
            self.assertIn("[DRY-RUN]", two_col_res.stdout)
            self.assertIn("task[01]: goal=src/auth | scope=src/auth", two_col_res.stdout)
            self.assertFalse(dry_out_dir.exists(), "--dry-run must not create --output-dir")
            self.assertFalse(dry_syn.parent.exists(), "--dry-run must not create --output parent")

            # Empty task list -> exit 1
            empty_tasks = tmp / "empty.txt"
            empty_tasks.write_text("# comment only\n\n", encoding="utf-8")
            # Path traversal task IDs in 3-column <id> | <goal> | <scope> -> exit 1
            bad_id_plain = tmp / "bad-id.txt"
            bad_id_plain.write_text("../evil | Escape | src/\n", encoding="utf-8")
            bad_id_slash = tmp / "bad-slash.txt"
            bad_id_slash.write_text("a/b | Slash | src/\n", encoding="utf-8")

            err_out_dir = tmp / "err-out"
            exit1_cases = [
                (
                    "empty_tasks",
                    [
                        "--workdir",
                        str(workdir),
                        "--tasks",
                        str(empty_tasks),
                        "--output-dir",
                        str(err_out_dir),
                        "--config",
                        str(roles_conf),
                    ],
                ),
                (
                    "zero_max_parallel",
                    [
                        "--workdir",
                        str(workdir),
                        "--tasks",
                        str(valid_tasks),
                        "--output-dir",
                        str(err_out_dir),
                        "--max-parallel",
                        "0",
                        "--config",
                        str(roles_conf),
                    ],
                ),
                (
                    "nonint_max_parallel",
                    [
                        "--workdir",
                        str(workdir),
                        "--tasks",
                        str(valid_tasks),
                        "--output-dir",
                        str(err_out_dir),
                        "--max-parallel",
                        "abc",
                        "--config",
                        str(roles_conf),
                    ],
                ),
                (
                    "missing_required_tasks",
                    [
                        "--workdir",
                        str(workdir),
                        "--output-dir",
                        str(err_out_dir),
                        "--config",
                        str(roles_conf),
                    ],
                ),
                (
                    "traversal_dotdot_id",
                    [
                        "--workdir",
                        str(workdir),
                        "--tasks",
                        str(bad_id_plain),
                        "--output-dir",
                        str(err_out_dir),
                        "--config",
                        str(roles_conf),
                    ],
                ),
                (
                    "traversal_slash_id",
                    [
                        "--workdir",
                        str(workdir),
                        "--tasks",
                        str(bad_id_slash),
                        "--output-dir",
                        str(err_out_dir),
                        "--config",
                        str(roles_conf),
                    ],
                ),
            ]
            for label, argv in exit1_cases:
                r = _run_bash(
                    [str(INVOKE_SWARM_SCRIPT), *argv],
                    env_overrides={"PATH": str(clean_bin)},
                )
                # AC-ASSERT: SWARM_S01_3 invalid input returns exit 1
                self.assertEqual(
                    r.returncode,
                    1,
                    f"{label} returned {r.returncode} instead of 1: stderr={r.stderr!r}",
                )

            # Missing roles.conf -> exit 2
            res_missing_cfg = _run_bash(
                [
                    str(INVOKE_SWARM_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--tasks",
                    str(valid_tasks),
                    "--output-dir",
                    str(err_out_dir),
                    "--config",
                    str(tmp / "nonexistent-roles.conf"),
                ],
                env_overrides={"PATH": str(clean_bin)},
            )
            # AC-ASSERT: SWARM_S01_3 missing roles.conf returns exit 2
            self.assertEqual(
                res_missing_cfg.returncode,
                2,
                f"missing roles.conf returned {res_missing_cfg.returncode}: {res_missing_cfg.stderr}",
            )

            # Missing external CLI -> exit 3
            res_missing_cli = _run_bash(
                [
                    str(INVOKE_SWARM_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--tasks",
                    str(valid_tasks),
                    "--output-dir",
                    str(err_out_dir),
                    "--config",
                    str(roles_conf),
                ],
                env_overrides={"PATH": str(clean_bin)},
            )
            # AC-ASSERT: SWARM_S01_3 missing external CLI returns exit 3
            self.assertEqual(
                res_missing_cli.returncode,
                3,
                f"missing CLI returned {res_missing_cli.returncode}: {res_missing_cli.stderr}",
            )

    def test_SWARM_S02_1_cli_guardrail_blocks_writable_and_resume_flags(self) -> None:
        record_data_source(
            "SWARM_S02_1",
            self._test_id(),
            "fake",
            "CLI invocations with forbidden writable, resume, or leading-dash model flags",
        )
        # AC-ASSERT: SWARM_S02_1 invoke-swarm.sh exists
        self.assertTrue(
            INVOKE_SWARM_SCRIPT.is_file(), f"missing script: {INVOKE_SWARM_SCRIPT}"
        )

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            workdir = tmp / "workdir"
            _init_git_workdir(workdir)
            roles_conf = tmp / "roles.conf"
            _write_roles_conf(roles_conf, workdir, agent="claude")
            tasks_file = tmp / "tasks.txt"
            tasks_file.write_text("t1 | Inspect\n", encoding="utf-8")

            bad_flags = [
                ["--allow-write"],
                ["--full-auto"],
                ["--yolo"],
                ["--dangerously-skip-permissions"],
                ["--resume"],
                ["--continue"],
                ["--model", "-bad"],
            ]
            for idx, extra in enumerate(bad_flags):
                out_dir = tmp / f"out-{idx}"
                syn_file = tmp / f"syn-{idx}.md"
                res = _run_bash(
                    [
                        str(INVOKE_SWARM_SCRIPT),
                        "--workdir",
                        str(workdir),
                        "--tasks",
                        str(tasks_file),
                        "--output-dir",
                        str(out_dir),
                        "--output",
                        str(syn_file),
                        "--config",
                        str(roles_conf),
                        *extra,
                    ]
                )
                # AC-ASSERT: SWARM_S02_1 forbidden CLI flag returns exit 4 with guardrail stderr and creates no output
                self.assertEqual(
                    res.returncode,
                    4,
                    f"flag {extra} returned {res.returncode} instead of 4: stderr={res.stderr!r}",
                )
                self.assertTrue(res.stderr.strip(), f"flag {extra} produced empty stderr")
                self.assertFalse(out_dir.exists(), f"flag {extra} created output dir")
                self.assertFalse(syn_file.exists(), f"flag {extra} created synthesis file")

    def test_SWARM_S02_2_adapter_guardrail_blocks_and_cleans_temp_prompts(self) -> None:
        record_data_source(
            "SWARM_S02_2",
            self._test_id(),
            "fake",
            "WORKFLOW_AGENTS_DIR adapters injecting --full-auto, -s workspace-write, and --resume",
        )
        # AC-ASSERT: SWARM_S02_2 invoke-swarm.sh exists
        self.assertTrue(
            INVOKE_SWARM_SCRIPT.is_file(), f"missing script: {INVOKE_SWARM_SCRIPT}"
        )

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            workdir = tmp / "workdir"
            _init_git_workdir(workdir)
            clean_bin = _build_clean_bin(tmp / "bin")
            _make_executable(
                clean_bin / "fakecli",
                "#!/usr/bin/env bash\nprintf 'SHOULD_NOT_RUN\\n'\n",
            )
            agents_dir = tmp / "agents.d"
            agents_dir.mkdir(parents=True, exist_ok=True)
            tasks_file = tmp / "tasks.txt"
            tasks_file.write_text("t1 | Inspect\n", encoding="utf-8")

            bad_adapters = {
                "badfullauto": '"fakecli" "--full-auto" "--read-only"',
                "badworkspace": '"fakecli" "-s" "workspace-write"',
                "badresume": '"fakecli" "--read-only" "--resume"',
            }
            for idx, (agent_id, argv_expr) in enumerate(bad_adapters.items()):
                (agents_dir / f"{agent_id}.sh").write_bytes(
                    (
                        "\n".join(
                            [
                                "#!/usr/bin/env bash",
                                f"agent_{agent_id}_label() {{ printf '%s\\n' '{agent_id}'; }}",
                                f"agent_{agent_id}_skills_subdir() {{ printf '%s\\n' '.{agent_id}/skills'; }}",
                                f"agent_{agent_id}_cli_bin() {{ printf '%s\\n' 'fakecli'; }}",
                                f"agent_{agent_id}_readonly_cli() {{ printf '%s\\n' 'yes'; }}",
                                f"agent_{agent_id}_readonly_argv() {{ printf '%s\\n' {argv_expr}; }}",
                                f"agent_{agent_id}_tier_model() {{ printf '%s\\n' 'm1'; }}",
                            ]
                        )
                        + "\n"
                    ).encode("utf-8")
                )
                roles_conf = tmp / f"roles-{agent_id}.conf"
                _write_roles_conf(roles_conf, workdir, agent=agent_id)
                out_dir = tmp / f"out-{idx}"
                res = _run_bash(
                    [
                        str(INVOKE_SWARM_SCRIPT),
                        "--workdir",
                        str(workdir),
                        "--tasks",
                        str(tasks_file),
                        "--output-dir",
                        str(out_dir),
                        "--config",
                        str(roles_conf),
                    ],
                    env_overrides={
                        "PATH": str(clean_bin),
                        "WORKFLOW_AGENTS_DIR": str(agents_dir),
                    },
                )
                # AC-ASSERT: SWARM_S02_2 adapter guardrail violation propagates exit 4
                self.assertEqual(
                    res.returncode,
                    4,
                    f"adapter {agent_id} returned {res.returncode} instead of 4: stderr={res.stderr!r}",
                )
                # AC-ASSERT: SWARM_S02_2 temporary prompts are cleaned and git workdir stays clean
                self.assertEqual(_find_leftover_prompts([out_dir, workdir]), [])
                self.assertEqual(_git_status_porcelain(workdir), "")

    def test_SWARM_S03_1_unverified_cli_degrades_exit5_with_unique_prompts(self) -> None:
        record_data_source(
            "SWARM_S03_1",
            self._test_id(),
            "fake",
            "agy (readonly_cli=unverified) with 2 tasks and pre-existing regular file + symlink in output-dir",
        )
        # AC-ASSERT: SWARM_S03_1 invoke-swarm.sh exists
        self.assertTrue(
            INVOKE_SWARM_SCRIPT.is_file(), f"missing script: {INVOKE_SWARM_SCRIPT}"
        )

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            workdir = tmp / "workdir"
            _init_git_workdir(workdir)
            roles_conf = tmp / "roles.conf"
            _write_roles_conf(roles_conf, workdir, agent="agy")

            tasks_file = tmp / "tasks.txt"
            tasks_file.write_text(
                "t1 | Inspect auth | auth/\nt2 | Inspect billing | billing/\n",
                encoding="utf-8",
            )

            out_dir = tmp / "swarm-out"
            out_dir.mkdir(parents=True, exist_ok=True)
            existing_reg = out_dir / "existing-file.md"
            existing_reg.write_text("KEEP_REGULAR\n", encoding="utf-8")
            sym_target = tmp / "external-target.txt"
            sym_target.write_text("KEEP_SYMLINK_TARGET\n", encoding="utf-8")
            existing_sym = out_dir / "existing-link.md"
            os.symlink(sym_target, existing_sym)

            synthesis = tmp / "research-synthesis.md"
            res = _run_bash(
                [
                    str(INVOKE_SWARM_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--tasks",
                    str(tasks_file),
                    "--output-dir",
                    str(out_dir),
                    "--output",
                    str(synthesis),
                    "--config",
                    str(roles_conf),
                ]
            )
            # AC-ASSERT: SWARM_S03_1 readonly_cli=unverified exits with code 5
            self.assertEqual(
                res.returncode,
                5,
                f"expected exit 5, got {res.returncode}: stdout={res.stdout!r}\nstderr={res.stderr!r}",
            )

            combined = res.stdout + "\n" + res.stderr
            prompt_paths = re.findall(
                r"\[HOST-SUBTASK\]\s*prompt-file:\s*(\S+)", combined
            )
            # AC-ASSERT: SWARM_S03_1 prints 2 unique non-empty [HOST-SUBTASK] prompt-file paths
            self.assertEqual(len(prompt_paths), 2, f"expected 2 prompt paths in:\n{combined}")
            self.assertEqual(len(set(prompt_paths)), 2, "prompt paths must be distinct")
            for p_str in prompt_paths:
                p = Path(p_str)
                self.assertTrue(p.is_file(), f"prompt file missing: {p}")
                self.assertTrue(p.read_text(encoding="utf-8").strip(), f"prompt file empty: {p}")

            # AC-ASSERT: SWARM_S03_1 output includes target task paths and --synthesize-only guidance
            self.assertIn("task-t1.md", combined)
            self.assertIn("task-t2.md", combined)
            self.assertIn("--synthesize-only", combined)

            # AC-ASSERT: SWARM_S03_1 pre-existing file and symlink target are never overwritten
            self.assertEqual(existing_reg.read_text(encoding="utf-8"), "KEEP_REGULAR\n")
            self.assertEqual(sym_target.read_text(encoding="utf-8"), "KEEP_SYMLINK_TARGET\n")

    def test_SWARM_S03_2_synthesize_only_collects_or_rejects_missing_subreports(self) -> None:
        record_data_source(
            "SWARM_S03_2",
            self._test_id(),
            "fake",
            "temp task-*.md fixtures (missing, empty, complete) tested with invoke-swarm.sh --synthesize-only",
        )
        # AC-ASSERT: SWARM_S03_2 invoke-swarm.sh exists
        self.assertTrue(
            INVOKE_SWARM_SCRIPT.is_file(), f"missing script: {INVOKE_SWARM_SCRIPT}"
        )

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            workdir = tmp / "workdir"
            _init_git_workdir(workdir)
            tasks_file = tmp / "tasks.txt"
            tasks_file.write_text(
                "t1 | Inspect auth | auth/\nt2 | Inspect billing | billing/\n",
                encoding="utf-8",
            )
            out_dir = tmp / "swarm-out"
            out_dir.mkdir(parents=True, exist_ok=True)
            synthesis = tmp / "research-synthesis.md"

            roles_conf = tmp / "roles.conf"
            _write_roles_conf(roles_conf, workdir, agent="agy")
            args = [str(INVOKE_SWARM_SCRIPT), "--workdir", str(workdir),
                    "--tasks", str(tasks_file), "--output-dir", str(out_dir),
                    "--output", str(synthesis)]
            dispatched = _run_bash(args + ["--config", str(roles_conf)])
            self.assertEqual(dispatched.returncode, 5, dispatched.stderr)
            (out_dir / "task-t1.md").write_text(
                "## Finding\nAuth uses JWT tokens (`auth/jwt.py:12`).\n",
                encoding="utf-8",
            )

            # Case 1: task-t2.md missing -> exit 1
            res_missing = _run_bash(
                [
                    str(INVOKE_SWARM_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--tasks",
                    str(tasks_file),
                    "--output-dir",
                    str(out_dir),
                    "--output",
                    str(synthesis),
                    "--synthesize-only",
                ]
            )
            # AC-ASSERT: SWARM_S03_2 --synthesize-only rejects missing subreport with exit 1
            self.assertEqual(res_missing.returncode, 1)
            self.assertIn("t2", res_missing.stderr)

            # Case 2: task-t2.md empty -> exit 1
            (out_dir / "task-t2.md").write_text("", encoding="utf-8")
            res_empty = _run_bash(
                [
                    str(INVOKE_SWARM_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--tasks",
                    str(tasks_file),
                    "--output-dir",
                    str(out_dir),
                    "--output",
                    str(synthesis),
                    "--synthesize-only",
                ]
            )
            # AC-ASSERT: SWARM_S03_2 --synthesize-only rejects empty subreport with exit 1
            self.assertEqual(res_empty.returncode, 1)
            self.assertIn("t2", res_empty.stderr)

            # Case 3: all subreports non-empty -> exit 0 & valid research-synthesis.md
            (out_dir / "task-t2.md").write_text(
                "## Finding\nBilling retries idempotently (`billing/retry.py:44`).\n",
                encoding="utf-8",
            )
            res_ok = _run_bash(
                [
                    str(INVOKE_SWARM_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--tasks",
                    str(tasks_file),
                    "--output-dir",
                    str(out_dir),
                    "--output",
                    str(synthesis),
                    "--synthesize-only",
                ]
            )
            # AC-ASSERT: SWARM_S03_2 --synthesize-only exits 0 and passes check-artifacts.sh when all subreports present
            self.assertEqual(
                res_ok.returncode, 0, f"{res_ok.stdout}\n{res_ok.stderr}"
            )
            self.assertTrue(synthesis.is_file())
            chk = _run_bash(
                [str(CHECK_ARTIFACTS_SCRIPT), "research-synthesis", str(synthesis)]
            )
            self.assertEqual(chk.returncode, 0, f"{chk.stdout}\n{chk.stderr}")

            original = synthesis.read_bytes()
            tasks = tasks_file.read_text(encoding="utf-8")
            for changed in (tasks.replace("auth/", "src/"), tasks.replace("Inspect auth", "Other")):
                tasks_file.write_text(changed, encoding="utf-8")
                stale = _run_bash(args + ["--synthesize-only"])
                self.assertEqual(stale.returncode, 1, stale.stderr)
                self.assertEqual(synthesis.read_bytes(), original)
            tasks_file.write_text(tasks, encoding="utf-8")
            retry = _run_bash(args + ["--config", str(roles_conf)])
            self.assertEqual(retry.returncode, 1, retry.stderr)
            subprocess.run(["git", "-C", str(workdir), "-c", "user.name=Test", "-c",
                            "user.email=test@example.com", "commit", "-q", "--allow-empty", "-m", "next"],
                           check=True)
            self.assertEqual(_run_bash(args + ["--synthesize-only"]).returncode, 1)
            self.assertEqual(synthesis.read_bytes(), original)
            legacy = tmp / "legacy"
            legacy.mkdir()
            for name in ("task-t1.md", "task-t2.md"):
                shutil.copyfile(out_dir / name, legacy / name)
            args[args.index(str(out_dir))] = str(legacy)
            self.assertEqual(_run_bash(args + ["--synthesize-only"]).returncode, 1)
            self.assertEqual(_run_bash(args + ["--config", str(roles_conf)]).returncode, 1)

    def test_SWARM_S04_1_bilingual_help_and_unknown_option_stderr(self) -> None:
        record_data_source(
            "SWARM_S04_1",
            self._test_id(),
            "fake",
            "invoke-swarm.sh --help under WORKFLOW_LANG=zh-TW and en, plus --unknown-opt",
        )
        # AC-ASSERT: SWARM_S04_1 invoke-swarm.sh exists
        self.assertTrue(
            INVOKE_SWARM_SCRIPT.is_file(), f"missing script: {INVOKE_SWARM_SCRIPT}"
        )

        required_flags = (
            "--workdir",
            "--tasks",
            "--output-dir",
            "--output",
            "--max-parallel",
            "--tier",
            "--synthesize-only",
            "--dry-run",
        )

        res_zh = _run_bash(
            [str(INVOKE_SWARM_SCRIPT), "--help"],
            env_overrides={"WORKFLOW_LANG": "zh-TW"},
        )
        # AC-ASSERT: SWARM_S04_1 zh-TW --help exits 0 with 用法 and without Usage:
        self.assertEqual(res_zh.returncode, 0, res_zh.stderr)
        self.assertIn("用法", res_zh.stdout)
        self.assertNotIn("Usage:", res_zh.stdout)
        for flag in required_flags:
            self.assertIn(flag, res_zh.stdout)

        res_en = _run_bash(
            [str(INVOKE_SWARM_SCRIPT), "--help"],
            env_overrides={"WORKFLOW_LANG": "en"},
        )
        # AC-ASSERT: SWARM_S04_1 en --help exits 0 with Usage: and without 用法
        self.assertEqual(res_en.returncode, 0, res_en.stderr)
        self.assertIn("Usage:", res_en.stdout)
        self.assertNotIn("用法", res_en.stdout)
        for flag in required_flags:
            self.assertIn(flag, res_en.stdout)

        res_unk = _run_bash(
            [str(INVOKE_SWARM_SCRIPT), "--unknown-opt"],
            env_overrides={"WORKFLOW_LANG": "zh-TW"},
        )
        # AC-ASSERT: SWARM_S04_1 --unknown-opt exits 1 and prints 用法 to stderr in zh-TW
        self.assertEqual(res_unk.returncode, 1)
        self.assertIn("用法", res_unk.stderr)

    def test_SWARM_S04_2_check_artifacts_and_invoke_planner_research_handoff(self) -> None:
        record_data_source(
            "SWARM_S04_2",
            self._test_id(),
            "fake",
            "valid/invalid research-synthesis.md fixtures with check-artifacts.sh and invoke-planner.sh --research",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            valid_syn = tmp / "valid-synthesis.md"
            valid_syn.write_text(
                "\n".join(
                    [
                        "# Research Synthesis",
                        "## 調研範圍與子任務清單",
                        "- t1: auth inspection",
                        "## 客觀事實與程式碼證據",
                        "- auth/jwt.py:12 verifies HS256",
                        "## 技術方案比較與取捨",
                        "- Option A vs Option B",
                        "## 未決風險與待 Planner 裁定事項",
                        "- Decide token TTL migration",
                    ]
                )
                + "\n",
                encoding="utf-8",
            )
            chk_ok = _run_bash(
                [str(CHECK_ARTIFACTS_SCRIPT), "research-synthesis", str(valid_syn)]
            )
            # AC-ASSERT: SWARM_S04_2 check-artifacts.sh research-synthesis accepts valid 4-section report
            self.assertEqual(
                chk_ok.returncode, 0, f"{chk_ok.stdout}\n{chk_ok.stderr}"
            )

            missing_sec = tmp / "missing-section.md"
            missing_sec.write_text(
                "\n".join(
                    [
                        "## 調研範圍與子任務清單",
                        "- t1",
                        "## 客觀事實與程式碼證據",
                        "- fact",
                        "## 技術方案比較與取捨",
                        "- option",
                    ]
                )
                + "\n",
                encoding="utf-8",
            )
            chk_missing = _run_bash(
                [str(CHECK_ARTIFACTS_SCRIPT), "research-synthesis", str(missing_sec)]
            )
            # AC-ASSERT: SWARM_S04_2 check-artifacts.sh research-synthesis rejects missing section
            self.assertNotEqual(chk_missing.returncode, 0)

            empty_sec = tmp / "empty-section.md"
            empty_sec.write_text(
                "\n".join(
                    [
                        "## 調研範圍與子任務清單",
                        "- t1",
                        "## 客觀事實與程式碼證據",
                        "",
                        "## 技術方案比較與取捨",
                        "- option",
                        "## 未決風險與待 Planner 裁定事項",
                        "- risk",
                    ]
                )
                + "\n",
                encoding="utf-8",
            )
            chk_empty = _run_bash(
                [str(CHECK_ARTIFACTS_SCRIPT), "research-synthesis", str(empty_sec)]
            )
            # AC-ASSERT: SWARM_S04_2 check-artifacts.sh research-synthesis rejects empty section
            self.assertNotEqual(chk_empty.returncode, 0)

            workdir = tmp / "workdir"
            _init_git_workdir(workdir)
            roles_conf = tmp / "roles.conf"
            _write_roles_conf(roles_conf, workdir, agent="claude")
            req_file = tmp / "request.md"
            req_file.write_text(
                "## 目標\n- Build\n## 非目標\n- None\n## 邊界條件與限制\n- Safe\n## 可驗證驗收標準\n- AC-1\n",
                encoding="utf-8",
            )
            ctx_file = tmp / "context-map.md"
            ctx_file.write_text("# Context Map\n- existing context\n", encoding="utf-8")
            ms_out = tmp / "milestones.md"

            dry_res = _run_bash(
                [
                    str(INVOKE_PLANNER_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req_file),
                    "--context",
                    str(ctx_file),
                    "--research",
                    str(valid_syn),
                    "--output",
                    str(ms_out),
                    "--config",
                    str(roles_conf),
                    "--dry-run",
                ]
            )
            # AC-ASSERT: SWARM_S04_2 invoke-planner.sh --research --dry-run prints [DRY-RUN] research:
            self.assertEqual(
                dry_res.returncode, 0, f"{dry_res.stdout}\n{dry_res.stderr}"
            )
            self.assertIn("[DRY-RUN] research:", dry_res.stdout)

            clean_bin = _build_clean_bin(tmp / "bin")
            prompt_cap = tmp / "captured-prompts"
            prompt_cap.mkdir(parents=True, exist_ok=True)
            _make_executable(
                clean_bin / "claude",
                f"""#!/usr/bin/env bash
set -euo pipefail
cat > "{prompt_cap}/planner.txt"
printf '%s\\n' \\
  "# Milestones: test" \\
  "## 規劃總覽" "Overview" \\
  "## 介面契約與共用規範" "Contracts" \\
  "## 里程碑清單" \\
  "### M1: First" \\
  "- **目標**：Goal" \\
  "- **子任務**：" "  - [ ] Step 1" \\
  "- **自動化驗收指令**：\\`true\\`" \\
  "## 平行工作軌與風險控管" "Risks"
""",
            )
            real_res = _run_bash(
                [
                    str(INVOKE_PLANNER_SCRIPT),
                    "--workdir",
                    str(workdir),
                    "--request",
                    str(req_file),
                    "--context",
                    str(ctx_file),
                    "--research",
                    str(valid_syn),
                    "--output",
                    str(ms_out),
                    "--config",
                    str(roles_conf),
                ],
                env_overrides={"PATH": str(clean_bin)},
            )
            # AC-ASSERT: SWARM_S04_2 invoke-planner.sh --research injects research synthesis and preserves --context
            self.assertEqual(
                real_res.returncode, 0, f"{real_res.stdout}\n{real_res.stderr}"
            )
            prompt_text = (prompt_cap / "planner.txt").read_text(encoding="utf-8")
            expected_lines = len(valid_syn.read_text(encoding="utf-8").splitlines())
            self.assertIn(str(valid_syn.resolve()), prompt_text)
            self.assertIn(f"({expected_lines} 行)", prompt_text)
            self.assertIn(valid_syn.name, prompt_text)
            self.assertIn("行", prompt_text)
            self.assertIn("客觀事實", prompt_text)
            self.assertIn("獨立裁定", prompt_text)
            self.assertIn(ctx_file.name, prompt_text)

    def test_SWARM_S05_1_docs_synced_and_quality_gates_pass(self) -> None:
        record_data_source(
            "SWARM_S05_1",
            self._test_id(),
            "fake",
            "inspecting teamwork-workflow README.md, SKILL.md, teamwork-spec.md, artifacts.md and running QA gates",
        )
        docs = (README_DOC, SKILL_DOC, SPEC_DOC, ARTIFACTS_DOC)
        for doc in docs:
            # AC-ASSERT: SWARM_S05_1 teamwork-workflow doc exists and documents invoke-swarm.sh and research-synthesis
            self.assertTrue(doc.is_file(), f"missing doc: {doc}")
            text = doc.read_text(encoding="utf-8")
            self.assertIn("invoke-swarm.sh", text, f"{doc.name} missing invoke-swarm.sh")
            self.assertIn(
                "research-synthesis", text, f"{doc.name} missing research-synthesis"
            )
            self.assertTrue(
                "invoke-planner.sh" in text or "--research" in text,
                f"{doc.name} missing invoke-planner.sh / --research handoff",
            )

        artifacts_text = ARTIFACTS_DOC.read_text(encoding="utf-8")
        for heading in SYNTHESIS_HEADINGS:
            # AC-ASSERT: SWARM_S05_1 artifacts.md documents all 4 research-synthesis headings
            self.assertIn(
                heading, artifacts_text, f"artifacts.md missing heading {heading}"
            )

        for gate in (DOC_SIZE_GATE_SCRIPT, NEUTRALITY_SCRIPT):
            res = _run_bash([str(gate), "--ci"])
            # AC-ASSERT: SWARM_S05_1 QA gate exits 0
            self.assertEqual(
                res.returncode,
                0,
                f"{gate.name} failed (rc={res.returncode}):\n{res.stdout}\n{res.stderr}",
            )

    def test_SWARM_S05_2_test_swarm_registered_static_checks_and_suites(self) -> None:
        record_data_source(
            "SWARM_S05_2",
            self._test_id(),
            "fake",
            "checking test-swarm.sh registration in run-all.sh, no-heredoc, bash -n, shellcheck, scan-quiet, selftest, and test-entries",
        )
        # AC-ASSERT: SWARM_S05_2 test-swarm.sh and invoke-swarm.sh exist and test-swarm.sh is executable
        self.assertTrue(
            TEST_SWARM_SCRIPT.is_file(), f"missing test script: {TEST_SWARM_SCRIPT}"
        )
        self.assertTrue(
            os.access(TEST_SWARM_SCRIPT, os.X_OK),
            f"test-swarm.sh not executable: {TEST_SWARM_SCRIPT}",
        )
        self.assertTrue(
            INVOKE_SWARM_SCRIPT.is_file(), f"missing script: {INVOKE_SWARM_SCRIPT}"
        )
        self.assertIn(
            "teamwork-workflow/tests/test-swarm.sh",
            RUN_ALL_SCRIPT.read_text(encoding="utf-8"),
        )

        # AC-ASSERT: SWARM_S05_2 invoke-swarm.sh and test-swarm.sh contain no << (heredoc/herestring)
        for path in (INVOKE_SWARM_SCRIPT, TEST_SWARM_SCRIPT):
            self.assertNotIn(
                "<<",
                path.read_text(encoding="utf-8"),
                f"{path.name} must not contain <<",
            )

        tool_path = (
            os.environ.get("PATH", "")
            if os.name == "nt"
            else f"/opt/homebrew/bin:/usr/local/bin:{os.environ.get('PATH', '')}"
        )
        env_with_brew = {"PATH": tool_path}

        checks = [
            (
                "bash-n-invoke-swarm",
                _run_bash(["-n", str(INVOKE_SWARM_SCRIPT)], env_overrides=env_with_brew),
            ),
            (
                "bash-n-test-swarm",
                _run_bash(["-n", str(TEST_SWARM_SCRIPT)], env_overrides=env_with_brew),
            ),
            (
                "scan-quiet-test-swarm",
                _run_bash(
                    [str(SCAN_QUIET_SCRIPT), _bash_bin(), str(TEST_SWARM_SCRIPT)],
                    env_overrides=env_with_brew,
                ),
            ),
            (
                "selftest",
                _run_bash([str(SELFTEST_SCRIPT)], env_overrides=env_with_brew),
            ),
            (
                "test-entries",
                _run_bash([str(TEST_ENTRIES_SCRIPT)], env_overrides=env_with_brew),
            ),
        ]
        if shutil.which("shellcheck", path=tool_path):
            checks.append(
                (
                    "shellcheck",
                    _run_cmd(
                        [
                            "shellcheck",
                            "-S",
                            "warning",
                            str(INVOKE_SWARM_SCRIPT),
                            str(TEST_SWARM_SCRIPT),
                        ],
                        env_overrides=env_with_brew,
                    ),
                )
            )

        for label, res in checks:
            # AC-ASSERT: SWARM_S05_2 static check / regression suite exits 0
            self.assertEqual(
                res.returncode,
                0,
                f"{label} failed (rc={res.returncode}):\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}",
            )


if __name__ == "__main__":
    unittest.main()
