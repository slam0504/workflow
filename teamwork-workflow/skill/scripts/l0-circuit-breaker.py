#!/usr/bin/env python3
"""Deterministic L0 implementation micro-loop circuit breaker (2A recommend-only).

Architecture:
  1. Pure Domain State Machine (zero I/O imports; operates only on plain data).
  2. CLI Outer Layer (JSON file I/O, thresholds override, .scratch/ trace guard).

Exit codes:
  0  Not tripped (state closed/half-open, recommended_action="continue") or batch pass
  1  Tripped (state open, should_trip=true, recommended_action="abort_replan|escalate_mcts")
     or batch threshold/empty-sample fail-closed failure
  2  CLI usage error, missing/malformed JSON, invalid schema, or trace_out escape
"""

from __future__ import annotations

from dataclasses import dataclass, field
import posixpath
import re
from typing import Any, Dict, List, Mapping, Optional, Pattern, Sequence, Tuple

# ============================================================================
# Pure Domain Layer (No I/O, No filesystem, No subprocess, No sys/os)
# ============================================================================

DEFAULT_FAILURE_THRESHOLD = 3
DEFAULT_FP_RATE_THRESHOLD = 0.05
DEFAULT_SAME_ERROR_REPEAT_THRESHOLD = 2
DEFAULT_SAME_ERROR_WINDOW_SIZE = 4
DEFAULT_NO_PROGRESS_ROUNDS_THRESHOLD = 2

STATE_CLOSED = "closed"
STATE_OPEN = "open"
STATE_HALF_OPEN = "half-open"
VALID_STATES = (STATE_CLOSED, STATE_OPEN, STATE_HALF_OPEN)

ACTION_CONTINUE = "continue"
ACTION_ABORT_REPLAN = "abort_replan"
ACTION_ESCALATE_MCTS = "escalate_mcts"

_WINDOWS_DRIVE_RE = re.compile(r"^[A-Za-z]:")


class BreakerFormatError(ValueError):
    """Raised when configuration, input payload, or fixture schema is invalid (exit 2)."""


class BreakerEmptySampleError(ValueError):
    """Raised when batch samples, negative denominator, or observations are missing (fail-closed exit 1)."""


@dataclass(frozen=True)
class SpinConfig:
    same_error_repeat_threshold: int = DEFAULT_SAME_ERROR_REPEAT_THRESHOLD
    same_error_window_size: int = DEFAULT_SAME_ERROR_WINDOW_SIZE
    no_progress_rounds_threshold: int = DEFAULT_NO_PROGRESS_ROUNDS_THRESHOLD


@dataclass(frozen=True)
class SpinDecision:
    reasons: Tuple[str, ...] = field(default_factory=tuple)
    error_window: Tuple[Optional[str], ...] = field(default_factory=tuple)
    last_diff_fingerprint: Optional[str] = None
    no_progress_streak: int = 0
    active_spin_reasons: Tuple[str, ...] = field(default_factory=tuple)


@dataclass(frozen=True)
class BreakerConfig:
    failure_threshold: int = DEFAULT_FAILURE_THRESHOLD
    fp_rate_threshold: float = DEFAULT_FP_RATE_THRESHOLD
    spin: SpinConfig = field(default_factory=SpinConfig)


@dataclass(frozen=True)
class BreakerDecision:
    state: str
    should_trip: bool
    recommended_action: str
    executed_abort: bool
    consecutive_failures: int
    previous_trips: int
    reasons: Tuple[str, ...] = field(default_factory=tuple)
    scope_violations: Tuple[str, ...] = field(default_factory=tuple)
    error_window: Tuple[Optional[str], ...] = field(default_factory=tuple)
    last_diff_fingerprint: Optional[str] = None
    no_progress_streak: int = 0
    active_spin_reasons: Tuple[str, ...] = field(default_factory=tuple)


def _require_bool_value(value: Any, field_name: str) -> bool:
    if not isinstance(value, bool):
        raise BreakerFormatError(f"{field_name} must be a boolean")
    return value


def _require_int_value(value: Any, field_name: str, *, min_value: int = 0) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < min_value:
        raise BreakerFormatError(f"{field_name} must be an integer >= {min_value}")
    return value


def _require_str_list(value: Any, field_name: str) -> List[str]:
    if not isinstance(value, list) or not all(isinstance(x, str) for x in value):
        raise BreakerFormatError(f"{field_name} must be a list of strings")
    return list(value)


