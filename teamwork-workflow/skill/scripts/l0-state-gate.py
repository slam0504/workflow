#!/usr/bin/env python3
"""Deterministic L0 state gates for teamwork-workflow (WF-02/04/05/06/10).

Strictly read-only CLI using Python 3.9+ standard library only.
Exit codes:
  0  Gate passed / deterministic routing result produced
  1  Gate check failed (e.g., cyclic dependency, 3C confirm-gate rejected)
  2  CLI usage error, missing/unreadable/invalid UTF-8 file, or malformed Markdown
"""

from __future__ import annotations

import argparse
import json
import math
import re
import subprocess
import sys
from pathlib import Path
from typing import Any, Dict, Iterator, List, Optional, Tuple


class CliInputError(Exception):
    """Raised for invalid CLI arguments, unreadable files, or malformed input."""


class _StrictArgumentParser(argparse.ArgumentParser):
    def error(self, message: str) -> None:
        raise CliInputError(message)


MILESTONE_HEADING_RE = re.compile(
    r"^###\s+(M\d+(?:\.\d+)?)\s*[:：]\s*(.+?)\s*$"
)
MILESTONE_ID_RE = re.compile(r"^M\d+(?:\.\d+)?$")
DEPS_LINE_RE = re.compile(
    r"^\s*[-*]\s*(?:\*\*)?前置依賴(?:\*\*)?\s*[：:]\s*(.*)$"
)
META_GEN_RE = re.compile(
    r"^\s*(?:[-*]\s*)?(?:\*\*)?Current-Orchestrator-Gen(?:\*\*)?\s*[:：]\s*(.+?)\s*$"
)
META_DISPATCH_RE = re.compile(
    r"^\s*(?:[-*]\s*)?(?:\*\*)?Subagent-Dispatches-In-Gen(?:\*\*)?\s*[:：]\s*(.+?)\s*$"
)
TABLE_SEP_RE = re.compile(r"^\|(?:\s*:?-+:?\s*\|)+\s*$")
NON_NEG_INT_RE = re.compile(r"^\d+$")
FENCE_RE = re.compile(r"^\s*(`{3,}|~{3,})")

NONE_TOKENS = {
    "",
    "無",
    "none",
    "n/a",
    "na",
    "-",
    "--",
    "—",
    "–",
    "(無)",
    "（無）",
}

VALID_TIERS = ("fast", "default", "high")
ESCALATION_LADDER = {
    "fast": "default",
    "default": "high",
    "high": "high",
}

# Review-pack hard-blocker patterns (outside fenced code blocks)
RP_HARD_BLOCK_TAG_RE = re.compile(r"\[硬阻塞(?:[:：][^\]\n]*)?\]")
RP_CONCLUSION_FAIL_RE = re.compile(r"結論\s*[:：]\s*不通過")
RP_COUNT_NONZERO_RE = re.compile(r"硬阻塞\s*[:：]\s*[1-9]\d*")
RP_HARD_BLOCKER_EN_RE = re.compile(r"\bHARD\s+BLOCKER\b", re.IGNORECASE)
RP_STATUS_FAIL_RE = re.compile(
    r"(?:^|\b)(?:狀態|status|結論|result|pre-audit)\s*[:：]\s*FAIL\b",
    re.IGNORECASE,
)
RP_TAG_FAIL_RE = re.compile(r"\[FAIL\]", re.IGNORECASE)

# Audit report [阻塞] block & Tier-1 hard-blocker detection
HEADING_RE = re.compile(r"^\s*(#{1,6})\s+")
LIST_ITEM_RE = re.compile(r"^\s*(?:[-*+]\s+|\d+[.)]\s+)")
BLOCK_LIST_RE = re.compile(
    r"^\s*(?:(?:[-*+]|\d+[.)])\s+.*\[阻塞\]|(?:\*\*)?\[阻塞\])"
)
NEGATED_TIER1_RE = re.compile(
    r"(?:非|已無|無|不含|沒有|no\s+|non-?)\s*"
    r"(?:第一層(?:\s*硬阻塞)?|tier[\s-]*1(?:\s*hard\s*blocker)?|硬阻塞|"
    r"測試失敗|測試未過|單元測試失敗|整合測試失敗|"
    r"驗證失敗|自動化驗證失敗|驗收失敗|驗收指令失敗|"
    r"test\s+fail(?:ed|ure)?|verification\s+fail(?:ed|ure)?)",
    re.IGNORECASE,
)
TIER1_EXPLICIT_RE = re.compile(
    r"(?:第一層|tier[\s-]*1|硬阻塞)",
    re.IGNORECASE,
)
TIER1_SUMMARY_NONZERO_RE = re.compile(
    r"第一層(?:硬阻塞)?\s*[:：]\s*(?:[1-9]\d*|有|存在|true|yes)\b",
    re.IGNORECASE,
)
TIER1_KEYWORDS_RE = re.compile(
    r"(?:"
    r"測試失敗|測試未過|單元測試失敗|整合測試失敗|"
    r"驗證失敗|自動化驗證失敗|驗收失敗|驗收指令失敗|"
    r"規格未達|AC\s*未達|驗收標準未達|"
    r"越界修改|越界改檔|禁止修改檔案|"
    r"刪改既有測試|篡改既有測試|刪除既有測試|跳過既有測試|"
    r"假測試|mock\s*承重支|"
    r"未實作\s*stub|NotImplementedError|佔位符|"
    r"安全(?:漏洞|缺陷|問題|風險)|"
    r"權限(?:繞過|越界|缺陷|問題|檢查缺失|不足)|"
    r"資料(?:損毀|破壞|遺失)|不可逆資料損毀|"
    r"test\s+fail(?:ed|ure)?|verification\s+fail(?:ed|ure)?|"
    r"out-of-scope\s+modif|fake\s+test|unimplemented\s+stub|"
    r"security\s+vuln|privilege\s+escalation|data\s+corruption"
    r")",
    re.IGNORECASE,
)

