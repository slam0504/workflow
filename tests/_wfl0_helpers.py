"""Shared test helpers for workflow-l0-gates BDD acceptance tests."""

from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Dict, Optional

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
        "AC_RUN_DIR",
    ):
        env.pop(key, None)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    if overrides:
        env.update(overrides)
    return env