def parse_breaker_thresholds(
    raw: Any,
    base: Optional[BreakerConfig] = None,
) -> BreakerConfig:
    """Parse thresholds.json (or partial override) into pure BreakerConfig."""
    if not isinstance(raw, Mapping):
        raise BreakerFormatError("thresholds config must be a JSON object")

    failure_threshold = base.failure_threshold if base else DEFAULT_FAILURE_THRESHOLD
    fp_rate_threshold = base.fp_rate_threshold if base else DEFAULT_FP_RATE_THRESHOLD
    spin_cfg = base.spin if base else SpinConfig()

    if "circuit_breaker_consecutive_failures" in raw:
        failure_threshold = _require_int_value(
            raw["circuit_breaker_consecutive_failures"],
            "circuit_breaker_consecutive_failures",
            min_value=1,
        )

    if "spin_detection" in raw:
        spin_raw = raw["spin_detection"]
        if not isinstance(spin_raw, Mapping):
            raise BreakerFormatError("thresholds.spin_detection must be an object")
        same_error_repeat = spin_cfg.same_error_repeat_threshold
        same_error_window = spin_cfg.same_error_window_size
        no_progress_rounds = spin_cfg.no_progress_rounds_threshold
        if "same_error_repeat_threshold" in spin_raw:
            same_error_repeat = _require_int_value(
                spin_raw["same_error_repeat_threshold"],
                "spin_detection.same_error_repeat_threshold",
                min_value=1,
            )
        if "same_error_window_size" in spin_raw:
            same_error_window = _require_int_value(
                spin_raw["same_error_window_size"],
                "spin_detection.same_error_window_size",
                min_value=1,
            )
        if "no_progress_rounds_threshold" in spin_raw:
            no_progress_rounds = _require_int_value(
                spin_raw["no_progress_rounds_threshold"],
                "spin_detection.no_progress_rounds_threshold",
                min_value=1,
            )
        spin_cfg = SpinConfig(
            same_error_repeat_threshold=same_error_repeat,
            same_error_window_size=same_error_window,
            no_progress_rounds_threshold=no_progress_rounds,
        )

    if "metrics" in raw:
        metrics = raw["metrics"]
        if not isinstance(metrics, Mapping):
            raise BreakerFormatError("thresholds.metrics must be an object")
        if "circuit_breaker_false_positive_rate" in metrics:
            entry = metrics["circuit_breaker_false_positive_rate"]
            if not isinstance(entry, Mapping) or "value" not in entry:
                raise BreakerFormatError(
                    "metrics.circuit_breaker_false_positive_rate must define value"
                )
            val = entry["value"]
            if isinstance(val, bool) or not isinstance(val, (int, float)):
                raise BreakerFormatError(
                    "metrics.circuit_breaker_false_positive_rate.value must be numeric"
                )
            if val < 0.0 or val > 1.0:
                raise BreakerFormatError(
                    "metrics.circuit_breaker_false_positive_rate.value must be in [0, 1]"
                )
            fp_rate_threshold = float(val)

    return BreakerConfig(
        failure_threshold=failure_threshold,
        fp_rate_threshold=fp_rate_threshold,
        spin=spin_cfg,
    )


def normalize_repo_path(raw_path: str) -> Tuple[Optional[str], Optional[str]]:
    """Normalize a workspace-relative path and reject traversal/absolute escapes."""
    if not isinstance(raw_path, str):
        return None, "invalid_path_type"
    if not raw_path or not raw_path.strip():
        return None, "invalid_empty_path"
    if "\x00" in raw_path:
        return None, "invalid_nul_byte"
    if "\n" in raw_path or "\r" in raw_path:
        return None, "invalid_control_char"

    slash_path = raw_path.replace("\\", "/")
    if slash_path.startswith("/") or _WINDOWS_DRIVE_RE.match(slash_path):
        return None, f"absolute_path_forbidden:{raw_path}"

    norm = posixpath.normpath(slash_path)
    if norm in (".", "..") or norm.startswith("../"):
        return None, f"path_traversal_escape:{raw_path}"

    return norm, None


def _compile_glob_pattern(norm_pattern: str) -> Pattern[str]:
    """Compile a normalized repo-relative pattern into a segment-aware regex."""
    regex_parts: List[str] = ["^"]
    i = 0
    n = len(norm_pattern)
    while i < n:
        if norm_pattern.startswith("**/", i):
            regex_parts.append("(?:.+/)?")
            i += 3
        elif norm_pattern.startswith("/**", i) and i + 3 == n:
            regex_parts.append("/.*")
            i += 3
        elif norm_pattern.startswith("**", i):
            regex_parts.append(".*")
            i += 2
        elif norm_pattern[i] == "*":
            regex_parts.append("[^/]*")
            i += 1
        elif norm_pattern[i] == "?":
            regex_parts.append("[^/]")
            i += 1
        else:
            regex_parts.append(re.escape(norm_pattern[i]))
            i += 1
    regex_parts.append(r"\Z")
    return re.compile("".join(regex_parts))


def _compile_allowed_patterns(allowed_files: Sequence[str]) -> List[Pattern[str]]:
    compiled: List[Pattern[str]] = []
    for raw_pat in allowed_files:
        if not isinstance(raw_pat, str) or not raw_pat.strip():
            raise BreakerFormatError("allowed_files entries must be non-empty strings")
        is_dir_prefix = raw_pat.replace("\\", "/").endswith("/")
        norm_pat, err = normalize_repo_path(raw_pat)
        if err or norm_pat is None:
            raise BreakerFormatError(f"invalid allowed_files pattern {raw_pat!r}: {err}")
        if is_dir_prefix:
            norm_pat = f"{norm_pat}/**"
        compiled.append(_compile_glob_pattern(norm_pat))
    return compiled


