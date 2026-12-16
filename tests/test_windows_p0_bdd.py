#!/usr/bin/env python3
"""BDD acceptance tests for Windows Git Bash P0 compatibility (docs/acceptance/windows-p0-compat.md)."""

import importlib.util
import json
import os
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from typing import Dict, List, Optional
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent.parent
COMMON_LIB = REPO_ROOT / "lib" / "workflow-common.sh"
INSTALLER_LIB = REPO_ROOT / "lib" / "installer-lib.sh"
DISPATCH_SH = REPO_ROOT / "lib" / "wf-dispatch.sh"
INSTALL_SH = REPO_ROOT / "install.sh"
UNINSTALL_SH = REPO_ROOT / "uninstall.sh"
INVOKE_PLANNER_SH = REPO_ROOT / "teamwork-workflow" / "skill" / "scripts" / "invoke-planner.sh"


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
    """Build a subprocess environment isolated from ambient workflow overrides."""
    env = os.environ.copy()
    for key in (
        "WORKFLOW_LANG",
        "WORKFLOW_HOME",
        "WORKFLOW_CONFIG",
        "XDG_CONFIG_HOME",
        "WORKFLOW_AGENTS_DIR",
        "WORKFLOW_RAG_HARNESS_ROOT",
        "WORKFLOW_RAG_DB",
        "MOCK_CLAUDE_LOG",
        "MOCK_CLAUDE_STDIN",
        "MOCK_CODEX_LOG",
        "MOCK_CODEX_STDIN",
    ):
        env.pop(key, None)
    for k in list(env):
        if k.startswith("WORKFLOW_SKILLS_DIR_"):
            env.pop(k, None)
    env["WORKFLOW_LANG"] = "en"
    if overrides:
        env.update(overrides)
    return env


def _bash_bin() -> str:
    """Return /bin/bash on POSIX when present, otherwise resolve bash from PATH."""
    if os.name != "nt" and os.path.exists("/bin/bash"):
        return "/bin/bash"
    return shutil.which("bash") or "/bin/bash"


def _run_bash(
    snippet: str,
    env_overrides: Optional[Dict[str, str]] = None,
    cwd: Optional[Path] = None,
) -> subprocess.CompletedProcess:
    """Run a /bin/bash -c snippet safely with closed stdin."""
    return subprocess.run(
        [_bash_bin(), "-c", snippet],
        cwd=str(cwd or REPO_ROOT),
        env=_clean_env(env_overrides),
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=False,
    )


def _run_script(
    script: Path,
    args: List[str],
    env_overrides: Optional[Dict[str, str]] = None,
    cwd: Optional[Path] = None,
) -> subprocess.CompletedProcess:
    """Run a bash script directly with closed stdin."""
    return subprocess.run(
        [_bash_bin(), str(script), *args],
        cwd=str(cwd or REPO_ROOT),
        env=_clean_env(env_overrides),
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=False,
    )


def _make_mock_cli_bin(mock_bin: Path) -> None:
    """Create mock claude (stdout mode) and codex (file mode) capturing argv and stdin."""
    mock_bin.mkdir(parents=True, exist_ok=True)

    claude_script = mock_bin / "claude"
    claude_script.write_bytes(
        (
            "#!/usr/bin/env bash\n"
            "set -euo pipefail\n"
            'if [ -n "${MOCK_CLAUDE_LOG:-}" ]; then\n'
            "  {\n"
            '    for arg in "$@"; do\n'
            "      printf 'ARG=%s\\n' \"$arg\"\n"
            "    done\n"
            '  } > "$MOCK_CLAUDE_LOG"\n'
            "fi\n"
            'if [ -n "${MOCK_CLAUDE_STDIN:-}" ]; then\n'
            '  cat > "$MOCK_CLAUDE_STDIN"\n'
            "else\n"
            "  cat >/dev/null\n"
            "fi\n"
            "printf 'MOCK_CLAUDE_OK\\n'\n"
        ).encode("utf-8")
    )
    claude_script.chmod(0o755)

    codex_script = mock_bin / "codex"
    codex_script.write_bytes(
        (
            "#!/usr/bin/env bash\n"
            "set -euo pipefail\n"
            'out_file=""\n'
            'if [ -n "${MOCK_CODEX_LOG:-}" ]; then\n'
            "  {\n"
            '    for arg in "$@"; do\n'
            "      printf 'ARG=%s\\n' \"$arg\"\n"
            "    done\n"
            '  } > "$MOCK_CODEX_LOG"\n'
            "fi\n"
            'if [ -n "${MOCK_CODEX_STDIN:-}" ]; then\n'
            '  cat > "$MOCK_CODEX_STDIN"\n'
            "else\n"
            "  cat >/dev/null\n"
            "fi\n"
            'while [ "$#" -gt 0 ]; do\n'
            '  if [ "$1" = "-o" ] && [ "$#" -ge 2 ]; then\n'
            '    out_file="$2"\n'
            "    shift 2\n"
            "    continue\n"
            "  fi\n"
            "  shift\n"
            "done\n"
            'if [ -n "$out_file" ]; then\n'
            '  mkdir -p "$(dirname "$out_file")"\n'
            "  printf 'MOCK_CODEX_OK\\n' > \"$out_file\"\n"
            "fi\n"
        ).encode("utf-8")
    )
    codex_script.chmod(0o755)


def _make_fake_harness(root: Path) -> None:
    """Create minimal read-only RAG harness structure accepted by wf_rag_harness_ok."""
    (root / "setup" / "rag-lib" / "teamwork").mkdir(parents=True, exist_ok=True)
    (root / "setup" / "rag-lib" / "rag_mcp.py").write_text("# stub\n", encoding="utf-8")
    (root / "setup" / "rag-lib" / "teamwork" / "tw_adapter.py").write_text(
        "# stub\n", encoding="utf-8"
    )


def _resolve_expected_python_bin(path_val: str) -> str:
    """Independently resolve the first Python 3.9+ executable on path_val (python3 then python)."""
    for name in ("python3", "python"):
        cand = shutil.which(name, path=path_val)
        if not cand:
            continue
        probe = subprocess.run(
            [
                cand,
                "-c",
                "import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)",
            ],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            check=False,
        )
        if probe.returncode == 0:
            return cand
    raise AssertionError(f"No Python 3.9+ executable found on PATH={path_val}")