GIT_RANGE_RE = re.compile(
    r"^([^\s/][^\s]*?)(?<![/.])\.\.\.?(?![/.])([^\s]+)$"
)


def _read_utf8_file(path_str: str, label: str) -> str:
    if not path_str or not path_str.strip():
        raise CliInputError(f"{label} path must not be empty")
    path = Path(path_str)
    if not path.exists():
        raise CliInputError(f"{label} file not found: {path_str}")
    if path.is_dir():
        raise CliInputError(f"{label} path is a directory: {path_str}")
    if not path.is_file():
        raise CliInputError(f"{label} path is not a regular file: {path_str}")
    try:
        raw = path.read_bytes()
    except OSError as exc:
        raise CliInputError(f"failed to read {label} file {path_str}: {exc}") from exc
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise CliInputError(
            f"{label} file is not valid UTF-8: {path_str} ({exc})"
        ) from exc
    return text.replace("\r\n", "\n").replace("\r", "\n")


def _iter_lines_with_fence_state(text: str) -> Iterator[Tuple[int, str, bool]]:
    in_fence = False
    fence_char = ""
    fence_len = 0
    for idx, line in enumerate(text.split("\n"), start=1):
        m = FENCE_RE.match(line)
        if m:
            marker = m.group(1)
            ch = marker[0]
            mlen = len(marker)
            if not in_fence:
                in_fence = True
                fence_char = ch
                fence_len = mlen
                yield idx, line, True
                continue
            if ch == fence_char and mlen >= fence_len and line.strip() == marker:
                in_fence = False
                fence_char = ""
                fence_len = 0
                yield idx, line, True
                continue
        yield idx, line, in_fence


def _iter_outside_fences(text: str) -> Iterator[Tuple[int, str]]:
    for idx, line, in_fence in _iter_lines_with_fence_state(text):
        if not in_fence:
            yield idx, line


def _parse_dep_list(raw_val: str, ms_id: str, path_str: str) -> List[str]:
    cleaned = raw_val.strip().replace("`", "")
    # Strip optional parenthetical notes like "M1（基礎）"
    cleaned = re.sub(r"（[^）]*）", " ", cleaned)
    cleaned = re.sub(r"\([^)]*\)", " ", cleaned)
    cleaned = cleaned.strip().rstrip("。").strip()
    if cleaned.lower() in NONE_TOKENS:
        return []

    tokens = [t.strip() for t in re.split(r"[,、;；/\s]+", cleaned) if t.strip()]
    deps: List[str] = []
    seen = set()
    for tok in tokens:
        tok_clean = tok.rstrip("。")
        if tok_clean.lower() in NONE_TOKENS:
            continue
        if not MILESTONE_ID_RE.match(tok_clean):
            raise CliInputError(
                f"invalid dependency token '{tok}' in {ms_id} ({path_str})"
            )
        if tok_clean not in seen:
            seen.add(tok_clean)
            deps.append(tok_clean)
    return deps


def _parse_milestones(text: str, path_str: str) -> Tuple[List[str], Dict[str, List[str]]]:
    order: List[str] = []
    deps_map: Dict[str, List[str]] = {}
    current_id: Optional[str] = None

    for _, line in _iter_outside_fences(text):
        m_head = MILESTONE_HEADING_RE.match(line)
        if m_head:
            ms_id = m_head.group(1)
            if ms_id in deps_map:
                raise CliInputError(
                    f"duplicate milestone '{ms_id}' in {path_str}"
                )
            order.append(ms_id)
            deps_map[ms_id] = []
            current_id = ms_id
            continue

        if current_id is not None:
            if line.startswith("## ") or line.startswith("### "):
                current_id = None
                continue
            m_dep = DEPS_LINE_RE.match(line)
            if m_dep:
                deps_map[current_id] = _parse_dep_list(
                    m_dep.group(1), current_id, path_str
                )

    if not order:
        raise CliInputError(f"no milestones (### M<N>: ...) found in {path_str}")

    defined = set(order)
    for ms_id in order:
        for dep in deps_map[ms_id]:
            if dep not in defined:
                raise CliInputError(
                    f"milestone {ms_id} references unknown dependency '{dep}' in {path_str}"
                )
    return order, deps_map