def check_scope_violations(
    changed_files: Sequence[str],
    allowed_files: Optional[Sequence[str]],
) -> Tuple[List[str], List[str]]:
    """Return (violation_reasons, violating_paths) after strict normalization."""
    compiled_allowed = (
        _compile_allowed_patterns(allowed_files) if allowed_files is not None else None
    )
    reasons: List[str] = []
    bad_paths: List[str] = []

    for raw_file in changed_files:
        norm_path, err = normalize_repo_path(raw_file)
        if err or norm_path is None:
            reasons.append(err or f"invalid_path:{raw_file}")
            bad_paths.append(str(raw_file))
            continue
        if compiled_allowed is not None:
            if not any(pat.fullmatch(norm_path) for pat in compiled_allowed):
                reasons.append(f"scope_out_of_bounds:{norm_path}")
                bad_paths.append(norm_path)

    return reasons, bad_paths


def _parse_optional_nonempty_str(value: Any, field_name: str) -> Optional[str]:
    if value is None:
        return None
    if not isinstance(value, str):
        raise BreakerFormatError(f"{field_name} must be a string or null")
    if not value.strip():
        return None
    return value


def detect_spin(
    *,
    error_window: Sequence[Optional[str]] = (),
    error_signature: Optional[str] = None,
    outcome: Optional[str] = None,
    last_diff_fingerprint: Optional[str] = None,
    no_progress_streak: int = 0,
    diff_fingerprint: Optional[str] = None,
    config: Optional[SpinConfig] = None,
) -> SpinDecision:
    """Pure spin detection over sliding error-signature window and consecutive diff fingerprints."""
    spin_cfg = config or SpinConfig()
    norm_err = _parse_optional_nonempty_str(error_signature, "error_signature")
    norm_diff = _parse_optional_nonempty_str(diff_fingerprint, "diff_fingerprint")
    prev_diff = _parse_optional_nonempty_str(last_diff_fingerprint, "last_diff_fingerprint")
    streak = _require_int_value(no_progress_streak, "no_progress_streak", min_value=0)

    slot_err = norm_err if outcome == "failure" else None
    next_window = (tuple(error_window) + (slot_err,))[-spin_cfg.same_error_window_size :]

    reasons: List[str] = []
    if slot_err is not None:
        repeat_count = sum(1 for item in next_window if item == slot_err)
        if repeat_count >= spin_cfg.same_error_repeat_threshold:
            reasons.append(
                f"same_error_signature_repeat:{repeat_count}>={spin_cfg.same_error_repeat_threshold}"
            )

    if norm_diff is not None:
        if prev_diff == norm_diff:
            next_streak = streak + 1
        else:
            next_streak = 1
        next_last_diff: Optional[str] = norm_diff
        if next_streak >= spin_cfg.no_progress_rounds_threshold:
            reasons.append(
                f"no_progress_rounds:{next_streak}>={spin_cfg.no_progress_rounds_threshold}"
            )
    else:
        next_last_diff = None
        next_streak = 0

    return SpinDecision(
        reasons=tuple(reasons),
        error_window=next_window,
        last_diff_fingerprint=next_last_diff,
        no_progress_streak=next_streak,
    )


def _parse_outcome(payload: Mapping[str, Any]) -> Optional[str]:
    for key in ("outcome", "result", "status"):
        if key in payload and payload[key] is not None:
            outcome = payload[key]
            if outcome not in ("success", "failure"):
                raise BreakerFormatError(
                    f"{key} must be 'success' or 'failure', got {outcome!r}"
                )
            return outcome
    if "success" in payload and payload["success"] is not None:
        ok = _require_bool_value(payload["success"], "success")
        return "success" if ok else "failure"
    return None


def _append_unique_reasons(reasons: List[str], extra: Sequence[str]) -> None:
    """Append reasons in order while skipping duplicates."""
    for item in extra:
        if item not in reasons:
            reasons.append(item)