def _build_expected_rag_guidance(
    py_bin: str, role: str, harness: Path, rag_db: Path
) -> str:
    """Independently construct expected Read-Only RAG Context Guidance block."""
    adapter = harness / "setup" / "rag-lib" / "teamwork" / "tw_adapter.py"
    cli_cmd = (
        f"{shlex.quote(py_bin)} {shlex.quote(str(adapter))} {role} "
        f"--db {shlex.quote(str(rag_db))}"
    )
    return "\n".join(
        [
            "Read-Only RAG Context Guidance:",
            f"- WORKFLOW_RAG_HARNESS_ROOT: {harness}",
            f"- WORKFLOW_RAG_DB: {rag_db}",
            "- Allowed read-only MCP tools: rag_query, rag_verify",
            f"- Allowed read-only CLI: {cli_cmd}",
            "- Strictly read-only: any write, draft, or index-modification operations are forbidden.",
        ]
    )


def _populate_isolated_posix_bin(iso_bin: Path) -> None:
    """Symlink core POSIX utilities (excluding any python binaries) into iso_bin."""
    iso_bin.mkdir(parents=True, exist_ok=True)
    tools = [
        "bash",
        "sh",
        "dirname",
        "basename",
        "tr",
        "grep",
        "sed",
        "cat",
        "uname",
        "env",
        "awk",
        "readlink",
        "mkdir",
        "rm",
        "mv",
        "mktemp",
        "date",
        "cmp",
        "find",
        "wc",
        "head",
        "tail",
        "cut",
        "sort",
        "printf",
    ]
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
        for tool in tools:
            dst = iso_bin / tool
            if dst.exists():
                continue
            cand = shutil.which(tool, path=nt_search_path)
            if cand:
                shebang = "#!/bin/sh" if tool == "bash" else "#!/usr/bin/env bash"
                dst.write_bytes(
                    f"{shebang}\nexec {shlex.quote(Path(cand).as_posix())} \"$@\"\n".encode(
                        "utf-8"
                    )
                )
                dst.chmod(0o755)
        return

    search_dirs = ["/bin", "/usr/bin", "/usr/local/bin", "/opt/homebrew/bin"]
    for tool in tools:
        for d in search_dirs:
            cand = Path(d) / tool
            if cand.exists() and os.access(cand, os.X_OK):
                dst = iso_bin / tool
                if not dst.exists():
                    os.symlink(str(cand), str(dst))
                break


def _load_bdd_helpers():
    """Import bdd-acceptance/tools/tests/helpers.py without creating __pycache__."""
    helpers_path = REPO_ROOT / "bdd-acceptance" / "tools" / "tests" / "helpers.py"
    prev_dont_write = sys.dont_write_bytecode
    sys.dont_write_bytecode = True
    try:
        spec = importlib.util.spec_from_file_location(
            "_bdd_tools_tests_helpers", str(helpers_path)
        )
        if spec is None or spec.loader is None:
            raise RuntimeError(f"Cannot load helpers module from {helpers_path}")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return mod
    finally:
        sys.dont_write_bytecode = prev_dont_write