def _split_md_row(line: str) -> List[str]:
    stripped = line.strip()
    if stripped.startswith("|"):
        stripped = stripped[1:]
    if stripped.endswith("|"):
        stripped = stripped[:-1]
    return [cell.strip().strip("`").strip() for cell in stripped.split("|")]


def _parse_progress(text: str, path_str: str) -> Dict[str, Any]:
    gen_raw: Optional[str] = None
    dispatch_raw: Optional[str] = None
    in_table_section = False
    table_lines: List[str] = []

    for _, line in _iter_outside_fences(text):
        m_gen = META_GEN_RE.match(line)
        if m_gen and gen_raw is None:
            gen_raw = m_gen.group(1).strip().strip("`")
        m_disp = META_DISPATCH_RE.match(line)
        if m_disp and dispatch_raw is None:
            dispatch_raw = m_disp.group(1).strip().strip("`")

        if re.match(r"^##\s+里程碑狀態\s*$", line.strip()):
            in_table_section = True
            continue
        if in_table_section:
            if re.match(r"^##\s+", line.strip()):
                in_table_section = False
                continue
            if line.strip().startswith("|"):
                table_lines.append(line.strip())

    if len(table_lines) < 3:
        raise CliInputError(
            f"missing or empty '## 里程碑狀態' table in {path_str}"
        )

    header_cells = _split_md_row(table_lines[0])
    if not TABLE_SEP_RE.match(table_lines[1]):
        raise CliInputError(
            f"malformed Markdown table separator under '## 里程碑狀態' in {path_str}"
        )

    col_idx: Dict[str, int] = {}
    for idx, name in enumerate(header_cells):
        norm = name.strip().lower()
        if norm == "milestone":
            col_idx["milestone"] = idx
        elif norm in ("狀態", "status"):
            col_idx["status"] = idx
        elif norm in ("當前輪次", "round"):
            col_idx["round"] = idx
        elif norm in ("builder tier", "tier"):
            col_idx["tier"] = idx

    if "milestone" not in col_idx or "status" not in col_idx:
        raise CliInputError(
            f"'## 里程碑狀態' table must include 'Milestone' and '狀態' columns in {path_str}"
        )

    rows: List[Dict[str, str]] = []
    seen_ids = set()
    for raw_row in table_lines[2:]:
        cells = _split_md_row(raw_row)
        if len(cells) < max(col_idx.values()) + 1:
            raise CliInputError(
                f"malformed table row in '## 里程碑狀態' ({path_str}): {raw_row}"
            )
        ms_id = cells[col_idx["milestone"]]
        if not MILESTONE_ID_RE.match(ms_id):
            raise CliInputError(
                f"invalid milestone ID '{ms_id}' in {path_str}"
            )
        if ms_id in seen_ids:
            raise CliInputError(
                f"duplicate milestone row '{ms_id}' in {path_str}"
            )
        seen_ids.add(ms_id)

        status = cells[col_idx["status"]].lower()
        if not status:
            raise CliInputError(
                f"empty status for milestone '{ms_id}' in {path_str}"
            )

        rows.append(
            {
                "milestone": ms_id,
                "status": status,
                "round_raw": cells[col_idx["round"]] if "round" in col_idx else "",
                "tier_raw": cells[col_idx["tier"]].lower() if "tier" in col_idx else "",
            }
        )

    if not rows:
        raise CliInputError(
            f"'## 里程碑狀態' table has no data rows in {path_str}"
        )

    return {
        "gen_raw": gen_raw,
        "dispatch_raw": dispatch_raw,
        "rows": rows,
        "has_round_col": "round" in col_idx,
        "has_tier_col": "tier" in col_idx,
    }


def _emit_json(payload: Dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False, indent=2) + "\n")


def _cmd_route_plan(args: argparse.Namespace) -> int:
    text = _read_utf8_file(args.milestones, "milestones")
    order, deps_map = _parse_milestones(text, args.milestones)
    order_idx = {m: i for i, m in enumerate(order)}

    children: Dict[str, List[str]] = {m: [] for m in order}
    in_deg: Dict[str, int] = {m: 0 for m in order}
    for m in order:
        for dep in deps_map[m]:
            children[dep].append(m)
            in_deg[m] += 1

    parallel_groups: List[List[str]] = []
    wave = [m for m in order if in_deg[m] == 0]
    visited = 0
    while wave:
        parallel_groups.append(wave)
        visited += len(wave)
        next_candidates: List[str] = []
        for node in wave:
            for ch in children[node]:
                in_deg[ch] -= 1
                if in_deg[ch] == 0:
                    next_candidates.append(ch)
        wave = sorted(next_candidates, key=lambda x: order_idx[x])

    if visited < len(order):
        cycle_nodes = [m for m in order if in_deg[m] > 0]
        _emit_json(
            {
                "gate": "route-plan",
                "ok": False,
                "error": "cyclic dependency detected",
                "milestone_count": len(order),
                "has_cycle": True,
                "cycle_nodes": cycle_nodes,
            }
        )
        return 1

    has_parallel_tracks = any(len(g) > 1 for g in parallel_groups)
    count = len(order)
    high_coupling = bool(args.high_coupling)
    orchestrator_mode = (
        "sentinel_inline"
        if (count <= 2 and not has_parallel_tracks)
        else "orchestrator"
    )
    orchestrator_tier = "high" if (count > 4 or high_coupling) else "default"

    _emit_json(
        {
            "gate": "route-plan",
            "ok": True,
            "milestone_count": count,
            "milestones": order,
            "has_parallel_tracks": has_parallel_tracks,
            "parallel_groups": parallel_groups,
            "high_coupling": high_coupling,
            "orchestrator_mode": orchestrator_mode,
            "orchestrator_tier": orchestrator_tier,
        }
    )
    return 0