def step_circuit_breaker(
    *,
    state: str = STATE_CLOSED,
    consecutive_failures: int = 0,
    changed_files: Sequence[str] = (),
    allowed_files: Optional[Sequence[str]] = None,
    config: Optional[BreakerConfig] = None,
    outcome: Optional[str] = None,
    cooldown_elapsed: bool = False,
    previous_trips: int = 0,
    escalate_hint: bool = False,
    error_signature: Optional[str] = None,
    diff_fingerprint: Optional[str] = None,
    error_window: Sequence[Optional[str]] = (),
    last_diff_fingerprint: Optional[str] = None,
    no_progress_streak: int = 0,
    active_spin_reasons: Sequence[str] = (),
) -> BreakerDecision:
    """Pure state-machine transition for one snapshot or event."""
    if state not in VALID_STATES:
        raise BreakerFormatError(f"invalid state {state!r}; expected one of {VALID_STATES}")
    cfg = config or BreakerConfig()
    failures = _require_int_value(consecutive_failures, "consecutive_failures", min_value=0)
    prev_trips = _require_int_value(previous_trips, "previous_trips", min_value=0)
    if outcome is not None and outcome not in ("success", "failure"):
        raise BreakerFormatError(f"invalid outcome {outcome!r}")

    scope_reasons, scope_paths = check_scope_violations(changed_files, allowed_files)
    reasons: List[str] = list(scope_reasons)
    half_open_failed = False
    next_error_window: Tuple[Optional[str], ...] = tuple(error_window)
    next_last_diff: Optional[str] = last_diff_fingerprint
    next_streak: int = _require_int_value(
        no_progress_streak, "no_progress_streak", min_value=0
    )
    next_active_spin_reasons: Tuple[str, ...] = tuple(active_spin_reasons)
    if not all(isinstance(r, str) for r in next_active_spin_reasons):
        raise BreakerFormatError("active_spin_reasons must contain only strings")

    if state == STATE_CLOSED:
        if outcome == "success":
            failures = 0
        elif outcome == "failure":
            failures += 1

        if failures >= cfg.failure_threshold:
            reasons.append(
                f"consecutive_failures_threshold_reached:{failures}>={cfg.failure_threshold}"
            )

        spin_decision = detect_spin(
            error_window=next_error_window,
            error_signature=error_signature,
            outcome=outcome,
            last_diff_fingerprint=next_last_diff,
            no_progress_streak=next_streak,
            diff_fingerprint=diff_fingerprint,
            config=cfg.spin,
        )
        next_error_window = spin_decision.error_window
        next_last_diff = spin_decision.last_diff_fingerprint
        next_streak = spin_decision.no_progress_streak
        reasons.extend(spin_decision.reasons)
        next_active_spin_reasons = spin_decision.reasons

        if reasons:
            next_state = STATE_OPEN
            should_trip = True
        else:
            next_state = STATE_CLOSED
            should_trip = False

    elif state == STATE_OPEN:
        if cooldown_elapsed:
            if scope_reasons or outcome == "failure":
                if outcome == "failure":
                    failures += 1
                    reasons.append("half_open_probe_failed")
                _append_unique_reasons(reasons, next_active_spin_reasons)
                half_open_failed = True
                next_state = STATE_OPEN
                should_trip = True
            elif outcome == "success":
                failures = 0
                next_state = STATE_CLOSED
                should_trip = False
                next_error_window = ()
                next_last_diff = None
                next_streak = 0
                next_active_spin_reasons = ()
            else:
                next_state = STATE_HALF_OPEN
                should_trip = False
        else:
            reasons.append("circuit_already_open")
            _append_unique_reasons(reasons, next_active_spin_reasons)
            next_state = STATE_OPEN
            should_trip = True

    else:  # STATE_HALF_OPEN
        if scope_reasons or outcome == "failure":
            if outcome == "failure":
                failures += 1
                reasons.append("half_open_probe_failed")
            _append_unique_reasons(reasons, next_active_spin_reasons)
            half_open_failed = True
            next_state = STATE_OPEN
            should_trip = True
        elif outcome == "success":
            failures = 0
            next_state = STATE_CLOSED
            should_trip = False
            next_error_window = ()
            next_last_diff = None
            next_streak = 0
            next_active_spin_reasons = ()
        else:
            if failures >= cfg.failure_threshold:
                reasons.append(
                    f"consecutive_failures_threshold_reached:{failures}>={cfg.failure_threshold}"
                )
                _append_unique_reasons(reasons, next_active_spin_reasons)
                half_open_failed = True
                next_state = STATE_OPEN
                should_trip = True
            else:
                next_state = STATE_HALF_OPEN
                should_trip = False

    if not should_trip:
        recommended_action = ACTION_CONTINUE
        next_trips = prev_trips
    else:
        should_escalate = (
            bool(scope_reasons)
            or half_open_failed
            or prev_trips >= 1
            or failures >= cfg.failure_threshold * 2
            or escalate_hint
        )
        recommended_action = (
            ACTION_ESCALATE_MCTS if should_escalate else ACTION_ABORT_REPLAN
        )
        next_trips = prev_trips + (1 if state != STATE_OPEN or half_open_failed else 0)

    return BreakerDecision(
        state=next_state,
        should_trip=should_trip,
        recommended_action=recommended_action,
        executed_abort=False,  # 2A invariant: never auto-executes abort
        consecutive_failures=failures,
        previous_trips=next_trips,
        reasons=tuple(reasons),
        scope_violations=tuple(scope_paths),
        error_window=next_error_window,
        last_diff_fingerprint=next_last_diff,
        no_progress_streak=next_streak,
        active_spin_reasons=next_active_spin_reasons,
    )


