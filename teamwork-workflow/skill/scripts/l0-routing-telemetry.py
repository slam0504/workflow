#!/usr/bin/env python3
"""Deterministic L0 routing telemetry domain validation and read-only CLI (WFRT).

Architecture:
  1. Pure Domain Layer (zero I/O imports; operates only on plain data).
  2. CLI & I/O Outer Layer (strict path isolation, O_NOFOLLOW reads, JSONL CLI).

Exit codes:
  0  Validation passed, or summarize succeeded (available / zero / unavailable)
  2  CLI usage error, missing file on validate, invalid JSON/schema/whitelist,
     downgrade attempt, executed_abort!=false, path/symlink escape, or size limit exceeded
"""

from __future__ import annotations

from datetime import datetime, timedelta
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
import json  # noqa: E402
import os  # noqa: E402
from pathlib import Path  # noqa: E402
import stat  # noqa: E402
import sys  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
DEFAULT_ALLOWED_ROOT = REPO_ROOT / ".scratch"

_KNOWN_COMMANDS: FrozenSet[str] = frozenset({"validate", "summarize"})
_SAFE_REASON_RE = re.compile(r"\A[a-z0-9_:-]{1,48}\Z")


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
    norm = path_str.rstrip("/") or "/"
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


def _walk_no_symlinks(base: Path, extra_parts: Tuple[str, ...], *, leaf_must_be_dir: bool) -> None:
    cur = base
    last_idx = len(extra_parts) - 1
    for idx, part in enumerate(extra_parts):
        cur = cur / part
        try:
            st = os.lstat(str(cur))
        except FileNotFoundError:
            break
        except OSError:
            raise _PathSecurityError("path_access_error")
        if stat.S_ISLNK(st.st_mode):
            raise _PathSecurityError("symlink_not_allowed")
        if (idx < last_idx or leaf_must_be_dir) and not stat.S_ISDIR(st.st_mode):
            raise _PathSecurityError("invalid_parent_path")


def _walk_path_components_no_symlinks(abs_path: Path, *, leaf_must_be_dir: bool) -> None:
    parts = abs_path.parts
    if len(parts) <= 1:
        return
    start_idx = 1
    base = Path(parts[0])
    # On macOS, /var is an OS-managed symlink to /private/var.
    if (
        sys.platform == "darwin"
        and len(parts) >= 2
        and parts[0] == "/"
        and parts[1] == "var"
        and os.path.realpath("/var") == "/private/var"
    ):
        base = Path("/private/var")
        start_idx = 2
    if start_idx < len(parts):
        _walk_no_symlinks(base, parts[start_idx:], leaf_must_be_dir=leaf_must_be_dir)


def resolve_safe_telemetry_path(
    file_arg: str,
    allowed_root_arg: Optional[str] = None,
) -> Path:
    """Resolve and enforce strict containment and anti-symlink rules on a telemetry file."""
    clean_file = _validate_raw_path_arg(file_arg, is_root=False)

    if allowed_root_arg is None:
        root_raw = DEFAULT_ALLOWED_ROOT
    else:
        clean_root = _validate_raw_path_arg(allowed_root_arg, is_root=True)
        root_p = Path(clean_root)
        root_raw = root_p if root_p.is_absolute() else (Path.cwd() / root_p)

    abs_root = Path(os.path.abspath(str(root_raw)))
    if abs_root == Path("/") or _is_forbidden_tmp_path(str(abs_root)):
        raise _PathSecurityError("forbidden_tmp_path" if _is_forbidden_tmp_path(str(abs_root)) else "invalid_allowed_root")

    # Verify no symlink or non-directory exists along allowed_root's ancestor chain.
    _walk_path_components_no_symlinks(abs_root, leaf_must_be_dir=True)

    resolved_root = abs_root.resolve(strict=False)
    if resolved_root == Path("/") or _is_forbidden_tmp_path(str(resolved_root)):
        raise _PathSecurityError("forbidden_tmp_path" if _is_forbidden_tmp_path(str(resolved_root)) else "invalid_allowed_root")

    file_p = Path(clean_file)
    cand_raw = file_p if file_p.is_absolute() else (Path.cwd() / file_p)
    abs_cand = Path(os.path.abspath(str(cand_raw)))
    if _is_forbidden_tmp_path(str(abs_cand)):
        raise _PathSecurityError("forbidden_tmp_path")

    # Walk every component of abs_cand to reject symlinked parents or targets.
    _walk_path_components_no_symlinks(abs_cand, leaf_must_be_dir=False)

    resolved_cand = abs_cand.resolve(strict=False)
    if _is_forbidden_tmp_path(str(resolved_cand)):
        raise _PathSecurityError("forbidden_tmp_path")
    if resolved_cand == resolved_root or not resolved_cand.is_relative_to(resolved_root):
        raise _PathSecurityError("path_outside_allowed_root")

    # Also walk resolved path components inside resolved_root to guard against symlink traversal.
    rel_resolved = resolved_cand.relative_to(resolved_root).parts
    _walk_no_symlinks(resolved_root, rel_resolved, leaf_must_be_dir=False)

    return resolved_cand


def _reject_json_constant(_token: str) -> Any:
    raise _TelemetryFormatError("invalid_json")


def _reject_duplicate_keys(pairs: List[Tuple[str, Any]]) -> Dict[str, Any]:
    obj: Dict[str, Any] = {}
    for key, val in pairs:
        if key in obj:
            raise _TelemetryFormatError("duplicate_json_key")
        obj[key] = val
    return obj


def read_telemetry_file(
    file_arg: str,
    allowed_root_arg: Optional[str] = None,
) -> List[Dict[str, Any]]:
    """Safely read and validate all non-empty JSONL events from a telemetry file."""
    safe_path = resolve_safe_telemetry_path(file_arg, allowed_root_arg)

    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
    try:
        fd = os.open(str(safe_path), flags)
    except FileNotFoundError as exc:
        raise _TelemetryNotFoundError("file_not_found") from exc
    except OSError as exc:
        if exc.errno == errno.ELOOP:
            raise _PathSecurityError("symlink_not_allowed") from exc
        raise _TelemetryCliError("unreadable_file") from exc

    chunks: List[bytes] = []
    total_bytes = 0
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise _TelemetryCliError("not_regular_file")
        if st.st_size > MAX_FILE_BYTES:
            raise _TelemetryOversizeError("file_too_large")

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
    finally:
        os.close(fd)

    raw_bytes = b"".join(chunks)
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
        except json.JSONDecodeError as exc:
            raise _TelemetryFormatError("invalid_json") from exc
        if not isinstance(parsed, dict):
            raise _TelemetryFormatError("event_not_object")
        events.append(validate_event(parsed))

    return events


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
        description="Deterministic L0 routing telemetry validator and summarizer (WFRT).",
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
