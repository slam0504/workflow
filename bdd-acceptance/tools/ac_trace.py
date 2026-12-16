#!/usr/bin/env python3
"""ac_trace：核對驗收規格、核准紀錄、測試清單與測試原始碼。

實作 --coverage-only、--red、--run（含 --regression、--cases）、--diff、--verify-chain。
--run 未加 --regression 時逐測試以案例指紋綁定紅燈證據。
只用 Python 3 標準函式庫，單一檔案，不 import 同目錄的其他模組。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import re
import secrets
import shlex
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

CASE_ID_RE = re.compile(r"^[A-Z0-9]{2,6}_S\d{2}_\d+$")
PREFIX_RE = re.compile(r"^- ID 前綴：([A-Z0-9]{2,6})\s*$")
VERSION_RE = re.compile(r"^v([1-9][0-9]*)$")
HEX40_RE = re.compile(r"^[0-9a-fA-F]{40}$")
EXCEPTION_KINDS = ("人工", "延後驗證")
JUNIT_EARLY_SLACK = 2.0  # JUnit 檔修改時間早於本次開始時間超過這個秒數就拒絕採用
REPORT_FOOTER = ("本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；"
                 "測試是否真的驗證了預期行為，需由審查核對交付證據。")

# 核准紀錄欄位：屬性名 -> 中文名稱（依契約順序）
APPROVAL_FIELDS = {
    "version": "版本",
    "spec_path": "規格路徑",
    "spec_commit": "規格 commit",
    "spec_hash": "規格雜湊",
    "approved_on": "核准日期",
    "user_quote": "使用者原話",
    "scope": "核准範圍",
}


class UsageError(Exception):
    """使用錯誤或輸入檔格式錯誤（結束碼 2）。"""


@dataclass
class Section:
    name: str
    kind: str  # preamble | common | plain | scenario
    scenario_id: str | None
    lines: list


@dataclass
class Case:
    id: str
    desc: str
    expected: str
    kind: str
    status: str
    automation: str
    data_plan: str
    scenario: str = ""
    cells: tuple = ()


@dataclass
class Spec:
    prefix: str
    cases: dict
    sections: list = field(default_factory=list)


@dataclass
class TableRow:
    fingerprint: str
    status: str
    approved_in: str


@dataclass
class Approval:
    version: str
    spec_path: str
    spec_commit: str
    spec_hash: str
    exceptions: dict
    approved_on: str = ""
    user_quote: str = ""
    scope: str = ""
    prev_version: str = ""
    prev_hash: str = ""
    table: dict | None = None
    diff_rows: list | None = None
    legacy: bool = True


@dataclass
class DiffResult:
    rows: list  # [(異動, 項目, 說明)]
    table: dict  # {項目: TableRow}
    violations: list  # list[Finding]
    version: str
    summary: str


@dataclass
class ManifestRow:
    case_id: str
    test_id: str
    source: str


@dataclass
class Finding:
    code: str
    case_id: str | None
    detail: str
    fatal: bool = True


@dataclass
class TestResult:
    test_id: str
    result: str  # pass | failure | error | skipped
    type: str = ""
    message: str = ""
    count: int = 1  # 同一測試識別在 JUnit 中出現的次數


@dataclass
class RunResult:
    run_dir: Path
    started: float
    ended: float
    exit_code: int
    results: dict
    data_sources: list
    integrity: list  # 完整性問題（執行前後的 HEAD 與工作目錄）；非空即為非正式證據
    errors: list  # JUnit 讀取與資料來源宣告的問題（失敗，但不是完整性問題）
    head: str = ""
    cmd: str = ""


@dataclass
class TestView:
    test_id: str
    result: object  # TestResult 或 None（未執行）
    modes: list  # 測試自己宣告的資料模式
    source: str = ""  # 測試清單登記的原始檔
    line: object = None  # 原始檔中含測試名稱的第一行行號


@dataclass
class CaseView:
    case: Case
    exception: object  # (種類, 剩餘風險) 或 None
    tests: list
    status: str  # 通過 | 失敗 | 未通過 | 缺少測試
    notes: list
    ok: bool  # 必驗案例本次是否通過（含資料模式檢查）
    data_fatal: list  # 資料來源的失敗說明
    assert_src: object = None  # (原始檔, 行號, 該行內容) 或 None
    src_missing: bool = False


class JunitError(Exception):
    """JUnit 結果檔缺少、無法解析或過舊。"""


@dataclass
class Context:
    root: Path
    spec: Spec
    approval: Approval
    manifest: list
    args: argparse.Namespace
    spec_hash: str = ""
    spec_repo: Path | None = None
    fingerprints: dict = field(default_factory=dict)
    extra: dict = field(default_factory=dict)


# ---------- 讀檔與解析 ----------

def read_text(path: Path, what: str) -> str:
    try:
        return Path(path).read_bytes().decode("utf-8-sig")
    except FileNotFoundError:
        raise UsageError(f"找不到{what}：{path}")
    except (OSError, UnicodeDecodeError) as e:
        raise UsageError(f"無法讀取{what}（{path}）：{e}")


def table_cells(line: str):
    """Markdown 表格列的儲存格（去前後空白）；不是表格列時回傳 None。"""
    s = line.strip()
    if not s.startswith("|"):
        return None
    s = s[1:]
    if s.endswith("|"):
        s = s[:-1]
    return [c.strip() for c in s.split("|")]


def clean(cell: str) -> str:
    return cell.strip().strip("`").strip()


def decode_spec(data: bytes, what: str) -> str:
    """規格內容唯一解碼入口（UTF-8 BOM 去除）。"""
    try:
        return data.decode("utf-8-sig")
    except UnicodeDecodeError as e:
        raise UsageError(f"無法解碼{what}：{e}")


def spec_lines(text: str) -> list[str]:
    """規格內容唯一切行入口：僅把 CRLF 轉成 LF 再依 LF 切開。"""
    return text.replace("\r\n", "\n").split("\n")


def spec_cells(line: str) -> list[str] | None:
    """規格表格列欄位（只去半形空格與 Tab，保留行尾 | 後的空字串）；非表格列回傳 None。"""
    first_pipe = line.find("|")
    if first_pipe == -1 or line[:first_pipe].strip(" \t") != "":
        return None
    return [c.strip(" \t") for c in line.split("|")[1:]]


def read_spec_blob(repo: Path, blob: str, *, strict_git=False) -> str | None:
    """讀取並解碼規格。綁定失敗證據時保留 Git 例外，其他呼叫沿用 None。"""
    if not blob:
        return None
    try:
        p = subprocess.run(["git", "-C", str(repo), "cat-file", "blob", blob], capture_output=True)
        p.check_returncode()
    except (OSError, subprocess.CalledProcessError):
        if strict_git:
            raise
        return None
    return decode_spec(p.stdout, f"規格 blob {blob}")


def _unquote_cell(cell: str) -> str:
    s = cell.strip(" \t")
    if len(s) >= 2 and s[0] == "`" and s[-1] == "`" and s.count("`") == 2:
        return s[1:-1].strip(" \t")
    return s


def parse_spec_text(text: str, what: str) -> Spec:
    """依設計 6.1 切分區段、正規化並解析案例。"""
    raw_lines = spec_lines(text)
    raw_sections: list[tuple[str, list[tuple[object, bool]]]] = []
    cur_title = "開頭"
    cur_items: list[tuple[object, bool]] = []
    in_fence = False
    prefix = None

    for ln in raw_lines:
        stripped = ln.strip(" \t")
        if stripped.startswith("```"):
            in_fence = not in_fence
            cur_items.append((ln, True))
            continue
        if in_fence:
            cur_items.append((ln, True))
            continue
        if prefix is None:
            m_pre = PREFIX_RE.match(ln)
            if m_pre:
                prefix = m_pre.group(1)
        if ln.startswith("## "):
            raw_sections.append((cur_title, cur_items))
            cur_title = ln[3:].strip(" \t")
            cur_items = [(ln, False)]
            continue
        cells = spec_cells(ln)
        cur_items.append((cells if cells is not None else ln, False))
    raw_sections.append((cur_title, cur_items))

    if prefix is None:
        raise UsageError(f"規格格式錯誤：找不到「- ID 前綴：<PREFIX>」行（{what}）")

    scen_re = re.compile(rf"^({re.escape(prefix)}_S\d{{2}})(?:[ \t]+.*|$)")
    case_id_re = re.compile(rf"^{re.escape(prefix)}_S\d{{2}}_\d+$")

    sections: list[Section] = []
    cases: dict = {}
    seen_non_scen = {"開頭"}
    seen_scen: set[str] = set()

    for idx, (title, items) in enumerate(raw_sections):
        while (
            items
            and not items[-1][1]
            and isinstance(items[-1][0], str)
            and items[-1][0].strip(" \t") == ""
        ):
            items.pop()

        if idx == 0:
            kind = "preamble"
            name = "開頭"
            scenario_id = None
        elif title == "共同約定":
            kind = "common"
            name = "共同約定"
            scenario_id = None
        else:
            m_scen = scen_re.match(title)
            if m_scen:
                kind = "scenario"
                name = title
                scenario_id = m_scen.group(1)
            else:
                kind = "plain"
                name = title
                scenario_id = None

        if kind != "preamble":
            if kind == "scenario":
                if scenario_id in seen_scen:
                    raise UsageError(f"規格格式錯誤：情境 ID 重複 {scenario_id}（{what}）")
                seen_scen.add(scenario_id)
            else:
                if name == "開頭":
                    raise UsageError(f"規格格式錯誤：非開頭區段不可取名為「開頭」（{what}）")
                if name in seen_non_scen:
                    raise UsageError(f"規格格式錯誤：非情境區段名稱重複「{name}」（{what}）")
                seen_non_scen.add(name)

        norm_lines = [val for val, _ in items]
        sections.append(Section(name=name, kind=kind, scenario_id=scenario_id, lines=norm_lines))

        if kind == "scenario":
            has_gherkin = False
            fence_open = False
            scen_case_count = 0
            for val, fenced in items:
                if fenced and isinstance(val, str):
                    s = val.strip(" \t")
                    if s.startswith("```"):
                        if not fence_open and s.lower().startswith("```gherkin"):
                            has_gherkin = True
                        fence_open = not fence_open
                elif not fenced and isinstance(val, list) and val:
                    cid = val[0].strip(" \t").strip("`").strip(" \t")
                    if not case_id_re.match(cid):
                        continue
                    cid_scen = cid.rsplit("_", 1)[0]
                    if cid_scen != scenario_id:
                        raise UsageError(
                            f"規格格式錯誤：案例 {cid} 位於情境 {scenario_id} 中（{what}）")
                    if cid in cases:
                        raise UsageError(f"規格格式錯誤：案例 ID 重複 {cid}（{what}）")
                    row_fields = val[:-1] if val[-1] == "" else list(val)
                    cleaned = [_unquote_cell(c) for c in row_fields] + [""] * 7
                    m_plan = re.match(r"(fake|sandbox|real)", cleaned[6])
                    cases[cid] = Case(
                        cid, cleaned[1], cleaned[2], cleaned[3], cleaned[4], cleaned[5],
                        m_plan.group(1) if m_plan else cleaned[6],
                        scenario=scenario_id,
                        cells=tuple(val),
                    )
                    scen_case_count += 1
            if not has_gherkin:
                raise UsageError(f"規格格式錯誤：情境 {scenario_id} 缺少 Gherkin 區塊（{what}）")
            if scen_case_count == 0:
                raise UsageError(f"規格格式錯誤：情境 {scenario_id} 沒有任何案例列（{what}）")

    return Spec(prefix=prefix, cases=cases, sections=sections)


def parse_spec(path: Path) -> Spec:
    p = Path(path)
    try:
        data = p.read_bytes()
    except FileNotFoundError:
        raise UsageError(f"找不到規格：{path}")
    except OSError as e:
        raise UsageError(f"無法讀取規格（{path}）：{e}")
    text = decode_spec(data, f"規格（{path}）")
    return parse_spec_text(text, str(path))


def _sha256_json(obj) -> str:
    payload = json.dumps(obj, ensure_ascii=False, separators=(",", ":"))
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def common_for(spec: Spec, case_id: str) -> list:
    """回傳綁定至指定案例的共同約定正規化行清單；無共同約定時回傳 []。"""
    for sec in spec.sections:
        if sec.kind == "common":
            return list(sec.lines)
    return []


def fingerprints(spec: Spec) -> dict[str, str]:
    """計算規格中全部案例與非情境區段的指紋。"""
    case_id_re = re.compile(rf"^{re.escape(spec.prefix)}_S\d{{2}}_\d+$")
    out: dict[str, str] = {}
    scen_without_cases: dict[str, list] = {}
    for sec in spec.sections:
        if sec.kind == "scenario":
            kept = []
            for item in sec.lines:
                if isinstance(item, list) and item:
                    cid = item[0].strip(" \t").strip("`").strip(" \t")
                    if case_id_re.match(cid):
                        continue
                kept.append(item)
            scen_without_cases[sec.scenario_id] = kept
        else:
            out[f"區段：{sec.name}"] = _sha256_json(["section", sec.name, sec.lines])
    for cid, case in spec.cases.items():
        scen_lines = scen_without_cases[case.scenario]
        out[cid] = _sha256_json(["case", common_for(spec, cid), scen_lines, list(case.cells)])
    return out


def parse_approval(path: Path, role: str = "current") -> Approval:
    text = read_text(path, "核准紀錄")
    labels = {v: k for k, v in APPROVAL_FIELDS.items()}
    opt_labels = {"前一版": "prev_version", "前一版雜湊": "prev_hash"}
    all_labels = {**labels, **opt_labels}
    values: dict = {}
    opt_values: dict = {}
    section_kind: str | None = None
    exceptions: dict = {}
    diff_rows: list | None = None
    table: dict | None = None
    has_prev_field = False
    has_table_section = False
    tbl_header = None
    tbl_sep = False
    problems = []
    for line in text.splitlines():
        m = re.match(r"^- (%s)：(.*)$" % "|".join(re.escape(x) for x in all_labels), line.strip())
        if m and section_kind is None:
            key = all_labels[m.group(1)]
            val = m.group(2).strip()
            if key in opt_values or m.group(1) in opt_labels:
                if key == "prev_version":
                    has_prev_field = True
                opt_values.setdefault(key, val)
            else:
                values.setdefault(key, val)
            continue
        if line.startswith("## "):
            heading = line[3:].strip()
            if heading.startswith("接受的例外"):
                section_kind = "exceptions"
            elif heading == "本版差異":
                section_kind = "diff"
                if diff_rows is None:
                    diff_rows = []
                tbl_header, tbl_sep = None, False
            elif heading == "指紋表":
                section_kind = "table"
                has_table_section = True
                if table is None:
                    table = {}
                tbl_header, tbl_sep = None, False
            else:
                section_kind = "other"
            continue
        if section_kind == "exceptions":
            cells = table_cells(line)
            if cells and len(cells) >= 2 and CASE_ID_RE.match(clean(cells[0])):
                cid, kind = clean(cells[0]), clean(cells[1])
                risk = clean(cells[2]) if len(cells) > 2 else ""
                if kind not in EXCEPTION_KINDS:
                    problems.append(f"例外種類不合法：{cid} 的「{kind}」（只接受 {'、'.join(EXCEPTION_KINDS)}）")
                exceptions[cid] = (kind, risk)
        elif section_kind == "diff":
            cells = table_cells(line)
            if cells:
                if tbl_header is None:
                    tbl_header = [clean(c) for c in cells]
                    continue
                if not tbl_sep and all(re.match(r"^:?-+:?$", c) for c in cells):
                    tbl_sep = True
                    continue
                padded = [clean(c) for c in cells] + [""] * 4
                diff_rows.append((padded[0], padded[1], padded[2], padded[3]))
        elif section_kind == "table":
            cells = table_cells(line)
            if cells:
                if tbl_header is None:
                    tbl_header = [clean(c) for c in cells]
                    continue
                if not tbl_sep and all(re.match(r"^:?-+:?$", c) for c in cells):
                    tbl_sep = True
                    continue
                padded = [clean(c) for c in cells] + [""] * 4
                item, fp, status, approved_in = padded[0], padded[1], padded[2], padded[3]
                if item:
                    if item in table:
                        problems.append(f"指紋表項目重複：{item}")
                    table[item] = TableRow(fp, status, approved_in)
                    if status not in ("有效", "作廢"):
                        problems.append(f"指紋表「狀態」不合法：{item} 的「{status}」（只接受 有效、作廢）")
                    if not VERSION_RE.match(approved_in):
                        problems.append(f"指紋表「核准於」格式不合法：{item} 的 {approved_in!r}（必須符合 v<數字>）")
    for key, label in APPROVAL_FIELDS.items():
        if key not in values:
            problems.append(f"核准紀錄缺少欄位：{label}")
        elif not values[key]:
            problems.append(f"核准紀錄欄位空白：{label}")
    if has_prev_field and not has_table_section:
        problems.append("核准紀錄有「前一版」欄卻缺少「指紋表」一節")
    legacy = (not has_table_section) and (not has_prev_field)
    if legacy and role == "current":
        problems.append("舊格式核准紀錄不被接受：需要新格式（含「## 指紋表」一節）")
    if not legacy:
        ver_str = values.get("version", "")
        m_ver = VERSION_RE.match(ver_str) if ver_str else None
        if ver_str and not m_ver:
            problems.append(f"核准紀錄「版本」格式不合法：{ver_str!r}（必須符合 v<正整數>）")
        sc_str = values.get("spec_commit", "")
        if sc_str and not HEX40_RE.match(sc_str):
            problems.append(f"核准紀錄「規格 commit」格式不合法：{sc_str!r}（必須為 40 碼十六進位）")
        if m_ver and int(m_ver.group(1)) > 1:
            if "prev_version" not in opt_values:
                problems.append("核准紀錄 v2 以後缺少欄位：前一版")
            elif not opt_values["prev_version"]:
                problems.append("核准紀錄 v2 以後欄位空白：前一版")
            if "prev_hash" not in opt_values:
                problems.append("核准紀錄 v2 以後缺少欄位：前一版雜湊")
            elif not opt_values["prev_hash"]:
                problems.append("核准紀錄 v2 以後欄位空白：前一版雜湊")
            elif not HEX40_RE.match(opt_values["prev_hash"]):
                problems.append(
                    f"核准紀錄「前一版雜湊」格式不合法：{opt_values['prev_hash']!r}（必須為 40 碼十六進位）")
        if role != "chain" and m_ver and table is not None:
            rec_ver_num = int(m_ver.group(1))
            for item, row in table.items():
                m_app = VERSION_RE.match(row.approved_in)
                if m_app and int(m_app.group(1)) > rec_ver_num:
                    problems.append(
                        f"指紋表「核准於」不可大於本紀錄版本：{item} 的 {row.approved_in} > {ver_str}")
    if problems:
        raise UsageError("核准紀錄格式錯誤（%s）：\n%s" % (path, "\n".join(problems)))
    return Approval(
        exceptions=exceptions,
        prev_version=opt_values.get("prev_version", ""),
        prev_hash=opt_values.get("prev_hash", ""),
        table=table,
        diff_rows=diff_rows,
        legacy=legacy,
        **values,
    )


def table_from_legacy(repo: Path, approval: Approval) -> dict[str, TableRow]:
    """將舊格式核准紀錄換算為指紋表（設計 6.6）；驗證失敗時拋 UsageError。"""
    if not SHA_RE.match(approval.spec_commit):
        raise UsageError(f"舊格式核准紀錄的規格 commit 格式不合法：{approval.spec_commit!r}")
    rc, out, err = _git(repo, "rev-parse", "--verify", "--quiet",
                        f"{approval.spec_commit}:{approval.spec_path}")
    if rc != 0:
        raise UsageError(
            f"無法從規格 commit {approval.spec_commit} 取得規格路徑 {approval.spec_path} 的 blob：{err}")
    commit_blob = out.strip()
    if commit_blob != approval.spec_hash:
        raise UsageError(
            f"舊格式核准紀錄的規格雜湊 {approval.spec_hash} 與 commit {approval.spec_commit} 中 "
            f"{approval.spec_path} 的 blob {commit_blob} 不符")
    text = read_spec_blob(repo, approval.spec_hash)
    if text is None:
        raise UsageError(f"無法讀取規格 blob：{approval.spec_hash}")
    old_spec = parse_spec_text(text, f"blob {approval.spec_hash}")
    fps = fingerprints(old_spec)
    return {item: TableRow(fp, "有效", approval.version) for item, fp in fps.items()}


def id_rule_violations(spec: Spec, prev_table: dict[str, TableRow]) -> list[Finding]:
    """依設計 6.5 以前一版指紋表為基準檢查 ID 規則。"""
    findings: list[Finding] = []
    case_parts_re = re.compile(r"^([A-Z0-9]{2,6}_S(\d{2}))_(\d+)$")
    prev_by_scen: dict[str, list[tuple[str, int, str]]] = {}
    prev_max_scen = 0
    for item, row in prev_table.items():
        if item.startswith("區段："):
            continue
        m = case_parts_re.match(item)
        if not m:
            continue
        scen_id = m.group(1)
        scen_num = int(m.group(2))
        case_num = int(m.group(3))
        if scen_num > prev_max_scen:
            prev_max_scen = scen_num
        prev_by_scen.setdefault(scen_id, []).append((item, case_num, row.status))

    retired_scenarios = {
        sid for sid, entries in prev_by_scen.items()
        if entries and all(st == "作廢" for _, _, st in entries)
    }
    max_case_by_scen = {
        sid: max(num for _, num, _ in entries)
        for sid, entries in prev_by_scen.items()
    }

    for cid in spec.cases:
        if cid in prev_table and prev_table[cid].status == "作廢":
            findings.append(Finding(
                "retired-case-reused", cid, f"{cid}：已作廢的 ID 被重新使用"))

    for sec in spec.sections:
        if sec.kind != "scenario":
            continue
        sid = sec.scenario_id
        if sid in retired_scenarios:
            findings.append(Finding(
                "retired-scenario-reused", sid, f"{sid}：已作廢的情境 ID 被重新使用"))
        elif sid not in prev_by_scen:
            s_num = int(sid.rsplit("_S", 1)[1])
            if s_num <= prev_max_scen:
                findings.append(Finding(
                    "scenario-number-not-greater", sid,
                    f"{sid}：新增情境編號 {s_num:02d} 必須大於前一版最大情境編號 {prev_max_scen:02d}"))

    for cid, case in spec.cases.items():
        if cid not in prev_table and case.scenario in prev_by_scen:
            c_num = int(cid.rsplit("_", 1)[1])
            prev_max = max_case_by_scen[case.scenario]
            if c_num <= prev_max:
                findings.append(Finding(
                    "case-number-not-greater", cid,
                    f"{cid}：新增案例流水號 {c_num} 必須大於前一版同情境最大流水號 {prev_max}"))

    return findings


def compute_diff(spec: Spec, prev_table: dict[str, TableRow] | None, prev_version: str | None) -> DiffResult:
    """計算本版差異與指紋表（設計 6.2、6.3、6.5）。"""
    curr_fps = fingerprints(spec)
    rows: list[tuple[str, str, str]] = []
    table: dict[str, TableRow] = {}
    sec_changes: list[str] = []

    if prev_table is None:
        version = "v1"
        violations: list[Finding] = []
        added = 0
        for cid, case in spec.cases.items():
            added += 1
            rows.append(("新增", cid, _one_line(case.desc)))
            table[cid] = TableRow(curr_fps[cid], "有效", version)
        for sec in spec.sections:
            if sec.kind == "scenario":
                continue
            key = f"區段：{sec.name}"
            desc = "全部案例的指紋隨之改變" if sec.kind == "common" else "不影響案例指紋"
            sec_changes.append(sec.name)
            rows.append(("區段新增", key, desc))
            table[key] = TableRow(curr_fps[key], "有效", version)
        summary = (
            f"新增 {added}、修改 0、移除 0、未變 0；"
            f"區段變動：{'、'.join(sec_changes) if sec_changes else '無'}"
        )
        return DiffResult(rows=rows, table=table, violations=violations, version=version, summary=summary)

    m_ver = re.match(r"^v([1-9][0-9]*)$", (prev_version or "").strip())
    if not m_ver:
        raise UsageError(f"前一版核准紀錄的版本號格式不合法：{prev_version!r}（應為 v<數字>）")
    version = f"v{int(m_ver.group(1)) + 1}"
    violations = id_rule_violations(spec, prev_table)

    added = modified = removed = unchanged = 0
    for cid, case in spec.cases.items():
        if cid not in prev_table:
            added += 1
            rows.append(("新增", cid, _one_line(case.desc)))
            table[cid] = TableRow(curr_fps[cid], "有效", version)
        else:
            prev_row = prev_table[cid]
            if curr_fps[cid] != prev_row.fingerprint or prev_row.status == "作廢":
                modified += 1
                change = "修改（既有，不要求紅燈）" if case.status == "既有" else "修改"
                rows.append((change, cid, _one_line(case.desc)))
                table[cid] = TableRow(curr_fps[cid], "有效", version)
            else:
                unchanged += 1
                table[cid] = TableRow(prev_row.fingerprint, "有效", prev_row.approved_in)

    for item, prev_row in prev_table.items():
        if item.startswith("區段：") or item in spec.cases:
            continue
        if prev_row.status == "有效":
            removed += 1
            rows.append(("移除", item, ""))
            table[item] = TableRow(prev_row.fingerprint, "作廢", version)
        else:
            table[item] = TableRow(prev_row.fingerprint, "作廢", prev_row.approved_in)

    for sec in spec.sections:
        if sec.kind == "scenario":
            continue
        key = f"區段：{sec.name}"
        desc = "全部案例的指紋隨之改變" if sec.kind == "common" else "不影響案例指紋"
        if key not in prev_table:
            sec_changes.append(sec.name)
            rows.append(("區段新增", key, desc))
            table[key] = TableRow(curr_fps[key], "有效", version)
        else:
            prev_row = prev_table[key]
            if curr_fps[key] != prev_row.fingerprint:
                sec_changes.append(sec.name)
                rows.append(("區段修改", key, desc))
                table[key] = TableRow(curr_fps[key], "有效", version)
            else:
                table[key] = TableRow(prev_row.fingerprint, "有效", prev_row.approved_in)

    for item in prev_table:
        if item.startswith("區段：") and item not in curr_fps:
            sec_name = item[len("區段："):]
            desc = "全部案例的指紋隨之改變" if item == "區段：共同約定" else "不影響案例指紋"
            sec_changes.append(sec_name)
            rows.append(("區段移除", item, desc))

    summary = (
        f"新增 {added}、修改 {modified}、移除 {removed}、未變 {unchanged}；"
        f"區段變動：{'、'.join(sec_changes) if sec_changes else '無'}"
    )
    return DiffResult(rows=rows, table=table, violations=violations, version=version, summary=summary)


def render_diff(result: DiffResult) -> str:
    """輸出 --diff 的 Markdown 內容；違反 ID 規則時只輸出結論與違規項目。"""
    if result.violations:
        lines = ["結論：不通過", ""]
        for f in result.violations:
            lines.append(f"- {f.detail}")
        return "\n".join(lines) + "\n"
    lines = [
        "## 本版差異",
        "",
        f"- 摘要：{result.summary}",
        "",
        "| 異動 | 項目 | 說明 | 來源 |",
        "|---|---|---|---|",
    ]
    for change, item, desc in result.rows:
        lines.append(f"| {change} | {item} | {desc} |  |")
    lines += [
        "",
        "## 指紋表",
        "",
        "| 項目 | 指紋 | 狀態 | 核准於 |",
        "|---|---|---|---|",
    ]
    for item, row in result.table.items():
        lines.append(f"| {item} | {row.fingerprint} | {row.status} | {row.approved_in} |")
    return "\n".join(lines) + "\n"


def parse_manifest(path: Path) -> list:
    text = read_text(path, "測試清單")
    rows = []
    for line in text.splitlines():
        cells = table_cells(line)
        if not cells or len(cells) < 3 or not CASE_ID_RE.match(clean(cells[0])):
            continue
        rows.append(ManifestRow(clean(cells[0]), clean(cells[1]), clean(cells[2])))
    return rows


def id_in_name(case_id: str, text: str) -> bool:
    return re.search(r"(?<![A-Z0-9])" + re.escape(case_id) + r"(?![0-9])", text) is not None


def test_name(test_id: str) -> str:
    """測試識別 <classname>::<name> 以第一個 :: 切開，取 name。"""
    return test_id.split("::", 1)[1] if "::" in test_id else test_id


# ---------- git ----------

def git_out(cwd: Path, *args: str) -> str:
    try:
        p = subprocess.run(["git", *args], cwd=str(cwd), capture_output=True,
                           text=True, encoding="utf-8")
    except OSError as e:
        raise UsageError(f"無法執行 git：{e}")
    if p.returncode != 0:
        raise UsageError(f"git {' '.join(args)} 失敗：{p.stderr.strip()}")
    return p.stdout.strip()


def spec_repo(spec_path: Path) -> Path:
    """取得規格檔所在 git repo／worktree 的根目錄；失敗時拋 UsageError。"""
    p = Path(spec_path).resolve()
    parent = p if p.is_dir() else p.parent
    if not parent.is_dir():
        raise UsageError(f"找不到規格所在目錄：{spec_path}")
    return Path(git_out(parent, "rev-parse", "--show-toplevel"))


def spec_file_findings(
    spec_path: Path,
    spec_hash: str,
    s_repo: Path | None = None,
    raw_spec: str | None = None,
) -> list[Finding]:
    """在規格檔所屬 git repo 獨立執行三項檢查：已追蹤、與 HEAD 相同、git 物件存在。"""
    repo = (s_repo or spec_repo(spec_path)).resolve()
    display = raw_spec if raw_spec is not None else str(spec_path)
    try:
        rel = Path(spec_path).resolve().relative_to(repo).as_posix()
    except ValueError:
        rel = str(spec_path).replace("\\", "/")
    findings: list[Finding] = []

    rc_ls, _, err_ls = _git(repo, "ls-files", "--error-unmatch", "--", rel)
    if rc_ls != 0:
        findings.append(Finding(
            "spec-untracked", None,
            f"非正式證據：規格檔 {display} 未追蹤" + (f"（{err_ls}）" if err_ls else "")))

    rc_diff, _, err_diff = _git(repo, "diff", "--quiet", "HEAD", "--", rel)
    if rc_diff != 0:
        findings.append(Finding(
            "spec-dirty", None,
            f"非正式證據：規格檔 {display} 與 HEAD 不同"
            + (f"（{err_diff}）" if rc_diff != 1 and err_diff else "")))

    rc_obj, _, err_obj = _git(repo, "cat-file", "-e", spec_hash)
    if rc_obj != 0:
        findings.append(Finding(
            "spec-object-missing", None,
            f"非正式證據：規格檔 {display} 的雜湊 {spec_hash} 在 git 物件庫中沒有對應的物件"
            + (f"（{err_obj}）" if err_obj else "")))

    return findings


# ---------- 核對 ----------

def approval_findings(ctx: Context) -> list[Finding]:
    """核對新格式核准紀錄：使用者原話、規格與指紋表、從規格 commit 重算與祖先關係。"""
    findings: list[Finding] = []
    approval = ctx.approval
    curr_fps = ctx.fingerprints
    table = approval.table or {}

    # 使用者原話檢查（ACT_S16_6）
    if not re.search(rf"(?<![A-Za-z0-9]){re.escape(approval.version)}(?![0-9])", approval.user_quote):
        findings.append(Finding(
            "user-quote-missing-version", None,
            f"核准紀錄使用者原話缺少版本號：{approval.version}"))
    if approval.spec_commit[:7].lower() not in approval.user_quote.lower():
        findings.append(Finding(
            "user-quote-missing-spec-commit", None,
            f"核准紀錄使用者原話缺少規格 commit 前 7 碼：{approval.spec_commit[:7]}"))

    # 規格與指紋表核對（ACT_S17_1–S17_6、ACT_S02_4）
    for cid in ctx.spec.cases:
        if cid not in table:
            findings.append(Finding("unapproved-case", cid, f"{cid}：尚未核准的案例（不在核准紀錄指紋表中）"))
        elif table[cid].status == "作廢":
            findings.append(Finding("retired-id-reused", cid, f"{cid}：已作廢的 ID 被重新使用"))
        elif table[cid].fingerprint != curr_fps[cid]:
            findings.append(Finding("case-modified", cid, f"{cid}：核准後被修改（指紋與核准紀錄不符）"))

    for item, row in table.items():
        if item.startswith("區段："):
            continue
        if row.status == "有效" and item not in ctx.spec.cases:
            findings.append(Finding(
                "approved-case-removed", item,
                f"{item}：已核准的案例被移除，尚未重新核准"))

    for sec in ctx.spec.sections:
        if sec.kind == "scenario":
            continue
        key = f"區段：{sec.name}"
        if key not in table:
            findings.append(Finding("unapproved-section", None, f"{key}：尚未核准的區段（不在核准紀錄指紋表中）"))
        elif table[key].status == "作廢":
            findings.append(Finding("retired-section-reused", None, f"{key}：已作廢的 ID 被重新使用（尚未核准的區段）"))
        elif table[key].fingerprint != curr_fps[key]:
            findings.append(Finding("section-modified", None, f"{key}：核准後被修改（指紋與核准紀錄不符）"))

    for item, row in table.items():
        if not item.startswith("區段："):
            continue
        if row.status == "有效" and item not in curr_fps:
            findings.append(Finding(
                "approved-section-removed", None,
                f"{item}：已核准的區段被移除，尚未重新核准"))

    # 從規格 commit 重算與祖先關係（ACT_S18_1–S18_6）
    sc = approval.spec_commit
    s_repo = ctx.spec_repo or spec_repo(Path(ctx.args.spec))
    rc_commit, _, err_commit = _git(s_repo, "cat-file", "-e", f"{sc}^{{commit}}")
    if rc_commit != 0:
        findings.append(Finding(
            "spec-commit-missing", None,
            f"找不到規格 commit：{sc}" + (f"（{err_commit}）" if err_commit else "")))
    else:
        rc_anc, _, err_anc = _git(ctx.root, "merge-base", "--is-ancestor", sc, "HEAD")
        if rc_anc != 0:
            findings.append(Finding(
                "spec-commit-not-ancestor", None,
                f"規格 commit {sc} 不是 HEAD 的祖先" + (f"（{err_anc}）" if rc_anc != 1 and err_anc else "")))

        spec_rel_git = approval.spec_path.replace("\\", "/")
        rc_blob, blob_out, _ = _git(s_repo, "rev-parse", "--verify", "--quiet", f"{sc}:{spec_rel_git}")
        if rc_blob != 0 or not blob_out.strip():
            findings.append(Finding(
                "spec-commit-content-mismatch", None,
                f"核准紀錄與規格 commit 的內容不符：無法從 {sc} 取得 {spec_rel_git}"))
        else:
            blob_sha = blob_out.strip()
            try:
                blob_text = read_spec_blob(s_repo, blob_sha)
                if blob_text is None:
                    raise UsageError(f"無法讀取規格 blob {blob_sha}")
                commit_spec = parse_spec_text(blob_text, f"{sc}:{spec_rel_git}")
                commit_fps = fingerprints(commit_spec)
            except UsageError as e:
                findings.append(Finding(
                    "spec-commit-content-mismatch", None,
                    f"核准紀錄與規格 commit 的內容不符（{e}）"))
            else:
                active_table = {item: row.fingerprint for item, row in table.items() if row.status == "有效"}
                if active_table != commit_fps:
                    findings.append(Finding(
                        "spec-commit-content-mismatch", None,
                        f"核准紀錄的指紋表與規格 commit 的內容不符（{sc}）"))

    return findings


def coverage_findings(ctx: Context) -> list:
    findings = []
    spec = ctx.spec
    by_case: dict = {}
    for row in ctx.manifest:
        by_case.setdefault(row.case_id, []).append(row)
    for cid, case in spec.cases.items():
        if case.automation == "人工":
            continue
        if cid not in by_case:
            findings.append(Finding("missing-test", cid, f"{cid}：缺少測試（測試清單沒有任何一列）"))
    sources: dict = {}
    for row in ctx.manifest:
        if row.case_id not in spec.cases:
            findings.append(Finding(
                "orphan-id", row.case_id,
                f"{row.case_id}：孤兒 ID（測試清單的 {row.test_id} 對應的案例 ID 不在規格中）"))
            continue
        if row.source not in sources:
            p = ctx.root / row.source
            try:
                sources[row.source] = p.read_bytes().decode("utf-8-sig") if p.is_file() else None
            except (OSError, UnicodeDecodeError):
                sources[row.source] = None
        text = sources[row.source]
        name = test_name(row.test_id)
        if text is None:
            findings.append(Finding(
                "source-missing", row.case_id,
                f"{row.case_id}：找不到原始檔 {row.source}（測試 {row.test_id}）"))
        elif not re.search(r"(?<![A-Za-z0-9_])%s(?![A-Za-z0-9_])" % re.escape(name), text):
            findings.append(Finding(
                "name-missing", row.case_id,
                f"{row.case_id}：找不到測試名稱 {name}（原始檔 {row.source}，測試 {row.test_id}）"))
    return findings


# ---------- 執行與 JUnit ----------

def quote_path(p) -> str:
    return '"%s"' % p if os.name == "nt" else shlex.quote(str(p))


def ensure_scratch_excluded(root: Path) -> None:
    """.scratch/ 未被 ignore 時加進 info/exclude（只在本機生效，不改追蹤中的檔案）。"""
    p = subprocess.run(["git", "check-ignore", "-q", ".scratch/"], cwd=str(root),
                       capture_output=True)
    if p.returncode == 0:
        return
    if p.returncode != 1:
        raise UsageError("git check-ignore 失敗：" + p.stderr.decode("utf-8", "replace").strip())
    path = Path(git_out(root, "rev-parse", "--git-path", "info/exclude"))
    if not path.is_absolute():
        path = root / path
    path.parent.mkdir(parents=True, exist_ok=True)
    existing = path.read_text(encoding="utf-8") if path.exists() else ""
    if ".scratch/" not in existing.splitlines():
        with open(path, "a", encoding="utf-8", newline="\n") as f:
            f.write(("" if not existing or existing.endswith("\n") else "\n") + ".scratch/\n")


def make_run_dir(root: Path) -> Path:
    runs = root / ".scratch" / "ac-runs"
    runs.mkdir(parents=True, exist_ok=True)
    for _ in range(20):
        run_dir = runs / secrets.token_hex(4)
        try:
            run_dir.mkdir()
        except FileExistsError:
            continue
        if any(run_dir.iterdir()):
            raise UsageError(f"執行目錄建立後不是空的：{run_dir}")
        return run_dir
    raise UsageError(f"無法建立不重複的執行目錄：{runs}")


def read_junit(run_dir: Path, started: float) -> dict:
    """讀取 run_dir 下所有 *.xml（含巢狀 testsuite），回傳 {classname::name: TestResult}。"""
    files = sorted(p for p in Path(run_dir).rglob("*.xml") if p.is_file())
    if not files:
        raise JunitError(f"執行目錄沒有任何 JUnit 檔（*.xml）：{run_dir}")
    results: dict = {}
    for f in files:
        try:
            mtime = f.stat().st_mtime
            root = ET.parse(f).getroot()
        except (OSError, ET.ParseError) as e:
            raise JunitError(f"JUnit 檔無法解析：{f.name}（{e}）")
        if mtime < started - JUNIT_EARLY_SLACK:
            raise JunitError(
                f"JUnit 檔 {f.name} 的修改時間早於本次開始時間超過 {JUNIT_EARLY_SLACK:g} 秒，"
                "判定不是本次執行產生的，拒絕採用")
        for tc in root.iter("testcase"):
            tid = f"{tc.get('classname', '')}::{tc.get('name', '')}"
            if tid in results:
                results[tid].count += 1
                continue
            res = TestResult(tid, "pass")
            for child in tc:
                if child.tag in ("failure", "error"):
                    res = TestResult(tid, "failure" if child.tag == "failure" else "error",
                                     child.get("type", ""), child.get("message", ""))
                    break
                if child.tag == "skipped":
                    res = TestResult(tid, "skipped", child.get("type", ""), child.get("message", ""))
            results[tid] = res
    return results


def _status(root: Path) -> list:
    out = subprocess.run(["git", "status", "--porcelain", "--untracked-files=all"],
                         cwd=str(root), capture_output=True, text=True, encoding="utf-8")
    if out.returncode != 0:
        raise UsageError("git status 失敗：" + out.stderr.strip())
    return [ln for ln in out.stdout.splitlines() if ln.strip()]


def _tail(text: str, n: int = 10) -> str:
    lines = [ln for ln in text.splitlines() if ln.strip()][-n:]
    return "".join("\n    | " + ln for ln in lines)


def execute(ctx: Context, cmd: str) -> RunResult:
    root = ctx.root
    ensure_scratch_excluded(root)
    head0 = git_out(root, "rev-parse", "HEAD")
    integrity = []
    before = _status(root)
    if before:
        integrity.append("執行前工作目錄不乾淨：" + "；".join(before[:10]))
    run_dir = make_run_dir(root)
    env = {**os.environ, "AC_RUN_DIR": str(run_dir)}
    started = time.time()
    proc = subprocess.run(cmd.replace("{junit_dir}", quote_path(run_dir)), shell=True,
                          cwd=str(root), env=env, capture_output=True)
    ended = time.time()
    head1 = git_out(root, "rev-parse", "HEAD")
    if head1 != head0:
        integrity.append(f"執行期間 HEAD 改變：{head0} → {head1}")
    after = _status(root)
    if after:
        integrity.append("執行後工作目錄不乾淨：" + "；".join(after[:10]))
    errors = []
    results: dict = {}
    try:
        results = read_junit(run_dir, started)
    except JunitError as e:
        output = (proc.stdout + b"\n" + proc.stderr).decode("utf-8", "replace")
        errors.append(f"{e}（測試指令結束碼 {proc.returncode}）" + _tail(output))
    for tid, r in results.items():
        if r.count > 1:
            errors.append(f"{tid}：重複的測試識別（JUnit 中出現 {r.count} 次）")
    data_sources = []
    ds_path = run_dir / "data-sources.jsonl"
    if ds_path.is_file():
        for n, line in enumerate(ds_path.read_text(encoding="utf-8").splitlines(), 1):
            if not line.strip():
                continue
            try:
                row = json.loads(line)
                if not isinstance(row, dict):
                    raise ValueError("不是 JSON 物件")
                data_sources.append(row)
            except ValueError as e:
                errors.append(f"data-sources.jsonl 第 {n} 行格式錯誤：{e}")
    return RunResult(run_dir, started, ended, proc.returncode, results, data_sources,
                     integrity, errors, head=head0, cmd=cmd)


def execution_findings(run: RunResult) -> list:
    out = [Finding("informal-evidence", None, f"非正式證據：{d}") for d in run.integrity]
    out += [Finding("junit", None, d) for d in run.errors]
    return out


def fingerprint_at_blob(repo: Path, blob: str, case_id: str, cache=None) -> str | None:
    """只在本次綁定重用成功解析的規格指紋。"""
    if not isinstance(blob, str) or not blob:
        return None
    if cache is None or not SHA_RE.fullmatch(blob):
        cache = {}
    if blob not in cache:
        try:
            text = read_spec_blob(repo, blob, strict_git=True)
            if text is None:
                return None
            cache[blob] = fingerprints(parse_spec_text(text, f"blob {blob}"))
        except UsageError:
            return None
    return cache[blob].get(case_id)


def tool_info(path) -> dict:
    p = Path(path).resolve()
    if not p.is_file():
        raise UsageError(f"找不到工具檔：{path}")
    try:
        commit = git_out(p.parent, "rev-parse", "HEAD")
    except UsageError:
        commit = None
    return {"path": str(p), "commit": commit, "hash": git_out(p.parent, "hash-object", str(p))}


def is_outside(path: str, root: Path) -> bool:
    try:
        Path(path).resolve().relative_to(root.resolve())
        return False
    except ValueError:
        return True


def judge_red(ctx: Context, run: RunResult, case_ids: list) -> list:
    """選定案例的每個已登記測試都必須在 JUnit 中失敗（failure 或 error）。"""
    findings = []
    for cid in case_ids:
        rows = [r for r in ctx.manifest if r.case_id == cid]
        if not rows:
            findings.append(Finding("missing-test", cid, f"{cid}：缺少測試（測試清單沒有任何一列）"))
            continue
        for tid in dict.fromkeys(r.test_id for r in rows):
            res = run.results.get(tid)
            if res is None:
                findings.append(Finding("not-executed", cid,
                                        f"{cid}：{tid} 未執行（JUnit 沒有這個測試的結果）"))
            elif res.result == "pass":
                findings.append(Finding("red-passed", cid, f"{cid}：{tid} 通過（紅燈要求測試失敗）"))
            elif res.result == "skipped":
                findings.append(Finding("red-skipped", cid, f"{cid}：{tid} 被 skip（紅燈要求測試失敗）"))
    return findings


def red_phase_findings(ctx: Context, expected_phase: str | None) -> list:
    """檢核紅燈 commit HEAD 的 Phase trailer。

    - 指定 --phase 時：必須存在唯一且非空的 Phase trailer 且嚴格等於 expected_phase；
      缺少、重複或不符時加入致命發現（結束碼 1）。
    - 未指定 --phase 時：維持單分支向後相容（不阻斷），若未含唯一非空 Phase trailer
      則附加非致命提醒（fatal=False）。
    """
    rc, out, err = _git(
        ctx.root,
        "log",
        "-1",
        "--format=%(trailers:key=Phase,valueonly,separator=%x1e)",
        "HEAD",
    )
    if rc != 0:
        msg = f"無法讀取 HEAD 的 Phase trailer（git log 結束碼 {rc}）：{err}"
        if expected_phase is not None:
            return [Finding("red-phase", None, msg)]
        return [Finding("red-phase-reminder", None, f"提醒：{msg}", fatal=False)]

    raw = out.rstrip("\r\n")
    vals = [v.strip() for v in raw.split("\x1e")] if raw else []
    unique_val = vals[0] if len(vals) == 1 and vals[0] else None

    if expected_phase is not None:
        if unique_val is None:
            if len(vals) > 1:
                shown = "、".join(repr(v) for v in vals)
                return [Finding(
                    "red-phase",
                    None,
                    f"紅燈 commit HEAD 含有多個 Phase trailer（{shown}），"
                    f"必須唯一且為「Phase: {expected_phase}」",
                )]
            return [Finding(
                "red-phase",
                None,
                f"紅燈 commit HEAD 缺少有效的 Phase trailer（預期：Phase: {expected_phase}）；"
                f"請於 commit 訊息最後連續 trailer 段加上「Phase: {expected_phase}」",
            )]
        if unique_val != expected_phase:
            return [Finding(
                "red-phase",
                None,
                f"紅燈 commit HEAD 的 Phase trailer 為 {unique_val!r}，"
                f"與 --phase 指定的 {expected_phase!r} 不符（預期：Phase: {expected_phase}）",
            )]
        return []

    if unique_val is None:
        return [Finding(
            "red-phase-reminder",
            None,
            "提醒：此紅燈 commit 未含唯一且非空的 Phase trailer；"
            "若搭配 git-branch-workflow squash 合併，請於紅燈 commit 最後連續 trailer 段加上 "
            "Phase: <phase> 並可用 --phase <phase> 強制檢核",
            fatal=False,
        )]
    return []


def load_red_evidence(path) -> dict:
    """讀紅燈報告中唯一的 `json ac-trace-evidence` 區塊。檔案不存在為使用錯誤；區塊缺少或格式不對丟 ValueError。"""
    text = read_text(Path(path), "紅燈報告")
    blocks, cur = [], None
    for ln in text.splitlines():
        if cur is None:
            if ln.strip() == "```json ac-trace-evidence":
                cur = []
        elif ln.strip() == "```":
            blocks.append("\n".join(cur))
            cur = None
        else:
            cur.append(ln)
    if len(blocks) != 1:
        raise ValueError(f"證據區塊數量應為 1，實際為 {len(blocks)}")
    try:
        data = json.loads(blocks[0])
    except ValueError as e:
        raise ValueError(f"證據區塊不是有效的 JSON：{e}")
    if not isinstance(data, dict) or not isinstance(data.get("cases"), dict):
        raise ValueError("證據區塊缺少 cases 物件")
    return data


SHA_RE = re.compile(r"^(?:[0-9a-fA-F]{40}|[0-9a-fA-F]{64})$")
TRAILER_LOG_FORMAT = ("%H%x1f%(trailers:key=Phase,valueonly,separator=%x1e)"
                      "%x1f%(trailers:key=Reviewed-SHA,valueonly,separator=%x1e)%x1d")


def _git(root: Path, *args: str, input_text=None):
    """執行 git，回傳 (結束碼, stdout, stderr)；git 無法執行時回傳 127，不丟例外。"""
    try:
        p = subprocess.run(["git", "--literal-pathspecs", *args], cwd=str(root), capture_output=True,
                           input=input_text,
                           text=True, encoding="utf-8", errors="replace")
    except OSError as e:
        return 127, "", str(e)
    return p.returncode, p.stdout, p.stderr.strip()


def _single(raw: str):
    """trailer 值（以 \\x1e 分隔）剛好一個且不為空時回傳該值，否則回傳 None。"""
    vals = [v.strip() for v in raw.split("\x1e")]
    return vals[0] if len(vals) == 1 and vals[0] else None


def _covers(d: dict, cid: str, tid: str) -> bool:
    entries = d.get("cases", {}).get(cid)
    return isinstance(entries, list) and any(isinstance(e, dict) and e.get("test") == tid for e in entries)


def _red_result(d: dict, cid: str, tid: str):
    """紅燈證據對該測試的判定：模式為 red 且該測試的所有項目 result 都是 failure／error 時回傳 None，否則回傳原因文字。"""
    if d.get("mode") != "red":
        return f"證據區塊 mode 為 {d.get('mode')!r}，不是 red"
    entries = [e for e in d["cases"][cid] if isinstance(e, dict) and e.get("test") == tid]
    bad = sorted({str(e.get("result")) for e in entries if e.get("result") not in ("failure", "error")})
    return f"該測試的紅燈結果為 {'、'.join(bad)}，不是 failure 或 error" if bad else None


def _commit_exists(query, sha: str):
    """回傳 (commit 是否存在, 操作錯誤文字或 None)。rev-parse --verify --quiet：找不到為結束碼 1，其他非 0 是操作失敗。"""
    rc, _, err = query("rev-parse", "--verify", "--quiet", f"{sha}^{{commit}}")
    if rc in (0, 1):
        return rc == 0, None
    return False, f"git rev-parse 檢查 {sha} 失敗（結束碼 {rc}）：{err}"


def _trace_red(query, head: str, red: str, sources: list) -> dict:
    """核對一個紅燈 commit 與 HEAD 的關係（設計 6.5）。回傳 {"notes": 說明行, "fail": 失敗原因或 None, "errors": git 操作失敗清單}。
    "不是祖先"（merge-base 結束碼 1）是正常分支；其他非 0 結束碼是操作失敗，記入 errors，該紅燈 commit 一律不採用。"""
    reasons: list = []
    errors: list = []
    notes: list = []
    fail = None
    exists, e = _commit_exists(query, red)
    if e:
        errors.append(e)
    elif exists:
        rc, _, err = query("merge-base", "--is-ancestor", red, head)
        if rc == 0:
            rc, out, err = query("diff", "--stat", red, head, "--", *sources)
            if rc != 0:
                errors.append(f"無法列出紅燈 commit {red} 到 HEAD 的 git diff --stat（結束碼 {rc}）：{err}")
            else:
                notes.append(f"- 紅燈 commit {red} 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：")
                notes += ["    " + ln for ln in out.splitlines()] or ["    無差異"]
                return {"notes": notes, "fail": None, "errors": errors}
        elif rc != 1:
            errors.append(f"git merge-base --is-ancestor {red} HEAD 失敗（結束碼 {rc}）：{err}")
    else:
        reasons.append(f"紅燈 commit {red} 在本機找不到")
    if errors:
        return {"notes": [], "fail": _errors_text(red, errors), "errors": errors}
    # 紅燈 commit 不是 HEAD 的祖先：從同一個 commit 的有效 trailer 段追溯 Phase 與 Reviewed-SHA
    rc, out, err = query("log", f"--format={TRAILER_LOG_FORMAT}", head)
    traced = None
    if rc != 0:
        errors.append(f"git log 失敗（結束碼 {rc}）：{err}")
    for rec in (out.split("\x1d") if rc == 0 else []):
        parts = rec.strip("\r\n ").split("\x1f")
        if len(parts) != 3 or not parts[2].strip():
            continue  # 沒有 Reviewed-SHA 的 commit 不是階段 squash commit
        sha, phase, rs = parts[0], _single(parts[1]), _single(parts[2])
        if phase is None:
            reasons.append(f"commit {sha} 的有效 trailer 段沒有唯一且非空的 Phase，不能追溯")
            continue
        if rs is None or not SHA_RE.match(rs):
            reasons.append(f"commit {sha} 的 Reviewed-SHA 不是唯一且有效的 SHA：{parts[2].strip()!r}")
            continue
        rs_exists, e = _commit_exists(query, rs)
        if e:
            errors.append(e)
            continue
        if not rs_exists:
            reasons.append(f"commit {sha} 的 Reviewed-SHA {rs} 找不到（該 commit 已不存在）")
            continue
        if not exists:
            continue
        rc2, _, err2 = query("merge-base", "--is-ancestor", red, rs)
        if rc2 == 1:
            continue
        if rc2 != 0:
            errors.append(f"git merge-base --is-ancestor {red} {rs} 失敗（結束碼 {rc2}）：{err2}")
            continue
        rc3, out3, err3 = query("log", "-1", "--format=%(trailers:key=Phase,valueonly,separator=%x1e)", red)
        if rc3 != 0:
            errors.append(f"git log -1 讀取紅燈 commit {red} 的 Phase 失敗（結束碼 {rc3}）：{err3}")
            continue
        red_phase = _single(out3.strip())
        if red_phase is None:
            reasons.append(f"紅燈 commit {red} 的有效 trailer 段沒有唯一且非空的 Phase，不能追溯")
            continue
        if red_phase != phase:
            reasons.append(f"commit {sha} 的 Phase {phase} 與紅燈 commit 的 Phase {red_phase} 不符")
            continue
        traced = (sha, phase, rs)
        break
    if errors:
        return {"notes": [], "fail": _errors_text(red, errors), "errors": errors}
    if traced is None:
        return {"notes": [], "errors": errors, "fail": "無法追溯到紅燈 commit " + red + "：" +
                ("；".join(reasons) or "HEAD 歷史中沒有帶 Reviewed-SHA 的 commit")}
    sha, phase, rs = traced
    rc, out, err = query("diff", "--stat", rs, head, "--", *sources)
    if rc != 0:
        errors.append(f"無法列出 Reviewed-SHA {rs} 到 HEAD 的 git diff --stat（結束碼 {rc}）：{err}")
        return {"notes": [], "fail": _errors_text(red, errors), "errors": errors}
    stat_lines = ["    " + ln for ln in out.splitlines() if ln.strip()]
    if stat_lines:
        notes.append(f"- 紅燈 commit {red} 不是 HEAD 的祖先；經 squash commit {sha}（Phase {phase}、"
                     f"Reviewed-SHA {rs}）追溯；測試檔 git diff --stat（Reviewed-SHA 到 HEAD）：")
        notes += stat_lines
    else:
        notes.append(f"- 紅燈 commit {red} 不是 HEAD 的祖先；經 squash commit {sha}（Phase {phase}、"
                     f"Reviewed-SHA {rs}）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同")
    return {"notes": notes, "fail": None, "errors": errors}


def _errors_text(red: str, errors: list) -> str:
    return f"紅燈 commit {red} 的核對遇到 git 操作失敗，不能判定：" + "；".join(errors)


def _binding_head(root: Path, expected: str | None, findings: list) -> str | None:
    rc, out, err = _git(root, "rev-parse", "--verify", "HEAD^{commit}")
    head = out.strip()
    if rc or not SHA_RE.fullmatch(head):
        detail = f"無法核對 HEAD（結束碼 {rc}）：{err or head}"
    elif expected and head != expected:
        detail = f"紅燈證據核對期間 HEAD 改變：{expected} → {head}"
    else:
        return head
    findings.append(Finding("red-evidence-git-error", None, detail))
    return None


def _check_objects(repo: Path, objects, findings: list) -> None:
    """一次重查曾重用的物件。cat-file 即使找不到物件也可能回傳 0。"""
    if not objects:
        return
    rc, out, err = _git(repo, "cat-file", "--batch-check=%(objectname)",
                        input_text="".join(oid + "\n" for oid in objects))
    if rc or out.splitlines() != [oid.lower() for oid in objects]:
        findings.append(Finding("red-evidence-git-error", None,
                                f"無法重查 {repo} 的 Git 物件（結束碼 {rc}）：{err or out.strip()}"))


def bind_red_evidence(ctx: Context, evidence: list, case_ids: list | None = None,
                      *, expected_head: str | None = None) -> tuple:
    """逐測試核對紅燈證據（設計 6.5）。evidence 為 [(傳入路徑, 證據區塊 dict)]。
    每個測試逐份檢查規格雜湊相符的報告，採用第一份符合完整綁定條件（含 commit 關係追溯）者；
    結果與 --red-evidence 的順序無關（多份都成立時取 head、路徑排序最前者）。
    回傳 (發現清單, 報告用的綁定說明行, {(案例 ID, 測試識別): (採用的報告路徑, 證據區塊)})。
    git 操作失敗一律是致命發現，不會被其他報告或後續追溯掩蓋。"""
    findings, notes = [], []
    pinned_head = _binding_head(ctx.root, expected_head, findings) if evidence else None
    if findings:
        return findings, [], {}
    blob_cache = {}
    s_repo = ctx.spec_repo or spec_repo(Path(ctx.args.spec))
    target_ids = set(case_ids) if case_ids is not None else None
    items = []  # (案例 ID, 測試識別, 原始檔, [(路徑, 證據區塊)])，後者為案例指紋相符且 head 有效者
    for cid, case in ctx.spec.cases.items():
        if target_ids is not None and cid not in target_ids:
            continue
        if case.status != "新增" or cid in ctx.approval.exceptions:
            continue
        curr_fp = ctx.fingerprints.get(cid)
        seen = set()
        for r in ctx.manifest:
            if r.case_id != cid or r.test_id in seen:
                continue
            seen.add(r.test_id)
            tid = r.test_id
            matches = [(p, d) for p, d in evidence if _covers(d, cid, tid)]
            try:
                valid = [
                    (p, d) for p, d in matches
                    if curr_fp is not None and fingerprint_at_blob(
                        s_repo, d.get("spec_hash") or "", cid, blob_cache) == curr_fp
                ]
            except (OSError, subprocess.CalledProcessError) as exc:
                detail = str(exc)
                if isinstance(exc, subprocess.CalledProcessError) and exc.stderr:
                    detail += "：" + exc.stderr.decode("utf-8", "replace").strip()
                findings.append(Finding("red-evidence-git-error", cid,
                                        f"{cid}：無法讀取紅燈證據的規格 blob：{detail}"))
                return findings, [], {}
            failing = [(p, d) for p, d in valid if _red_result(d, cid, tid) is None]
            usable = [(p, d) for p, d in failing if isinstance(d.get("head"), str) and SHA_RE.match(d["head"])]
            if not evidence:
                findings.append(Finding(
                    "red-evidence-missing", cid,
                    f"{cid}：{tid} 找不到紅燈紀錄（紅燈證據缺漏：沒有提供 --red-evidence）"))
            elif not matches:
                findings.append(Finding(
                    "red-evidence-missing", cid,
                    f"{cid}：{tid} 找不到紅燈紀錄（紅燈證據缺漏：所有紅燈報告都沒有這個測試）"))
            elif not valid:
                hashes = "、".join(sorted({str(d.get("spec_hash")) for _, d in matches}))
                findings.append(Finding(
                    "red-evidence-spec-hash", cid,
                    f"{cid}：{tid} 找不到有效的紅燈紀錄（紅燈證據的規格雜湊 {hashes} 對應案例指紋與目前規格 {curr_fp} 不符）"))
            elif not failing:
                why = "；".join(sorted({_red_result(d, cid, tid) for _, d in valid}))
                findings.append(Finding(
                    "red-evidence-not-failure", cid,
                    f"{cid}：{tid} 找不到有效的紅燈紀錄（紅燈證據不是失敗結果：{why}）"))
            elif not usable:
                findings.append(Finding(
                    "red-evidence-invalid", cid,
                    f"{cid}：{tid} 紅燈證據的 head 不是有效的 commit SHA：{failing[0][1].get('head')!r}"))
            else:
                items.append((cid, tid, r.source, usable))
    # 差異判定依各測試自己的原始檔（head, 原始檔），未採用的候選或其他測試的檔案不互相影響
    traces = {(d["head"], src): None for _, _, src, usable in items for _, d in usable}
    # 所有查詢都限定在 ctx.root 與固定的 commit，diff 仍逐檔執行。
    cache = {}
    commits = {}

    def query(*args):
        if args in cache:
            return cache[args]
        result = _git(ctx.root, *args)
        rc = result[0]
        if (args[0] == "merge-base" and rc in (0, 1)) or (args[0] in ("log", "rev-parse") and rc == 0):
            cache[args] = result
            if args[0] == "rev-parse":
                commits[result[1].strip()] = None
        return result

    traces = {k: _trace_red(query, pinned_head, k[0], [k[1]]) for k in traces}
    adopted, used_keys, reported = {}, [], set()
    for cid, tid, src, usable in items:
        good = sorted(((d["head"], str(p), p, d) for p, d in usable if traces[(d["head"], src)]["fail"] is None),
                      key=lambda g: (g[0], g[1]))
        if good:
            head, _, p, d = good[0]
            adopted[(cid, tid)] = (p, d)
            if (head, src) not in used_keys:
                used_keys.append((head, src))
        for head in dict.fromkeys(d["head"] for _, d in usable):
            t = traces[(head, src)]
            if (cid, head, src) in reported or not (t["errors"] or (not good and t["fail"])):
                continue
            reported.add((cid, head, src))
            code = "red-evidence-git-error" if t["errors"] else "red-evidence-untraceable"
            findings.append(Finding(code, cid, f"{cid}：紅燈證據 {t['fail']}"))
    for key in used_keys:
        notes += traces[key]["notes"]
    if pinned_head:
        before = len(findings)
        _check_objects(ctx.root, commits, findings)
        _check_objects(s_repo, blob_cache, findings)
        _binding_head(ctx.root, pinned_head, findings)
        if len(findings) != before:
            return findings, [], {}
    return findings, notes, adopted


def _brief(text, n: int = 160) -> str:
    t = _one_line(text)
    return t if len(t) <= n else t[:n] + "…"


def _source_lines(ctx: Context, rel: str):
    cache = ctx.extra.setdefault("_src", {})
    if rel not in cache:
        p = ctx.root / rel
        try:
            cache[rel] = p.read_bytes().decode("utf-8-sig").splitlines() if p.is_file() else None
        except (OSError, UnicodeDecodeError):
            cache[rel] = None
    return cache[rel]


def case_views(ctx: Context, run: RunResult, case_ids: list | None = None) -> list:
    """逐案例整理本次結果（判定與報告共用）。"""
    declared: dict = {}
    for d in run.data_sources:
        cid, tid = d.get("case"), d.get("test")
        if isinstance(cid, str) and isinstance(tid, str) and d.get("mode") is not None:
            declared.setdefault((cid, tid), []).append(str(d["mode"]))
    views = []
    selected = [(cid, ctx.spec.cases[cid]) for cid in case_ids] if case_ids is not None else list(ctx.spec.cases.items())
    for cid, case in selected:
        rows = [r for r in ctx.manifest if r.case_id == cid]
        exc = ctx.approval.exceptions.get(cid)
        tids = list(dict.fromkeys(r.test_id for r in rows))
        src_of = {}
        for r in rows:
            src_of.setdefault(r.test_id, r.source)
        tests = []
        for tid in tids:
            lines = _source_lines(ctx, src_of[tid])
            line = None
            if lines is not None:
                pat = re.compile(r"(?<![A-Za-z0-9_])%s(?![A-Za-z0-9_])" % re.escape(test_name(tid)))
                line = next((n for n, ln in enumerate(lines, 1) if pat.search(ln)), None)
            tests.append(TestView(tid, run.results.get(tid), declared.get((cid, tid), []), src_of[tid], line))
        # 結果狀態
        notes = []
        if not tests:
            status = "缺少測試"
        elif any(t.result is not None and t.result.result in ("failure", "error") for t in tests):
            status = "失敗"
        else:
            if any(t.result is not None and t.result.result == "skipped" for t in tests):
                notes.append("skip")
            if any(t.result is None for t in tests):
                notes.append("未執行")
            status = "未通過" if notes else "通過"
        # 資料來源
        data_fatal = []
        plan = case.data_plan
        if plan in ("fake", "sandbox", "real"):
            for t in tests:
                if t.result is None or t.result.result == "skipped":
                    continue
                if not t.modes:
                    if plan in ("sandbox", "real"):
                        data_fatal.append(Finding(
                            "source-unconfirmed", cid,
                            f"{cid}：來源未確認（規格資料計畫為 {plan}，{t.test_id} 沒有宣告實際資料模式）"))
                else:
                    bad = sorted(set(m for m in t.modes if m != plan))
                    if bad:
                        data_fatal.append(Finding(
                            "data-mode-mismatch", cid,
                            f"{cid}：資料模式不符（規格資料計畫為 {plan}，{t.test_id} 宣告 {'、'.join(bad)}）"))
        # AC-ASSERT
        assert_src, src_missing = None, False
        pat = re.compile(r"AC-ASSERT:\s*%s(?![0-9])" % re.escape(cid))
        for rel in dict.fromkeys(r.source for r in rows):
            lines = _source_lines(ctx, rel)
            if lines is None:
                src_missing = True
                continue
            hit = next((n for n, ln in enumerate(lines, 1) if pat.search(ln)), None)
            if hit:
                assert_src = (rel, hit, lines[hit - 1].strip())
                break
        ok = status == "通過" and not data_fatal
        views.append(CaseView(case, exc, tests, status, notes, ok, data_fatal, assert_src, src_missing))
    return views


def judge_run(ctx: Context, run: RunResult, views=None, case_ids: list | None = None) -> list:
    """--run 的逐筆核對：案例結果、未登記、孤兒 ID、資料來源、核准例外、測試指令結束碼。
    不含紅燈證據綁定（Task 7）。"""
    views = views if views is not None else case_views(ctx, run, case_ids)
    findings = []
    for v in views:
        cid = v.case.id
        exempt = v.exception is not None
        if v.status == "缺少測試":
            if not exempt:
                hint = "（人工案例須列入核准例外）" if v.case.automation == "人工" else ""
                findings.append(Finding("missing-test", cid,
                                        f"{cid}：缺少測試（測試清單沒有任何一列）{hint}"))
            continue
        for t in v.tests:
            r = t.result
            if r is not None and r.result in ("failure", "error"):
                extra = "；核准例外不豁免實際失敗" if exempt else ""
                findings.append(Finding(
                    "test-failed", cid,
                    f"{cid}：{t.test_id} 失敗（{r.result}，{_brief(r.type)}：{_brief(r.message)}）{extra}"))
            elif exempt:
                continue
            elif r is None:
                findings.append(Finding("not-executed", cid,
                                        f"{cid}：{t.test_id} 未執行（JUnit 沒有這個測試的結果）"))
            elif r.result == "skipped":
                msg = r.message.strip()
                reason = msg[len("AC-MISSING:"):].strip() if msg.startswith("AC-MISSING:") else msg
                note = f"{msg}" if reason else "原因未說明"
                findings.append(Finding("test-skipped", cid, f"{cid}：{t.test_id} skip（{_brief(note)}）"))
        findings += v.data_fatal
    seen = set()
    for row in ctx.manifest:
        if row.case_id not in ctx.spec.cases and (row.case_id, row.test_id) not in seen:
            seen.add((row.case_id, row.test_id))
            findings.append(Finding(
                "orphan-id", row.case_id,
                f"{row.case_id}：孤兒 ID（測試清單的 {row.test_id} 對應的案例 ID 不在規格中）"))
    registered = {r.test_id for r in ctx.manifest}
    for tid in run.results:
        if tid in registered:
            continue
        hits = [cid for cid in ctx.spec.cases if id_in_name(cid, test_name(tid))]
        if hits:
            findings.append(Finding(
                "unregistered", hits[0],
                f"{'、'.join(hits)}：{tid} 未登記（測試名稱含案例 ID，但不在測試清單）"))
    if run.exit_code != 0:
        findings.append(Finding(
            "command-exit", None,
            f"測試指令結束碼為 {run.exit_code}（非 0 一律判定不通過，核准例外也不豁免）"))
    return findings


def red_evidence_block(ctx: Context, run: RunResult, case_ids: list, info: dict) -> dict:
    cases = {}
    for cid in case_ids:
        entries = []
        for tid in dict.fromkeys(r.test_id for r in ctx.manifest if r.case_id == cid):
            res = run.results.get(tid)
            if res is not None and res.result in ("failure", "error"):
                entries.append({"test": tid, "result": res.result, "type": res.type,
                                "message": res.message})
        cases[cid] = entries
    return {"mode": "red", "run_type": info["run_type"], "head": run.head,
            "spec_path": ctx.args.spec, "spec_hash": ctx.spec_hash,
            "approval_version": ctx.approval.version, "cases": cases,
            "tool": {**info["tool"], "outside_worktree": info["outside"]},
            "external_tools": info["external_tools"]}


# ---------- 報告 ----------

def _iso(ts: float) -> str:
    return datetime.fromtimestamp(ts).astimezone().isoformat(timespec="milliseconds")


def _one_line(text: str) -> str:
    return " ".join(str(text).split())


def execution_info_lines(ctx: Context, run: RunResult, info: dict) -> list:
    tool = info["tool"]
    lines = [
        f"- 指令：{run.cmd}",
        f"- 開始：{_iso(run.started)}",
        f"- 結束：{_iso(run.ended)}",
        f"- 測試指令結束碼：{run.exit_code}",
        f"- HEAD：{run.head}",
        f"- 規格：{ctx.args.spec}",
        f"- 規格雜湊：{ctx.spec_hash}",
        f"- 核准紀錄版本：{ctx.approval.version}",
        f"- Python 版本：{platform.python_version()}",
        f"- 作業系統：{platform.system()}",
        f"- ac_trace.py 路徑：{tool['path']}",
        f"- ac_trace.py 內容雜湊：{tool['hash']}",
        f"- ac_trace.py 所在 commit：{tool['commit'] or '無（不在 git repo 內）'}",
        f"- ac_trace.py 位於受測工作目錄之外：{'是' if info['outside'] else '否'}",
        f"- 執行型態：{info['run_type']}",
        f"- 執行目錄：{run.run_dir}",
    ]
    for t in info["external_tools"]:
        lines.append(f"- 外部工具：{t['path']}（所在 commit：{t['commit'] or '無'}，內容雜湊：{t['hash']}）")
    return lines


RESULT_LABEL = {"pass": "通過", "failure": "失敗（failure）", "error": "失敗（error）", "skipped": "skip"}


def _case_label(v: CaseView) -> str:
    label = v.status
    if v.status == "通過" and v.data_fatal:
        label = "未通過"
    notes = list(v.notes)
    if v.data_fatal:
        notes.append("資料來源核對失敗")
    return label + ("（" + "、".join(notes) + "）" if notes else "")


def _evidence_row(ctx: Context, v: CaseView, mode: str, adopted: dict) -> list:
    c = v.case
    if v.assert_src:
        rel, n, text = v.assert_src
        assertion = f"關鍵斷言：{rel}:{n} {text}"
    else:
        assertion = "缺少關鍵斷言標記"
    if mode == "regression":
        red = "紅燈證據：未核對（回歸執行）"
        extra_lines = []
    elif v.exception is not None:
        red, extra_lines = "紅燈證據：核准例外，免填", []
    elif c.status != "新增":
        red, extra_lines = "紅燈證據：既有案例，免填", []
    else:
        # 逐測試顯示綁定實際採用的報告（路徑與傳入字串相同）與紅燈 commit 完整 SHA
        used = [(t.test_id, adopted[(c.id, t.test_id)]) for t in v.tests if (c.id, t.test_id) in adopted]
        extra_lines = []
        if not v.tests or len(used) < len(v.tests):
            red = "紅燈證據：無（此案例有測試沒有通過綁定的紅燈報告）"
        else:
            pairs = list(dict.fromkeys((p, d.get("head", "")) for _, (p, d) in used))
            red = "紅燈證據：" + "、".join(f"{p}｜紅燈 commit {h}" for p, h in pairs) + f"｜規格雜湊 {ctx.approval.spec_hash}"
            for tid, (_, d) in used:
                extra_lines += [f"    - 紅燈失敗訊息：{e.get('test', '')}｜{e.get('type', '')}｜{_brief(e.get('message', ''))}"
                                for e in d["cases"][c.id] if isinstance(e, dict) and e.get("test") == tid]
    modes = sorted({m for t in v.tests for m in t.modes})
    data = "、".join(modes) if modes else "來源未確認"
    row = [f"- {c.id}｜{_case_label(v)}｜預期：{_one_line(c.expected)}｜{assertion}｜{red}｜"
           f"規格資料計畫：{c.data_plan}｜實際資料模式：{data}"]
    row += extra_lines
    for t in v.tests:
        res = RESULT_LABEL[t.result.result] if t.result is not None else "未執行"
        at = f"{t.source}:{t.line}" if t.line else f"{t.source}:？"
        tmodes = "、".join(t.modes) if t.modes else "來源未確認"
        row.append(f"    - 測試 {t.test_id}｜{at}｜{res}｜資料模式：{tmodes}")
    return row


def render_run_report(ctx: Context, mode: str, findings: list, run: RunResult, extra: dict, verdict: str) -> list:
    views = extra["views"]
    adopted = extra.get("adopted", {})
    required = [v for v in views if v.exception is None]
    ok_n = sum(1 for v in required if v.ok)
    if mode == "run":
        lines = ["# 完整驗收（--run）", ""]
    elif mode == "partial":
        lines = ["# 部分驗收（僅指定案例，非完整驗收）", "",
                 "本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。", ""]
    else:
        lines = ["# 回歸執行（未核對紅燈證據）", "",
                 "本次只執行測試並照常核對其餘規則，沒有核對紅燈證據，不能當成完整驗收。", ""]
    lines += ["## 結論與執行資訊", "", verdict, ""]
    if mode == "partial":
        selected_ids = extra.get("case_ids") or [v.case.id for v in views]
        lines.append(f"- 指定案例（{len(selected_ids)} 個）：{'、'.join(selected_ids)}")
        lines.append(
            f"- 必驗案例 {len(required)} 個（指定共 {len(views)} 個案例，核准例外 {len(views) - len(required)} 個；"
            f"規格共 {len(ctx.spec.cases)} 個案例）：通過 {ok_n} 個、未通過 {len(required) - ok_n} 個"
        )
    else:
        lines.append(
            f"- 必驗案例 {len(required)} 個（規格共 {len(views)} 個案例，核准例外 {len(views) - len(required)} 個）："
            f"通過 {ok_n} 個、未通過 {len(required) - ok_n} 個"
        )
    lines += execution_info_lines(ctx, run, extra["info"])
    fatal = [f for f in findings if f.fatal]
    lines += ["", "## 未通過案例", ""]
    lines += ["- " + (f.detail if "\n" in f.detail else _one_line(f.detail)) for f in fatal] or ["- 無"]
    lines += ["", "## 核准例外", ""]
    by_id = {v.case.id: v for v in views}
    exc_rows = []
    for cid, (kind, risk) in ctx.approval.exceptions.items():
        v = by_id.get(cid)
        if v is not None:
            now = _case_label(v)
        elif mode == "partial" and cid in ctx.spec.cases:
            now = "本次未指定"
        else:
            now = "規格沒有這個案例"
        exc_rows.append(f"- {cid}｜{kind}｜剩餘風險：{risk}｜本次結果：{now}")
    lines += exc_rows or ["- 無"]
    lines += ["", "## 逐案例證據表", "",
              "實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。", ""]
    if extra.get("bind_notes"):
        lines += ["### 紅燈證據綁定", ""] + extra["bind_notes"] + [""]
    buckets = {"fake": [], "real": [], "other": []}
    for v in views:
        if v.exception is not None or not v.ok:
            key = "other"
        elif any(m in ("sandbox", "real") for t in v.tests for m in t.modes):
            key = "real"
        else:
            key = "fake"
        buckets[key] += _evidence_row(ctx, v, mode, adopted)
    for title, key in (("### 以 fake 通過", "fake"), ("### 以 sandbox／real 通過", "real"),
                       ("### 未通過或核准例外（不計入通過）", "other")):
        lines += [title, ""] + (buckets[key] or ["- 無"]) + [""]
    lines.pop()
    return lines


MODE_TITLES = {
    "red": "# 紅燈證據（--red）",
    "run": "# 完整驗收（--run）",
    "regression": "# 回歸執行（未核對紅燈證據）",
    "partial": "# 部分驗收（僅指定案例，非完整驗收）",
}


def render_spec_file_rejected(mode: str, findings: list) -> str:
    """規格檔檢查不符時的精簡失敗輸出（無證據區塊、無測試結果）。"""
    title = MODE_TITLES.get(mode, f"# {mode}")
    found = ["- " + (f.detail if "\n" in f.detail else _one_line(f.detail)) for f in findings] or ["- 無"]
    lines = [title, "", "結論：不通過", "", "## 發現", ""] + found + ["", REPORT_FOOTER]
    return "\n".join(lines) + "\n"


def render_report(ctx: Context, mode: str, findings: list, run=None, extra=None) -> str:
    passed = not any(f.fatal for f in findings)
    verdict = "結論：通過" if passed else "結論：不通過"
    found = ["- " + (f.detail if "\n" in f.detail else _one_line(f.detail)) for f in findings] or ["- 無"]
    if mode == "coverage":
        lines = [
            "# ID 對照檢查（非驗收）",
            "",
            verdict,
            "",
            "本報告只是原始碼層級對照：核對規格、測試清單與測試原始碼的 ID 與名稱，沒有執行任何測試，不是驗收。",
            "",
            "## 對照範圍",
            "",
            f"- 規格：{ctx.args.spec}（案例 {len(ctx.spec.cases)} 個）",
            f"- 核准紀錄版本：{ctx.approval.version}",
            f"- 測試清單：{ctx.args.manifest}（{len(ctx.manifest)} 列）",
            f"- 規格雜湊：{ctx.spec_hash}",
            "",
            "## 發現",
            "",
        ]
        lines += found
    elif mode == "red":
        extra = extra or {}
        title = "# 紅燈證據（--red）"
        intro = "本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。"
        lines = [title, "", verdict, "", intro, "", "## 執行資訊", ""]
        lines += execution_info_lines(ctx, run, extra["info"])
        lines += ["", "## 紅燈結果", ""]
        rows = []
        for cid, entries in extra["evidence_cases"].items():
            for e in entries:
                rows.append(f"- {cid}｜{e['test']}｜{e['result']}｜{e['type']}｜{_one_line(e['message'])}")
        lines += rows or ["- 無"]
        lines += ["", "## 發現", ""] + found
        if passed:
            lines += ["", "## 證據區塊", "", "```json ac-trace-evidence",
                      json.dumps(extra["evidence"], ensure_ascii=False), "```"]
    elif mode in ("run", "regression", "partial"):
        lines = render_run_report(ctx, mode, findings, run, extra or {}, verdict)
    else:
        raise UsageError(f"尚未實作的報告模式：{mode}")
    lines += ["", REPORT_FOOTER]
    return "\n".join(lines) + "\n"


def _diff_row_map(diff_rows: list) -> tuple[dict[str, tuple[str, str]], list[str]]:
    out: dict[str, tuple[str, str]] = {}
    dups: list[str] = []
    for row in diff_rows:
        change, item, desc = row[0], row[1], _one_line(row[2])
        if item in out:
            dups.append(item)
        else:
            out[item] = (change, desc)
    return out, dups


def _compare_chain_tables(
    exp_ver: str,
    path: Path,
    rec_table: dict[str, TableRow],
    exp_table: dict[str, TableRow],
) -> list[Finding]:
    findings: list[Finding] = []
    for item, exp_row in exp_table.items():
        if item not in rec_table:
            findings.append(Finding(
                "chain-table-missing", exp_ver,
                f"{exp_ver}（{path}）：指紋表缺少項目 {item}"))
            continue
        rec_row = rec_table[item]
        if (rec_row.fingerprint, rec_row.status, rec_row.approved_in) != (
            exp_row.fingerprint, exp_row.status, exp_row.approved_in
        ):
            findings.append(Finding(
                "chain-table-mismatch", exp_ver,
                f"{exp_ver}（{path}）：指紋表項目 {item} 不符（紀錄為 {rec_row.status}/{rec_row.approved_in}/{rec_row.fingerprint[:12]}，"
                f"重算為 {exp_row.status}/{exp_row.approved_in}/{exp_row.fingerprint[:12]}）"))
    for item in rec_table:
        if item not in exp_table:
            findings.append(Finding(
                "chain-table-extra", exp_ver,
                f"{exp_ver}（{path}）：指紋表多出未預期項目 {item}"))
    return findings


def _compare_chain_diff(
    exp_ver: str,
    path: Path,
    rec_diff_rows: list | None,
    exp_diff_rows: list[tuple[str, str, str]],
) -> list[Finding]:
    if rec_diff_rows is None:
        return [Finding("chain-diff-missing", exp_ver, f"{exp_ver}（{path}）：缺少「本版差異」一節")]
    findings: list[Finding] = []
    rec_map, dups = _diff_row_map(rec_diff_rows)
    for item in dups:
        findings.append(Finding(
            "chain-diff-duplicate", exp_ver,
            f"{exp_ver}（{path}）：本版差異重複項目 {item}"))
    exp_map = {item: (change, _one_line(clean(desc))) for change, item, desc in exp_diff_rows}
    for item, exp_val in exp_map.items():
        if item not in rec_map:
            findings.append(Finding(
                "chain-diff-missing-row", exp_ver,
                f"{exp_ver}（{path}）：本版差異缺少項目 {item}"))
        elif rec_map[item] != exp_val:
            findings.append(Finding(
                "chain-diff-mismatch", exp_ver,
                f"{exp_ver}（{path}）：本版差異項目 {item} 不符（紀錄為 {rec_map[item]}，重算為 {exp_val}）"))
    for item in rec_map:
        if item not in exp_map:
            findings.append(Finding(
                "chain-diff-extra-row", exp_ver,
                f"{exp_ver}（{path}）：本版差異多出未預期項目 {item}"))
    return findings


def verify_chain(paths: list[Path], repo: Path) -> list[Finding]:
    """從第 1 版到最新版逐版重算並核對核准紀錄（設計 6.8，嚴格唯讀）。"""
    findings: list[Finding] = []
    parsed: list[Approval | None] = []
    for idx, path in enumerate(paths):
        if not path.is_file():
            parsed.append(None)
            continue
        app = parse_approval(path, role="chain")
        if idx > 0 and app.legacy:
            raise UsageError(
                f"核准紀錄格式錯誤（{path}）：第 2 版以後不可使用舊格式（需要新格式含「## 指紋表」一節）")
        parsed.append(app)

    prev_verified_table: dict[str, TableRow] | None = None
    for idx, path in enumerate(paths):
        exp_ver = f"v{idx + 1}"
        app = parsed[idx]
        if app is None:
            findings.append(Finding(
                "chain-record-missing", exp_ver,
                f"{exp_ver}（{path}）：找不到核准紀錄檔"))
            prev_verified_table = None
            continue

        if app.version != exp_ver:
            if idx == 0:
                findings.append(Finding(
                    "chain-version-mismatch", exp_ver,
                    f"{exp_ver}（{path}）：第一份核准紀錄的版本必須為 v1，實際為 {app.version}"))
            else:
                findings.append(Finding(
                    "chain-version-mismatch", exp_ver,
                    f"{exp_ver}（{path}）：版本號應為 {exp_ver}，實際為 {app.version}"))

        if idx > 0:
            exp_prev = f"v{idx}"
            if app.prev_version != exp_prev:
                findings.append(Finding(
                    "chain-prev-version-mismatch", exp_ver,
                    f"{exp_ver}（{path}）：前一版欄位為 {app.prev_version!r}，應為 {exp_prev}"))
            if parsed[idx - 1] is not None:
                actual_prev_hash = git_out(repo, "hash-object", str(paths[idx - 1].resolve()))
                if app.prev_hash != actual_prev_hash:
                    findings.append(Finding(
                        "chain-prev-hash-mismatch", exp_ver,
                        f"{exp_ver}（{path}）：前一版雜湊不符（紀錄為 {app.prev_hash}，實際為 {actual_prev_hash}）"))

        if not (idx == 0 and app.legacy):
            if not re.search(rf"(?<![A-Za-z0-9]){re.escape(app.version)}(?![0-9])", app.user_quote):
                findings.append(Finding(
                    "chain-quote-missing-version", exp_ver,
                    f"{exp_ver}（{path}）：核准紀錄使用者原話缺少版本號：{app.version}"))
            if app.spec_commit[:7].lower() not in app.user_quote.lower():
                findings.append(Finding(
                    "chain-quote-missing-spec-commit", exp_ver,
                    f"{exp_ver}（{path}）：核准紀錄使用者原話缺少規格 commit 前 7 碼：{app.spec_commit[:7]}"))

        sc = app.spec_commit
        rc_commit, _, err_commit = _git(repo, "cat-file", "-e", f"{sc}^{{commit}}")
        if not HEX40_RE.match(sc) or rc_commit != 0:
            findings.append(Finding(
                "chain-spec-commit-missing", exp_ver,
                f"{exp_ver}（{path}）：找不到規格 commit {sc}" + (f"（{err_commit}）" if err_commit else "")))
            prev_verified_table = None
            continue

        spec_rel_git = app.spec_path.replace("\\", "/")
        rc_blob, blob_out, _ = _git(repo, "rev-parse", "--verify", "--quiet", f"{sc}:{spec_rel_git}")
        if rc_blob != 0 or not blob_out.strip():
            findings.append(Finding(
                "chain-spec-path-missing", exp_ver,
                f"{exp_ver}（{path}）：規格 commit {sc} 中沒有規格路徑 {spec_rel_git}"))
            prev_verified_table = None
            continue

        commit_blob = blob_out.strip()
        try:
            blob_text = read_spec_blob(repo, commit_blob)
            if blob_text is None:
                raise UsageError(f"無法讀取規格 blob {commit_blob}")
            ver_spec = parse_spec_text(blob_text, f"{sc}:{spec_rel_git}")
        except UsageError as e:
            findings.append(Finding(
                "chain-spec-invalid", exp_ver,
                f"{exp_ver}（{path}）：規格無法解析（{e}）"))
            prev_verified_table = None
            continue

        if idx == 0 and app.legacy:
            if commit_blob != app.spec_hash:
                findings.append(Finding(
                    "chain-legacy-hash-mismatch", exp_ver,
                    f"{exp_ver}（{path}）：舊格式核准紀錄的規格雜湊 {app.spec_hash} 與規格 commit {sc} 中 "
                    f"{spec_rel_git} 的 blob {commit_blob} 不符"))
            curr_fps = fingerprints(ver_spec)
            prev_verified_table = {item: TableRow(fp, "有效", app.version) for item, fp in curr_fps.items()}
            continue

        if idx == 0:
            diff_res = compute_diff(ver_spec, None, None)
            findings += _compare_chain_tables(exp_ver, path, app.table or {}, diff_res.table)
            findings += _compare_chain_diff(exp_ver, path, app.diff_rows, diff_res.rows)
            prev_verified_table = diff_res.table
        else:
            if prev_verified_table is None:
                findings.append(Finding(
                    "chain-prev-unverified", exp_ver,
                    f"{exp_ver}（{path}）：前一版 v{idx} 無法重算指紋表，無法核對本版差異與指紋表"))
                continue
            diff_res = compute_diff(ver_spec, prev_verified_table, f"v{idx}")
            if diff_res.violations:
                for v in diff_res.violations:
                    findings.append(Finding(
                        "chain-id-rule", exp_ver,
                        f"{exp_ver}（{path}）：違反 ID 規則：{v.detail}"))
            findings += _compare_chain_tables(exp_ver, path, app.table or {}, diff_res.table)
            findings += _compare_chain_diff(exp_ver, path, app.diff_rows, diff_res.rows)
            prev_verified_table = diff_res.table

    return findings


def render_chain_report(paths: list[Path], findings: list[Finding]) -> str:
    passed = not any(f.fatal for f in findings)
    verdict = "結論：通過" if passed else "結論：不通過"
    by_ver: dict[str, list[Finding]] = {}
    for f in findings:
        by_ver.setdefault(f.case_id or "", []).append(f)
    lines = ["# 逐版核對", "", verdict, ""]
    for idx, p in enumerate(paths):
        ver = f"v{idx + 1}"
        ver_findings = by_ver.get(ver, [])
        if ver_findings:
            details = "；".join(_one_line(f.detail) for f in ver_findings)
            lines.append(f"- {ver}（{p}）：不通過｜{details}")
        else:
            lines.append(f"- {ver}（{p}）：通過")
    extra_findings = by_ver.get("", [])
    if extra_findings:
        lines += ["", "## 其他發現", ""]
        lines += ["- " + _one_line(f.detail) for f in extra_findings]
    lines += ["", REPORT_FOOTER]
    return "\n".join(lines) + "\n"


# ---------- CLI ----------

class _Parser(argparse.ArgumentParser):
    def error(self, message):
        raise UsageError(message)


def build_parser() -> argparse.ArgumentParser:
    p = _Parser(prog="ac_trace.py", description="核對驗收規格、核准紀錄、測試清單與測試原始碼")
    mode = p.add_mutually_exclusive_group(required=True)
    mode.add_argument("--coverage-only", action="store_true")
    mode.add_argument("--red", nargs="+", metavar="ID")
    mode.add_argument("--run", action="store_true")
    mode.add_argument("--diff", action="store_true")
    mode.add_argument("--verify-chain", nargs="+", metavar="RECORD")
    p.add_argument("--regression", action="store_true")
    p.add_argument("--cases", nargs="+", metavar="ID")
    p.add_argument("--spec")
    p.add_argument("--approval")
    p.add_argument("--manifest")
    p.add_argument("--tests")
    p.add_argument("--prev", metavar="RECORD")
    p.add_argument("--exclude", nargs="+", action="extend", default=[], metavar="GLOB")
    p.add_argument("--report")
    p.add_argument("--cmd")
    p.add_argument("--red-evidence", nargs="+", action="extend", default=[], metavar="PATH")
    p.add_argument("--external-tool", nargs="+", action="extend", default=[], metavar="PATH")
    p.add_argument("--phase", metavar="PHASE")
    return p


def run(argv) -> int:
    args = build_parser().parse_args(argv)
    if args.verify_chain is not None:
        if args.report:
            raise UsageError("--verify-chain 不接受 --report")
        if args.regression or args.cases is not None:
            raise UsageError("--verify-chain 不使用 --regression 或 --cases")
        if args.phase is not None:
            raise UsageError("--phase 只能搭配 --red")
        if args.cmd or args.red_evidence or args.external_tool or args.prev:
            raise UsageError("--verify-chain 不使用測試執行或 --prev 參數")
        if args.spec or args.approval or args.manifest or args.tests:
            raise UsageError("--verify-chain 不需要 --spec、--approval、--manifest、--tests")
        repo = Path(git_out(Path.cwd(), "rev-parse", "--show-toplevel"))
        record_paths = [Path(p) for p in args.verify_chain]
        findings = verify_chain(record_paths, repo)
        sys.stdout.write(render_chain_report(record_paths, findings))
        return 1 if any(f.fatal for f in findings) else 0

    if not args.spec:
        raise UsageError("缺少必要參數：--spec")

    if args.diff:
        if args.report:
            raise UsageError("--diff 不接受 --report")
        if args.regression or args.cases is not None:
            raise UsageError("--regression 與 --cases 只能搭配 --run")
        if args.phase is not None:
            raise UsageError("--phase 只能搭配 --red")
        if args.cmd or args.red_evidence or args.external_tool:
            raise UsageError("--diff 不使用測試執行參數")
        spec_path = Path(args.spec)
        spec = parse_spec(spec_path)
        prev_table = None
        prev_version = None
        if args.prev:
            prev_approval = parse_approval(Path(args.prev), role="prev")
            if prev_approval.legacy:
                s_repo = spec_repo(spec_path)
                prev_table = table_from_legacy(s_repo, prev_approval)
            else:
                prev_table = prev_approval.table
            prev_version = prev_approval.version
        diff_res = compute_diff(spec, prev_table, prev_version)
        sys.stdout.write(render_diff(diff_res))
        return 1 if diff_res.violations else 0

    if args.prev:
        raise UsageError("--prev 只能搭配 --diff")
    missing = [f"--{name}" for name in ("approval", "manifest", "tests") if not getattr(args, name)]
    if missing:
        raise UsageError("缺少必要參數：" + "、".join(missing))
    if args.regression and not args.run:
        raise UsageError("--regression 只能搭配 --run")
    if args.cases is not None and not args.run:
        raise UsageError("--cases 只能搭配 --run")
    if args.cases is not None and args.regression:
        raise UsageError("--cases 不能與 --regression 併用")
    if args.phase is not None:
        if args.red is None:
            raise UsageError("--phase 只能搭配 --red")
        if not args.phase.strip() or "\n" in args.phase or "\r" in args.phase:
            raise UsageError("--phase 不可為空字串、純空白或含換行字元")
    executing = args.run or args.red is not None
    if executing and not args.cmd:
        raise UsageError("--red 與 --run 必須提供 --cmd")
    spec_path, approval_path = Path(args.spec), Path(args.approval)
    manifest_path, tests_dir = Path(args.manifest), Path(args.tests)
    if not tests_dir.is_dir():
        raise UsageError(f"找不到測試目錄：{tests_dir}")
    spec = parse_spec(spec_path)
    approval = parse_approval(approval_path, role="current")
    manifest = parse_manifest(manifest_path)
    root = Path(git_out(Path.cwd(), "rev-parse", "--show-toplevel"))
    s_repo = spec_repo(spec_path)
    spec_hash = git_out(spec_path.resolve().parent, "hash-object", str(spec_path.resolve()))
    ctx = Context(root=root, spec=spec, approval=approval, manifest=manifest,
                  args=args, spec_hash=spec_hash, spec_repo=s_repo, fingerprints=fingerprints(spec))
    if not executing:
        findings = approval_findings(ctx) + coverage_findings(ctx)
        report = render_report(ctx, "coverage", findings)
    else:
        if args.red is not None:
            unknown = [c for c in args.red if c not in spec.cases]
            if unknown:
                raise UsageError("--red 指定的案例 ID 不在規格中：" + "、".join(unknown))
        selected_cases = None
        if args.cases is not None:
            unknown = [c for c in args.cases if c not in spec.cases]
            if unknown:
                raise UsageError("--cases 指定的案例 ID 不在規格中：" + "、".join(unknown))
            selected_cases = list(dict.fromkeys(args.cases))
        if args.red is not None:
            mode = "red"
        elif args.regression:
            mode = "regression"
        elif selected_cases is not None:
            mode = "partial"
        else:
            mode = "run"
        spec_findings = spec_file_findings(spec_path, spec_hash, s_repo, args.spec)
        if spec_findings:
            findings = spec_findings + approval_findings(ctx)
            sys.stdout.write(render_spec_file_rejected(mode, findings))
            return 1
        tool = tool_info(Path(__file__))
        externals = [tool_info(p) for p in args.external_tool]
        outside = is_outside(tool["path"], root)
        info = {"tool": tool, "outside": outside, "external_tools": externals,
                "run_type": "事後回放" if outside else "當時執行"}
        evidence, evidence_findings = [], []
        if args.run and not args.regression:
            # 讀取紅燈報告的證據區塊；逐測試綁定在 judge_run 之後由 bind_red_evidence 核對。
            for ev_path in args.red_evidence:
                try:
                    evidence.append((ev_path, load_red_evidence(ev_path)))
                except ValueError as e:
                    evidence_findings.append(Finding(
                        "red-evidence-invalid", None, f"紅燈證據：{ev_path} 無法使用（{e}）"))
        run_result = execute(ctx, args.cmd)
        findings = approval_findings(ctx) + execution_findings(run_result)
        extra = {"info": info}
        if args.run:
            views = case_views(ctx, run_result, selected_cases)
            findings += evidence_findings + judge_run(ctx, run_result, views, selected_cases)
            bind_notes, adopted = [], {}
            if not args.regression:
                bind_findings, bind_notes, adopted = bind_red_evidence(
                    ctx, evidence, selected_cases, expected_head=run_result.head)
                findings += bind_findings
            extra.update(views=views, adopted=adopted, bind_notes=bind_notes, case_ids=selected_cases)
        if args.red is not None:
            findings += judge_red(ctx, run_result, args.red)
            findings += red_phase_findings(ctx, args.phase)
            evidence = red_evidence_block(ctx, run_result, args.red, info)
            extra.update(evidence=evidence, evidence_cases=evidence["cases"])
        report = render_report(ctx, mode, findings, run=run_result, extra=extra)
    sys.stdout.write(report)
    if args.report:
        out = Path(args.report)
        try:
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(report.encode("utf-8"))
        except OSError as e:
            raise UsageError(f"無法寫入報告 {out}：{e}")
    if any(f.fatal for f in findings):
        return 1
    return 3 if executing and mode == "partial" else 0


def main(argv=None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")
    try:
        return run(argv)
    except UsageError as e:
        print(f"錯誤：{e}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