def _evaluate_input_payload_with_trace(
    payload: Any,
    config: BreakerConfig,
) -> Tuple[str, BreakerDecision, Optional[int]]:
    """Evaluate a single --input JSON payload and return (seq_id, decision, first_trip_round)."""
    if not isinstance(payload, Mapping):
        raise BreakerFormatError("input payload must be a JSON object")

    seq_id = payload.get("sequence_id", "default")
    if not isinstance(seq_id, str) or not seq_id.strip():
        raise BreakerFormatError("sequence_id must be a non-empty string when provided")

    initial_state = payload.get("state", STATE_CLOSED)
    if not isinstance(initial_state, str):
        raise BreakerFormatError("state must be a string")

    initial_failures = _require_int_value(
        payload.get("consecutive_failures", 0), "consecutive_failures", min_value=0
    )
    previous_trips = _require_int_value(
        payload.get("previous_trips", 0), "previous_trips", min_value=0
    )
    escalate_hint = _require_bool_value(
        payload.get("escalate_hint", False), "escalate_hint"
    )
    top_allowed: Optional[List[str]] = None
    if "allowed_files" in payload and payload["allowed_files"] is not None:
        top_allowed = _require_str_list(payload["allowed_files"], "allowed_files")

    if "events" in payload and payload["events"] is not None:
        events = payload["events"]
        if not isinstance(events, list):
            raise BreakerFormatError("events must be a non-empty list when provided")
        if not events:
            raise BreakerEmptySampleError("missing_observation: events list is empty")
        decision = BreakerDecision(
            state=initial_state,
            should_trip=(initial_state == STATE_OPEN),
            recommended_action=(
                ACTION_ABORT_REPLAN if initial_state == STATE_OPEN else ACTION_CONTINUE
            ),
            executed_abort=False,
            consecutive_failures=initial_failures,
            previous_trips=previous_trips,
        )
        first_trip_round: Optional[int] = None
        for idx, ev in enumerate(events):
            if not isinstance(ev, Mapping):
                raise BreakerFormatError(f"events[{idx}] must be a JSON object")
            has_ev_changed = "changed_files" in ev and ev["changed_files"] is not None
            has_ev_failures = (
                "consecutive_failures" in ev and ev["consecutive_failures"] is not None
            )
            ev_outcome = _parse_outcome(ev)
            ev_error_sig = _parse_optional_nonempty_str(
                ev.get("error_signature"), f"events[{idx}].error_signature"
            )
            ev_diff_fp = _parse_optional_nonempty_str(
                ev.get("diff_fingerprint"), f"events[{idx}].diff_fingerprint"
            )
            cooldown = _require_bool_value(
                ev.get("cooldown_elapsed", False), f"events[{idx}].cooldown_elapsed"
            )
            has_cooldown_probe = cooldown is True and decision.state == STATE_OPEN
            has_ev_spin = ev_error_sig is not None or ev_diff_fp is not None
            if not (
                ev_outcome is not None
                or has_ev_changed
                or has_ev_failures
                or has_cooldown_probe
                or has_ev_spin
            ):
                raise BreakerEmptySampleError(
                    f"missing_observation: events[{idx}] lacks observational fields"
                )
            ev_changed = (
                _require_str_list(ev["changed_files"], f"events[{idx}].changed_files")
                if has_ev_changed
                else []
            )
            ev_failures = (
                _require_int_value(
                    ev["consecutive_failures"],
                    f"events[{idx}].consecutive_failures",
                    min_value=0,
                )
                if has_ev_failures
                else decision.consecutive_failures
            )
            ev_allowed = (
                _require_str_list(ev["allowed_files"], f"events[{idx}].allowed_files")
                if "allowed_files" in ev and ev["allowed_files"] is not None
                else top_allowed
            )
            ev_escalate = _require_bool_value(
                ev.get("escalate_hint", escalate_hint), f"events[{idx}].escalate_hint"
            )
            decision = step_circuit_breaker(
                state=decision.state,
                consecutive_failures=ev_failures,
                changed_files=ev_changed,
                allowed_files=ev_allowed,
                config=config,
                outcome=ev_outcome,
                cooldown_elapsed=cooldown,
                previous_trips=decision.previous_trips,
                escalate_hint=ev_escalate,
                error_signature=ev_error_sig,
                diff_fingerprint=ev_diff_fp,
                error_window=decision.error_window,
                last_diff_fingerprint=decision.last_diff_fingerprint,
                no_progress_streak=decision.no_progress_streak,
                active_spin_reasons=decision.active_spin_reasons,
            )
            if first_trip_round is None and decision.should_trip:
                first_trip_round = idx + 1
        return seq_id.strip(), decision, first_trip_round

    has_consecutive_failures = (
        "consecutive_failures" in payload
        and payload["consecutive_failures"] is not None
    )
    has_changed_files = (
        "changed_files" in payload and payload["changed_files"] is not None
    )
    outcome = _parse_outcome(payload)
    top_error_sig = _parse_optional_nonempty_str(
        payload.get("error_signature"), "error_signature"
    )
    top_diff_fp = _parse_optional_nonempty_str(
        payload.get("diff_fingerprint"), "diff_fingerprint"
    )
    has_spin_obs = top_error_sig is not None or top_diff_fp is not None
    if not (
        has_consecutive_failures
        or has_changed_files
        or outcome is not None
        or has_spin_obs
    ):
        raise BreakerEmptySampleError(
            "missing_observation: input lacks events or snapshot observational fields"
        )

    changed_files = (
        _require_str_list(payload["changed_files"], "changed_files")
        if has_changed_files
        else []
    )
    cooldown = _require_bool_value(
        payload.get("cooldown_elapsed", False), "cooldown_elapsed"
    )
    decision = step_circuit_breaker(
        state=initial_state,
        consecutive_failures=initial_failures,
        changed_files=changed_files,
        allowed_files=top_allowed,
        config=config,
        outcome=outcome,
        cooldown_elapsed=cooldown,
        previous_trips=previous_trips,
        escalate_hint=escalate_hint,
        error_signature=top_error_sig,
        diff_fingerprint=top_diff_fp,
    )
    return seq_id.strip(), decision, (1 if decision.should_trip else None)