def _cmd_audit_route(args: argparse.Namespace) -> int:
    ms_text = _read_utf8_file(args.milestones, "milestones")
    prog_text = _read_utf8_file(args.progress, "progress")

    ms_order, _ = _parse_milestones(ms_text, args.milestones)
    prog = _parse_progress(prog_text, args.progress)

    ms_set = set(ms_order)
    status_by_id: Dict[str, str] = {}
    for row in prog["rows"]:
        mid = row["milestone"]
        if mid not in ms_set:
            raise CliInputError(
                f"progress.md references milestone '{mid}' not present in milestones.md"
            )
        status_by_id[mid] = row["status"]

    skipped = [m for m in ms_order if status_by_id.get(m, "pending") == "skipped-audit"]
    non_skip = [m for m in ms_order if status_by_id.get(m, "pending") != "skipped-audit"]

    if len(non_skip) == 1:
        audit_mode = "final"
        skip_milestone_audit = True
    elif len(non_skip) == 0:
        audit_mode = "none"
        skip_milestone_audit = True
    else:
        audit_mode = "milestone"
        skip_milestone_audit = False

    _emit_json(
        {
            "gate": "audit-route",
            "ok": True,
            "total_milestones": len(ms_order),
            "skipped_audit_count": len(skipped),
            "skipped_milestones": skipped,
            "non_skip_count": len(non_skip),
            "non_skip_milestones": non_skip,
            "audit_mode": audit_mode,
            "skip_milestone_audit": skip_milestone_audit,
        }
    )
    return 0


def _cmd_escalation(args: argparse.Namespace) -> int:
    prog_text = _read_utf8_file(args.progress, "progress")
    prog = _parse_progress(prog_text, args.progress)

    if not prog["has_round_col"] or not prog["has_tier_col"]:
        raise CliInputError(
            f"'## 里程碑狀態' table must include '當前輪次' and 'Builder Tier' columns in {args.progress}"
        )

    target = args.milestone.strip()
    if not MILESTONE_ID_RE.match(target):
        raise CliInputError(f"invalid --milestone value: '{args.milestone}'")

    row_match: Optional[Dict[str, str]] = None
    for row in prog["rows"]:
        if row["milestone"] == target:
            row_match = row
            break
    if row_match is None:
        raise CliInputError(
            f"milestone '{target}' not found in {args.progress}"
        )

    round_raw = row_match["round_raw"]
    if not NON_NEG_INT_RE.match(round_raw):
        raise CliInputError(
            f"invalid 當前輪次 '{round_raw}' for {target} in {args.progress}"
        )
    rnd = int(round_raw)

    current_tier = row_match["tier_raw"]
    if current_tier not in VALID_TIERS:
        raise CliInputError(
            f"invalid Builder Tier '{current_tier}' for {target} in {args.progress} (expected fast|default|high)"
        )

    recommended_tier = current_tier if rnd < 2 else ESCALATION_LADDER[current_tier]
    escalated = recommended_tier != current_tier

    _emit_json(
        {
            "gate": "escalation",
            "ok": True,
            "milestone": target,
            "round": rnd,
            "current_tier": current_tier,
            "recommended_tier": recommended_tier,
            "escalated": escalated,
            "confirm_round_eligible_round": rnd >= 3,
        }
    )
    return 0


def _build_handover_skeleton(
    gen: int,
    completed: List[Dict[str, Any]],
    active: List[Dict[str, Any]],
    triggered_reasons: List[str],
) -> str:
    lines = [
        f"# Handover: Generation {gen} -> {gen + 1}",
        "",
        "## 已完成里程碑與證據",
    ]
    if completed:
        for row in completed:
            lines.append(
                f"- {row['milestone']}（狀態：{row['status']}，輪次：{row['round']}）"
            )
    else:
        lines.append("- 無")

    lines.extend(["", "## 未完成里程碑"])
    if active:
        for row in active:
            tier = row["tier"] or "fast"
            lines.append(
                f"- {row['milestone']}（狀態：{row['status']}，當前輪次：{row['round']}，Builder Tier：{tier}）"
            )
    else:
        lines.append("- 無")

    reasons_str = ", ".join(triggered_reasons) if triggered_reasons else "無"
    lines.extend(
        [
            "",
            "## 當前工作樹與環境狀態",
            "- Git 分支 / worktree：...",
            "- 已知待清理暫存檔：無",
            "",
            "## 已知地雷與決策紀錄",
            f"- 觸發交接原因：{reasons_str}",
            "",
            "## 下一步精確指令",
            "1. 讀取 request.md、milestones.md、progress.md 與本交接檔，接續未完成里程碑。",
            "",
        ]
    )
    return "\n".join(lines)


