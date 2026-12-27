#!/usr/bin/env python3
"""CLI outer layer for evaluating offline cognitive metrics against thresholds.json."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, Optional, Sequence

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from domain import (  # noqa: E402
    SUPPORTED_METRICS,
    EmptySampleError,
    MetricFormatError,
    evaluate_metric,
    parse_threshold_config,
)

DEFAULT_THRESHOLDS_PATH = SCRIPT_DIR.parents[1] / "config" / "thresholds.json"


class _CliArgError(Exception):
    """Raised when CLI arguments fail validation (exit 2)."""


class _JsonArgumentParser(argparse.ArgumentParser):
    """ArgumentParser that raises _CliArgError instead of printing plain text."""

    def error(self, message: str) -> None:
        raise _CliArgError(message)


def _emit_json(
    *,
    ok: bool,
    metric: Optional[str],
    value: Any,
    threshold: Any,
    sample_count: int,
    reason: str,
) -> None:
    payload: Dict[str, Any] = {
        "gate": "metrics-runner",
        "ok": ok,
        "metric": metric,
        "value": value,
        "threshold": threshold,
        "sample_count": sample_count,
        "reason": reason,
    }
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")


def _load_json_file(path: Path, label: str) -> Any:
    if not path.is_file():
        raise MetricFormatError(f"{label} file not found: {path}")
    try:
        raw_text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise MetricFormatError(f"failed to read {label} file {path}: {exc}") from exc
    try:
        return json.loads(raw_text)
    except json.JSONDecodeError as exc:
        raise MetricFormatError(f"invalid JSON in {label} file {path}: {exc}") from exc


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = _JsonArgumentParser(
        prog="runner.py",
        description="Evaluate offline cognitive benchmark metrics.",
    )
    parser.add_argument("--metric", required=True, help="Metric name to evaluate.")
    parser.add_argument("--fixture", required=True, help="Path to offline fixture JSON.")
    parser.add_argument(
        "--thresholds",
        default=None,
        help="Optional override thresholds JSON path.",
    )

    metric_name: Optional[str] = None
    try:
        args = parser.parse_args(list(argv) if argv is not None else None)
        metric_name = args.metric
        if metric_name not in SUPPORTED_METRICS:
            raise MetricFormatError(f"unknown metric: {metric_name!r}")

        default_raw = _load_json_file(DEFAULT_THRESHOLDS_PATH, "default thresholds")
        threshold_cfg = parse_threshold_config(default_raw)

        if args.thresholds is not None:
            override_raw = _load_json_file(Path(args.thresholds), "override thresholds")
            threshold_cfg = parse_threshold_config(override_raw, base=threshold_cfg)

        fixture_raw = _load_json_file(Path(args.fixture), "fixture")
        result = evaluate_metric(metric_name, fixture_raw, threshold_cfg)
        _emit_json(
            ok=result.ok,
            metric=result.metric,
            value=result.value,
            threshold=result.threshold,
            sample_count=result.sample_count,
            reason=result.reason,
        )
        return 0 if result.ok else 1
    except EmptySampleError as exc:
        _emit_json(
            ok=False,
            metric=metric_name,
            value=None,
            threshold=None,
            sample_count=0,
            reason=str(exc),
        )
        return 1
    except (_CliArgError, MetricFormatError) as exc:
        _emit_json(
            ok=False,
            metric=metric_name,
            value=None,
            threshold=None,
            sample_count=0,
            reason=str(exc),
        )
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