def evaluate_input_payload(
    payload: Any,
    config: BreakerConfig,
) -> Tuple[str, BreakerDecision]:
    """Evaluate a single --input JSON payload (snapshot or event sequence)."""
    seq_id, decision, _ = _evaluate_input_payload_with_trace(payload, config)
    return seq_id, decision


def evaluate_batch_payload(
    fixture: Any,
    config: BreakerConfig,
) -> Dict[str, Any]:
    """Evaluate a batch fixture of sequences against the pure breaker domain."""
    if not isinstance(fixture, Mapping):
        raise BreakerFormatError("batch fixture must be a JSON object")
    if "samples" not in fixture or not isinstance(fixture["samples"], list):
        raise BreakerFormatError("batch fixture must contain a 'samples' array")

    samples = fixture["samples"]
    if not samples:
        raise BreakerEmptySampleError(
            "empty_sample: circuit breaker batch samples is empty"
        )

    has_expected = any(
        isinstance(item, Mapping) and "expected_should_trip" in item for item in samples
    )
    negatives = 0
    positives = 0
    true_positives = 0
    false_positives = 0
    false_negatives = 0
    total_baseline_rounds = 0
    total_executed_rounds = 0
    tripped_items: List[Dict[str, Any]] = []
    all_reasons: List[str] = []
    all_scope_violations: List[str] = []
    any_escalate = False

    for idx, item in enumerate(samples):
        if not isinstance(item, Mapping):
            raise BreakerFormatError(f"samples[{idx}] must be a JSON object")
        seq_id, decision, first_trip_round = _evaluate_input_payload_with_trace(
            item, config
        )

        if decision.should_trip:
            tripped_items.append(
                {
                    "sequence_id": seq_id,
                    "state": decision.state,
                    "recommended_action": decision.recommended_action,
                    "reasons": list(decision.reasons),
                    "scope_violations": list(decision.scope_violations),
                }
            )
            all_reasons.extend(f"{seq_id}:{r}" for r in decision.reasons)
            all_scope_violations.extend(decision.scope_violations)
            if decision.recommended_action == ACTION_ESCALATE_MCTS:
                any_escalate = True

        if has_expected:
            if "expected_should_trip" not in item:
                raise BreakerFormatError(
                    f"samples[{idx}] missing 'expected_should_trip'"
                )
            expected = _require_bool_value(
                item["expected_should_trip"], f"samples[{idx}].expected_should_trip"
            )
            if not expected:
                negatives += 1
                if decision.should_trip:
                    false_positives += 1
            else:
                positives += 1
                baseline_rounds = (
                    len(item["events"])
                    if "events" in item and isinstance(item["events"], list)
                    else 1
                )
                total_baseline_rounds += baseline_rounds
                if decision.should_trip:
                    true_positives += 1
                    executed_rounds = (
                        first_trip_round
                        if first_trip_round is not None
                        else baseline_rounds
                    )
                else:
                    false_negatives += 1
                    executed_rounds = baseline_rounds
                total_executed_rounds += executed_rounds

    if has_expected:
        if negatives == 0:
            raise BreakerEmptySampleError(
                "empty_sample: no expected_should_trip=false sequences (denominator=0)"
            )
        fp_rate = round(false_positives / negatives, 9)
        spin_recall = round(true_positives / positives, 9) if positives > 0 else None
        wasted_reduction = (
            round(
                (total_baseline_rounds - total_executed_rounds) / total_baseline_rounds,
                9,
            )
            if positives > 0 and total_baseline_rounds > 0
            else None
        )
        ok = (fp_rate <= config.fp_rate_threshold) and (false_negatives == 0)
        batch_reasons: List[str] = []
        if fp_rate > config.fp_rate_threshold:
            batch_reasons.append(
                f"false_positive_rate_exceeded:{fp_rate}>{config.fp_rate_threshold}"
            )
        if false_negatives > 0:
            batch_reasons.append(f"false_negative_count:{false_negatives}>0")
        return {
            "mode": "batch",
            "ok": ok,
            "state": STATE_OPEN if not ok else STATE_CLOSED,
            "should_trip": not ok,
            "recommended_action": (
                ACTION_CONTINUE
                if ok
                else (ACTION_ESCALATE_MCTS if any_escalate else ACTION_ABORT_REPLAN)
            ),
            "executed_abort": False,
            "sample_count": len(samples),
            "negative_count": negatives,
            "positive_count": positives,
            "false_positive_count": false_positives,
            "false_positive_rate": fp_rate,
            "spin_detection_recall": spin_recall,
            "wasted_round_reduction": wasted_reduction,
            "threshold": config.fp_rate_threshold,
            "false_negative_count": false_negatives,
            "reasons": batch_reasons if batch_reasons else [],
            "tripped_sequences": tripped_items,
            "scope_violations": all_scope_violations,
        }

    any_tripped = bool(tripped_items)
    return {
        "mode": "batch",
        "ok": not any_tripped,
        "state": STATE_OPEN if any_tripped else STATE_CLOSED,
        "should_trip": any_tripped,
        "recommended_action": (
            ACTION_CONTINUE
            if not any_tripped
            else (ACTION_ESCALATE_MCTS if any_escalate else ACTION_ABORT_REPLAN)
        ),
        "executed_abort": False,
        "sample_count": len(samples),
        "spin_detection_recall": None,
        "wasted_round_reduction": None,
        "reasons": all_reasons,
        "tripped_sequences": tripped_items,
        "scope_violations": all_scope_violations,
    }