def _cmd_succession(args: argparse.Namespace) -> int:
    try:
        context_pct = float(args.context_pct)
    except ValueError as exc:
        raise CliInputError(
            f"--context-pct must be a number (got '{args.context_pct}')"
        ) from exc
    if math.isnan(context_pct) or math.isinf(context_pct) or context_pct < 0.0 or context_pct > 100.0:
        raise CliInputError(
            f"--context-pct must be within 0..100 (got '{args.context_pct}')"
        )

    if args.completed_threshold is not None:
        if not NON_NEG_INT_RE.match(args.completed_threshold) or int(args.completed_threshold) < 1:
            raise CliInputError(
                f"--completed-threshold must be a positive integer (got '{args.completed_threshold}')"
            )
        threshold = int(args.completed_threshold)
    else:
        threshold = 3 if args.milestone_weight == "light" else 2

    prog_text = _read_utf8_file(args.progress, "progress")
    prog = _parse_progress(prog_text, args.progress)

    if not prog["has_round_col"]:
        raise CliInputError(
            f"'## 里程碑狀態' table must include '當前輪次' column in {args.progress}"
        )

    dispatch_raw = prog["dispatch_raw"]
    if dispatch_raw is None or not NON_NEG_INT_RE.match(dispatch_raw):
        raise CliInputError(
            f"missing or invalid 'Subagent-Dispatches-In-Gen' in {args.progress}"
        )
    dispatches = int(dispatch_raw)

    gen_raw = prog["gen_raw"]
    if gen_raw is None:
        gen = 1
    else:
        if not NON_NEG_INT_RE.match(gen_raw) or int(gen_raw) < 1:
            raise CliInputError(
                f"invalid 'Current-Orchestrator-Gen' ('{gen_raw}') in {args.progress}"
            )
        gen = int(gen_raw)

    completed: List[Dict[str, Any]] = []
    active: List[Dict[str, Any]] = []
    for row in prog["rows"]:
        if not NON_NEG_INT_RE.match(row["round_raw"]):
            raise CliInputError(
                f"invalid 當前輪次 '{row['round_raw']}' for {row['milestone']} in {args.progress}"
            )
        item = {
            "milestone": row["milestone"],
            "status": row["status"],
            "round": int(row["round_raw"]),
            "tier": row["tier_raw"],
        }
        if item["status"] in ("passed", "skipped-audit"):
            completed.append(item)
        else:
            active.append(item)

    rejected_ge_2 = [item["milestone"] for item in active if item["round"] >= 2]

    triggered_reasons: List[str] = []
    if len(completed) >= threshold:
        triggered_reasons.append("completed_milestones_threshold")
    if dispatches > 8:
        triggered_reasons.append("subagent_dispatches_over_8")
    if rejected_ge_2:
        triggered_reasons.append("milestone_rejected_ge_2")
    if context_pct > 55.0:
        triggered_reasons.append("context_pct_over_55")

    payload: Dict[str, Any] = {
        "gate": "succession",
        "ok": True,
        "should_handover": bool(triggered_reasons),
        "triggered_reasons": triggered_reasons,
        "current_gen": gen,
        "milestone_weight": args.milestone_weight,
        "completed_threshold": threshold,
        "completed_milestones_count": len(completed),
        "completed_milestones": [item["milestone"] for item in completed],
        "subagent_dispatches_in_gen": dispatches,
        "rejected_ge_2_milestones": rejected_ge_2,
        "context_pct": context_pct,
    }
    if args.skeleton:
        payload["handover_skeleton"] = _build_handover_skeleton(
            gen, completed, active, triggered_reasons
        )
    _emit_json(payload)
    return 0


def _check_review_pack_clean(text: str) -> Tuple[bool, List[str]]:
    if not text.strip():
        return False, ["review-pack is empty"]

    reasons: List[str] = []
    in_hb_section = False
    for line_no, line in _iter_outside_fences(text):
        stripped = line.strip()
        if re.match(r"^###\s+硬阻塞判定\s*$", stripped):
            in_hb_section = True
            continue
        if in_hb_section:
            if stripped.startswith("#") or stripped == "<<<審查包結束>>>":
                in_hb_section = False
            elif stripped.startswith("-") or stripped.startswith("*"):
                item_body = re.sub(r"^[-*]\s*", "", stripped).strip()
                if item_body.lower() not in ("無硬阻塞", "無", "none", "n/a", "-"):
                    reasons.append(f"line {line_no}: {stripped}")

        if RP_HARD_BLOCK_TAG_RE.search(line):
            reasons.append(f"line {line_no}: unresolved [硬阻塞] marker")
        elif RP_CONCLUSION_FAIL_RE.search(line):
            reasons.append(f"line {line_no}: review-pack conclusion is 不通過")
        elif RP_COUNT_NONZERO_RE.search(line):
            reasons.append(f"line {line_no}: non-zero 硬阻塞 count")
        elif RP_HARD_BLOCKER_EN_RE.search(line):
            reasons.append(f"line {line_no}: HARD BLOCKER marker")
        elif RP_STATUS_FAIL_RE.search(line) or RP_TAG_FAIL_RE.search(line):
            reasons.append(f"line {line_no}: FAIL status marker")

    # Deduplicate preserving order
    dedup = list(dict.fromkeys(reasons))
    return (len(dedup) == 0), dedup