class WindowsP0BddTests(unittest.TestCase):
    """BDD acceptance test suite for Windows Git Bash P0 compatibility."""

    def _test_id(self) -> str:
        return f"test_windows_p0_bdd.WindowsP0BddTests::{self._testMethodName}"

    def test_WINP0_S01_1_dir_link_junction_and_posix_symlink(self) -> None:
        record_data_source(
            "WINP0_S01_1",
            self._test_id(),
            "fake",
            "subprocess /bin/bash sourcing lib/installer-lib.sh with stubbed _wf_is_windows and cmd",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            src_dir = tmp / "src"
            src_dir.mkdir()
            (src_dir / "SKILL.md").write_text("# skill\n", encoding="utf-8")
            win_dst = tmp / "win_dst"
            posix_dst = tmp / "posix_dst"
            cmd_log = tmp / "cmd_calls.log"

            win_snippet = (
                f"source {shlex.quote(str(INSTALLER_LIB))}\n"
                "_wf_is_windows() { return 0; }\n"
                "cmd() {\n"
                '  printf "%s\\n" "$@" > "$CMD_LOG"\n'
                "}\n"
                f'wf_create_dir_link {shlex.quote(str(src_dir))} {shlex.quote(str(win_dst))}\n'
            )
            res_win = _run_bash(win_snippet, {"CMD_LOG": str(cmd_log)})
            # AC-ASSERT: WINP0_S01_1 Windows mode calls cmd //c mklink /J with target and source
            self.assertEqual(res_win.returncode, 0, res_win.stderr)
            self.assertTrue(cmd_log.is_file(), "cmd stub was not invoked")
            logged = cmd_log.read_text(encoding="utf-8").splitlines()
            self.assertGreaterEqual(len(logged), 5, f"unexpected cmd args: {logged}")
            self.assertEqual(logged[:3], ["//c", "mklink", "/J"])
            self.assertIn("win_dst", logged[3])
            self.assertIn("src", logged[4])

            posix_snippet = (
                f"source {shlex.quote(str(INSTALLER_LIB))}\n"
                "_wf_is_windows() { return 1; }\n"
                f'wf_create_dir_link {shlex.quote(str(src_dir))} {shlex.quote(str(posix_dst))}\n'
            )
            res_posix = _run_bash(posix_snippet)
            self.assertEqual(res_posix.returncode, 0, res_posix.stderr)
            self.assertTrue(posix_dst.is_symlink(), "POSIX mode did not create symlink")
            self.assertEqual(os.path.realpath(posix_dst), os.path.realpath(src_dir))

    def test_WINP0_S01_2_install_status_invoke_and_safe_uninstall(self) -> None:
        record_data_source(
            "WINP0_S01_2",
            self._test_id(),
            "fake",
            "temporary --home running real install.sh, install.sh --status, installed invoke-planner.sh --dry-run, and uninstall.sh --yes",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            home_dir = tmp / "home"
            work_dir = tmp / "work"
            work_dir.mkdir()
            req_file = tmp / "request.md"
            req_file.write_text("# Request\n", encoding="utf-8")
            out_file = tmp / "plan.md"

            res_inst = _run_script(
                INSTALL_SH,
                ["--non-interactive", "--agents", "claude,codex", "--home", str(home_dir)],
            )
            self.assertEqual(res_inst.returncode, 0, res_inst.stdout + res_inst.stderr)

            res_status = _run_script(
                INSTALL_SH,
                ["--status", "--home", str(home_dir)],
            )
            self.assertEqual(res_status.returncode, 0, res_status.stdout + res_status.stderr)
            self.assertNotIn("conflict-file", res_status.stdout)
            for agent in ("claude", "codex"):
                for skill in ("teamwork-workflow", "git-branch-workflow", "bdd-acceptance"):
                    self.assertIn(f"  {agent}/{skill}: ok ", res_status.stdout)

            installed_planner = (
                home_dir
                / ".claude"
                / "skills"
                / "teamwork-workflow"
                / "scripts"
                / "invoke-planner.sh"
            )
            cfg_path = home_dir / ".config" / "workflow" / "roles.conf"
            res_plan = _run_script(
                installed_planner,
                [
                    "--dry-run",
                    "--workdir",
                    str(work_dir),
                    "--request",
                    str(req_file),
                    "--output",
                    str(out_file),
                    "--config",
                    str(cfg_path),
                ],
            )
            self.assertEqual(res_plan.returncode, 0, res_plan.stdout + res_plan.stderr)

            # Verify lib/installer-lib.sh defines wf_create_dir_link and wf_install_skill_link delegates to it
            stub_src = tmp / "stub_src"
            stub_src.mkdir()
            stub_dst = tmp / "stub_dst"
            hook_log = tmp / "hook.log"
            hook_snippet = (
                f"source {shlex.quote(str(INSTALLER_LIB))}\n"
                '[ "$(type -t wf_create_dir_link || true)" = "function" ] || { echo "missing wf_create_dir_link" >&2; exit 1; }\n'
                "wf_create_dir_link() {\n"
                '  printf "HOOK:%s:%s\\n" "$1" "$2" > "$HOOK_LOG"\n'
                "}\n"
                f'wf_install_skill_link {shlex.quote(str(stub_src))} {shlex.quote(str(stub_dst))} 0 0\n'
            )
            res_hook = _run_bash(hook_snippet, {"HOOK_LOG": str(hook_log)})
            # AC-ASSERT: WINP0_S01_2 wf_install_skill_link uses wf_create_dir_link and install/status/invoke/uninstall lifecycle preserves source files
            self.assertEqual(res_hook.returncode, 0, res_hook.stdout + res_hook.stderr)
            self.assertTrue(hook_log.is_file(), "wf_create_dir_link was not called by wf_install_skill_link")
            self.assertIn("HOOK:", hook_log.read_text(encoding="utf-8"))

            res_uninst = _run_script(
                UNINSTALL_SH,
                ["--yes", "--home", str(home_dir)],
            )
            self.assertEqual(res_uninst.returncode, 0, res_uninst.stdout + res_uninst.stderr)
            claude_link = home_dir / ".claude" / "skills" / "teamwork-workflow"
            codex_link = home_dir / ".agents" / "skills" / "teamwork-workflow"
            self.assertFalse(claude_link.exists() or claude_link.is_symlink())
            self.assertFalse(codex_link.exists() or codex_link.is_symlink())
            self.assertTrue((REPO_ROOT / "teamwork-workflow" / "skill" / "SKILL.md").is_file())

    def test_WINP0_S02_1_dispatch_stdin_prompt_and_rag_guidance(self) -> None:
        record_data_source(
            "WINP0_S02_1",
            self._test_id(),
            "fake",
            "mock claude (stdout) and codex (file) capturing argv and stdin via lib/wf-dispatch.sh with RAG guidance",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            mock_bin = tmp / "mock-bin"
            _make_mock_cli_bin(mock_bin)
            workdir = tmp / "work"
            workdir.mkdir()
            harness = tmp / "harness"
            _make_fake_harness(harness)
            rag_db = tmp / "index.sqlite"
            rag_db.write_text("", encoding="utf-8")

            prompt_file = tmp / "prompt.txt"
            prompt_marker = "PROMPT_MARKER_STDIN_ONLY_WINP0"
            prompt_body = f"Analyze strictly read-only.\n{prompt_marker}\n"
            prompt_file.write_bytes(prompt_body.encode("utf-8"))

            path_val = f"{mock_bin}{os.pathsep}{os.environ.get('PATH', '')}"
            expected_py = _resolve_expected_python_bin(path_val)
            expected_claude_bytes = (
                prompt_body
                + "\n\n"
                + _build_expected_rag_guidance(expected_py, "planner", harness, rag_db)
                + "\n"
            ).encode("utf-8")
            expected_codex_bytes = (
                prompt_body
                + "\n\n"
                + _build_expected_rag_guidance(expected_py, "auditor", harness, rag_db)
                + "\n"
            ).encode("utf-8")

            claude_log = tmp / "claude.argv"
            claude_stdin = tmp / "claude.stdin"
            claude_out = tmp / "claude.out"
            res_claude = _run_script(
                DISPATCH_SH,
                [
                    "--role",
                    "planner",
                    "--agent",
                    "claude",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt_file),
                    "--output",
                    str(claude_out),
                    "--rag-harness-root",
                    str(harness),
                    "--rag-db",
                    str(rag_db),
                ],
                {
                    "PATH": path_val,
                    "MOCK_CLAUDE_LOG": str(claude_log),
                    "MOCK_CLAUDE_STDIN": str(claude_stdin),
                },
            )
            self.assertEqual(res_claude.returncode, 0, res_claude.stderr)
            claude_argv = claude_log.read_text(encoding="utf-8").splitlines()
            # AC-ASSERT: WINP0_S02_1 stdout and file modes pass prompt and exact RAG guidance bytes via stdin without -- <prompt> in argv
            self.assertNotIn("ARG=--", claude_argv)
            self.assertNotIn(prompt_marker, "\n".join(claude_argv))
            self.assertEqual(claude_stdin.read_bytes(), expected_claude_bytes)

            codex_log = tmp / "codex.argv"
            codex_stdin = tmp / "codex.stdin"
            codex_out = tmp / "codex.out"
            res_codex = _run_script(
                DISPATCH_SH,
                [
                    "--role",
                    "auditor",
                    "--agent",
                    "codex",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt_file),
                    "--output",
                    str(codex_out),
                    "--rag-harness-root",
                    str(harness),
                    "--rag-db",
                    str(rag_db),
                ],
                {
                    "PATH": path_val,
                    "MOCK_CODEX_LOG": str(codex_log),
                    "MOCK_CODEX_STDIN": str(codex_stdin),
                },
            )
            self.assertEqual(res_codex.returncode, 0, res_codex.stderr)
            codex_argv = codex_log.read_text(encoding="utf-8").splitlines()
            self.assertNotIn("ARG=--", codex_argv)
            self.assertNotIn(prompt_marker, "\n".join(codex_argv))
            self.assertEqual(codex_stdin.read_bytes(), expected_codex_bytes)

    def test_WINP0_S02_2_dispatch_stdin_long_utf8_multiline_and_flag_text(self) -> None:
        record_data_source(
            "WINP0_S02_2",
            self._test_id(),
            "fake",
            "12000+ char UTF-8 prompt with >1500 newlines and leading --continue/--write sent to mock claude and codex",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            mock_bin = tmp / "mock-bin"
            _make_mock_cli_bin(mock_bin)
            workdir = tmp / "work"
            workdir.mkdir()

            lines = [
                "--continue",
                "--write",
                "中文測試提示詞：確認長多行內容透過 stdin 完整送達不截斷。",
            ]
            for i in range(1600):
                lines.append(f"第 {i:04d} 行：Windows cmd.exe stdin 完整性測試 payload")
            prompt_text = "\n".join(lines) + "\n"
            self.assertGreater(len(prompt_text), 12000)
            self.assertGreater(prompt_text.count("\n"), 1500)

            prompt_file = tmp / "long-prompt.txt"
            prompt_bytes = prompt_text.encode("utf-8")
            prompt_file.write_bytes(prompt_bytes)
            expected_bytes = len(prompt_bytes)
            expected_newlines = prompt_bytes.count(b"\n")

            path_val = f"{mock_bin}{os.pathsep}{os.environ.get('PATH', '')}"

            claude_stdin = tmp / "claude.stdin"
            res_claude = _run_script(
                DISPATCH_SH,
                [
                    "--role",
                    "planner",
                    "--agent",
                    "claude",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt_file),
                    "--output",
                    str(tmp / "claude.out"),
                ],
                {"PATH": path_val, "MOCK_CLAUDE_STDIN": str(claude_stdin)},
            )
            # AC-ASSERT: WINP0_S02_2 mock claude and codex receive exact byte count and newline count via stdin
            self.assertEqual(res_claude.returncode, 0, res_claude.stderr)
            got_claude = claude_stdin.read_bytes()
            self.assertEqual(len(got_claude), expected_bytes)
            self.assertEqual(got_claude.count(b"\n"), expected_newlines)

            codex_stdin = tmp / "codex.stdin"
            res_codex = _run_script(
                DISPATCH_SH,
                [
                    "--role",
                    "auditor",
                    "--agent",
                    "codex",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt_file),
                    "--output",
                    str(tmp / "codex.out"),
                ],
                {"PATH": path_val, "MOCK_CODEX_STDIN": str(codex_stdin)},
            )
            self.assertEqual(res_codex.returncode, 0, res_codex.stderr)
            got_codex = codex_stdin.read_bytes()
            self.assertEqual(len(got_codex), expected_bytes)
            self.assertEqual(got_codex.count(b"\n"), expected_newlines)

    def test_WINP0_S02_3_readonly_and_continuation_guardrail_exit4(self) -> None:
        record_data_source(
            "WINP0_S02_3",
            self._test_id(),
            "fake",
            "malicious WORKFLOW_AGENTS_DIR adapters returning --continue and --write tested against lib/wf-dispatch.sh",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            agents_dir = tmp / "agents.d"
            agents_dir.mkdir()
            workdir = tmp / "work"
            workdir.mkdir()
            prompt_file = tmp / "prompt.txt"
            prompt_file.write_text("Check readonly guardrails.\n", encoding="utf-8")

            for agent_id, bad_flag in (("evil_cont", "--continue"), ("evil_write", "--write")):
                (agents_dir / f"{agent_id}.sh").write_bytes(
                    (
                        f"agent_{agent_id}_label() {{ printf '%s\\n' '{agent_id}'; }}\n"
                        f"agent_{agent_id}_skills_subdir() {{ printf '%s\\n' '.{agent_id}/skills'; }}\n"
                        f"agent_{agent_id}_cli_bin() {{ printf '%s\\n' 'echo'; }}\n"
                        f"agent_{agent_id}_readonly_cli() {{ printf '%s\\n' 'yes'; }}\n"
                        f"agent_{agent_id}_readonly_argv() {{ printf '%s\\n' 'echo' '--read-only' '{bad_flag}'; }}\n"
                        f"agent_{agent_id}_tier_model() {{ return 0; }}\n"
                    ).encode("utf-8")
                )
                res = _run_script(
                    DISPATCH_SH,
                    [
                        "--role",
                        "auditor",
                        "--agent",
                        agent_id,
                        "--workdir",
                        str(workdir),
                        "--prompt-file",
                        str(prompt_file),
                        "--output",
                        str(tmp / f"{agent_id}.out"),
                    ],
                    {"WORKFLOW_AGENTS_DIR": str(agents_dir)},
                )
                # AC-ASSERT: WINP0_S02_3 malicious adapter returning continuation or writable flag exits 4
                self.assertEqual(res.returncode, 4, f"{agent_id}: {res.stderr}")

    def test_WINP0_S03_1_crlf_roles_conf_validate_and_state_ok(self) -> None:
        record_data_source(
            "WINP0_S03_1",
            self._test_id(),
            "fake",
            "CRLF-converted roles.conf passed to wf_cfg_validate and wf_config_state",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            cfg = Path(tmpdir) / "roles.conf"
            lf_content = (
                "# workflow roles configuration\n"
                "version=1\n"
                f"repo_root={REPO_ROOT}\n"
                "agents=claude,codex\n"
                "role.host=claude\n"
                "role.planner=claude\n"
                "role.auditor=codex\n"
                "skills=teamwork-workflow,git-branch-workflow,bdd-acceptance\n"
            )
            cfg.write_bytes(lf_content.replace("\n", "\r\n").encode("utf-8"))

            snippet = (
                f"source {shlex.quote(str(COMMON_LIB))}\n"
                f"source {shlex.quote(str(INSTALLER_LIB))}\n"
                f"wf_cfg_validate {shlex.quote(str(cfg))}\n"
                f"wf_config_state {shlex.quote(str(cfg))} {shlex.quote(str(REPO_ROOT))} "
                '"claude,codex" "claude" "claude" "codex" "" '
                '"teamwork-workflow,git-branch-workflow,bdd-acceptance" "" ""\n'
            )
            res = _run_bash(snippet)
            # AC-ASSERT: WINP0_S03_1 CRLF roles.conf passes wf_cfg_validate (exit 0) and wf_config_state returns ok
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertEqual(res.stdout.strip(), "ok")

    def test_WINP0_S03_2_crlf_roles_conf_rejects_unsafe_char_on_target_key(self) -> None:
        record_data_source(
            "WINP0_S03_2",
            self._test_id(),
            "fake",
            "CRLF roles.conf containing $(id) and backtick tested via wf_cfg_validate",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            cfg_dollar = Path(tmpdir) / "dollar.conf"
            dollar_content = (
                "# workflow roles configuration\r\n"
                "version=1\r\n"
                "repo_root=/tmp/workflow\r\n"
                "agents=claude\r\n"
                "role.host=claude\r\n"
                "role.planner=claude\r\n"
                "role.auditor=claude\r\n"
                "skills=teamwork-workflow$(id)\r\n"
            )
            cfg_dollar.write_bytes(dollar_content.encode("utf-8"))
            res_dollar = _run_bash(
                f"source {shlex.quote(str(COMMON_LIB))} && wf_cfg_validate {shlex.quote(str(cfg_dollar))}"
            )
            # AC-ASSERT: WINP0_S03_2 CRLF roles.conf rejects unsafe char with exit 2 naming the offending key
            self.assertEqual(res_dollar.returncode, 2, res_dollar.stderr)
            self.assertIn("unsafe character", res_dollar.stderr)
            self.assertIn('in key "skills"', res_dollar.stderr)

            cfg_bt = Path(tmpdir) / "backtick.conf"
            bt_content = (
                "# workflow roles configuration\r\n"
                "version=1\r\n"
                "repo_root=/tmp/`id`\r\n"
                "agents=claude\r\n"
                "role.host=claude\r\n"
                "role.planner=claude\r\n"
                "role.auditor=claude\r\n"
                "skills=teamwork-workflow\r\n"
            )
            cfg_bt.write_bytes(bt_content.encode("utf-8"))
            res_bt = _run_bash(
                f"source {shlex.quote(str(COMMON_LIB))} && wf_cfg_validate {shlex.quote(str(cfg_bt))}"
            )
            self.assertEqual(res_bt.returncode, 2, res_bt.stderr)
            self.assertIn("unsafe character", res_bt.stderr)
            self.assertIn('in key "repo_root"', res_bt.stderr)

    def test_WINP0_S03_3_windows_drive_path_normalization_and_invoke_planner(self) -> None:
        record_data_source(
            "WINP0_S03_3",
            self._test_id(),
            "fake",
            "subprocess calls to wf_norm_path, wf_cfg_validate with C:/Gas/workflow, and invoke-planner.sh --dry-run",
        )
        res_norm = _run_bash(
            f"source {shlex.quote(str(COMMON_LIB))}\n"
            "wf_norm_path 'C:\\Gas\\sub'\n"
            "wf_norm_path 'C:/Gas/sub'\n"
        )
        # AC-ASSERT: WINP0_S03_3 wf_norm_path converts Windows drive paths and invoke-planner/wf_cfg_validate handle them without ${PWD}/C:/
        self.assertEqual(res_norm.returncode, 0, res_norm.stderr)
        self.assertEqual(res_norm.stdout.splitlines(), ["/c/Gas/sub", "/c/Gas/sub"])

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            cfg_win = tmp / "roles-win.conf"
            cfg_win.write_text(
                "version=1\n"
                "repo_root=C:/Gas/workflow\n"
                "agents=claude\n"
                "role.host=claude\n"
                "role.planner=claude\n"
                "role.auditor=claude\n"
                "skills=teamwork-workflow\n",
                encoding="utf-8",
            )
            res_cfg = _run_bash(
                f"source {shlex.quote(str(COMMON_LIB))} && wf_cfg_validate {shlex.quote(str(cfg_win))}"
            )
            self.assertEqual(res_cfg.returncode, 0, res_cfg.stderr)

            workdir = tmp / "work"
            workdir.mkdir()
            req = tmp / "req.md"
            req.write_text("# Request\n", encoding="utf-8")
            for win_out in (r"C:\Gas\out.md", "C:/Gas/out.md"):
                res_plan = _run_script(
                    INVOKE_PLANNER_SH,
                    [
                        "--dry-run",
                        "--agent",
                        "claude",
                        "--workdir",
                        str(workdir),
                        "--request",
                        str(req),
                        "--output",
                        win_out,
                    ],
                    cwd=tmp,
                )
                self.assertEqual(res_plan.returncode, 0, res_plan.stdout + res_plan.stderr)
                self.assertIn("/c/Gas/out.md", res_plan.stdout)
                self.assertNotIn(f"{tmp}/C:", res_plan.stdout)
                self.assertNotIn(f"{REPO_ROOT}/C:", res_plan.stdout)

    def test_WINP0_S04_1_wf_python_bin_fallback_to_python(self) -> None:
        record_data_source(
            "WINP0_S04_1",
            self._test_id(),
            "fake",
            "isolated PATH containing exit-9009 python3 stub and wrapper python pointing to sys.executable",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            iso_bin = Path(tmpdir) / "iso-bin"
            _populate_isolated_posix_bin(iso_bin)

            fake_py3 = iso_bin / "python3"
            fake_py3.write_bytes("#!/bin/sh\nexit 9009\n".encode("utf-8"))
            fake_py3.chmod(0o755)

            real_py_wrap = iso_bin / "python"
            py_exec = Path(sys.executable).as_posix() if os.name == "nt" else sys.executable
            real_py_wrap.write_bytes(
                f"#!/bin/sh\nexec {shlex.quote(py_exec)} \"$@\"\n".encode("utf-8")
            )
            real_py_wrap.chmod(0o755)

            res = _run_bash(
                f"source {shlex.quote(str(COMMON_LIB))} && wf_python_bin",
                {"PATH": str(iso_bin)},
            )
            # AC-ASSERT: WINP0_S04_1 wf_python_bin skips failing python3 and resolves working python
            self.assertEqual(res.returncode, 0, res.stderr)
            resolved = res.stdout.strip()
            self.assertTrue(resolved, "wf_python_bin returned empty path")
            self.assertEqual(Path(resolved).name, "python")
            ver_cmd = (
                [
                    _bash_bin(),
                    "-c",
                    'exec "$1" -c "import sys; print(sys.version_info >= (3, 9))"',
                    "_",
                    resolved,
                ]
                if os.name == "nt"
                else [resolved, "-c", "import sys; print(sys.version_info >= (3, 9))"]
            )
            ver_check = subprocess.run(
                ver_cmd,
                env={"PATH": str(iso_bin)},
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(ver_check.returncode, 0, ver_check.stderr)
            self.assertEqual(ver_check.stdout.strip(), "True")

            mock_bin = Path(tmpdir) / "mock-bin"
            _make_mock_cli_bin(mock_bin)
            workdir = Path(tmpdir) / "work"
            workdir.mkdir()
            harness = Path(tmpdir) / "harness"
            _make_fake_harness(harness)
            rag_db = Path(tmpdir) / "index.sqlite"
            rag_db.write_text("", encoding="utf-8")
            prompt_file = Path(tmpdir) / "prompt.txt"
            prompt_file.write_text(
                "Verify python fallback in RAG guidance.\n", encoding="utf-8"
            )
            claude_stdin = Path(tmpdir) / "claude.stdin"
            claude_out = Path(tmpdir) / "claude.out"

            res_dispatch = _run_script(
                DISPATCH_SH,
                [
                    "--role",
                    "planner",
                    "--agent",
                    "claude",
                    "--workdir",
                    str(workdir),
                    "--prompt-file",
                    str(prompt_file),
                    "--output",
                    str(claude_out),
                    "--rag-harness-root",
                    str(harness),
                    "--rag-db",
                    str(rag_db),
                ],
                {
                    "PATH": f"{mock_bin}{os.pathsep}{iso_bin}",
                    "MOCK_CLAUDE_STDIN": str(claude_stdin),
                },
            )
            self.assertEqual(res_dispatch.returncode, 0, res_dispatch.stderr)
            stdin_lines = claude_stdin.read_text(encoding="utf-8").splitlines()
            adapter = harness / "setup" / "rag-lib" / "teamwork" / "tw_adapter.py"
            expected_cli_line = (
                f"- Allowed read-only CLI: {shlex.quote(resolved)} "
                f"{shlex.quote(str(adapter))} planner --db {shlex.quote(str(rag_db))}"
            )
            self.assertIn(expected_cli_line, stdin_lines)
            self.assertNotIn("- Allowed read-only CLI: python3 ", "\n".join(stdin_lines))

    def test_WINP0_S04_2_wf_python_bin_fails_without_python39(self) -> None:
        record_data_source(
            "WINP0_S04_2",
            self._test_id(),
            "fake",
            "isolated PATH with no python and with Python 3.8 stub calling wf_python_bin",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            iso_empty = Path(tmpdir) / "iso-empty"
            _populate_isolated_posix_bin(iso_empty)

            res_empty = _run_bash(
                f"source {shlex.quote(str(COMMON_LIB))}\n"
                '[ "$(type -t wf_python_bin || true)" = "function" ] || { echo "missing function" >&2; exit 99; }\n'
                "wf_python_bin\n",
                {"PATH": str(iso_empty)},
            )
            # AC-ASSERT: WINP0_S04_2 wf_python_bin returns non-zero with explicit error when no Python 3.9+ exists
            self.assertNotEqual(res_empty.returncode, 0)
            self.assertNotEqual(res_empty.returncode, 99, "wf_python_bin is not defined")
            self.assertNotIn("command not found", res_empty.stderr)
            self.assertIn("python", res_empty.stderr.lower())

            iso_38 = Path(tmpdir) / "iso-38"
            _populate_isolated_posix_bin(iso_38)
            for name in ("python3", "python"):
                stub = iso_38 / name
                stub.write_bytes(
                    (
                        "#!/bin/sh\n"
                        'if [ "${1:-}" = "--version" ] || [ "${1:-}" = "-V" ]; then\n'
                        "  printf 'Python 3.8.18\\n'\n"
                        "  exit 0\n"
                        "fi\n"
                        "exit 1\n"
                    ).encode("utf-8")
                )
                stub.chmod(0o755)

            res_38 = _run_bash(
                f"source {shlex.quote(str(COMMON_LIB))}\n"
                '[ "$(type -t wf_python_bin || true)" = "function" ] || { echo "missing function" >&2; exit 99; }\n'
                "wf_python_bin\n",
                {"PATH": str(iso_38)},
            )
            self.assertNotEqual(res_38.returncode, 0)
            self.assertNotEqual(res_38.returncode, 99, "wf_python_bin is not defined")
            self.assertNotIn("command not found", res_38.stderr)
            self.assertIn("python", res_38.stderr.lower())

    def test_WINP0_S05_1_remove_loose_object_readonly_chmod(self) -> None:
        record_data_source(
            "WINP0_S05_1",
            self._test_id(),
            "fake",
            "temp Git repo with 0o444 loose object and monkeypatched Path.unlink enforcing write bit before unlink",
        )
        helpers_mod = _load_bdd_helpers()

        with tempfile.TemporaryDirectory() as tmpdir:
            repo_dir = Path(tmpdir) / "repo"
            repo_dir.mkdir()
            subprocess.run(["git", "init", "-q"], cwd=str(repo_dir), check=True)
            sample = repo_dir / "blob.txt"
            sample.write_text("winp0 readonly loose object test\n", encoding="utf-8")
            sha = subprocess.check_output(
                ["git", "hash-object", "-w", str(sample)],
                cwd=str(repo_dir),
                text=True,
            ).strip()
            obj = repo_dir / ".git" / "objects" / sha[:2] / sha[2:]
            self.assertTrue(obj.is_file())
            os.chmod(obj, 0o444)

            orig_unlink = Path.unlink

            def win_readonly_unlink(path_self: Path, missing_ok: bool = False) -> None:
                mode = os.stat(path_self).st_mode
                if not (mode & stat.S_IWUSR):
                    raise PermissionError(
                        13, "Simulated Windows read-only unlink failure", str(path_self)
                    )
                return orig_unlink(path_self, missing_ok=missing_ok)

            proj = SimpleNamespace(root=repo_dir, tc=self)
            try:
                with mock.patch.object(Path, "unlink", win_readonly_unlink):
                    # AC-ASSERT: WINP0_S05_1 FixtureProject.remove_loose_object clears read-only attribute before deleting
                    helpers_mod.FixtureProject.remove_loose_object(proj, sha)
                self.assertFalse(obj.exists(), "loose object was not removed")
            finally:
                if obj.exists():
                    os.chmod(obj, 0o644)

    def test_WINP0_S05_2_e2e_macos_and_gcp_windows_sandbox(self) -> None:
        record_data_source(
            "WINP0_S05_2",
            self._test_id(),
            "sandbox",
            "GCP wf-win-2022 Windows Server 2022 IAP SSH e2e verification of P0 items and 270 bdd-acceptance tests",
        )
        if os.environ.get("WINP0_RUN_GCP_SANDBOX") != "1":
            self.skipTest(
                "AC-MISSING: 未啟用 WINP0_RUN_GCP_SANDBOX=1（需 GCP wf-win-2022 實測機）"
            )

        gcloud_bin = os.environ.get("WINP0_GCLOUD_BIN", "/opt/homebrew/bin/gcloud")
        project = os.environ.get("WINP0_GCP_PROJECT", "wf-win-test-20261211")
        vm_name = os.environ.get("WINP0_GCP_VM", "wf-win-2022")
        zone = os.environ.get("WINP0_GCP_ZONE", "asia-east1-b")

        remote_script_body = """#!/usr/bin/env bash
set -euo pipefail

VERIFY_DIR="/c/Gas/winp0-verify"
HOME_DIR="/c/Gas/winp0-home"
MOCK_BIN="/c/Gas/winp0-mock-bin"
ARCHIVE="/c/Gas/winp0-sandbox-test.tar.gz"

cleanup() {
  rm -rf "$HOME_DIR" "$MOCK_BIN" "$VERIFY_DIR" "$ARCHIVE" /c/Gas/winp0-verify.sh
}
trap cleanup EXIT

rm -rf "$VERIFY_DIR" "$HOME_DIR" "$MOCK_BIN"
mkdir -p "$VERIFY_DIR" "$HOME_DIR" "$MOCK_BIN"
tar -xzf "$ARCHIVE" -C "$VERIFY_DIR"

git -C "$VERIFY_DIR" init -q
git -C "$VERIFY_DIR" config user.name winp0-sandbox
git -C "$VERIFY_DIR" config user.email winp0@example.invalid
git -C "$VERIFY_DIR" add -A
git -C "$VERIFY_DIR" commit -q -m "sandbox snapshot"

cd "$VERIFY_DIR"

# (a) Junction install + --status ok + installed invoke-planner --dry-run + safe uninstall
bash install.sh --non-interactive --agents claude,codex --home "$HOME_DIR"
status_out=$(bash install.sh --status --home "$HOME_DIR")
printf '%s\\n' "$status_out"
case "$status_out" in
  *conflict-file*)
    echo "FAIL: conflict-file found in --status" >&2
    exit 1
    ;;
esac
for ag in claude codex; do
  for sk in teamwork-workflow git-branch-workflow bdd-acceptance; do
    case "$status_out" in
      *"  ${ag}/${sk}: ok "*) ;;
      *)
        echo "FAIL: missing ok status for ${ag}/${sk}" >&2
        exit 1
        ;;
    esac
  done
done
[ -L "${HOME_DIR}/.claude/skills/teamwork-workflow" ] || {
  echo "FAIL: installed skill is not a symlink/junction" >&2
  exit 1
}

req_tmp="${MOCK_BIN}/req.md"
printf '# Sandbox Request\\n' > "$req_tmp"
bash "${HOME_DIR}/.claude/skills/teamwork-workflow/scripts/invoke-planner.sh" \\
  --dry-run \\
  --workdir "$VERIFY_DIR" \\
  --request "$req_tmp" \\
  --output "${HOME_DIR}/plan.md" \\
  --config "${HOME_DIR}/.config/workflow/roles.conf"

bash uninstall.sh --yes --home "$HOME_DIR"
[ ! -e "${HOME_DIR}/.claude/skills/teamwork-workflow" ] || {
  echo "FAIL: installed link still exists after uninstall" >&2
  exit 1
}
[ -f "${VERIFY_DIR}/teamwork-workflow/skill/SKILL.md" ] || {
  echo "FAIL: source SKILL.md was deleted by uninstall" >&2
  exit 1
}

# (b) 12,000+ char UTF-8 >1,500-newline prompt via .cmd mock CLI stdin
cat > "${MOCK_BIN}/mock_cli.py" <<'PYEOF'
import os
import sys

data = sys.stdin.buffer.read()
stdin_log = os.environ.get("WINP0_MOCK_STDIN")
if stdin_log:
    with open(stdin_log, "wb") as f:
        f.write(data)
out_file = ""
args = sys.argv[1:]
i = 0
while i < len(args):
    if args[i] == "-o" and i + 1 < len(args):
        out_file = args[i + 1]
        i += 2
        continue
    i += 1
if out_file:
    os.makedirs(os.path.dirname(out_file), exist_ok=True)
    with open(out_file, "w", encoding="utf-8") as f:
        f.write("MOCK_CODEX_OK\\n")
else:
    sys.stdout.write("MOCK_CLAUDE_OK\\n")
PYEOF

printf '@echo off\\r\\npython "%s" %%*\\r\\n' "$(cygpath -w "${MOCK_BIN}/mock_cli.py")" > "${MOCK_BIN}/claude.cmd"
printf '@echo off\\r\\npython "%s" %%*\\r\\n' "$(cygpath -w "${MOCK_BIN}/mock_cli.py")" > "${MOCK_BIN}/codex.cmd"

long_prompt="${MOCK_BIN}/long-prompt.txt"
python - "$long_prompt" <<'PYEOF'
import sys
lines = ["--continue", "--write", "中文實機測試：Windows .cmd stdin 長多行提示詞"]
lines.extend(f"line-{i:04d}: Windows Git Bash stdin 完整性驗證" for i in range(1600))
text = "\\n".join(lines) + "\\n"
assert len(text) > 12000
with open(sys.argv[1], "wb") as f:
    f.write(text.encode("utf-8"))
PYEOF

expected_bytes=$(wc -c < "$long_prompt" | tr -d ' ')
expected_lines=$(wc -l < "$long_prompt" | tr -d ' ')

export PATH="${MOCK_BIN}:${PATH}"
export WINP0_MOCK_STDIN="$(cygpath -w "${MOCK_BIN}/claude.stdin")"
bash "${VERIFY_DIR}/lib/wf-dispatch.sh" \\
  --role planner --agent claude --workdir "$VERIFY_DIR" \\
  --prompt-file "$long_prompt" --output "${MOCK_BIN}/claude.out"
got_bytes=$(wc -c < "${MOCK_BIN}/claude.stdin" | tr -d ' ')
got_lines=$(wc -l < "${MOCK_BIN}/claude.stdin" | tr -d ' ')
[ "$got_bytes" = "$expected_bytes" ] && [ "$got_lines" = "$expected_lines" ] || {
  echo "FAIL: claude stdin mismatch bytes=$got_bytes/$expected_bytes lines=$got_lines/$expected_lines" >&2
  exit 1
}

export WINP0_MOCK_STDIN="$(cygpath -w "${MOCK_BIN}/codex.stdin")"
bash "${VERIFY_DIR}/lib/wf-dispatch.sh" \\
  --role auditor --agent codex --workdir "$VERIFY_DIR" \\
  --prompt-file "$long_prompt" --output "${MOCK_BIN}/codex.out"
got_bytes=$(wc -c < "${MOCK_BIN}/codex.stdin" | tr -d ' ')
got_lines=$(wc -l < "${MOCK_BIN}/codex.stdin" | tr -d ' ')
[ "$got_bytes" = "$expected_bytes" ] && [ "$got_lines" = "$expected_lines" ] || {
  echo "FAIL: codex stdin mismatch bytes=$got_bytes/$expected_bytes lines=$got_lines/$expected_lines" >&2
  exit 1
}

# (c) CRLF roles.conf + wf_norm_path + wf_python_bin without python3
source "${VERIFY_DIR}/lib/workflow-common.sh"
crlf_conf="${MOCK_BIN}/roles.conf"
python - "$crlf_conf" <<'PYEOF'
import sys
content = (
    "version=1\\r\\n"
    "repo_root=C:/Gas/workflow\\r\\n"
    "agents=claude,codex\\r\\n"
    "role.host=claude\\r\\n"
    "role.planner=claude\\r\\n"
    "role.auditor=codex\\r\\n"
    "skills=teamwork-workflow\\r\\n"
)
with open(sys.argv[1], "wb") as f:
    f.write(content.encode("utf-8"))
PYEOF
wf_cfg_validate "$crlf_conf"
norm_out=$(wf_norm_path 'C:\\Gas')
[ "$norm_out" = "/c/Gas" ] || {
  echo "FAIL: wf_norm_path returned '$norm_out'" >&2
  exit 1
}
py_bin=$(wf_python_bin)
[ -n "$py_bin" ] || {
  echo "FAIL: wf_python_bin returned empty" >&2
  exit 1
}

# (d) Full 270 bdd-acceptance/tools/tests suite on Windows
PYTHONDONTWRITEBYTECODE=1 "$py_bin" -m unittest discover -s bdd-acceptance/tools/tests
"""

        with tempfile.TemporaryDirectory() as tmpdir:
            archive_path = Path(tmpdir) / "winp0-sandbox-test.tar.gz"
            remote_sh = Path(tmpdir) / "winp0-verify.sh"
            remote_sh.write_bytes(remote_script_body.encode("utf-8"))
            try:
                subprocess.run(
                    ["git", "archive", "--format=tar.gz", "-o", str(archive_path), "HEAD"],
                    cwd=str(REPO_ROOT),
                    check=True,
                )
                gcloud_env = os.environ.copy()
                gcloud_env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" + gcloud_env.get("PATH", "")
                scp_base = [
                    gcloud_bin,
                    "compute",
                    "scp",
                    "--scp-flag=-O",
                    f"--project={project}",
                    f"--zone={zone}",
                    "--tunnel-through-iap",
                    "--quiet",
                ]
                subprocess.run(
                    [*scp_base, str(archive_path), f"{vm_name}:C:/Gas/winp0-sandbox-test.tar.gz"],
                    env=gcloud_env,
                    check=True,
                )
                subprocess.run(
                    [*scp_base, str(remote_sh), f"{vm_name}:C:/Gas/winp0-verify.sh"],
                    env=gcloud_env,
                    check=True,
                )
                res_ssh = subprocess.run(
                    [
                        gcloud_bin,
                        "compute",
                        "ssh",
                        vm_name,
                        f"--project={project}",
                        f"--zone={zone}",
                        "--tunnel-through-iap",
                        "--quiet",
                        "--ssh-flag=-o",
                        "--ssh-flag=ServerAliveInterval=30",
                        "--ssh-flag=-o",
                        "--ssh-flag=ServerAliveCountMax=40",
                        "--command",
                        '"C:\\Program Files\\Git\\bin\\bash.exe" -lc "bash /c/Gas/winp0-verify.sh"',
                    ],
                    env=gcloud_env,
                    capture_output=True,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                    check=False,
                )
                combined = res_ssh.stdout + "\n" + res_ssh.stderr
                # AC-ASSERT: WINP0_S05_2 Windows Server 2022 sandbox passes P0 checks and 270 bdd-acceptance tests
                self.assertEqual(res_ssh.returncode, 0, combined)
                self.assertIn("Ran 270 tests", combined)
                self.assertIn("OK", combined)
            finally:
                if archive_path.exists():
                    archive_path.unlink()


if __name__ == "__main__":
    unittest.main()