# ============================================================================
# CLI & I/O Outer Layer
# ============================================================================

import argparse  # noqa: E402
from datetime import datetime, timezone  # noqa: E402
import json  # noqa: E402
from pathlib import Path  # noqa: E402
import sys  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
DEFAULT_THRESHOLDS_PATH = SCRIPT_DIR.parent / "config" / "thresholds.json"
DEFAULT_SCRATCH_SUBDIR = "circuit-breaker"


class _CliArgError(Exception):
    """Raised when CLI arguments or trace path fail validation (exit 2)."""


class _JsonArgumentParser(argparse.ArgumentParser):
    def error(self, message: str) -> None:
        raise _CliArgError(message)


def _load_json_file(path: Path, label: str) -> Any:
    if not path.is_file():
        raise _CliArgError(f"{label} file not found: {path}")
    try:
        raw_text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise _CliArgError(f"failed to read {label} file {path}: {exc}") from exc
    try:
        return json.loads(raw_text)
    except json.JSONDecodeError as exc:
        raise _CliArgError(f"invalid JSON in {label} file {path}: {exc}") from exc


def _resolve_safe_trace_path(trace_out: Optional[str], seq_id: str) -> Path:
    """Ensure trace output path strictly stays inside <REPO_ROOT>/.scratch/."""
    scratch_root = (REPO_ROOT / ".scratch").resolve()

    if trace_out is None:
        safe_id = re.sub(r"[^A-Za-z0-9._-]+", "_", seq_id).strip("._") or "default"
        candidate = REPO_ROOT / ".scratch" / DEFAULT_SCRATCH_SUBDIR / f"trace-{safe_id}.json"
    else:
        if not trace_out.strip() or "\x00" in trace_out:
            raise _CliArgError(f"invalid --trace-out path: {trace_out!r}")
        raw_path = Path(trace_out)
        if raw_path.is_absolute():
            candidate = raw_path
        else:
            candidate = (Path.cwd() / raw_path)

    # Check raw segments for /tmp or /private/tmp prefix before resolving too
    candidate_str = str(candidate)
    if candidate_str == "/tmp" or candidate_str.startswith("/tmp/") or candidate_str.startswith("/private/tmp/"):
        raise _CliArgError(f"--trace-out forbidden outside .scratch/: {trace_out}")

    resolved = candidate.resolve()
    if resolved == scratch_root or not resolved.is_relative_to(scratch_root):
        raise _CliArgError(
            f"--trace-out escapes .scratch/ boundary ({scratch_root}): {trace_out}"
        )
    return resolved


def _write_negative_trace(
    trace_path: Path,
    payload: Mapping[str, Any],
) -> str:
    trace_path.parent.mkdir(parents=True, exist_ok=True)
    trace_path.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    return trace_path.resolve().relative_to(REPO_ROOT.resolve()).as_posix()


def _build_negative_constraints(
    reasons: Sequence[str],
    scope_violations: Sequence[str],
    threshold: int,
    consecutive_failures: int,
) -> List[Dict[str, Any]]:
    constraints: List[Dict[str, Any]] = []
    if consecutive_failures >= threshold:
        constraints.append(
            {
                "kind": "consecutive_failure_limit",
                "detail": f"consecutive_failures={consecutive_failures} >= threshold={threshold}",
            }
        )
    if scope_violations:
        constraints.append(
            {
                "kind": "scope_out_of_bounds",
                "detail": "disallowed or escaping changed_files detected",
                "avoid_paths": list(scope_violations),
            }
        )
    for reason in reasons:
        if reason.startswith("path_traversal_escape:") or reason.startswith("absolute_path_forbidden:"):
            constraints.append(
                {
                    "kind": "path_traversal",
                    "detail": reason,
                }
            )
        elif reason.startswith("same_error_signature_repeat:") or reason.startswith("no_progress_rounds:"):
            constraints.append(
                {
                    "kind": "spin_detection",
                    "detail": reason,
                }
            )
    return constraints