def _line_indent(line: str) -> int:
    n = 0
    for ch in line:
        if ch == " ":
            n += 1
        elif ch == "\t":
            n += 4
        else:
            break
    return n


def _extract_blocker_blocks(text: str) -> List[Tuple[int, str]]:
    lines = list(_iter_lines_with_fence_state(text))
    blocks: List[Tuple[int, str]] = []
    i = 0
    total = len(lines)
    while i < total:
        line_no, line, in_fence = lines[i]
        if in_fence:
            i += 1
            continue
        m_head = HEADING_RE.match(line)
        is_block_head = bool(m_head) and "[阻塞]" in line
        is_block_list = (not m_head) and bool(BLOCK_LIST_RE.match(line))
        if not is_block_head and not is_block_list:
            i += 1
            continue

        head_level = len(m_head.group(1)) if m_head else 0
        base_ind = _line_indent(line)
        buf = [line]
        j = i + 1
        saw_blank = False
        while j < total:
            _, nxt, nxt_in_fence = lines[j]
            if nxt_in_fence:
                if is_block_head:
                    buf.append(nxt)
                    j += 1
                    continue
                # List-item blocker: indented/attached fenced block belongs to item;
                # top-level fenced block after a blank line ends the list item.
                _, _, prev_in_fence = lines[j - 1]
                if not prev_in_fence and saw_blank and _line_indent(nxt) <= base_ind:
                    break
                buf.append(nxt)
                j += 1
                continue
            if not nxt.strip():
                saw_blank = True
                j += 1
                continue
            m_nxt_head = HEADING_RE.match(nxt)
            if re.match(r"^審計結論\s*[:：]", nxt.strip()):
                break
            if is_block_head:
                if m_nxt_head:
                    nxt_level = len(m_nxt_head.group(1))
                    if nxt_level <= head_level or "[阻塞]" in nxt:
                        break
                buf.append(nxt)
                j += 1
                continue
            # List-item blocker continuation
            if m_nxt_head:
                break
            nxt_ind = _line_indent(nxt)
            is_nxt_list = bool(LIST_ITEM_RE.match(nxt)) or bool(BLOCK_LIST_RE.match(nxt))
            if is_nxt_list and nxt_ind <= base_ind:
                break
            if saw_blank and nxt_ind <= base_ind:
                break
            buf.append(nxt)
            j += 1

        blocks.append((line_no, "\n".join(buf)))
        i = j
    return blocks


def _has_unnegated_tier1_marker(block_text: str) -> bool:
    sanitized = NEGATED_TIER1_RE.sub(" ", block_text)
    if TIER1_EXPLICIT_RE.search(sanitized):
        return True
    if TIER1_KEYWORDS_RE.search(sanitized):
        return True
    return False


def _check_prev_audit_no_tier1(text: str) -> Tuple[bool, List[str]]:
    if not text.strip():
        return False, ["prev-audit is empty"]

    reasons: List[str] = []
    for line_no, line in _iter_outside_fences(text):
        sanitized = NEGATED_TIER1_RE.sub(" ", line)
        if TIER1_SUMMARY_NONZERO_RE.search(sanitized):
            reasons.append(f"line {line_no}: explicit Tier-1 hard blocker summary")

    for line_no, block in _extract_blocker_blocks(text):
        if _has_unnegated_tier1_marker(block):
            first_line = block.split("\n", 1)[0].strip()
            reasons.append(f"line {line_no}: Tier-1 blocker -> {first_line}")

    dedup = list(dict.fromkeys(reasons))
    return (len(dedup) == 0), dedup


def _check_confirm_scope(
    scope: Optional[str], workdir: Optional[str]
) -> Tuple[bool, str]:
    if scope is None or not scope.strip():
        return False, "confirm-scope is empty or omitted"
    cleaned = scope.strip()
    if "\x00" in cleaned or "\n" in cleaned or "\r" in cleaned:
        return False, "confirm-scope contains control characters"

    if workdir is None:
        return True, "non-empty scope (no --workdir provided)"

    wd_path = Path(workdir).resolve()

    m_range = GIT_RANGE_RE.match(cleaned)
    if m_range:
        left, right = m_range.group(1), m_range.group(2)
        if left.startswith("-") or right.startswith("-"):
            return False, f"invalid git range endpoint starting with '-': {cleaned}"
        for endpoint in (left, right):
            proc = subprocess.run(
                ["git", "-C", str(wd_path), "rev-parse", "--verify", "--quiet", endpoint],
                capture_output=True,
                text=True,
                encoding="utf-8",
                check=False,
            )
            if proc.returncode != 0:
                return (
                    False,
                    f"git rev-parse --verify failed for endpoint '{endpoint}' in {wd_path}",
                )
        return True, f"verified git range {left}..{right}"

    # Otherwise verify as file/directory path inside workdir
    cand = Path(cleaned)
    if not cand.is_absolute():
        cand = wd_path / cand
    if not cand.exists():
        return False, f"scope path does not exist in workdir: {cleaned}"
    try:
        resolved = cand.resolve()
        resolved.relative_to(wd_path)
    except (OSError, ValueError):
        return False, f"scope path escapes workdir: {cleaned}"
    return True, f"verified path inside workdir: {cleaned}"


