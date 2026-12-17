"""Shared test helpers for sandbox-subtask-compat BDD acceptance tests."""

from __future__ import annotations

import json
import os
import subprocess
from pathlib import Path
from typing import Dict, List, Optional

REPO_ROOT = Path(__file__).resolve().parent.parent


def record_data_source(case_id: str, test_id: str, mode: str, detail: str) -> None:
    """Append a data-source usage record to $AC_RUN_DIR/data-sources.jsonl if set."""
    run_dir = os.environ.get("AC_RUN_DIR")
    if not run_dir:
        return
    row = {"case": case_id, "test": test_id, "mode": mode, "detail": detail}
    with (Path(run_dir) / "data-sources.jsonl").open(
        "a", encoding="utf-8", newline="\n"
    ) as fh:
        fh.write(json.dumps(row, ensure_ascii=False) + "\n")


def clean_subprocess_env(overrides: Optional[Dict[str, str]] = None) -> Dict[str, str]:
    """Return an isolated subprocess env with PYTHONDONTWRITEBYTECODE=1."""
    env = os.environ.copy()
    for key in (
        "WORKFLOW_LANG",
        "WORKFLOW_HOME",
        "WORKFLOW_CONFIG",
        "WORKFLOW_ISOLATION",
        "WORKFLOW_INLINE_BUDGET",
        "WORKFLOW_SKILLS_DIR_AGY",
        "WORKFLOW_SKILLS_DIR_CLAUDE",
        "WORKFLOW_SKILLS_DIR_CODEX",
        "WORKFLOW_RAG_HARNESS_ROOT",
        "WORKFLOW_RAG_DB",
        "WORKFLOW_AC_ROOT",
        "WORKFLOW_AC_PYTHON",
        "WORKFLOW_AC_CONFIG_DIR",
        "WORKFLOW_AC_LOCAL_CONFIG",
        "XDG_CONFIG_HOME",
        "AC_RUN_DIR",
    ):
        env.pop(key, None)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    if overrides:
        env.update(overrides)
    return env


def run_bash(
    args: List[str],
    cwd: Optional[Path] = None,
    env_overrides: Optional[Dict[str, str]] = None,
) -> subprocess.CompletedProcess[str]:
    """Run /bin/bash with isolated environment and UTF-8 capture."""
    return subprocess.run(
        ["/bin/bash", *args],
        cwd=str(cwd or REPO_ROOT),
        env=clean_subprocess_env(env_overrides),
        text=True,
        encoding="utf-8",
        errors="replace",
        capture_output=True,
        check=False,
    )