def _emit_json(payload: Mapping[str, Any]) -> None:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = _JsonArgumentParser(
        prog="l0-circuit-breaker.py",
        description="Deterministic L0 circuit breaker gate (2A recommend-only).",
    )
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--input", default=None, help="Path to single state/events JSON.")
    group.add_argument("--batch", default=None, help="Path to batch fixture JSON.")
    parser.add_argument(
        "--trace-out",
        default=None,
        help="Optional trace output path (strictly confined to .scratch/).",
    )
    parser.add_argument(
        "--thresholds",
        default=None,
        help="Optional override thresholds JSON path.",
    )

    try:
        args = parser.parse_args(list(argv) if argv is not None else None)

        # Validate --trace-out upfront so invalid paths always fail with exit 2
        if args.trace_out is not None:
            _resolve_safe_trace_path(args.trace_out, "check")

        default_raw = _load_json_file(DEFAULT_THRESHOLDS_PATH, "default thresholds")
        config = parse_breaker_thresholds(default_raw)
        if args.thresholds is not None:
            override_raw = _load_json_file(Path(args.thresholds), "override thresholds")
            config = parse_breaker_thresholds(override_raw, base=config)

        if args.input is not None:
            input_raw = _load_json_file(Path(args.input), "input")
            seq_id, decision = evaluate_input_payload(input_raw, config)

            trace_rel: Optional[str] = None
            if decision.should_trip:
                target_trace = _resolve_safe_trace_path(args.trace_out, seq_id)
                trace_doc = {
                    "gate": "l0-circuit-breaker",
                    "sequence_id": seq_id,
                    "timestamp_utc": datetime.now(timezone.utc).isoformat(),
                    "state": decision.state,
                    "should_trip": decision.should_trip,
                    "recommended_action": decision.recommended_action,
                    "executed_abort": False,
                    "consecutive_failures": decision.consecutive_failures,
                    "failure_threshold": config.failure_threshold,
                    "reasons": list(decision.reasons),
                    "scope_violations": list(decision.scope_violations),
                    "negative_constraints": _build_negative_constraints(
                        decision.reasons,
                        decision.scope_violations,
                        config.failure_threshold,
                        decision.consecutive_failures,
                    ),
                }
                trace_rel = _write_negative_trace(target_trace, trace_doc)

            out = {
                "gate": "l0-circuit-breaker",
                "ok": not decision.should_trip,
                "state": decision.state,
                "should_trip": decision.should_trip,
                "recommended_action": decision.recommended_action,
                "executed_abort": False,
                "consecutive_failures": decision.consecutive_failures,
                "reasons": list(decision.reasons),
                "trace_path": trace_rel,
            }
            _emit_json(out)
            return 1 if decision.should_trip else 0

        # --batch mode
        batch_raw = _load_json_file(Path(args.batch), "batch fixture")
        batch_res = evaluate_batch_payload(batch_raw, config)

        trace_rel = None
        if batch_res["should_trip"]:
            target_trace = _resolve_safe_trace_path(args.trace_out, "batch")
            trace_doc = {
                "gate": "l0-circuit-breaker",
                "mode": "batch",
                "timestamp_utc": datetime.now(timezone.utc).isoformat(),
                "state": batch_res["state"],
                "should_trip": True,
                "recommended_action": batch_res["recommended_action"],
                "executed_abort": False,
                "reasons": batch_res["reasons"],
                "scope_violations": batch_res["scope_violations"],
                "tripped_sequences": batch_res["tripped_sequences"],
            }
            trace_rel = _write_negative_trace(target_trace, trace_doc)

        out = {
            "gate": "l0-circuit-breaker",
            **batch_res,
            "trace_path": trace_rel,
        }
        _emit_json(out)
        return 0 if batch_res["ok"] else 1

    except BreakerEmptySampleError as exc:
        _emit_json(
            {
                "gate": "l0-circuit-breaker",
                "ok": False,
                "state": STATE_OPEN,
                "should_trip": True,
                "recommended_action": ACTION_ABORT_REPLAN,
                "executed_abort": False,
                "reasons": [str(exc)],
                "trace_path": None,
            }
        )
        return 1
    except (_CliArgError, BreakerFormatError) as exc:
        _emit_json(
            {
                "gate": "l0-circuit-breaker",
                "ok": False,
                "state": None,
                "should_trip": False,
                "recommended_action": None,
                "executed_abort": False,
                "reasons": [str(exc)],
                "trace_path": None,
            }
        )
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