def _cmd_confirm_gate(args: argparse.Namespace) -> int:
    try:
        rnd = int(args.round)
    except ValueError as exc:
        raise CliInputError(
            f"--round must be an integer (got '{args.round}')"
        ) from exc

    if args.workdir is not None:
        wd = Path(args.workdir)
        if not wd.exists() or not wd.is_dir():
            raise CliInputError(f"--workdir not found or not a directory: {args.workdir}")

    checks: Dict[str, bool] = {}
    details: Dict[str, Any] = {}
    failed_checks: List[str] = []

    # 1. round == 3
    round_ok = rnd == 3
    checks["round_is_3"] = round_ok
    if not round_ok:
        failed_checks.append("round_is_3")
        details["round_is_3"] = f"expected round 3, got {rnd}"

    # 2. review-pack exists and passes pre-audit without unresolved hard blocks
    if not args.review_pack:
        checks["review_pack_clean"] = False
        failed_checks.append("review_pack_clean")
        details["review_pack_clean"] = "review-pack not provided"
    else:
        rp_path = Path(args.review_pack)
        if not rp_path.exists():
            checks["review_pack_clean"] = False
            failed_checks.append("review_pack_clean")
            details["review_pack_clean"] = f"review-pack file not found: {args.review_pack}"
        else:
            rp_text = _read_utf8_file(args.review_pack, "review-pack")
            rp_ok, rp_reasons = _check_review_pack_clean(rp_text)
            checks["review_pack_clean"] = rp_ok
            if not rp_ok:
                failed_checks.append("review_pack_clean")
                details["review_pack_clean"] = rp_reasons

    # 3. prev-audit exists and contains no Tier-1 hard blocker
    if not args.prev_audit:
        checks["prev_audit_no_tier1_blocker"] = False
        failed_checks.append("prev_audit_no_tier1_blocker")
        details["prev_audit_no_tier1_blocker"] = "prev-audit not provided"
    else:
        pa_path = Path(args.prev_audit)
        if not pa_path.exists():
            checks["prev_audit_no_tier1_blocker"] = False
            failed_checks.append("prev_audit_no_tier1_blocker")
            details["prev_audit_no_tier1_blocker"] = f"prev-audit file not found: {args.prev_audit}"
        else:
            pa_text = _read_utf8_file(args.prev_audit, "prev-audit")
            pa_ok, pa_reasons = _check_prev_audit_no_tier1(pa_text)
            checks["prev_audit_no_tier1_blocker"] = pa_ok
            if not pa_ok:
                failed_checks.append("prev_audit_no_tier1_blocker")
                details["prev_audit_no_tier1_blocker"] = pa_reasons

    # 4. --user-authorized explicitly provided
    auth_ok = bool(args.user_authorized)
    checks["user_authorized"] = auth_ok
    if not auth_ok:
        failed_checks.append("user_authorized")
        details["user_authorized"] = "--user-authorized flag was not provided"

    # 5. --confirm-scope non-empty and valid in workdir (if workdir provided)
    scope_ok, scope_msg = _check_confirm_scope(args.confirm_scope, args.workdir)
    checks["confirm_scope_valid"] = scope_ok
    if not scope_ok:
        failed_checks.append("confirm_scope_valid")
        details["confirm_scope_valid"] = scope_msg

    ok = len(failed_checks) == 0
    _emit_json(
        {
            "gate": "confirm-gate",
            "ok": ok,
            "round": rnd,
            "checks": checks,
            "failed_checks": failed_checks,
            "details": details,
        }
    )
    return 0 if ok else 1


