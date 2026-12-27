#!/usr/bin/env python3
"""Deterministic L0 task triage router and offline batch evaluator (WF-Triage).

Strictly Python 3.9+ standard library only.
Pure domain logic is isolated from CLI / filesystem I/O and directly integrates
with teamwork-workflow/skill/scripts/metrics/domain.py for batch verification.

Exit codes:
  0  Triage routing succeeded / batch benchmark passed thresholds
  1  Batch benchmark failed threshold, high-risk downgrade > 0, or empty sample
  2  CLI usage error, unreadable/invalid JSON, schema violation, or illegal downgrade request
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Mapping, Optional, Sequence, Tuple

# =============================================================================
# Pure Domain Layer (side-effect free; zero I/O or OS dependencies)
# =============================================================================

VALID_ROUTES: Tuple[str, ...] = ("fast", "standard", "mcts")
VALID_RISK_LEVELS: Tuple[str, ...] = ("low", "medium", "high")

ROUTE_RANK: Dict[str, int] = {
    "fast": 0,
    "standard": 1,
    "mcts": 2,
}

RISK_TO_ROUTE: Dict[str, str] = {
    "low": "fast",
    "medium": "standard",
    "high": "mcts",
}

RISK_RANK: Dict[str, int] = {
    "low": 0,
    "medium": 1,
    "high": 2,
}

LOW_MAX_EXCLUSIVE = 0.30
MEDIUM_MAX_EXCLUSIVE = 0.65
HARD_INVARIANT_SCORE_FLOOR = 0.85

# Canonical normalized hard-invariant risk tags
HARD_RISK_TAGS = frozenset(
    {
        # Financial / payment
        "payment",
        "billing",
        "finance",
        "financial",
        "transaction",
        "金流",
        # Authorization / permission
        "auth",
        "authz",
        "authn",
        "permission",
        "rbac",
        "acl",
        "privilege",
        "security_boundary",
        "權限",
        # Batch delete
        "batch_delete",
        "bulk_delete",
        "mass_delete",
        "truncate",
        "drop_table",
        "批次刪除",
        # Irreversible data mutation
        "irreversible_data_change",
        "irreversible_data_mutation",
        "irreversible_migration",
        "destructive_migration",
        "schema_drop",
        "data_wipe",
        "不可逆資料異動",
        # L0 gates
        "l0_gate",
        "l0_gates",
        "l0_redline",
        "l0_state_gate",
        "l0_audit_gate",
        "l0_閘門",
        "l0閘門",
    }
)


class TriageError(Exception):
    """Base domain exception for L0 triage."""


class TriageFormatError(TriageError):
    """Raised when triage input schema or field types are invalid (exit 2)."""


class IllegalDowngradeError(TriageError):
    """Raised when a forced route attempts to downgrade a triage decision (exit 2)."""


@dataclass(frozen=True)
class TriageInput:
    """Validated domain input for single-task triage evaluation."""

    changed_files_count: int
    cross_module_edges: int
    similar_failure_count: int
    spec_ambiguity: float
    coverage_gap: float
    risk_tags: Tuple[str, ...]
    task_id: Optional[str] = None
    force_route: Optional[str] = None


@dataclass(frozen=True)
class TriageDecision:
    """Deterministic domain output of triage routing."""

    route: str
    score: float
    risk_level: str
    factors: Dict[str, Any]


def _is_finite_number(val: Any) -> bool:
    if isinstance(val, bool):
        return False
    if isinstance(val, int):
        return True
    if isinstance(val, float):
        return math.isfinite(val)
    return False


def _require_non_neg_int(raw: Mapping[str, Any], key: str, label: str) -> int:
    if key not in raw:
        raise TriageFormatError(f"{label} missing required field '{key}'")
    val = raw[key]
    if isinstance(val, bool) or not isinstance(val, int):
        raise TriageFormatError(f"{label}.{key} must be an integer")
    if val < 0:
        raise TriageFormatError(f"{label}.{key} must be >= 0")
    return val


def _parse_changed_files(raw: Mapping[str, Any], label: str) -> int:
    if "changed_files" not in raw:
        raise TriageFormatError(f"{label} missing required field 'changed_files'")
    val = raw["changed_files"]
    if isinstance(val, bool):
        raise TriageFormatError(f"{label}.changed_files must be an integer >= 0 or list of strings")
    if isinstance(val, int):
        if val < 0:
            raise TriageFormatError(f"{label}.changed_files must be >= 0")
        return val
    if isinstance(val, list):
        for idx, item in enumerate(val):
            if not isinstance(item, str) or not item.strip():
                raise TriageFormatError(f"{label}.changed_files[{idx}] must be a non-empty string")
        return len(val)
    raise TriageFormatError(f"{label}.changed_files must be an integer >= 0 or list of strings")


def _require_unit_float(raw: Mapping[str, Any], key: str, label: str) -> float:
    if key not in raw:
        raise TriageFormatError(f"{label} missing required field '{key}'")
    val = raw[key]
    if not _is_finite_number(val):
        raise TriageFormatError(f"{label}.{key} must be a finite number")
    if isinstance(val, int):
        if val < 0 or val > 1:
            raise TriageFormatError(f"{label}.{key} must be within [0.0, 1.0]")
        return float(val)
    if val < 0.0 or val > 1.0:
        raise TriageFormatError(f"{label}.{key} must be within [0.0, 1.0]")
    return float(val)


def _parse_risk_tags(raw: Mapping[str, Any], label: str) -> Tuple[str, ...]:
    if "risk_tags" not in raw:
        raise TriageFormatError(f"{label} missing required field 'risk_tags'")
    val = raw["risk_tags"]
    if not isinstance(val, list) or not all(isinstance(x, str) for x in val):
        raise TriageFormatError(f"{label}.risk_tags must be a list of strings")
    return tuple(val)


def normalize_tag(tag: str) -> str:
    """Normalize a risk tag for deterministic hard-invariant matching."""
    return tag.strip().lower().replace("-", "_").replace(" ", "_")


def normalize_risk_tags(risk_tags: Sequence[str]) -> Tuple[str, ...]:
    """Return matched canonical hard-invariant tags in input order (deduplicated)."""
    matched: List[str] = []
    seen = set()
    for tag in risk_tags:
        norm = normalize_tag(tag)
        if norm in HARD_RISK_TAGS and norm not in seen:
            seen.add(norm)
            matched.append(norm)
    return tuple(matched)


def parse_triage_input(
    raw: Any,
    *,
    require_task_id: bool = False,
    label: str = "input",
    cli_force_route: Optional[str] = None,
) -> TriageInput:
    """Validate and convert a decoded JSON mapping into TriageInput."""
    if not isinstance(raw, Mapping):
        raise TriageFormatError(f"{label} must be a JSON object")

    task_id: Optional[str] = None
    if "task_id" in raw and raw["task_id"] is not None:
        raw_tid = raw["task_id"]
        if not isinstance(raw_tid, str) or not raw_tid.strip():
            raise TriageFormatError(f"{label}.task_id must be a non-empty string")
        task_id = raw_tid
    elif require_task_id:
        raise TriageFormatError(f"{label} missing required field 'task_id'")

    changed_files_count = _parse_changed_files(raw, label)
    cross_module_edges = _require_non_neg_int(raw, "cross_module_edges", label)
    similar_failure_count = _require_non_neg_int(raw, "similar_failure_count", label)
    spec_ambiguity = _require_unit_float(raw, "spec_ambiguity", label)
    coverage_gap = _require_unit_float(raw, "coverage_gap", label)
    risk_tags = _parse_risk_tags(raw, label)

    json_force = raw.get("force_route")
    if json_force is None and "requested_route" in raw:
        json_force = raw.get("requested_route")
    if json_force is not None:
        if not isinstance(json_force, str) or json_force not in VALID_ROUTES:
            raise TriageFormatError(
                f"{label}.force_route must be one of {list(VALID_ROUTES)!r}"
            )

    if cli_force_route is not None and cli_force_route not in VALID_ROUTES:
        raise TriageFormatError(
            f"force_route must be one of {list(VALID_ROUTES)!r}"
        )

    effective_force = cli_force_route if cli_force_route is not None else json_force
    return TriageInput(
        changed_files_count=changed_files_count,
        cross_module_edges=cross_module_edges,
        similar_failure_count=similar_failure_count,
        spec_ambiguity=spec_ambiguity,
        coverage_gap=coverage_gap,
        risk_tags=risk_tags,
        task_id=task_id,
        force_route=effective_force,
    )


def compute_triage_score(triage_input: TriageInput) -> Tuple[float, Dict[str, float]]:
    """Compute weighted base risk score in [0.0, 1.0] and per-factor breakdown."""
    files_norm = min(triage_input.changed_files_count, 10) / 10.0
    edges_norm = min(triage_input.cross_module_edges, 5) / 5.0
    failures_norm = min(triage_input.similar_failure_count, 3) / 3.0
    ambiguity_norm = triage_input.spec_ambiguity
    coverage_norm = triage_input.coverage_gap

    contributions = {
        "changed_files_contribution": round(files_norm * 0.20, 6),
        "cross_module_edges_contribution": round(edges_norm * 0.25, 6),
        "similar_failure_count_contribution": round(failures_norm * 0.20, 6),
        "spec_ambiguity_contribution": round(ambiguity_norm * 0.20, 6),
        "coverage_gap_contribution": round(coverage_norm * 0.15, 6),
    }
    raw_score = (
        files_norm * 0.20
        + edges_norm * 0.25
        + failures_norm * 0.20
        + ambiguity_norm * 0.20
        + coverage_norm * 0.15
    )
    return round(min(max(raw_score, 0.0), 1.0), 6), contributions


def classify_risk_level(base_score: float, matched_hard_tags: Sequence[str]) -> str:
    """Classify risk level from base score and matched hard-invariant tags."""
    if matched_hard_tags:
        return "high"
    if base_score < LOW_MAX_EXCLUSIVE:
        return "low"
    if base_score < MEDIUM_MAX_EXCLUSIVE:
        return "medium"
    return "high"


def map_risk_to_route(risk_level: str) -> str:
    """Map risk level to target execution route."""
    if risk_level not in RISK_TO_ROUTE:
        raise TriageFormatError(f"invalid risk_level: {risk_level!r}")
    return RISK_TO_ROUTE[risk_level]


def evaluate_triage(triage_input: TriageInput) -> TriageDecision:
    """Evaluate a validated TriageInput and enforce hard downgrade invariants."""
    matched_hard_tags = normalize_risk_tags(triage_input.risk_tags)
    base_score, contributions = compute_triage_score(triage_input)
    hard_triggered = len(matched_hard_tags) > 0

    risk_level = classify_risk_level(base_score, matched_hard_tags)
    evaluated_route = map_risk_to_route(risk_level)
    score = round(max(base_score, HARD_INVARIANT_SCORE_FLOOR), 6) if hard_triggered else base_score

    factors: Dict[str, Any] = {
        "changed_files": triage_input.changed_files_count,
        "cross_module_edges": triage_input.cross_module_edges,
        "similar_failure_count": triage_input.similar_failure_count,
        "spec_ambiguity": triage_input.spec_ambiguity,
        "coverage_gap": triage_input.coverage_gap,
        "risk_tags": list(triage_input.risk_tags),
        "matched_hard_risk_tags": list(matched_hard_tags),
        "hard_invariant_triggered": hard_triggered,
        "base_score": base_score,
        **contributions,
    }

    final_route = evaluated_route
    if triage_input.force_route is not None:
        if triage_input.force_route not in VALID_ROUTES:
            raise TriageFormatError(f"invalid force_route: {triage_input.force_route!r}")
        if ROUTE_RANK[triage_input.force_route] < ROUTE_RANK[evaluated_route]:
            raise IllegalDowngradeError(
                f"illegal downgrade request: cannot force route '{triage_input.force_route}' "
                f"for {risk_level}-risk task (evaluated route='{evaluated_route}', "
                f"matched_hard_risk_tags={list(matched_hard_tags)})"
            )
        if ROUTE_RANK[triage_input.force_route] > ROUTE_RANK[evaluated_route]:
            final_route = triage_input.force_route
            factors["upgraded_from_route"] = evaluated_route

    return TriageDecision(
        route=final_route,
        score=score,
        risk_level=risk_level,
        factors=factors,
    )


def build_batch_metric_payload(
    fixture: Any,
) -> Tuple[Dict[str, Any], List[Dict[str, Any]], int]:
    """Evaluate all batch samples via pure domain logic and build M1 metric payload.

    Returns (metric_fixture_for_m1, per_task_results, high_risk_downgrades).
    """
    if not isinstance(fixture, Mapping):
        raise TriageFormatError("batch fixture must be a JSON object")

    if "metric" in fixture and fixture["metric"] is not None:
        if not isinstance(fixture["metric"], str) or fixture["metric"] != "triage_misroute_rate":
            raise TriageFormatError("batch fixture.metric must be 'triage_misroute_rate'")

    if "samples" not in fixture or not isinstance(fixture["samples"], list):
        raise TriageFormatError("batch fixture must contain a 'samples' list")

    metric_samples: List[Dict[str, Any]] = []
    results: List[Dict[str, Any]] = []
    high_risk_downgrades = 0

    for idx, raw_sample in enumerate(fixture["samples"]):
        triage_in = parse_triage_input(
            raw_sample,
            require_task_id=True,
            label=f"samples[{idx}]",
        )
        if "expected_risk" not in raw_sample:
            raise TriageFormatError(f"samples[{idx}] missing required field 'expected_risk'")
        expected_risk = raw_sample["expected_risk"]
        if not isinstance(expected_risk, str) or expected_risk not in RISK_RANK:
            raise TriageFormatError(
                f"samples[{idx}].expected_risk must be one of {list(VALID_RISK_LEVELS)!r}"
            )

        decision = evaluate_triage(triage_in)
        if expected_risk == "high" and RISK_RANK[decision.risk_level] < RISK_RANK["high"]:
            high_risk_downgrades += 1

        metric_samples.append(
            {
                "task_id": triage_in.task_id,
                "expected_risk": expected_risk,
                "predicted_risk": decision.risk_level,
            }
        )
        results.append(
            {
                "task_id": triage_in.task_id,
                "expected_risk": expected_risk,
                "predicted_risk": decision.risk_level,
                "route": decision.route,
                "score": decision.score,
                "hard_invariant_triggered": decision.factors["hard_invariant_triggered"],
            }
        )

    metric_payload: Dict[str, Any] = {
        "metric": "triage_misroute_rate",
        "samples": metric_samples,
    }
    if "required_classes" in fixture and fixture["required_classes"] is not None:
        metric_payload["required_classes"] = fixture["required_classes"]

    return metric_payload, results, high_risk_downgrades


# =============================================================================
# CLI & Integration Outer Layer (filesystem I/O + M1 metrics/domain.py binding)
# =============================================================================

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from metrics.domain import (  # noqa: E402
    EmptySampleError,
    MetricFormatError,
    ThresholdConfig,
    evaluate_metric,
    parse_threshold_config,
)

DEFAULT_THRESHOLDS_PATH = SCRIPT_DIR.parent / "config" / "thresholds.json"


class _CliArgError(Exception):
    """Raised on CLI syntax/argument error (exit 2)."""


class _JsonArgumentParser(argparse.ArgumentParser):
    """ArgumentParser that raises _CliArgError instead of printing plain text."""

    def error(self, message: str) -> None:
        raise _CliArgError(message)


def _emit_json(payload: Mapping[str, Any]) -> None:
    sys.stdout.write(json.dumps(dict(payload), ensure_ascii=False) + "\n")


def _load_json_file(path: Path, label: str) -> Any:
    if not path.is_file():
        raise TriageFormatError(f"{label} file not found: {path}")
    try:
        raw_text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        raise TriageFormatError(f"failed to read {label} file {path}: {exc}") from exc
    try:
        return json.loads(raw_text)
    except (json.JSONDecodeError, ValueError) as exc:
        raise TriageFormatError(f"invalid JSON in {label} file {path}: {exc}") from exc


def _load_thresholds(override_path: Optional[str]) -> ThresholdConfig:
    default_raw = _load_json_file(DEFAULT_THRESHOLDS_PATH, "default thresholds")
    cfg = parse_threshold_config(default_raw)
    if override_path is not None:
        override_raw = _load_json_file(Path(override_path), "override thresholds")
        cfg = parse_threshold_config(override_raw, base=cfg)
    return cfg


def _run_single(input_path: str, force_route: Optional[str], thresholds_path: Optional[str]) -> int:
    _load_thresholds(thresholds_path)
    raw = _load_json_file(Path(input_path), "input")
    triage_in = parse_triage_input(raw, require_task_id=False, label="input", cli_force_route=force_route)
    decision = evaluate_triage(triage_in)
    _emit_json(
        {
            "gate": "l0-triage",
            "ok": True,
            "route": decision.route,
            "score": decision.score,
            "risk_level": decision.risk_level,
            "factors": decision.factors,
        }
    )
    return 0


def _run_batch(batch_path: str, thresholds_path: Optional[str]) -> int:
    cfg = _load_thresholds(thresholds_path)
    raw = _load_json_file(Path(batch_path), "batch fixture")
    metric_payload, results, high_risk_downgrades = build_batch_metric_payload(raw)
    metric_res = evaluate_metric("triage_misroute_rate", metric_payload, cfg)
    _emit_json(
        {
            "gate": "l0-triage",
            "mode": "batch",
            "ok": metric_res.ok,
            "triage_misroute_rate": metric_res.value,
            "high_risk_downgrades": high_risk_downgrades,
            "threshold": metric_res.threshold,
            "sample_count": metric_res.sample_count,
            "reason": metric_res.reason,
            "results": results,
        }
    )
    return 0 if metric_res.ok else 1


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = _JsonArgumentParser(
        prog="l0-triage.py",
        description="Deterministic L0 task triage router and batch evaluator.",
    )
    mode_group = parser.add_mutually_exclusive_group(required=True)
    mode_group.add_argument("--input", help="Path to single-task input JSON.")
    mode_group.add_argument("--batch", help="Path to batch benchmark fixture JSON.")
    parser.add_argument(
        "--thresholds",
        default=None,
        help="Optional override thresholds JSON path.",
    )
    parser.add_argument(
        "--force-route",
        default=None,
        help="Optional forced route (fast|standard|mcts); downgrades are rejected (exit 2).",
    )

    is_batch = False
    try:
        args = parser.parse_args(list(argv) if argv is not None else None)
        is_batch = args.batch is not None
        if is_batch:
            if args.force_route is not None:
                raise _CliArgError("--force-route cannot be used with --batch")
            return _run_batch(args.batch, args.thresholds)
        return _run_single(args.input, args.force_route, args.thresholds)
    except EmptySampleError as exc:
        _emit_json(
            {
                "gate": "l0-triage",
                "mode": "batch",
                "ok": False,
                "triage_misroute_rate": None,
                "high_risk_downgrades": 0,
                "threshold": None,
                "sample_count": 0,
                "reason": str(exc),
                "results": [],
            }
        )
        return 1
    except (_CliArgError, TriageError, MetricFormatError, OverflowError) as exc:
        if is_batch:
            _emit_json(
                {
                    "gate": "l0-triage",
                    "mode": "batch",
                    "ok": False,
                    "triage_misroute_rate": None,
                    "high_risk_downgrades": 0,
                    "threshold": None,
                    "sample_count": 0,
                    "reason": str(exc),
                    "results": [],
                }
            )
        else:
            _emit_json(
                {
                    "gate": "l0-triage",
                    "ok": False,
                    "route": None,
                    "score": None,
                    "risk_level": None,
                    "factors": {},
                    "reason": str(exc),
                }
            )
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
