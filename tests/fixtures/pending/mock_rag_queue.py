#!/usr/bin/env python3
"""Offline mock rag_queue.py CLI fixture for M8 four-state testing (pure stdlib)."""

from __future__ import annotations

import argparse
import json
import os
import sys


def main() -> int:
    parser = argparse.ArgumentParser(prog="mock_rag_queue.py")
    sub = parser.add_subparsers(dest="command")
    p_list = sub.add_parser("list")
    p_list.add_argument("--profile", default="starter")
    p_list.add_argument("--staging-dir", default=None)
    p_list.add_argument("--corpus-root", default=None)

    args = parser.parse_args()
    if args.command != "list":
        sys.stderr.write("error: only list supported\n")
        return 64

    mode = os.environ.get("MOCK_PENDING_MODE") or args.profile or "count_3"

    if mode == "count_3":
        sys.stdout.write(
            json.dumps(
                {
                    "ok": True,
                    "role": "queue",
                    "payload": {
                        "command": "list",
                        "profile": args.profile,
                        "staging_dir": args.staging_dir or "staging",
                        "pending_count": 3,
                    },
                }
            )
            + "\n"
        )
        return 0

    if mode == "zero":
        sys.stdout.write(
            json.dumps(
                {
                    "ok": True,
                    "role": "queue",
                    "payload": {
                        "command": "list",
                        "profile": args.profile,
                        "staging_dir": args.staging_dir or "staging",
                        "pending_count": 0,
                    },
                }
            )
            + "\n"
        )
        return 0

    if mode == "staging_unavailable":
        sys.stdout.write(
            json.dumps(
                {
                    "ok": False,
                    "role": "queue",
                    "payload": {
                        "command": "list",
                        "profile": args.profile,
                        "staging_dir": args.staging_dir or "staging",
                        "error": "STAGING_DIR_UNAVAILABLE",
                        "message": "staging directory does not exist",
                    },
                }
            )
            + "\n"
        )
        return 1

    if mode == "query_fail_with_zero":
        sys.stdout.write(
            json.dumps(
                {
                    "ok": False,
                    "role": "queue",
                    "payload": {
                        "command": "list",
                        "error": "CORPUS_ROOT_REQUIRED",
                        "pending_count": 0,
                    },
                }
            )
            + "\n"
        )
        return 1

    if mode == "exit_2_fail":
        sys.stderr.write("fatal queue failure\n")
        return 2

    if mode == "ok_false_zero":
        sys.stdout.write(
            json.dumps(
                {
                    "ok": False,
                    "role": "queue",
                    "payload": {"pending_count": 0},
                }
            )
            + "\n"
        )
        return 0

    if mode == "malformed_json":
        sys.stdout.write("{not-valid-json\n")
        return 0

    if mode == "empty_out":
        return 0

    if mode == "missing_count":
        sys.stdout.write(json.dumps({"ok": True, "role": "queue", "payload": {}}) + "\n")
        return 0

    if mode == "null_count":
        sys.stdout.write(
            json.dumps({"ok": True, "role": "queue", "payload": {"pending_count": None}})
            + "\n"
        )
        return 0

    if mode == "bool_count":
        sys.stdout.write(
            json.dumps({"ok": True, "role": "queue", "payload": {"pending_count": True}})
            + "\n"
        )
        return 0

    if mode == "float_count":
        sys.stdout.write(
            json.dumps({"ok": True, "role": "queue", "payload": {"pending_count": 1.5}})
            + "\n"
        )
        return 0

    if mode == "str_count":
        sys.stdout.write(
            json.dumps({"ok": True, "role": "queue", "payload": {"pending_count": "0"}})
            + "\n"
        )
        return 0

    if mode == "negative_count":
        sys.stdout.write(
            json.dumps({"ok": True, "role": "queue", "payload": {"pending_count": -2}})
            + "\n"
        )
        return 0

    sys.stderr.write(f"unknown MOCK_PENDING_MODE: {mode}\n")
    return 64


if __name__ == "__main__":
    raise SystemExit(main())