def _forward_sibling_script(script_name: str, forward_args: List[str]) -> int:
    script_path = Path(__file__).resolve().parent / script_name
    if not script_path.is_file():
        raise CliInputError(f"sibling gate script not found: {script_path}")
    proc = subprocess.run(
        [sys.executable, "-B", str(script_path), *forward_args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=False,
    )
    if proc.stdout:
        sys.stdout.write(proc.stdout)
    if proc.stderr:
        sys.stderr.write(proc.stderr)
    return proc.returncode


def _cmd_triage(args: argparse.Namespace) -> int:
    forward_args: List[str] = []
    if args.input is not None:
        forward_args.extend(["--input", args.input])
    if args.batch is not None:
        forward_args.extend(["--batch", args.batch])
    if args.thresholds is not None:
        forward_args.extend(["--thresholds", args.thresholds])
    if args.force_route is not None:
        forward_args.extend(["--force-route", args.force_route])
    return _forward_sibling_script("l0-triage.py", forward_args)


def _cmd_circuit_breaker(args: argparse.Namespace) -> int:
    forward_args: List[str] = []
    if args.input is not None:
        forward_args.extend(["--input", args.input])
    if args.batch is not None:
        forward_args.extend(["--batch", args.batch])
    if args.thresholds is not None:
        forward_args.extend(["--thresholds", args.thresholds])
    if args.trace_out is not None:
        forward_args.extend(["--trace-out", args.trace_out])
    return _forward_sibling_script("l0-circuit-breaker.py", forward_args)


def _build_parser() -> _StrictArgumentParser:
    parser = _StrictArgumentParser(
        prog="l0-state-gate.py",
        description="Deterministic L0 state gates for teamwork-workflow.",
    )
    sub = parser.add_subparsers(dest="command")

    p_rp = sub.add_parser("route-plan", help="WF-02 milestone count & DAG parallel-track router")
    p_rp.add_argument("--milestones", required=True, help="Path to milestones.md")
    p_rp.add_argument("--high-coupling", action="store_true", help="Mark plan as high-coupling")

    p_ar = sub.add_parser("audit-route", help="WF-04 single non-skip milestone audit router")
    p_ar.add_argument("--milestones", required=True, help="Path to milestones.md")
    p_ar.add_argument("--progress", required=True, help="Path to progress.md")

    p_es = sub.add_parser("escalation", help="WF-05 Builder tier escalation calculator")
    p_es.add_argument("--progress", required=True, help="Path to progress.md")
    p_es.add_argument("--milestone", required=True, help="Target milestone ID (e.g. M1)")

    p_su = sub.add_parser("succession", help="WF-06 Self-Succession 4-threshold evaluator")
    p_su.add_argument("--progress", required=True, help="Path to progress.md")
    p_su.add_argument(
        "--milestone-weight",
        choices=("light", "heavy"),
        default="light",
        help="Milestone weight class (default: light)",
    )
    p_su.add_argument(
        "--completed-threshold",
        default=None,
        help="Optional positive integer override for completed milestone threshold",
    )
    p_su.add_argument(
        "--context-pct",
        default="0.0",
        help="Current context usage percentage in 0..100 (default: 0.0)",
    )
    p_su.add_argument(
        "--skeleton",
        action="store_true",
        help="Include compliant handover.md skeleton in JSON output",
    )

    p_cg = sub.add_parser("confirm-gate", help="WF-10 3C confirmation-round eligibility gate")
    p_cg.add_argument("--round", required=True, help="Audit round integer")
    p_cg.add_argument("--review-pack", default=None, help="Path to review-pack.md")
    p_cg.add_argument("--prev-audit", default=None, help="Path to previous-round audit report")
    p_cg.add_argument("--confirm-scope", default=None, help="Diff range (A..B) or file path")
    p_cg.add_argument("--workdir", default=None, help="Target git workdir for scope verification")
    p_cg.add_argument(
        "--user-authorized",
        action="store_true",
        help="Explicit user authorization for 3C confirm round",
    )

    p_tr = sub.add_parser("triage", help="WF-Triage deterministic task triage router and batch evaluator")
    p_tr.add_argument("--input", default=None, help="Path to single-task input JSON")
    p_tr.add_argument("--batch", default=None, help="Path to batch benchmark fixture JSON")
    p_tr.add_argument("--thresholds", default=None, help="Optional override thresholds JSON path")
    p_tr.add_argument(
        "--force-route",
        default=None,
        help="Optional forced route (fast|standard|mcts); downgrades are rejected (exit 2)",
    )

    p_cb = sub.add_parser(
        "circuit-breaker",
        help="WF-Breaker deterministic circuit breaker gate (2A recommend-only)",
    )
    p_cb.add_argument("--input", default=None, help="Path to single state/events JSON")
    p_cb.add_argument("--batch", default=None, help="Path to batch fixture JSON")
    p_cb.add_argument("--thresholds", default=None, help="Optional override thresholds JSON path")
    p_cb.add_argument(
        "--trace-out",
        default=None,
        help="Optional trace output path (strictly confined to .scratch/)",
    )

    return parser


def main(argv: Optional[List[str]] = None) -> int:
    parser = _build_parser()
    try:
        args = parser.parse_args(argv)
        if not args.command:
            raise CliInputError(
                "a subcommand is required (route-plan|audit-route|escalation|succession|confirm-gate|triage|circuit-breaker)"
            )
        if args.command == "route-plan":
            return _cmd_route_plan(args)
        if args.command == "audit-route":
            return _cmd_audit_route(args)
        if args.command == "escalation":
            return _cmd_escalation(args)
        if args.command == "succession":
            return _cmd_succession(args)
        if args.command == "confirm-gate":
            return _cmd_confirm_gate(args)
        if args.command == "triage":
            return _cmd_triage(args)
        if args.command == "circuit-breaker":
            return _cmd_circuit_breaker(args)
        raise CliInputError(f"unknown subcommand: {args.command}")
    except CliInputError as exc:
        sys.stderr.write(f"Error: {exc}\n")
        return 2
    except SystemExit as exc:
        code = exc.code if isinstance(exc.code, int) else 2
        return code
    except Exception as exc:  # pragma: no cover - defensive fail-closed
        sys.stderr.write(f"Error: unexpected internal failure: {exc}\n")
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
