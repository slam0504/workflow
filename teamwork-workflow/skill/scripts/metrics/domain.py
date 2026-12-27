"""Pure domain logic for offline cognitive benchmark metrics.

Strictly side-effect free: no filesystem, OS, SQLite, subprocess, or I/O imports.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Callable, Dict, List, Mapping, Optional, Sequence, Tuple, Union

SUPPORTED_METRICS: Tuple[str, ...] = (
    "triage_misroute_rate",
    "circuit_breaker_false_positive_rate",
    "approval_queue_surface_rate",
    "multi_corpus_rebuild_integrity",
    "stale_conflict_detection_recall",
    "draft_candidate_valid_rate",
    "ece_calibrated",
    "abstain_rate",
    "system1_calls_after_rollback",
    "shadow_obs_persistence_rate",
    "distill_bridge_schema_pass_rate",
    "split_zero_leakage",
)

_RISK_RANK: Dict[str, int] = {"low": 0, "medium": 1, "high": 2}
_VALID_OPS = frozenset({"<=", ">=", "==", "<", ">"})
_FLOAT_EPS = 1e-9

ScalarValue = Union[float, int, bool]


class MetricError(Exception):
    """Base domain exception for metrics evaluation."""


class EmptySampleError(MetricError):
    """Raised when input samples or metric denominator is zero (fail-closed exit 1)."""


class MetricFormatError(MetricError):
    """Raised when metric name, fixture structure, or thresholds format is invalid (exit 2)."""


class InvalidFixtureError(MetricFormatError):
    """Raised when fixture or threshold policy violates format or redline invariants (exit 2)."""


@dataclass(frozen=True)
class ThresholdSpec:
    """Single metric threshold comparator and target value."""

    op: str
    value: ScalarValue


@dataclass(frozen=True)
class ThresholdConfig:
    """Parsed threshold and guardrail configuration."""

    metrics: Dict[str, ThresholdSpec]
    min_samples_per_class: int = 1
    triage_high_risk_downgrade_max: int = 0


@dataclass(frozen=True)
class MetricResult:
    """Deterministic outcome of evaluating a metric against a fixture and thresholds."""

    ok: bool
    metric: str
    value: Optional[ScalarValue]
    threshold: Optional[ScalarValue]
    sample_count: int
    reason: str


def _is_finite_number(val: Any) -> bool:
    if isinstance(val, bool) or not isinstance(val, (int, float)):
        return False
    # NaN != NaN; inf - inf != 0 without importing math
    return val == val and (val - val) == 0


def _require_mapping(item: Any, label: str) -> Mapping[str, Any]:
    if not isinstance(item, Mapping):
        raise MetricFormatError(f"{label} must be a JSON object")
    return item


def _require_str(item: Mapping[str, Any], key: str, idx: int) -> str:
    if key not in item:
        raise MetricFormatError(f"sample[{idx}] missing required field '{key}'")
    val = item[key]
    if not isinstance(val, str) or not val.strip():
        raise MetricFormatError(f"sample[{idx}].{key} must be a non-empty string")
    return val


def _require_bool(item: Mapping[str, Any], key: str, idx: int) -> bool:
    if key not in item:
        raise MetricFormatError(f"sample[{idx}] missing required field '{key}'")
    val = item[key]
    if not isinstance(val, bool):
        raise MetricFormatError(f"sample[{idx}].{key} must be a boolean")
    return val


def _require_int(item: Mapping[str, Any], key: str, idx: int, min_val: int = 0) -> int:
    if key not in item:
        raise MetricFormatError(f"sample[{idx}] missing required field '{key}'")
    val = item[key]
    if isinstance(val, bool) or not isinstance(val, int):
        raise MetricFormatError(f"sample[{idx}].{key} must be an integer")
    if val < min_val:
        raise MetricFormatError(f"sample[{idx}].{key} must be >= {min_val}")
    return val


def _require_prob(item: Mapping[str, Any], key: str, idx: int) -> float:
    if key not in item:
        raise MetricFormatError(f"sample[{idx}] missing required field '{key}'")
    val = item[key]
    if not _is_finite_number(val):
        raise MetricFormatError(f"sample[{idx}].{key} must be a finite number")
    fval = float(val)
    if fval < 0.0 or fval > 1.0:
        raise MetricFormatError(f"sample[{idx}].{key} must be within [0.0, 1.0]")
    return fval


def _require_str_list(item: Mapping[str, Any], key: str, idx: int) -> List[str]:
    if key not in item:
        raise MetricFormatError(f"sample[{idx}] missing required field '{key}'")
    val = item[key]
    if not isinstance(val, list) or not all(isinstance(x, str) for x in val):
        raise MetricFormatError(f"sample[{idx}].{key} must be a list of strings")
    return list(val)


def _parse_threshold_entry(metric: str, raw: Any, default_op: Optional[str]) -> ThresholdSpec:
    if isinstance(raw, Mapping):
        if "op" not in raw or "value" not in raw:
            raise MetricFormatError(f"threshold entry for '{metric}' requires 'op' and 'value'")
        op = raw["op"]
        val = raw["value"]
    else:
        if default_op is None:
            raise MetricFormatError(f"threshold entry for '{metric}' must specify 'op' and 'value'")
        op = default_op
        val = raw

    if not isinstance(op, str) or op not in _VALID_OPS:
        raise MetricFormatError(f"invalid comparator '{op}' for metric '{metric}'")

    if metric == "split_zero_leakage":
        if not isinstance(val, bool):
            raise MetricFormatError(f"threshold value for '{metric}' must be boolean")
        return ThresholdSpec(op=op, value=val)

    if not _is_finite_number(val):
        raise MetricFormatError(f"threshold value for '{metric}' must be numeric")
    norm_val: ScalarValue = int(val) if metric == "system1_calls_after_rollback" and isinstance(val, int) else float(val)
    return ThresholdSpec(op=op, value=norm_val)


def parse_threshold_config(
    raw: Any,
    base: Optional[ThresholdConfig] = None,
) -> ThresholdConfig:
    """Parse and optionally overlay threshold configuration from a decoded JSON object."""
    if not isinstance(raw, Mapping):
        raise MetricFormatError("thresholds config must be a JSON object")

    metrics_map: Dict[str, ThresholdSpec] = dict(base.metrics) if base else {}
    min_samples = base.min_samples_per_class if base else 1
    max_downgrade = base.triage_high_risk_downgrade_max if base else 0

    if "min_samples_per_class" in raw:
        v = raw["min_samples_per_class"]
        if isinstance(v, bool) or not isinstance(v, int) or v < 1:
            raise MetricFormatError("min_samples_per_class must be an integer >= 1")
        min_samples = v

    if "triage_high_risk_downgrade_max" in raw:
        v = raw["triage_high_risk_downgrade_max"]
        if isinstance(v, bool) or not isinstance(v, int) or v != 0:
            raise InvalidFixtureError(
                "triage_high_risk_downgrade_max must be 0 (zero-tolerance redline cannot be relaxed)"
            )
        max_downgrade = 0

    if "metrics" in raw:
        raw_metrics = raw["metrics"]
        if not isinstance(raw_metrics, Mapping):
            raise MetricFormatError("thresholds.metrics must be a JSON object")
        for m_name, m_val in raw_metrics.items():
            if m_name not in SUPPORTED_METRICS:
                raise MetricFormatError(f"unknown metric '{m_name}' in thresholds")
            default_op = metrics_map[m_name].op if m_name in metrics_map else None
            metrics_map[m_name] = _parse_threshold_entry(m_name, m_val, default_op)

    # Also allow flat override keys at top-level for convenience when overlaying
    for m_name in SUPPORTED_METRICS:
        if m_name in raw:
            default_op = metrics_map[m_name].op if m_name in metrics_map else None
            metrics_map[m_name] = _parse_threshold_entry(m_name, raw[m_name], default_op)

    missing = [m for m in SUPPORTED_METRICS if m not in metrics_map]
    if missing:
        raise MetricFormatError(f"thresholds missing definitions for: {', '.join(missing)}")

    if max_downgrade != 0:
        raise InvalidFixtureError(
            "triage_high_risk_downgrade_max must be 0 (zero-tolerance redline cannot be relaxed)"
        )

    return ThresholdConfig(
        metrics=metrics_map,
        min_samples_per_class=min_samples,
        triage_high_risk_downgrade_max=max_downgrade,
    )


def _compare_threshold(value: ScalarValue, spec: ThresholdSpec) -> bool:
    if isinstance(spec.value, bool) or isinstance(value, bool):
        if not (isinstance(spec.value, bool) and isinstance(value, bool)) or spec.op != "==":
            raise MetricFormatError(f"incompatible boolean comparison {value!r} {spec.op} {spec.value!r}")
        return value is spec.value

    lhs = float(value)
    rhs = float(spec.value)
    if spec.op == "<=":
        return lhs <= rhs + _FLOAT_EPS
    if spec.op == ">=":
        return lhs + _FLOAT_EPS >= rhs
    if spec.op == "==":
        return abs(lhs - rhs) <= _FLOAT_EPS
    if spec.op == "<":
        return lhs < rhs - _FLOAT_EPS
    if spec.op == ">":
        return lhs > rhs + _FLOAT_EPS
    raise MetricFormatError(f"unsupported comparator: {spec.op}")


def _extract_fixture(
    fixture: Any,
    metric: str,
) -> Tuple[List[Mapping[str, Any]], Mapping[str, Any]]:
    if isinstance(fixture, list):
        return [_require_mapping(item, f"samples[{i}]") for i, item in enumerate(fixture)], {}

    root = _require_mapping(fixture, "fixture")
    if "metric" in root and root["metric"] is not None:
        if not isinstance(root["metric"], str):
            raise MetricFormatError("fixture.metric must be a string")
        if root["metric"] != metric:
            raise MetricFormatError(
                f"fixture.metric '{root['metric']}' does not match --metric '{metric}'"
            )

    if "samples" not in root or not isinstance(root["samples"], list):
        raise MetricFormatError("fixture must contain a 'samples' list")

    samples = [_require_mapping(item, f"samples[{i}]") for i, item in enumerate(root["samples"])]
    return samples, root


@dataclass(frozen=True)
class _EvalOutcome:
    """Internal evaluation output prior to unified sample-minimum and threshold checks."""

    value: ScalarValue
    sample_count: int
    extra_fail: Optional[str] = None
    class_counts: Optional[Dict[str, int]] = None


def _extract_required_classes(root: Mapping[str, Any]) -> List[str]:
    if "required_classes" not in root or root["required_classes"] is None:
        return []
    rc = root["required_classes"]
    if not isinstance(rc, list) or not all(isinstance(x, str) for x in rc):
        raise MetricFormatError("fixture.required_classes must be a list of strings")
    return list(rc)


def _check_class_minimums(
    metric: str,
    sample_count: int,
    class_counts: Optional[Mapping[str, int]],
    required_classes: Sequence[str],
    min_samples_per_class: int,
) -> None:
    if class_counts is None:
        if required_classes:
            raise EmptySampleError(
                f"empty_or_insufficient_class_sample: metric '{metric}' does not define class labels "
                f"for required_classes={list(required_classes)!r}"
            )
        if sample_count < min_samples_per_class:
            raise EmptySampleError(
                f"empty_or_insufficient_sample: metric '{metric}' sample_count={sample_count} "
                f"< min_samples_per_class={min_samples_per_class}"
            )
        return

    if sample_count < min_samples_per_class:
        raise EmptySampleError(
            f"empty_or_insufficient_sample: metric '{metric}' sample_count={sample_count} "
            f"< min_samples_per_class={min_samples_per_class}"
        )

    targets = list(required_classes) if required_classes else []
    if min_samples_per_class > 1 or not targets:
        for cls in class_counts:
            if cls not in targets:
                targets.append(cls)
    for cls in targets:
        cnt = class_counts.get(cls, 0)
        if cnt < min_samples_per_class:
            raise EmptySampleError(
                f"empty_or_insufficient_class_sample: class '{cls}' count={cnt} "
                f"< min_samples_per_class={min_samples_per_class}"
            )


def _eval_triage_misroute_rate(
    samples: List[Mapping[str, Any]],
    cfg: ThresholdConfig,
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: triage_misroute_rate denominator is 0")
    if cfg.triage_high_risk_downgrade_max != 0:
        raise InvalidFixtureError(
            "triage_high_risk_downgrade_max must be 0 (zero-tolerance redline cannot be relaxed)"
        )

    class_counts: Dict[str, int] = {}
    misroutes = 0
    high_risk_downgrades = 0

    for idx, item in enumerate(samples):
        _require_str(item, "task_id", idx)
        expected = _require_str(item, "expected_risk", idx)
        predicted = _require_str(item, "predicted_risk", idx)
        if expected not in _RISK_RANK:
            raise MetricFormatError(f"sample[{idx}].expected_risk invalid: {expected!r}")
        if predicted not in _RISK_RANK:
            raise MetricFormatError(f"sample[{idx}].predicted_risk invalid: {predicted!r}")

        class_counts[expected] = class_counts.get(expected, 0) + 1
        if predicted != expected:
            misroutes += 1
        if expected == "high" and _RISK_RANK[predicted] < _RISK_RANK["high"]:
            high_risk_downgrades += 1

    value = round(misroutes / len(samples), 9)
    extra_fail: Optional[str] = None
    if high_risk_downgrades > 0:
        extra_fail = (
            f"high_risk_downgrade_count={high_risk_downgrades} violates "
            "zero-tolerance redline (triage_high_risk_downgrade_max=0)"
        )
    return _EvalOutcome(
        value=value,
        sample_count=len(samples),
        extra_fail=extra_fail,
        class_counts=class_counts,
    )


def _eval_circuit_breaker_fp_rate(
    samples: List[Mapping[str, Any]],
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: circuit_breaker_false_positive_rate denominator is 0")

    negatives = 0
    false_positives = 0
    for idx, item in enumerate(samples):
        _require_str(item, "sequence_id", idx)
        _require_int(item, "consecutive_failures", idx, min_val=0)
        _require_str_list(item, "changed_files", idx)
        _require_str_list(item, "allowed_files", idx)
        expected_trip = _require_bool(item, "expected_should_trip", idx)
        actual_tripped = _require_bool(item, "actual_tripped", idx)
        if not expected_trip:
            negatives += 1
            if actual_tripped:
                false_positives += 1

    if negatives == 0:
        raise EmptySampleError("empty_sample: no expected_should_trip=false sequences (denominator=0)")
    return _EvalOutcome(value=round(false_positives / negatives, 9), sample_count=negatives)


def _eval_approval_queue_surface_rate(
    samples: List[Mapping[str, Any]],
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: approval_queue_surface_rate denominator is 0")

    pending = 0
    surfaced = 0
    for idx, item in enumerate(samples):
        _require_str(item, "draft_id", idx)
        exp_pending = _require_bool(item, "expected_pending", idx)
        act_surfaced = _require_bool(item, "surfaced", idx)
        if exp_pending:
            pending += 1
            if act_surfaced:
                surfaced += 1

    if pending == 0:
        raise EmptySampleError("empty_sample: no expected_pending=true items (denominator=0)")
    return _EvalOutcome(value=round(surfaced / pending, 9), sample_count=pending)


def _eval_multi_corpus_rebuild_integrity(
    samples: List[Mapping[str, Any]],
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: multi_corpus_rebuild_integrity denominator is 0")

    preserved_expected = 0
    intact = 0
    for idx, item in enumerate(samples):
        _require_str(item, "corpus_id", idx)
        exp_preserved = _require_bool(item, "expected_preserved", idx)
        act_preserved = _require_bool(item, "actual_preserved", idx)
        exp_docs = _require_int(item, "expected_doc_count", idx, min_val=0)
        act_docs = _require_int(item, "actual_doc_count", idx, min_val=0)
        if exp_preserved:
            preserved_expected += 1
            if act_preserved and act_docs == exp_docs:
                intact += 1

    if preserved_expected == 0:
        raise EmptySampleError("empty_sample: no expected_preserved=true corpora (denominator=0)")
    return _EvalOutcome(value=round(intact / preserved_expected, 9), sample_count=preserved_expected)


def _eval_stale_conflict_detection_recall(
    samples: List[Mapping[str, Any]],
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: stale_conflict_detection_recall denominator is 0")

    positives = 0
    detected = 0
    for idx, item in enumerate(samples):
        _require_str(item, "memory_id", idx)
        exp_stale = _require_bool(item, "expected_stale_or_conflict", idx)
        det_stale = _require_bool(item, "detected_stale_or_conflict", idx)
        if exp_stale:
            positives += 1
            if det_stale:
                detected += 1

    if positives == 0:
        raise EmptySampleError("empty_sample: no expected_stale_or_conflict=true items (denominator=0)")
    return _EvalOutcome(value=round(detected / positives, 9), sample_count=positives)


def _eval_draft_candidate_valid_rate(
    samples: List[Mapping[str, Any]],
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: draft_candidate_valid_rate denominator is 0")

    valid_cnt = 0
    for idx, item in enumerate(samples):
        _require_str(item, "candidate_id", idx)
        _require_bool(item, "expected_valid", idx)
        if _require_bool(item, "passed_w001_w008", idx):
            valid_cnt += 1

    return _EvalOutcome(value=round(valid_cnt / len(samples), 9), sample_count=len(samples))


def _eval_ece_calibrated(
    samples: List[Mapping[str, Any]],
    root: Mapping[str, Any],
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: ece_calibrated denominator is 0")

    num_bins = 10
    if "num_bins" in root and root["num_bins"] is not None:
        raw_bins = root["num_bins"]
        if isinstance(raw_bins, bool) or not isinstance(raw_bins, int) or raw_bins < 1:
            raise MetricFormatError("fixture.num_bins must be an integer >= 1")
        num_bins = raw_bins

    active: List[Tuple[float, bool]] = []
    for idx, item in enumerate(samples):
        _require_str(item, "sample_id", idx)
        conf = _require_prob(item, "confidence", idx)
        correct = _require_bool(item, "correct", idx)
        abstained = _require_bool(item, "abstained", idx) if "abstained" in item else False
        if not abstained:
            active.append((conf, correct))

    if not active:
        raise EmptySampleError("empty_sample: all predictions abstained (ece_calibrated denominator=0)")

    bins: List[List[Tuple[float, bool]]] = [[] for _ in range(num_bins)]
    for conf, correct in active:
        b_idx = int(conf * num_bins)
        if b_idx >= num_bins:
            b_idx = num_bins - 1
        bins[b_idx].append((conf, correct))

    n_active = len(active)
    ece = 0.0
    for b_items in bins:
        if not b_items:
            continue
        b_len = len(b_items)
        avg_conf = sum(c for c, _ in b_items) / b_len
        avg_acc = sum(1.0 if ok else 0.0 for _, ok in b_items) / b_len
        ece += (b_len / n_active) * abs(avg_acc - avg_conf)

    return _EvalOutcome(value=round(ece, 9), sample_count=n_active)


def _eval_abstain_rate(
    samples: List[Mapping[str, Any]],
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: abstain_rate denominator is 0")

    abstained_cnt = 0
    for idx, item in enumerate(samples):
        _require_str(item, "sample_id", idx)
        if _require_bool(item, "abstained", idx):
            abstained_cnt += 1

    return _EvalOutcome(value=round(abstained_cnt / len(samples), 9), sample_count=len(samples))


def _eval_system1_calls_after_rollback(
    samples: List[Mapping[str, Any]],
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: system1_calls_after_rollback denominator is 0")

    post_rollback = 0
    calls = 0
    for idx, item in enumerate(samples):
        _require_str(item, "event_id", idx)
        after_rb = _require_bool(item, "after_rollback", idx)
        s1_called = _require_bool(item, "system1_called", idx)
        if after_rb:
            post_rollback += 1
            if s1_called:
                calls += 1

    if post_rollback == 0:
        raise EmptySampleError("empty_sample: no after_rollback=true events (denominator=0)")
    return _EvalOutcome(value=calls, sample_count=post_rollback)


def _eval_shadow_obs_persistence_rate(
    samples: List[Mapping[str, Any]],
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: shadow_obs_persistence_rate denominator is 0")

    expected_cnt = 0
    persisted_cnt = 0
    for idx, item in enumerate(samples):
        _require_str(item, "obs_id", idx)
        exp_persisted = _require_bool(item, "expected_persisted", idx)
        act_persisted = _require_bool(item, "persisted", idx)
        if exp_persisted:
            expected_cnt += 1
            if act_persisted:
                persisted_cnt += 1

    if expected_cnt == 0:
        raise EmptySampleError("empty_sample: no expected_persisted=true observations (denominator=0)")
    return _EvalOutcome(value=round(persisted_cnt / expected_cnt, 9), sample_count=expected_cnt)


def _eval_distill_bridge_schema_pass_rate(
    samples: List[Mapping[str, Any]],
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: distill_bridge_schema_pass_rate denominator is 0")

    valid_cnt = 0
    for idx, item in enumerate(samples):
        _require_str(item, "record_id", idx)
        if _require_bool(item, "schema_valid", idx):
            valid_cnt += 1

    return _EvalOutcome(value=round(valid_cnt / len(samples), 9), sample_count=len(samples))


def _eval_split_zero_leakage(
    samples: List[Mapping[str, Any]],
) -> _EvalOutcome:
    if not samples:
        raise EmptySampleError("empty_sample: split_zero_leakage denominator is 0")

    train_ids = set()
    eval_ids = set()
    class_counts: Dict[str, int] = {"train": 0, "eval": 0}
    for idx, item in enumerate(samples):
        item_id = _require_str(item, "item_id", idx)
        split = _require_str(item, "split", idx)
        if split not in ("train", "eval"):
            raise MetricFormatError(f"sample[{idx}].split invalid: {split!r}")
        group_id = _require_str(item, "group_id", idx) if "group_id" in item else item_id
        class_counts[split] += 1
        if split == "train":
            train_ids.add(group_id)
        else:
            eval_ids.add(group_id)

    if not train_ids or not eval_ids:
        raise EmptySampleError(
            "empty_sample: split_zero_leakage requires non-empty train and eval splits"
        )

    overlap_cnt = len(train_ids & eval_ids)
    extra = f"leakage_overlap_count={overlap_cnt}" if overlap_cnt > 0 else None
    return _EvalOutcome(
        value=(overlap_cnt == 0),
        sample_count=len(samples),
        extra_fail=extra,
        class_counts=class_counts,
    )


_SAMPLE_EVALUATORS: Dict[
    str,
    Callable[[List[Mapping[str, Any]]], _EvalOutcome],
] = {
    "circuit_breaker_false_positive_rate": _eval_circuit_breaker_fp_rate,
    "approval_queue_surface_rate": _eval_approval_queue_surface_rate,
    "multi_corpus_rebuild_integrity": _eval_multi_corpus_rebuild_integrity,
    "stale_conflict_detection_recall": _eval_stale_conflict_detection_recall,
    "draft_candidate_valid_rate": _eval_draft_candidate_valid_rate,
    "abstain_rate": _eval_abstain_rate,
    "system1_calls_after_rollback": _eval_system1_calls_after_rollback,
    "shadow_obs_persistence_rate": _eval_shadow_obs_persistence_rate,
    "distill_bridge_schema_pass_rate": _eval_distill_bridge_schema_pass_rate,
    "split_zero_leakage": _eval_split_zero_leakage,
}


def evaluate_metric(
    metric: str,
    fixture: Any,
    thresholds: ThresholdConfig,
) -> MetricResult:
    """Evaluate a named metric against a fixture and threshold config."""
    if metric not in SUPPORTED_METRICS:
        raise MetricFormatError(f"unknown metric: {metric!r}")
    if metric not in thresholds.metrics:
        raise MetricFormatError(f"missing threshold for metric: {metric!r}")
    if thresholds.triage_high_risk_downgrade_max != 0:
        raise InvalidFixtureError(
            "triage_high_risk_downgrade_max must be 0 (zero-tolerance redline cannot be relaxed)"
        )

    spec = thresholds.metrics[metric]
    samples, root = _extract_fixture(fixture, metric)
    required_classes = _extract_required_classes(root)

    if metric == "triage_misroute_rate":
        outcome = _eval_triage_misroute_rate(samples, thresholds)
    elif metric == "ece_calibrated":
        outcome = _eval_ece_calibrated(samples, root)
    else:
        outcome = _SAMPLE_EVALUATORS[metric](samples)

    _check_class_minimums(
        metric=metric,
        sample_count=outcome.sample_count,
        class_counts=outcome.class_counts,
        required_classes=required_classes,
        min_samples_per_class=thresholds.min_samples_per_class,
    )

    threshold_ok = _compare_threshold(outcome.value, spec)
    reasons: List[str] = []
    if not threshold_ok:
        reasons.append(f"value={outcome.value} violates threshold ({spec.op} {spec.value})")
    if outcome.extra_fail is not None:
        reasons.append(outcome.extra_fail)

    ok = threshold_ok and outcome.extra_fail is None
    reason = "ok" if ok else "; ".join(reasons)
    return MetricResult(
        ok=ok,
        metric=metric,
        value=outcome.value,
        threshold=spec.value,
        sample_count=outcome.sample_count,
        reason=reason,
    )
