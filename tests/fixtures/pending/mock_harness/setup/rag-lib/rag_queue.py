#!/usr/bin/env python3
"""Offline mock WORKFLOW_RAG_HARNESS_ROOT/setup/rag-lib/rag_queue.py fixture."""

from __future__ import annotations

import json
import sys


def main() -> int:
    if len(sys.argv) < 2 or sys.argv[1] != "list":
        return 64
    sys.stdout.write(
        json.dumps(
            {
                "ok": True,
                "role": "queue",
                "payload": {
                    "command": "list",
                    "source": "mock_harness_root",
                    "pending_count": 5,
                },
            }
        )
        + "\n"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
