#!/usr/bin/env python3
"""Deterministic L0 routing telemetry domain validation and read/write CLI (WFRT).

Architecture:
  1. Pure Domain Layer (zero I/O imports; operates only on plain data).
  2. CLI & I/O Outer Layer (strict path isolation, dir_fd + O_NOFOLLOW I/O, JSONL CLI).

Exit codes:
  0  Validation/write passed, breaker closed, or summarize succeeded (available / zero / unavailable)
  1  record-breaker succeeded and persisted a tripped event (should_trip=true, executed_abort=false)
  2  CLI usage error, missing file on validate/input, invalid JSON/schema/whitelist,
     downgrade attempt, executed_abort!=false, path/symlink escape, or size limit exceeded
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
import math
import re
from typing import Any, Dict, FrozenSet, List, Mapping, Optional, Sequence, Tuple

# ============================================================================
# Pure Domain Layer (No I/O, No filesystem, No subprocess, No sys/os)
# ============================================================================

SCHEMA_VERSION: str = "routing-telemetry/1"
MAX_FILE_BYTES: int = 1048576  # 1 MiB
MAX_LINE_BYTES: int = 8192     # 8 KiB

VALID_ROUTES: Tuple[str, ...] = ("fast", "standard", "mcts")
ROUTE_RANK: Dict[str, int] = {
    "fast": 0,
    "standard": 1,
    "mcts": 2,
}

VALID_EVENT_TYPES: Tuple[str, ...] = ("triage", "breaker", "outcome")
VALID_RISK_LEVELS: Tuple[str, ...] = ("low", "medium", "high")
VALID_BREAKER_STATES: Tuple[str, ...] = ("closed", "open", "half-open")
VALID_BREAKER_ACTIONS: Tuple[str, ...] = ("continue", "abort_replan", "escalate_mcts")
VALID_OUTCOME_RESULTS: Tuple[str, ...] = ("passed", "failed", "reworked", "escalated")

# Closed whitelist synchronized with l0-triage.py HARD_RISK_TAGS (35 normalized tags).
VALID_RISK_TAGS: FrozenSet[str] = frozenset(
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

# Closed whitelist of canonical reason codes emitted by l0-circuit-breaker.py (13 codes).
VALID_BREAKER_REASON_CODES: FrozenSet[str] = frozenset(
    {
        "consecutive_failures_threshold_reached",
        "scope_out_of_bounds",
        "half_open_probe_failed",
        "circuit_already_open",
        "absolute_path_forbidden",
        "path_traversal_escape",
        "invalid_path_type",
        "invalid_empty_path",
        "invalid_nul_byte",
        "invalid_control_char",
        "invalid_path",
        "missing_observation",
        "empty_sample",
    }
)

_COMMON_KEYS: FrozenSet[str] = frozenset({"schema", "event_type", "task_id", "ts"})
_TRIAGE_KEYS: FrozenSet[str] = _COMMON_KEYS | frozenset(
    {"features", "score", "risk_level", "l0_route", "adopted_route"}
)
_TRIAGE_FEATURE_KEYS: FrozenSet[str] = frozenset(
    {
        "changed_files_count",
        "cross_module_edges",
        "similar_failure_count",
        "spec_ambiguity",
        "coverage_gap",
        "matched_risk_tags",
    }
)
_BREAKER_KEYS: FrozenSet[str] = _COMMON_KEYS | frozenset(
    {
        "state",
        "should_trip",
        "recommended_action",
        "executed_abort",
        "consecutive_failures",
        "reason_codes",
    }
)
_OUTCOME_KEYS: FrozenSet[str] = _COMMON_KEYS | frozenset({"result"})

TRIAGE_RAW_INPUT_KEYS: FrozenSet[str] = frozenset(
    {
        "changed_files",
        "cross_module_edges",
        "similar_failure_count",
        "spec_ambiguity",
        "coverage_gap",
        "risk_tags",
        "task_id",
        "force_route",
        "requested_route",
    }
)
TRIAGE_PREEVAL_INPUT_KEYS: FrozenSet[str] = frozenset(
    {
        "gate",
        "ok",
        "task_id",
        "route",
        "score",
        "risk_level",
        "factors",
    }
)
TRIAGE_PREEVAL_REQUIRED_KEYS: FrozenSet[str] = frozenset(
    {
        "gate",
        "ok",
        "route",
        "score",
        "risk_level",
        "factors",
    }
)
TRIAGE_PREEVAL_FACTOR_KEYS: FrozenSet[str] = frozenset(
    {
        "changed_files",
        "cross_module_edges",
        "similar_failure_count",
        "spec_ambiguity",
        "coverage_gap",
        "risk_tags",
        "matched_hard_risk_tags",
        "hard_invariant_triggered",
        "base_score",
        "changed_files_contribution",
        "cross_module_edges_contribution",
        "similar_failure_count_contribution",
        "spec_ambiguity_contribution",
        "coverage_gap_contribution",
        "upgraded_from_route",
    }
)
TRIAGE_PREEVAL_REQUIRED_FACTOR_KEYS: FrozenSet[str] = frozenset(
    {
        "changed_files",
        "cross_module_edges",
        "similar_failure_count",
        "spec_ambiguity",
        "coverage_gap",
        "matched_hard_risk_tags",
    }
)
BREAKER_TOP_INPUT_KEYS: FrozenSet[str] = frozenset(
    {
        "sequence_id",
        "state",
        "consecutive_failures",
        "previous_trips",
        "escalate_hint",
        "allowed_files",
        "events",
        "changed_files",
        "cooldown_elapsed",
        "outcome",
        "result",
        "status",
        "success",
        "error_signature",
        "diff_fingerprint",
    }
)
BREAKER_EVENT_INPUT_KEYS: FrozenSet[str] = frozenset(
    {
        "changed_files",
        "consecutive_failures",
        "allowed_files",
        "cooldown_elapsed",
        "escalate_hint",
        "outcome",
        "result",
        "status",
        "success",
        "error_signature",
        "diff_fingerprint",
    }
)

_EVENT_TYPE_KEYS: Dict[str, FrozenSet[str]] = {
    "triage": _TRIAGE_KEYS,
    "breaker": _BREAKER_KEYS,
    "outcome": _OUTCOME_KEYS,
}

_TASK_ID_RE = re.compile(r"\A[A-Za-z0-9][A-Za-z0-9._-]{0,63}\Z")
_UTC_ISO8601_RE = re.compile(
    r"\A(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})(?:\.(\d{1,6}))?(Z|\+00:00)\Z"
)
_WINDOWS_DRIVE_RE = re.compile(r"[A-Za-z]:[\\/]")
_FORBIDDEN_PATH_PREFIX_RE = re.compile(
    r"(?:^|[^A-Za-z0-9_])/(?:users|home|etc|tmp|private/tmp)(?:/|$)",
    re.IGNORECASE,
)
_FORBIDDEN_PATH_SUBSTRINGS: Tuple[str, ...] = (
    "/users/",
    "/home/",
    "/etc/",
    "/tmp/",
    "/private/tmp/",
)


class TelemetryValidationError(ValueError):
    """Raised when a routing telemetry event or collection violates domain invariants."""

    def __init__(self, message: str, *, reason_code: str = "validation_failed") -> None:
        super().__init__(message)
        self.reason_code = reason_code


def _check_safe_string(
    value: str,
    field_name: str,
    *,
    allow_double_dot: bool = False,
) -> str:
    if any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in value):
        raise TelemetryValidationError(
            f"{field_name} contains forbidden control character",
            reason_code="forbidden_string_pattern",
        )
    if not allow_double_dot and ".." in value:
        raise TelemetryValidationError(
            f"{field_name} contains forbidden traversal sequence",
            reason_code="forbidden_string_pattern",
        )
    lower = value.lower()
    for token in _FORBIDDEN_PATH_SUBSTRINGS:
        if token in lower:
            raise TelemetryValidationError(
                f"{field_name} contains forbidden path pattern",
                reason_code="forbidden_string_pattern",
            )
    if _FORBIDDEN_PATH_PREFIX_RE.search(value) or _WINDOWS_DRIVE_RE.search(value):
        raise TelemetryValidationError(
            f"{field_name} contains forbidden path pattern",
            reason_code="forbidden_string_pattern",
        )
    return value


def _scan_all_strings(obj: Any, path: str = "event", depth: int = 0) -> None:
    if depth > 8:
        raise TelemetryValidationError(
            f"{path} exceeds maximum nesting depth",
            reason_code="invalid_structure",
        )
    if isinstance(obj, str):
        _check_safe_string(obj, path)
    elif isinstance(obj, Mapping):
        for key, val in obj.items():
            if not isinstance(key, str):
                raise TelemetryValidationError(
                    f"{path} contains non-string key",
                    reason_code="invalid_structure",
                )
            _check_safe_string(key, f"{path}.<key>")
            if depth == 0 and key == "task_id" and isinstance(val, str):
                _check_safe_string(val, f"{path}.task_id", allow_double_dot=True)
            else:
                _scan_all_strings(val, f"{path}.{key}", depth + 1)
    elif isinstance(obj, (list, tuple)):
        for idx, item in enumerate(obj):
            _scan_all_strings(item, f"{path}[{idx}]", depth + 1)


def _validate_task_id(value: Any) -> str:
    if not isinstance(value, str):
        raise TelemetryValidationError(
            "task_id violates allowed pattern ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$",
            reason_code="invalid_task_id",
        )
    _check_safe_string(value, "event.task_id", allow_double_dot=True)
    if not _TASK_ID_RE.fullmatch(value):
        raise TelemetryValidationError(
            "task_id violates allowed pattern ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$",
            reason_code="invalid_task_id",
        )
    return value


def _require_bool(value: Any, field_name: str) -> bool:
    if not isinstance(value, bool):
        raise TelemetryValidationError(
            f"{field_name} must be a boolean",
            reason_code="invalid_field_value",
        )
    return value


def _require_non_neg_int(value: Any, field_name: str) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        raise TelemetryValidationError(
            f"{field_name} must be an integer >= 0",
            reason_code="invalid_field_value",
        )
    return value


def _require_unit_float(value: Any, field_name: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise TelemetryValidationError(
            f"{field_name} must be a finite number in [0.0, 1.0]",
            reason_code="invalid_field_value",
        )
    num = float(value)
    if not math.isfinite(num) or num < 0.0 or num > 1.0:
        raise TelemetryValidationError(
            f"{field_name} must be a finite number in [0.0, 1.0]",
            reason_code="invalid_field_value",
        )
    return 0.0 if num == 0.0 else num


def _require_enum(value: Any, allowed: Tuple[str, ...], field_name: str) -> str:
    if not isinstance(value, str) or value not in allowed:
        raise TelemetryValidationError(
            f"{field_name} must be one of {'|'.join(allowed)}",
            reason_code="invalid_field_value",
        )
    return value


def _validate_utc_ts(value: Any) -> str:
    if not isinstance(value, str):
        raise TelemetryValidationError(
            "ts must be a UTC ISO-8601 string",
            reason_code="invalid_timestamp",
        )
    match = _UTC_ISO8601_RE.fullmatch(value)
    if not match:
        raise TelemetryValidationError(
            "ts must be a strict UTC ISO-8601 string ending in Z or +00:00",
            reason_code="invalid_timestamp",
        )
    base, frac = match.group(1), match.group(2)
    if frac is not None:
        iso_norm = f"{base}.{frac.ljust(6, '0')}+00:00"
    else:
        iso_norm = f"{base}+00:00"
    try:
        parsed = datetime.fromisoformat(iso_norm)
    except ValueError as exc:
        raise TelemetryValidationError(
            f"invalid UTC ISO-8601 timestamp: {exc}",
            reason_code="invalid_timestamp",
        ) from exc
    if parsed.tzinfo is None or parsed.utcoffset() != timedelta(0):
        raise TelemetryValidationError(
            "ts must have UTC offset +00:00",
            reason_code="invalid_timestamp",
        )
    return value


def _validate_risk_tags(value: Any) -> List[str]:
    if not isinstance(value, list):
        raise TelemetryValidationError(
            "features.matched_risk_tags must be a list of strings",
            reason_code="invalid_field_value",
        )
    out: List[str] = []
    for idx, tag in enumerate(value):
        if not isinstance(tag, str):
            raise TelemetryValidationError(
                f"features.matched_risk_tags[{idx}] must be a string",
                reason_code="invalid_field_value",
            )
        if tag not in VALID_RISK_TAGS:
            raise TelemetryValidationError(
                f"features.matched_risk_tags[{idx}] is not a recognized risk tag",
                reason_code="invalid_risk_tag",
            )
        out.append(tag)
    return out


def _validate_triage_features(raw_features: Any) -> Dict[str, Any]:
    if not isinstance(raw_features, Mapping):
        raise TelemetryValidationError(
            "features must be a JSON object",
            reason_code="invalid_field_value",
        )
    actual_keys = set(raw_features.keys())
    extra_keys = actual_keys - _TRIAGE_FEATURE_KEYS
    if extra_keys:
        raise TelemetryValidationError(
            f"unexpected keys in features: {', '.join(sorted(extra_keys))}",
            reason_code="unexpected_keys",
        )
    missing_keys = _TRIAGE_FEATURE_KEYS - actual_keys
    if missing_keys:
        raise TelemetryValidationError(
            f"missing required keys in features: {', '.join(sorted(missing_keys))}",
            reason_code="missing_keys",
        )
    return {
        "changed_files_count": _require_non_neg_int(
            raw_features["changed_files_count"], "features.changed_files_count"
        ),
        "cross_module_edges": _require_non_neg_int(
            raw_features["cross_module_edges"], "features.cross_module_edges"
        ),
        "similar_failure_count": _require_non_neg_int(
            raw_features["similar_failure_count"], "features.similar_failure_count"
        ),
        "spec_ambiguity": _require_unit_float(
            raw_features["spec_ambiguity"], "features.spec_ambiguity"
        ),
        "coverage_gap": _require_unit_float(
            raw_features["coverage_gap"], "features.coverage_gap"
        ),
        "matched_risk_tags": _validate_risk_tags(raw_features["matched_risk_tags"]),
    }


def _validate_reason_codes(value: Any) -> List[str]:
    if not isinstance(value, list):
        raise TelemetryValidationError(
            "reason_codes must be a list of strings",
            reason_code="invalid_field_value",
        )
    out: List[str] = []
    for idx, code in enumerate(value):
        if not isinstance(code, str):
            raise TelemetryValidationError(
                f"reason_codes[{idx}] must be a string",
                reason_code="invalid_field_value",
            )
        if code not in VALID_BREAKER_REASON_CODES:
            raise TelemetryValidationError(
                f"reason_codes[{idx}] is not an allowed breaker reason code",
                reason_code="invalid_reason_code",
            )
        out.append(code)
    return out


def check_no_downgrade(l0_route: str, adopted_route: str) -> None:
    """Enforce monotonic routing invariant: adopted_route >= l0_route."""
    if not isinstance(l0_route, str) or l0_route not in ROUTE_RANK:
        raise TelemetryValidationError(
            "l0_route must be one of fast|standard|mcts",
            reason_code="invalid_route",
        )
    if not isinstance(adopted_route, str) or adopted_route not in ROUTE_RANK:
        raise TelemetryValidationError(
            "adopted_route must be one of fast|standard|mcts",
            reason_code="invalid_route",
        )
    if ROUTE_RANK[adopted_route] < ROUTE_RANK[l0_route]:
        raise TelemetryValidationError(
            f"route downgrade forbidden: {l0_route} -> {adopted_route}",
            reason_code="downgrade_forbidden",
        )


def validate_event(raw: Mapping[str, Any]) -> Dict[str, Any]:
    """Validate and normalize a single routing-telemetry/1 event."""
    if not isinstance(raw, Mapping):
        raise TelemetryValidationError(
            "event must be a JSON object",
            reason_code="event_not_object",
        )

    _scan_all_strings(raw)

    schema = raw.get("schema")
    if not isinstance(schema, str) or schema != SCHEMA_VERSION:
        raise TelemetryValidationError(
            f"schema must equal {SCHEMA_VERSION!r}",
            reason_code="invalid_schema",
        )

    event_type = raw.get("event_type")
    if not isinstance(event_type, str) or event_type not in _EVENT_TYPE_KEYS:
        raise TelemetryValidationError(
            f"event_type must be one of {'|'.join(VALID_EVENT_TYPES)}",
            reason_code="invalid_event_type",
        )

    expected_keys = _EVENT_TYPE_KEYS[event_type]
    actual_keys = set(raw.keys())
    extra_keys = actual_keys - expected_keys
    if extra_keys:
        raise TelemetryValidationError(
            f"unexpected keys for {event_type} event: {', '.join(sorted(extra_keys))}",
            reason_code="unexpected_keys",
        )
    missing_keys = expected_keys - actual_keys
    if missing_keys:
        raise TelemetryValidationError(
            f"missing required keys for {event_type} event: {', '.join(sorted(missing_keys))}",
            reason_code="missing_keys",
        )

    task_id = _validate_task_id(raw["task_id"])

    ts = _validate_utc_ts(raw["ts"])

    if event_type == "triage":
        features = _validate_triage_features(raw["features"])
        score = _require_unit_float(raw["score"], "score")
        risk_level = _require_enum(raw["risk_level"], VALID_RISK_LEVELS, "risk_level")
        l0_route = _require_enum(raw["l0_route"], VALID_ROUTES, "l0_route")
        adopted_route = _require_enum(raw["adopted_route"], VALID_ROUTES, "adopted_route")
        check_no_downgrade(l0_route, adopted_route)
        return {
            "schema": SCHEMA_VERSION,
            "event_type": "triage",
            "task_id": task_id,
            "ts": ts,
            "features": features,
            "score": score,
            "risk_level": risk_level,
            "l0_route": l0_route,
            "adopted_route": adopted_route,
        }

    if event_type == "breaker":
        state = _require_enum(raw["state"], VALID_BREAKER_STATES, "state")
        should_trip = _require_bool(raw["should_trip"], "should_trip")
        recommended_action = _require_enum(
            raw["recommended_action"], VALID_BREAKER_ACTIONS, "recommended_action"
        )
        if raw["executed_abort"] is not False:
            raise TelemetryValidationError(
                "executed_abort must be literal False (2A recommend-only)",
                reason_code="executed_abort_forbidden",
            )
        consecutive_failures = _require_non_neg_int(
            raw["consecutive_failures"], "consecutive_failures"
        )
        reason_codes = _validate_reason_codes(raw["reason_codes"])
        return {
            "schema": SCHEMA_VERSION,
            "event_type": "breaker",
            "task_id": task_id,
            "ts": ts,
            "state": state,
            "should_trip": should_trip,
            "recommended_action": recommended_action,
            "executed_abort": False,
            "consecutive_failures": consecutive_failures,
            "reason_codes": reason_codes,
        }

    result = _require_enum(raw["result"], VALID_OUTCOME_RESULTS, "result")
    return {
        "schema": SCHEMA_VERSION,
        "event_type": "outcome",
        "task_id": task_id,
        "ts": ts,
        "result": result,
    }


def normalize_breaker_reason_codes(raw_reasons: Sequence[Any]) -> List[str]:
    """Strip colon suffixes from breaker reasons, validate whitelist, and deduplicate."""
    if not isinstance(raw_reasons, Sequence) or isinstance(
        raw_reasons, (str, bytes, bytearray)
    ):
        raise TelemetryValidationError(
            "raw_reasons must be a sequence of strings",
            reason_code="invalid_field_value",
        )
    normalized: List[str] = []
    seen = set()
    for idx, item in enumerate(raw_reasons):
        if not isinstance(item, str):
            raise TelemetryValidationError(
                f"raw_reasons[{idx}] must be a string",
                reason_code="invalid_field_value",
            )
        code = item.split(":", 1)[0]
        if code in ("same_error_signature_repeat", "no_progress_rounds"):
            code = "consecutive_failures_threshold_reached"
        if code not in VALID_BREAKER_REASON_CODES:
            raise TelemetryValidationError(
                f"raw_reasons[{idx}] has unrecognized breaker reason code",
                reason_code="invalid_reason_code",
            )
        if code not in seen:
            seen.add(code)
            normalized.append(code)
    return normalized


def validate_triage_raw_input_keys(raw: Mapping[str, Any]) -> None:
    """Enforce closed top-level key whitelist on raw triage input JSON."""
    if not isinstance(raw, Mapping):
        raise TelemetryValidationError(
            "triage input must be a JSON object",
            reason_code="invalid_triage_input",
        )
    extra = set(raw.keys()) - TRIAGE_RAW_INPUT_KEYS
    if extra:
        raise TelemetryValidationError(
            f"unexpected keys in triage input: {', '.join(sorted(str(k) for k in extra))}",
            reason_code="unexpected_keys",
        )


def validate_triage_preeval_input_keys(raw: Mapping[str, Any]) -> None:
    """Enforce closed top-level and factors key whitelists on pre-evaluated triage output."""
    if not isinstance(raw, Mapping):
        raise TelemetryValidationError(
            "pre-evaluated triage input must be a JSON object",
            reason_code="invalid_triage_input",
        )
    actual_keys = set(raw.keys())
    extra = actual_keys - TRIAGE_PREEVAL_INPUT_KEYS
    if extra:
        raise TelemetryValidationError(
            f"unexpected keys in pre-evaluated triage input: {', '.join(sorted(str(k) for k in extra))}",
            reason_code="unexpected_keys",
        )
    missing = TRIAGE_PREEVAL_REQUIRED_KEYS - actual_keys
    if missing:
        raise TelemetryValidationError(
            f"missing required keys in pre-evaluated triage input: {', '.join(sorted(missing))}",
            reason_code="missing_keys",
        )
    factors = raw.get("factors")
    if not isinstance(factors, Mapping):
        raise TelemetryValidationError(
            "pre-evaluated triage factors must be a JSON object",
            reason_code="invalid_triage_input",
        )
    factor_keys = set(factors.keys())
    extra_factors = factor_keys - TRIAGE_PREEVAL_FACTOR_KEYS
    if extra_factors:
        raise TelemetryValidationError(
            f"unexpected keys in triage factors: {', '.join(sorted(str(k) for k in extra_factors))}",
            reason_code="unexpected_keys",
        )
    missing_factors = TRIAGE_PREEVAL_REQUIRED_FACTOR_KEYS - factor_keys
    if missing_factors:
        raise TelemetryValidationError(
            f"missing required keys in triage factors: {', '.join(sorted(missing_factors))}",
            reason_code="missing_keys",
        )


def validate_breaker_input_keys(raw: Mapping[str, Any]) -> None:
    """Enforce closed top-level and events[] key whitelists on breaker input JSON."""
    if not isinstance(raw, Mapping):
        raise TelemetryValidationError(
            "breaker input must be a JSON object",
            reason_code="invalid_breaker_input",
        )
    extra = set(raw.keys()) - BREAKER_TOP_INPUT_KEYS
    if extra:
        raise TelemetryValidationError(
            f"unexpected keys in breaker input: {', '.join(sorted(str(k) for k in extra))}",
            reason_code="unexpected_keys",
        )
    if "events" in raw and raw["events"] is not None:
        events = raw["events"]
        if not isinstance(events, list):
            raise TelemetryValidationError(
                "breaker input events must be a list",
                reason_code="invalid_breaker_input",
            )
        for idx, item in enumerate(events):
            if not isinstance(item, Mapping):
                raise TelemetryValidationError(
                    f"breaker input events[{idx}] must be a JSON object",
                    reason_code="invalid_breaker_input",
                )
            ev_extra = set(item.keys()) - BREAKER_EVENT_INPUT_KEYS
            if ev_extra:
                raise TelemetryValidationError(
                    f"unexpected keys in breaker events[{idx}]: {', '.join(sorted(str(k) for k in ev_extra))}",
                    reason_code="unexpected_keys",
                )


def build_triage_event(
    *,
    task_id: str,
    ts: str,
    changed_files_count: int,
    cross_module_edges: int,
    similar_failure_count: int,
    spec_ambiguity: float,
    coverage_gap: float,
    matched_risk_tags: Sequence[str],
    score: float,
    risk_level: str,
    l0_route: str,
    adopted_route: str,
) -> Dict[str, Any]:
    """Construct and validate a canonical routing-telemetry/1 triage event."""
    check_no_downgrade(l0_route, adopted_route)
    event: Dict[str, Any] = {
        "schema": SCHEMA_VERSION,
        "event_type": "triage",
        "task_id": task_id,
        "ts": ts,
        "features": {
            "changed_files_count": changed_files_count,
            "cross_module_edges": cross_module_edges,
            "similar_failure_count": similar_failure_count,
            "spec_ambiguity": spec_ambiguity,
            "coverage_gap": coverage_gap,
            "matched_risk_tags": list(matched_risk_tags),
        },
        "score": score,
        "risk_level": risk_level,
        "l0_route": l0_route,
        "adopted_route": adopted_route,
    }
    return validate_event(event)


def build_breaker_event(
    *,
    task_id: str,
    ts: str,
    state: str,
    should_trip: bool,
    recommended_action: str,
    consecutive_failures: int,
    raw_reasons: Sequence[Any],
) -> Dict[str, Any]:
    """Construct and validate a canonical routing-telemetry/1 breaker event (2A recommend-only)."""
    reason_codes = normalize_breaker_reason_codes(raw_reasons)
    event: Dict[str, Any] = {
        "schema": SCHEMA_VERSION,
        "event_type": "breaker",
        "task_id": task_id,
        "ts": ts,
        "state": state,
        "should_trip": should_trip,
        "recommended_action": recommended_action,
        "executed_abort": False,
        "consecutive_failures": consecutive_failures,
        "reason_codes": reason_codes,
    }
    return validate_event(event)


def build_outcome_event(
    *,
    task_id: str,
    ts: str,
    result: str,
) -> Dict[str, Any]:
    """Construct and validate a canonical routing-telemetry/1 outcome event."""
    event: Dict[str, Any] = {
        "schema": SCHEMA_VERSION,
        "event_type": "outcome",
        "task_id": task_id,
        "ts": ts,
        "result": result,
    }
    return validate_event(event)


def summarize_events(events: Sequence[Mapping[str, Any]]) -> Dict[str, Any]:
    """Validate every event and compute canonical routing-telemetry summary metrics."""
    if not isinstance(events, Sequence) or isinstance(events, (str, bytes, bytearray)):
        raise TelemetryValidationError(
            "events must be a sequence of event mappings",
            reason_code="invalid_structure",
        )

    l0_dist: Dict[str, int] = {route: 0 for route in VALID_ROUTES}
    adopted_dist: Dict[str, int] = {route: 0 for route in VALID_ROUTES}
    task_ids = set()
    triage_count = 0
    breaker_event_count = 0
    outcome_count = 0
    breaker_recommend_count = 0

    for item in events:
        ev = validate_event(item)
        task_ids.add(ev["task_id"])
        et = ev["event_type"]
        if et == "triage":
            triage_count += 1
            l0_dist[ev["l0_route"]] += 1
            adopted_dist[ev["adopted_route"]] += 1
        elif et == "breaker":
            breaker_event_count += 1
            if ev["recommended_action"] != "continue":
                breaker_recommend_count += 1
        elif et == "outcome":
            outcome_count += 1

    event_count = triage_count + breaker_event_count + outcome_count
    return {
        "state": "available" if event_count > 0 else "zero",
        "event_count": event_count,
        "task_count": len(task_ids),
        "triage_count": triage_count,
        "breaker_event_count": breaker_event_count,
        "outcome_count": outcome_count,
        "l0_route_distribution": l0_dist,
        "adopted_route_distribution": adopted_dist,
        "breaker_recommend_count": breaker_recommend_count,
        "downgrade_violations": 0,
        "executed_abort_all_false": True,
        "reason": None,
    }


# ============================================================================
# CLI & I/O Outer Layer
# ============================================================================

import argparse  # noqa: E402
import errno  # noqa: E402
import fcntl  # noqa: E402
import importlib.util  # noqa: E402
import json  # noqa: E402
import os  # noqa: E402
from pathlib import Path  # noqa: E402
import stat  # noqa: E402
import sys  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
DEFAULT_ALLOWED_ROOT = REPO_ROOT / ".scratch"
DEFAULT_THRESHOLDS_PATH = SCRIPT_DIR.parent / "config" / "thresholds.json"

_KNOWN_COMMANDS: FrozenSet[str] = frozenset(
    {
        "validate",
        "summarize",
        "record-triage",
        "record-breaker",
        "record-outcome",
    }
)
_SAFE_REASON_RE = re.compile(r"\A[a-z0-9_:-]{1,48}\Z")
_SIBLING_MODULE_CACHE: Dict[str, Any] = {}


class _TelemetryCliError(Exception):
    """Base error for outer-layer CLI, path, and I/O failures (exit 2)."""

    def __init__(self, reason_code: str) -> None:
        super().__init__(reason_code)
        self.reason_code = _sanitize_reason(reason_code)


class _PathSecurityError(_TelemetryCliError):
    """Raised when --file or --allowed-root violates path/symlink boundaries."""


class _TelemetryNotFoundError(_TelemetryCliError):
    """Raised when a safe telemetry file path does not exist."""


class _TelemetryOversizeError(_TelemetryCliError):
    """Raised when file exceeds MAX_FILE_BYTES or a line exceeds MAX_LINE_BYTES."""


class _TelemetryFormatError(_TelemetryCliError):
    """Raised when file bytes cannot be decoded as UTF-8 or parsed as strict JSON."""


class _TelemetryArgumentParser(argparse.ArgumentParser):
    def error(self, message: str) -> None:
        raise _TelemetryCliError("invalid_arguments")


def _sanitize_reason(reason: Any) -> str:
    if isinstance(reason, str) and _SAFE_REASON_RE.fullmatch(reason):
        return reason
    return "validation_failed"


def _is_forbidden_tmp_path(path_str: str) -> bool:
    norm = (path_str.rstrip("/") or "/").lower()
    return (
        norm == "/tmp"
        or norm.startswith("/tmp/")
        or norm == "/private/tmp"
        or norm.startswith("/private/tmp/")
    )


def _validate_raw_path_arg(raw_arg: Any, *, is_root: bool) -> str:
    if not isinstance(raw_arg, str) or not raw_arg.strip():
        raise _PathSecurityError("invalid_allowed_root" if is_root else "invalid_file_path")
    if any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in raw_arg):
        raise _PathSecurityError("invalid_allowed_root" if is_root else "invalid_file_path")
    if "\\" in raw_arg or _WINDOWS_DRIVE_RE.search(raw_arg):
        raise _PathSecurityError("invalid_allowed_root" if is_root else "invalid_file_path")
    if _is_forbidden_tmp_path(raw_arg):
        raise _PathSecurityError("forbidden_tmp_path")
    parts = Path(raw_arg).parts
    if ".." in parts:
        raise _PathSecurityError("path_traversal_rejected")
    return raw_arg


def _normalize_macos_var_path(abs_path: Path) -> Path:
    """Only normalize macOS OS-managed /var -> /private/var at root level."""
    parts = abs_path.parts
    if (
        sys.platform == "darwin"
        and len(parts) >= 2
        and parts[0] == "/"
        and parts[1] == "var"
        and os.path.realpath("/var") == "/private/var"
    ):
        return Path("/private/var").joinpath(*parts[2:])
    return abs_path


def _classify_dir_open_error(cur_fd: int, part: str, exc: OSError) -> None:
    if exc.errno == errno.ELOOP:
        raise _PathSecurityError("symlink_not_allowed") from exc
    if exc.errno == errno.ENOTDIR:
        try:
            st = os.lstat(part, dir_fd=cur_fd)
        except OSError:
            raise _PathSecurityError("invalid_parent_path") from exc
        if stat.S_ISLNK(st.st_mode):
            raise _PathSecurityError("symlink_not_allowed") from exc
        raise _PathSecurityError("invalid_parent_path") from exc
    raise _PathSecurityError("path_access_error") from exc


def _open_dir_step_nofollow(
    cur_fd: int,
    part: str,
    *,
    create_missing: bool = False,
) -> int:
    dir_flags = (
        os.O_RDONLY
        | getattr(os, "O_DIRECTORY", 0)
        | getattr(os, "O_NOFOLLOW", 0)
    )
    try:
        return os.open(part, dir_flags, dir_fd=cur_fd)
    except FileNotFoundError:
        if not create_missing:
            raise
        try:
            os.mkdir(part, 0o755, dir_fd=cur_fd)
        except FileExistsError:
            pass
        except OSError as exc:
            raise _PathSecurityError("path_access_error") from exc
        try:
            return os.open(part, dir_flags, dir_fd=cur_fd)
        except OSError as exc:
            _classify_dir_open_error(cur_fd, part, exc)
            raise  # pragma: no cover
    except OSError as exc:
        _classify_dir_open_error(cur_fd, part, exc)
        raise  # pragma: no cover


def _open_dir_chain_nofollow(
    abs_root: Path,
    rel_parent_parts: Tuple[str, ...] = (),
    *,
    create_root_leaf: bool = False,
    create_rel_parents: bool = False,
) -> int:
    """Open abs_root/rel_parent_parts from '/' via dir_fd + O_DIRECTORY | O_NOFOLLOW.

    Permits only macOS OS-managed /var -> /private/var at root level; rejects all
    symlinks along allowed_root ancestors and relative parent directories.
    Caller must close the returned directory fd.
    """
    norm_root = _normalize_macos_var_path(abs_root)
    if not norm_root.is_absolute() or norm_root.parts[0] != "/":
        raise _PathSecurityError("invalid_allowed_root")

    root_parts = norm_root.parts[1:]
    dir_flags = (
        os.O_RDONLY
        | getattr(os, "O_DIRECTORY", 0)
        | getattr(os, "O_NOFOLLOW", 0)
    )
    try:
        cur_fd = os.open("/", dir_flags)
    except OSError as exc:
        raise _PathSecurityError("path_access_error") from exc

    try:
        last_root_idx = len(root_parts) - 1
        for idx, part in enumerate(root_parts):
            allow_create = create_root_leaf and idx == last_root_idx
            nxt_fd = _open_dir_step_nofollow(
                cur_fd, part, create_missing=allow_create
            )
            os.close(cur_fd)
            cur_fd = nxt_fd

        for part in rel_parent_parts:
            nxt_fd = _open_dir_step_nofollow(
                cur_fd, part, create_missing=create_rel_parents
            )
            os.close(cur_fd)
            cur_fd = nxt_fd

        return cur_fd
    except BaseException:
        os.close(cur_fd)
        raise


def _prepare_safe_telemetry_target(
    file_arg: str,
    allowed_root_arg: Optional[str] = None,
) -> Tuple[Path, Tuple[str, ...], str]:
    """Validate raw paths and return (norm_root, rel_parent_parts, leaf_name)."""
    clean_file = _validate_raw_path_arg(file_arg, is_root=False)

    if allowed_root_arg is None:
        root_raw = DEFAULT_ALLOWED_ROOT
    else:
        clean_root = _validate_raw_path_arg(allowed_root_arg, is_root=True)
        root_p = Path(clean_root)
        root_raw = root_p if root_p.is_absolute() else (Path.cwd() / root_p)

    abs_root = Path(os.path.abspath(str(root_raw)))
    if abs_root == Path("/") or _is_forbidden_tmp_path(str(abs_root)):
        raise _PathSecurityError(
            "forbidden_tmp_path"
            if _is_forbidden_tmp_path(str(abs_root))
            else "invalid_allowed_root"
        )
    norm_root = _normalize_macos_var_path(abs_root)
    if norm_root == Path("/") or _is_forbidden_tmp_path(str(norm_root)):
        raise _PathSecurityError(
            "forbidden_tmp_path"
            if _is_forbidden_tmp_path(str(norm_root))
            else "invalid_allowed_root"
        )

    file_p = Path(clean_file)
    cand_raw = file_p if file_p.is_absolute() else (Path.cwd() / file_p)
    abs_cand = Path(os.path.abspath(str(cand_raw)))
    if _is_forbidden_tmp_path(str(abs_cand)):
        raise _PathSecurityError("forbidden_tmp_path")
    norm_cand = _normalize_macos_var_path(abs_cand)
    if _is_forbidden_tmp_path(str(norm_cand)):
        raise _PathSecurityError("forbidden_tmp_path")

    if norm_cand == norm_root or not norm_cand.is_relative_to(norm_root):
        raise _PathSecurityError("path_outside_allowed_root")

    rel_parts = norm_cand.relative_to(norm_root).parts
    if not rel_parts:
        raise _PathSecurityError("path_outside_allowed_root")

    for part in norm_root.parts[1:] + rel_parts:
        if part in ("", ".", "..") or "/" in part or "\\" in part:
            raise _PathSecurityError("path_traversal_rejected")

    return norm_root, rel_parts[:-1], rel_parts[-1]


def resolve_safe_telemetry_path(
    file_arg: str,
    allowed_root_arg: Optional[str] = None,
) -> Path:
    """Resolve and enforce strict containment and anti-symlink rules on a telemetry file."""
    norm_root, rel_parent_parts, leaf = _prepare_safe_telemetry_target(
        file_arg, allowed_root_arg
    )
    try:
        parent_fd = _open_dir_chain_nofollow(
            norm_root,
            rel_parent_parts,
            create_root_leaf=False,
            create_rel_parents=False,
        )
    except FileNotFoundError:
        return norm_root.joinpath(*rel_parent_parts, leaf)

    try:
        try:
            st = os.lstat(leaf, dir_fd=parent_fd)
        except FileNotFoundError:
            st = None
        except OSError as exc:
            raise _PathSecurityError("path_access_error") from exc
        if st is not None and stat.S_ISLNK(st.st_mode):
            raise _PathSecurityError("symlink_not_allowed")
    finally:
        os.close(parent_fd)

    return norm_root.joinpath(*rel_parent_parts, leaf)


def _reject_json_constant(_token: str) -> Any:
    raise _TelemetryFormatError("invalid_json")


def _reject_duplicate_keys(pairs: List[Tuple[str, Any]]) -> Dict[str, Any]:
    obj: Dict[str, Any] = {}
    for key, val in pairs:
        if key in obj:
            raise _TelemetryFormatError("duplicate_json_key")
        obj[key] = val
    return obj


def _read_fd_bounded(fd: int) -> bytes:
    st = os.fstat(fd)
    if not stat.S_ISREG(st.st_mode):
        raise _TelemetryCliError("not_regular_file")
    if st.st_size > MAX_FILE_BYTES:
        raise _TelemetryOversizeError("file_too_large")

    chunks: List[bytes] = []
    total_bytes = 0
    while True:
        remaining = (MAX_FILE_BYTES + 1) - total_bytes
        if remaining <= 0:
            break
        chunk = os.read(fd, min(65536, remaining))
        if not chunk:
            break
        chunks.append(chunk)
        total_bytes += len(chunk)
        if total_bytes > MAX_FILE_BYTES:
            raise _TelemetryOversizeError("file_too_large")
    return b"".join(chunks)


def _read_strict_json_input(
    input_arg: str,
    *,
    not_found_reason: str = "input_not_found",
) -> Dict[str, Any]:
    """Read a single JSON object with O_RDONLY | O_NOFOLLOW | O_NONBLOCK and 1 MiB cap."""
    if not isinstance(input_arg, str) or not input_arg.strip():
        raise _TelemetryCliError("invalid_input_path")
    if any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in input_arg):
        raise _TelemetryCliError("invalid_input_path")

    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
    try:
        fd = os.open(input_arg, flags)
    except FileNotFoundError as exc:
        raise _TelemetryNotFoundError(not_found_reason) from exc
    except OSError as exc:
        if exc.errno == errno.ELOOP:
            raise _PathSecurityError("symlink_not_allowed") from exc
        if exc.errno == errno.EISDIR:
            raise _TelemetryCliError("not_regular_file") from exc
        raise _TelemetryCliError("unreadable_input") from exc

    try:
        raw_bytes = _read_fd_bounded(fd)
    finally:
        os.close(fd)

    try:
        raw_text = raw_bytes.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise _TelemetryFormatError("invalid_utf8") from exc

    try:
        parsed = json.loads(
            raw_text,
            parse_constant=_reject_json_constant,
            object_pairs_hook=_reject_duplicate_keys,
        )
    except _TelemetryFormatError:
        raise
    except (json.JSONDecodeError, RecursionError) as exc:
        raise _TelemetryFormatError("invalid_json") from exc

    if not isinstance(parsed, dict):
        raise _TelemetryFormatError("invalid_json")
    return parsed


def read_telemetry_file(
    file_arg: str,
    allowed_root_arg: Optional[str] = None,
) -> List[Dict[str, Any]]:
    """Safely read and validate all non-empty JSONL events from a telemetry file."""
    norm_root, rel_parent_parts, leaf = _prepare_safe_telemetry_target(
        file_arg, allowed_root_arg
    )
    try:
        parent_fd = _open_dir_chain_nofollow(
            norm_root,
            rel_parent_parts,
            create_root_leaf=False,
            create_rel_parents=False,
        )
    except FileNotFoundError as exc:
        raise _TelemetryNotFoundError("file_not_found") from exc

    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
    try:
        try:
            fd = os.open(leaf, flags, dir_fd=parent_fd)
        except FileNotFoundError as exc:
            raise _TelemetryNotFoundError("file_not_found") from exc
        except OSError as exc:
            if exc.errno == errno.ELOOP:
                raise _PathSecurityError("symlink_not_allowed") from exc
            raise _TelemetryCliError("unreadable_file") from exc
    finally:
        os.close(parent_fd)

    try:
        raw_bytes = _read_fd_bounded(fd)
    finally:
        os.close(fd)

    if not raw_bytes:
        return []

    events: List[Dict[str, Any]] = []
    for raw_line in raw_bytes.split(b"\n"):
        if raw_line.endswith(b"\r"):
            raw_line = raw_line[:-1]
        if len(raw_line) > MAX_LINE_BYTES:
            raise _TelemetryOversizeError("line_too_large")
        if not raw_line:
            continue
        try:
            line_text = raw_line.decode("utf-8")
        except UnicodeDecodeError as exc:
            raise _TelemetryFormatError("invalid_utf8") from exc
        if not line_text.strip():
            continue
        try:
            parsed = json.loads(
                line_text,
                parse_constant=_reject_json_constant,
                object_pairs_hook=_reject_duplicate_keys,
            )
        except _TelemetryFormatError:
            raise
        except (json.JSONDecodeError, RecursionError) as exc:
            raise _TelemetryFormatError("invalid_json") from exc
        if not isinstance(parsed, dict):
            raise _TelemetryFormatError("event_not_object")
        events.append(validate_event(parsed))

    return events


def append_telemetry_event(
    event: Mapping[str, Any],
    file_arg: str,
    allowed_root_arg: Optional[str] = None,
) -> Dict[str, Any]:
    """Validate an event and atomically append it to a telemetry JSONL file.

    Enforces validate-before-write: any domain, line/file size, path, or symlink
    violation raises before opening or mutating the target file.
    """
    validated = validate_event(event)
    line_text = json.dumps(validated, ensure_ascii=False, separators=(",", ":"))
    if "\n" in line_text or "\r" in line_text:
        raise TelemetryValidationError(
            "serialized event contains forbidden line break",
            reason_code="forbidden_string_pattern",
        )
    line_content_bytes = line_text.encode("utf-8")
    if len(line_content_bytes) > MAX_LINE_BYTES:
        raise _TelemetryOversizeError("line_too_large")
    line_bytes = line_content_bytes + b"\n"
    if len(line_bytes) > MAX_FILE_BYTES:
        raise _TelemetryOversizeError("file_too_large")

    norm_root, rel_parent_parts, leaf = _prepare_safe_telemetry_target(
        file_arg, allowed_root_arg
    )
    try:
        parent_fd = _open_dir_chain_nofollow(
            norm_root,
            rel_parent_parts,
            create_root_leaf=(allowed_root_arg is None),
            create_rel_parents=True,
        )
    except FileNotFoundError as exc:
        raise _PathSecurityError("allowed_root_not_found") from exc

    try:
        # Pre-open lstat check avoids O_CREAT or write side effects on symlinks/oversize files.
        try:
            existing_st = os.lstat(leaf, dir_fd=parent_fd)
        except FileNotFoundError:
            existing_st = None
        except OSError as exc:
            raise _PathSecurityError("path_access_error") from exc

        if existing_st is not None:
            if stat.S_ISLNK(existing_st.st_mode):
                raise _PathSecurityError("symlink_not_allowed")
            if not stat.S_ISREG(existing_st.st_mode):
                raise _TelemetryCliError("not_regular_file")
            if existing_st.st_size + len(line_bytes) > MAX_FILE_BYTES:
                raise _TelemetryOversizeError("file_too_large")

        open_flags = (
            os.O_RDWR
            | os.O_CREAT
            | os.O_APPEND
            | getattr(os, "O_NOFOLLOW", 0)
        )
        try:
            fd = os.open(leaf, open_flags, 0o644, dir_fd=parent_fd)
        except OSError as exc:
            if exc.errno == errno.ELOOP:
                raise _PathSecurityError("symlink_not_allowed") from exc
            if exc.errno == errno.EISDIR:
                raise _TelemetryCliError("not_regular_file") from exc
            raise _TelemetryCliError("write_failed") from exc

        try:
            fcntl.flock(fd, fcntl.LOCK_EX)
            try:
                st = os.fstat(fd)
                if not stat.S_ISREG(st.st_mode):
                    raise _TelemetryCliError("not_regular_file")

                payload_bytes = line_bytes
                if st.st_size > 0:
                    try:
                        last_byte = os.pread(fd, 1, st.st_size - 1)
                    except OSError as exc:
                        raise _TelemetryCliError("write_failed") from exc
                    if last_byte != b"\n":
                        payload_bytes = b"\n" + line_bytes

                if st.st_size + len(payload_bytes) > MAX_FILE_BYTES:
                    raise _TelemetryOversizeError("file_too_large")

                view = memoryview(payload_bytes)
                written = 0
                total = len(payload_bytes)
                while written < total:
                    n = os.write(fd, view[written:])
                    if n <= 0:
                        raise _TelemetryCliError("write_failed")
                    written += n
            finally:
                try:
                    fcntl.flock(fd, fcntl.LOCK_UN)
                except OSError:
                    pass
        finally:
            os.close(fd)
    finally:
        os.close(parent_fd)

    return validated


def _utc_now_iso8601() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _load_sibling_module(module_name: str, filename: str) -> Any:
    cached = _SIBLING_MODULE_CACHE.get(module_name)
    if cached is not None:
        return cached
    module_path = SCRIPT_DIR / filename
    if not module_path.is_file():
        raise _TelemetryCliError("missing_sibling_module")
    spec = importlib.util.spec_from_file_location(module_name, str(module_path))
    if spec is None or spec.loader is None:
        raise _TelemetryCliError("missing_sibling_module")
    module = importlib.util.module_from_spec(spec)
    sys.modules[module_name] = module
    try:
        spec.loader.exec_module(module)
    except Exception as exc:
        sys.modules.pop(module_name, None)
        raise _TelemetryCliError("sibling_module_load_failed") from exc
    _SIBLING_MODULE_CACHE[module_name] = module
    return module


def _evaluate_triage_record_input(
    raw_input: Mapping[str, Any],
    *,
    task_id: str,
    adopted_route_arg: Optional[str],
    ts: str,
) -> Dict[str, Any]:
    triage_mod = _load_sibling_module("_wfrt_sibling_l0_triage", "l0-triage.py")
    is_preeval = "gate" in raw_input or "factors" in raw_input

    if is_preeval:
        validate_triage_preeval_input_keys(raw_input)
        if raw_input.get("gate") != "l0-triage" or raw_input.get("ok") is not True:
            raise _TelemetryCliError("invalid_triage_input")
        if "task_id" in raw_input and raw_input["task_id"] is not None:
            if not isinstance(raw_input["task_id"], str):
                raise _TelemetryCliError("invalid_triage_input")
            _check_safe_string(
                raw_input["task_id"], "input.task_id", allow_double_dot=True
            )

        factors = raw_input["factors"]
        raw_route = _require_enum(raw_input["route"], VALID_ROUTES, "route")
        raw_risk = _require_enum(
            raw_input["risk_level"], VALID_RISK_LEVELS, "risk_level"
        )
        raw_score = _require_unit_float(raw_input["score"], "score")
        _require_non_neg_int(factors["changed_files"], "factors.changed_files")
        claimed_tags = _validate_risk_tags(factors["matched_hard_risk_tags"])

        if (
            "hard_invariant_triggered" in factors
            and factors["hard_invariant_triggered"] is not None
        ):
            _require_bool(
                factors["hard_invariant_triggered"], "factors.hard_invariant_triggered"
            )
        for opt_float_key in (
            "base_score",
            "changed_files_contribution",
            "cross_module_edges_contribution",
            "similar_failure_count_contribution",
            "spec_ambiguity_contribution",
            "coverage_gap_contribution",
        ):
            if opt_float_key in factors and factors[opt_float_key] is not None:
                _require_unit_float(factors[opt_float_key], f"factors.{opt_float_key}")

        upgraded_from = factors.get("upgraded_from_route")
        if upgraded_from is not None:
            upgraded_from = _require_enum(
                upgraded_from, VALID_ROUTES, "factors.upgraded_from_route"
            )

        recompute_raw: Dict[str, Any] = {
            "changed_files": factors["changed_files"],
            "cross_module_edges": factors["cross_module_edges"],
            "similar_failure_count": factors["similar_failure_count"],
            "spec_ambiguity": factors["spec_ambiguity"],
            "coverage_gap": factors["coverage_gap"],
            "risk_tags": (
                factors["risk_tags"]
                if "risk_tags" in factors and factors["risk_tags"] is not None
                else claimed_tags
            ),
        }
        try:
            triage_in = triage_mod.parse_triage_input(
                recompute_raw, require_task_id=False, label="factors"
            )
            recomputed = triage_mod.evaluate_triage(triage_in)
        except triage_mod.IllegalDowngradeError as exc:
            raise _TelemetryCliError("downgrade_forbidden") from exc
        except triage_mod.TriageError as exc:
            raise _TelemetryCliError("invalid_triage_input") from exc

        check_no_downgrade(recomputed.route, raw_route)
        claimed_l0 = upgraded_from or raw_route
        if claimed_l0 != recomputed.route:
            raise _TelemetryCliError("invalid_triage_input")
        if raw_risk != recomputed.risk_level:
            raise _TelemetryCliError("invalid_triage_input")
        if abs(raw_score - recomputed.score) > 1e-6:
            raise _TelemetryCliError("invalid_triage_input")
        if claimed_tags != list(recomputed.factors["matched_hard_risk_tags"]):
            raise _TelemetryCliError("invalid_triage_input")

        l0_route = claimed_l0
        adopted_route = (
            adopted_route_arg if adopted_route_arg is not None else raw_route
        )
        return build_triage_event(
            task_id=task_id,
            ts=ts,
            changed_files_count=int(recomputed.factors["changed_files"]),
            cross_module_edges=int(recomputed.factors["cross_module_edges"]),
            similar_failure_count=int(recomputed.factors["similar_failure_count"]),
            spec_ambiguity=float(recomputed.factors["spec_ambiguity"]),
            coverage_gap=float(recomputed.factors["coverage_gap"]),
            matched_risk_tags=list(recomputed.factors["matched_hard_risk_tags"]),
            score=float(recomputed.score),
            risk_level=recomputed.risk_level,
            l0_route=l0_route,
            adopted_route=adopted_route,
        )

    validate_triage_raw_input_keys(raw_input)
    if (
        raw_input.get("force_route") is not None
        and raw_input.get("requested_route") is not None
    ):
        req_route = raw_input.get("requested_route")
        if not isinstance(req_route, str) or req_route not in VALID_ROUTES:
            raise _TelemetryCliError("invalid_triage_input")

    try:
        triage_in = triage_mod.parse_triage_input(
            raw_input, require_task_id=False, label="input"
        )
        decision = triage_mod.evaluate_triage(triage_in)
    except triage_mod.IllegalDowngradeError as exc:
        raise _TelemetryCliError("downgrade_forbidden") from exc
    except triage_mod.TriageError as exc:
        raise _TelemetryCliError("invalid_triage_input") from exc

    l0_route = decision.factors.get("upgraded_from_route") or decision.route
    if (
        raw_input.get("force_route") is not None
        and raw_input.get("requested_route") is not None
    ):
        check_no_downgrade(l0_route, raw_input["requested_route"])
    adopted_route = (
        adopted_route_arg if adopted_route_arg is not None else decision.route
    )
    return build_triage_event(
        task_id=task_id,
        ts=ts,
        changed_files_count=int(decision.factors["changed_files"]),
        cross_module_edges=int(decision.factors["cross_module_edges"]),
        similar_failure_count=int(decision.factors["similar_failure_count"]),
        spec_ambiguity=float(decision.factors["spec_ambiguity"]),
        coverage_gap=float(decision.factors["coverage_gap"]),
        matched_risk_tags=list(decision.factors["matched_hard_risk_tags"]),
        score=float(decision.score),
        risk_level=decision.risk_level,
        l0_route=l0_route,
        adopted_route=adopted_route,
    )


def _evaluate_breaker_record_input(
    raw_input: Mapping[str, Any],
    *,
    task_id: str,
    ts: str,
) -> Dict[str, Any]:
    validate_breaker_input_keys(raw_input)
    breaker_mod = _load_sibling_module(
        "_wfrt_sibling_l0_circuit_breaker", "l0-circuit-breaker.py"
    )
    thresholds_raw = _read_strict_json_input(
        str(DEFAULT_THRESHOLDS_PATH), not_found_reason="thresholds_not_found"
    )
    try:
        config = breaker_mod.parse_breaker_thresholds(thresholds_raw)
        _, decision = breaker_mod.evaluate_input_payload(raw_input, config)
    except breaker_mod.BreakerEmptySampleError as exc:
        raise _TelemetryCliError("empty_sample") from exc
    except breaker_mod.BreakerFormatError as exc:
        raise _TelemetryCliError("invalid_breaker_input") from exc

    return build_breaker_event(
        task_id=task_id,
        ts=ts,
        state=decision.state,
        should_trip=decision.should_trip,
        recommended_action=decision.recommended_action,
        consecutive_failures=decision.consecutive_failures,
        raw_reasons=decision.reasons,
    )


def _null_summary(state: str, reason: str) -> Dict[str, Any]:
    return {
        "state": state,
        "event_count": None,
        "task_count": None,
        "triage_count": None,
        "breaker_event_count": None,
        "outcome_count": None,
        "l0_route_distribution": None,
        "adopted_route_distribution": None,
        "breaker_recommend_count": None,
        "downgrade_violations": None,
        "executed_abort_all_false": None,
        "reason": _sanitize_reason(reason),
    }


def _emit_json(payload: Mapping[str, Any]) -> None:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")


def _emit_summary_text(summary: Mapping[str, Any]) -> None:
    lines = [
        f"state={summary['state']}",
        f"event_count={summary['event_count']}",
        f"task_count={summary['task_count']}",
        f"triage_count={summary['triage_count']}",
        f"breaker_event_count={summary['breaker_event_count']}",
        f"outcome_count={summary['outcome_count']}",
        f"breaker_recommend_count={summary['breaker_recommend_count']}",
        f"downgrade_violations={summary['downgrade_violations']}",
        f"executed_abort_all_false={summary['executed_abort_all_false']}",
        f"reason={summary['reason']}",
    ]
    sys.stdout.write("\n".join(lines) + "\n")


def _build_parser() -> _TelemetryArgumentParser:
    parser = _TelemetryArgumentParser(
        prog="l0-routing-telemetry.py",
        description="Deterministic L0 routing telemetry recorder, validator, and summarizer (WFRT).",
    )
    sub = parser.add_subparsers(dest="command")

    p_val = sub.add_parser("validate", help="Validate a routing-telemetry/1 JSONL file")
    p_val.add_argument("--file", required=True, help="Path to routing-telemetry JSONL file")
    p_val.add_argument(
        "--allowed-root",
        default=None,
        help="Allowed root directory boundary (default: <repo>/.scratch)",
    )
    p_val.add_argument("--json", action="store_true", help="Emit JSON output")

    p_sum = sub.add_parser("summarize", help="Summarize a routing-telemetry/1 JSONL file")
    p_sum.add_argument("--file", required=True, help="Path to routing-telemetry JSONL file")
    p_sum.add_argument(
        "--allowed-root",
        default=None,
        help="Allowed root directory boundary (default: <repo>/.scratch)",
    )
    p_sum.add_argument("--json", action="store_true", help="Emit machine-readable JSON output")

    p_tri = sub.add_parser(
        "record-triage",
        help="Evaluate triage input and append a routing-telemetry/1 triage event",
    )
    p_tri.add_argument("--input", required=True, help="Path to triage input JSON")
    p_tri.add_argument(
        "--adopted-route",
        default=None,
        help="Optional adopted route (fast|standard|mcts); downgrades are rejected (exit 2)",
    )
    p_tri.add_argument("--task-id", required=True, help="Task identifier")
    p_tri.add_argument(
        "--allowed-root",
        default=None,
        help="Allowed root directory boundary (default: <repo>/.scratch)",
    )
    p_tri.add_argument("--file", required=True, help="Path to routing-telemetry JSONL file")

    p_brk = sub.add_parser(
        "record-breaker",
        help="Evaluate circuit breaker input (2A recommend-only) and append a breaker event",
    )
    p_brk.add_argument("--input", required=True, help="Path to circuit breaker input JSON")
    p_brk.add_argument("--task-id", required=True, help="Task identifier")
    p_brk.add_argument(
        "--allowed-root",
        default=None,
        help="Allowed root directory boundary (default: <repo>/.scratch)",
    )
    p_brk.add_argument("--file", required=True, help="Path to routing-telemetry JSONL file")

    p_out = sub.add_parser(
        "record-outcome",
        help="Append a routing-telemetry/1 task outcome event",
    )
    p_out.add_argument("--task-id", required=True, help="Task identifier")
    p_out.add_argument(
        "--result",
        required=True,
        help="Task outcome (passed|failed|reworked|escalated)",
    )
    p_out.add_argument(
        "--allowed-root",
        default=None,
        help="Allowed root directory boundary (default: <repo>/.scratch)",
    )
    p_out.add_argument("--file", required=True, help="Path to routing-telemetry JSONL file")

    return parser


def _cmd_validate(args: argparse.Namespace) -> int:
    try:
        events = read_telemetry_file(args.file, args.allowed_root)
        summary = summarize_events(events)
        _emit_json(
            {
                "gate": "l0-routing-telemetry",
                "command": "validate",
                "ok": True,
                "schema": SCHEMA_VERSION,
                "state": summary["state"],
                "event_count": summary["event_count"],
                "reason": None,
            }
        )
        return 0
    except (_TelemetryCliError, TelemetryValidationError) as exc:
        _emit_json(
            {
                "gate": "l0-routing-telemetry",
                "command": "validate",
                "ok": False,
                "schema": SCHEMA_VERSION,
                "state": "unknown",
                "event_count": None,
                "reason": _sanitize_reason(exc.reason_code),
            }
        )
        return 2


def _cmd_summarize(args: argparse.Namespace) -> int:
    emit = _emit_json if args.json else _emit_summary_text
    try:
        events = read_telemetry_file(args.file, args.allowed_root)
        summary = summarize_events(events)
        emit(summary)
        return 0
    except _TelemetryNotFoundError as exc:
        emit(_null_summary("unavailable", exc.reason_code))
        return 0
    except (_TelemetryCliError, TelemetryValidationError) as exc:
        emit(_null_summary("unknown", exc.reason_code))
        return 2


def _cmd_record_triage(args: argparse.Namespace) -> int:
    try:
        raw_input = _read_strict_json_input(args.input)
        event = _evaluate_triage_record_input(
            raw_input,
            task_id=args.task_id,
            adopted_route_arg=args.adopted_route,
            ts=_utc_now_iso8601(),
        )
        written = append_telemetry_event(event, args.file, args.allowed_root)
        _emit_json(
            {
                "gate": "l0-routing-telemetry",
                "command": "record-triage",
                "ok": True,
                "schema": SCHEMA_VERSION,
                "event_type": "triage",
                "task_id": written["task_id"],
                "l0_route": written["l0_route"],
                "adopted_route": written["adopted_route"],
                "risk_level": written["risk_level"],
                "score": written["score"],
                "reason": None,
            }
        )
        return 0
    except (_TelemetryCliError, TelemetryValidationError) as exc:
        _emit_json(
            {
                "gate": "l0-routing-telemetry",
                "command": "record-triage",
                "ok": False,
                "schema": SCHEMA_VERSION,
                "reason": _sanitize_reason(exc.reason_code),
            }
        )
        return 2


def _cmd_record_breaker(args: argparse.Namespace) -> int:
    try:
        raw_input = _read_strict_json_input(args.input)
        event = _evaluate_breaker_record_input(
            raw_input,
            task_id=args.task_id,
            ts=_utc_now_iso8601(),
        )
        written = append_telemetry_event(event, args.file, args.allowed_root)
        tripped = written["should_trip"] is True
        _emit_json(
            {
                "gate": "l0-routing-telemetry",
                "command": "record-breaker",
                "ok": not tripped,
                "schema": SCHEMA_VERSION,
                "event_type": "breaker",
                "task_id": written["task_id"],
                "state": written["state"],
                "should_trip": written["should_trip"],
                "recommended_action": written["recommended_action"],
                "executed_abort": False,
                "reason_codes": written["reason_codes"],
                "reason": None,
            }
        )
        return 1 if tripped else 0
    except (_TelemetryCliError, TelemetryValidationError) as exc:
        _emit_json(
            {
                "gate": "l0-routing-telemetry",
                "command": "record-breaker",
                "ok": False,
                "schema": SCHEMA_VERSION,
                "reason": _sanitize_reason(exc.reason_code),
            }
        )
        return 2


def _cmd_record_outcome(args: argparse.Namespace) -> int:
    try:
        event = build_outcome_event(
            task_id=args.task_id,
            ts=_utc_now_iso8601(),
            result=args.result,
        )
        written = append_telemetry_event(event, args.file, args.allowed_root)
        _emit_json(
            {
                "gate": "l0-routing-telemetry",
                "command": "record-outcome",
                "ok": True,
                "schema": SCHEMA_VERSION,
                "event_type": "outcome",
                "task_id": written["task_id"],
                "result": written["result"],
                "reason": None,
            }
        )
        return 0
    except (_TelemetryCliError, TelemetryValidationError) as exc:
        _emit_json(
            {
                "gate": "l0-routing-telemetry",
                "command": "record-outcome",
                "ok": False,
                "schema": SCHEMA_VERSION,
                "reason": _sanitize_reason(exc.reason_code),
            }
        )
        return 2


def main(argv: Optional[Sequence[str]] = None) -> int:
    raw_argv = list(sys.argv[1:] if argv is None else argv)
    safe_command = raw_argv[0] if (raw_argv and raw_argv[0] in _KNOWN_COMMANDS) else None
    parser = _build_parser()
    try:
        args = parser.parse_args(raw_argv)
        if args.command == "validate":
            return _cmd_validate(args)
        if args.command == "summarize":
            return _cmd_summarize(args)
        if args.command == "record-triage":
            return _cmd_record_triage(args)
        if args.command == "record-breaker":
            return _cmd_record_breaker(args)
        if args.command == "record-outcome":
            return _cmd_record_outcome(args)
        raise _TelemetryCliError("invalid_arguments")
    except _TelemetryCliError as exc:
        if safe_command == "summarize":
            if "--json" in raw_argv:
                _emit_json(_null_summary("unknown", exc.reason_code))
            else:
                _emit_summary_text(_null_summary("unknown", exc.reason_code))
        else:
            _emit_json(
                {
                    "gate": "l0-routing-telemetry",
                    "command": safe_command,
                    "ok": False,
                    "schema": SCHEMA_VERSION,
                    "state": "unknown",
                    "event_count": None,
                    "reason": _sanitize_reason(exc.reason_code),
                }
            )
        return 2
    except SystemExit as exc:
        code = exc.code if isinstance(exc.code, int) else 2
        return code
    except Exception:  # pragma: no cover - defensive fail-closed
        if safe_command == "summarize":
            if "--json" in raw_argv:
                _emit_json(_null_summary("unknown", "internal_error"))
            else:
                _emit_summary_text(_null_summary("unknown", "internal_error"))
        else:
            _emit_json(
                {
                    "gate": "l0-routing-telemetry",
                    "command": safe_command,
                    "ok": False,
                    "schema": SCHEMA_VERSION,
                    "state": "unknown",
                    "event_count": None,
                    "reason": "internal_error",
                }
            )
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
