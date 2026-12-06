#!/usr/bin/env python3
"""ac_trace：核對驗收規格、核准紀錄、測試清單與測試原始碼。

實作 --coverage-only、--red、--run（含 --regression）。--run 未加 --regression 時逐測試綁定紅燈證據。
只用 Python 3 標準函式庫，單一檔案，不 import 同目錄的其他模組。
"""
from __future__ import annotations

import argparse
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
class Case:
    id: str
    desc: str
    expected: str
    kind: str
    status: str
    automation: str
    data_plan: str


@dataclass
class Spec:
    prefix: str
    cases: dict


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


def parse_spec(path: Path) -> Spec:
    text = read_text(path, "規格")
    prefix = None
    for line in text.splitlines():
        m = PREFIX_RE.match(line)
        if m:
            prefix = m.group(1)
            break
    if prefix is None:
        raise UsageError(f"規格格式錯誤：找不到「- ID 前綴：<PREFIX>」行（{path}）")
    id_re = re.compile(r"^%s_S\d{2}_\d+$" % re.escape(prefix))
    cases: dict = {}
    for line in text.splitlines():
        cells = table_cells(line)
        if not cells or not id_re.match(clean(cells[0])):
            continue
        cells = [clean(c) for c in cells] + [""] * 7
        cid = cells[0]
        if cid in cases:
            raise UsageError(f"規格格式錯誤：案例 ID 重複 {cid}（{path}）")
        m = re.match(r"(fake|sandbox|real)", cells[6])
        cases[cid] = Case(cid, cells[1], cells[2], cells[3], cells[4], cells[5],
                          m.group(1) if m else cells[6])
    return Spec(prefix, cases)


def parse_approval(path: Path) -> Approval:
    text = read_text(path, "核准紀錄")
    labels = {v: k for k, v in APPROVAL_FIELDS.items()}
    values: dict = {}
    in_exceptions = False
    exceptions: dict = {}
    problems = []
    for line in text.splitlines():
        m = re.match(r"^- (%s)：(.*)$" % "|".join(re.escape(x) for x in labels), line.strip())
        if m and not in_exceptions:
            values.setdefault(labels[m.group(1)], m.group(2).strip())
            continue
        if line.startswith("## "):
            in_exceptions = line.startswith("## 接受的例外")
            continue
        if in_exceptions:
            cells = table_cells(line)
            if cells and len(cells) >= 2 and CASE_ID_RE.match(clean(cells[0])):
                cid, kind = clean(cells[0]), clean(cells[1])
                risk = clean(cells[2]) if len(cells) > 2 else ""
                if kind not in EXCEPTION_KINDS:
                    problems.append(f"例外種類不合法：{cid} 的「{kind}」（只接受 {'、'.join(EXCEPTION_KINDS)}）")
                exceptions[cid] = (kind, risk)
    for key, label in APPROVAL_FIELDS.items():
        if key not in values:
            problems.append(f"核准紀錄缺少欄位：{label}")
        elif not values[key]:
            problems.append(f"核准紀錄欄位空白：{label}")
    if problems:
        raise UsageError("核准紀錄格式錯誤（%s）：\n%s" % (path, "\n".join(problems)))
    return Approval(exceptions=exceptions, **values)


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


# ---------- 核對 ----------

def coverage_findings(ctx: Context) -> list:
    findings = []
    spec, approval = ctx.spec, ctx.approval
    if ctx.spec_hash != approval.spec_hash:
        findings.append(Finding(
            "spec-hash-mismatch", None,
            f"規格雜湊不符：核准紀錄 {approval.spec_hash}，目前檔案 {ctx.spec_hash}"))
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


def _git(root: Path, *args: str):
    """執行 git，回傳 (結束碼, stdout, stderr)；git 無法執行時回傳 127，不丟例外。"""
    try:
        p = subprocess.run(["git", "--literal-pathspecs", *args], cwd=str(root), capture_output=True,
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


def _commit_exists(root: Path, sha: str):
    """回傳 (commit 是否存在, 操作錯誤文字或 None)。rev-parse --verify --quiet：找不到為結束碼 1，其他非 0 是操作失敗。"""
    rc, _, err = _git(root, "rev-parse", "--verify", "--quiet", f"{sha}^{{commit}}")
    if rc in (0, 1):
        return rc == 0, None
    return False, f"git rev-parse 檢查 {sha} 失敗（結束碼 {rc}）：{err}"


def _trace_red(ctx: Context, red: str, sources: list) -> dict:
    """核對一個紅燈 commit 與 HEAD 的關係（設計 6.5）。回傳 {"notes": 說明行, "fail": 失敗原因或 None, "errors": git 操作失敗清單}。
    "不是祖先"（merge-base 結束碼 1）是正常分支；其他非 0 結束碼是操作失敗，記入 errors，該紅燈 commit 一律不採用。"""
    reasons: list = []
    errors: list = []
    notes: list = []
    fail = None
    exists, e = _commit_exists(ctx.root, red)
    if e:
        errors.append(e)
    elif exists:
        rc, _, err = _git(ctx.root, "merge-base", "--is-ancestor", red, "HEAD")
        if rc == 0:
            rc, out, err = _git(ctx.root, "diff", "--stat", red, "HEAD", "--", *sources)
            if rc != 0:
                errors.append(f"無法列出紅燈 commit {red} 到 HEAD 的 git diff --stat（結束碼 {rc}）：{err}")
            else:
                notes.append(f"- 紅燈 commit {red} 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：")
                notes += ["    " + ln for ln in out.splitlines()] or ["    無差異"]
                return {"notes": notes, "fail": None, "errors": errors}
        if rc != 1:
            errors.append(f"git merge-base --is-ancestor {red} HEAD 失敗（結束碼 {rc}）：{err}")
    else:
        reasons.append(f"紅燈 commit {red} 在本機找不到")
    if errors:
        return {"notes": [], "fail": _errors_text(red, errors), "errors": errors}
    # 紅燈 commit 不是 HEAD 的祖先：從同一個 commit 的有效 trailer 段追溯 Phase 與 Reviewed-SHA
    rc, out, err = _git(ctx.root, "log", f"--format={TRAILER_LOG_FORMAT}", "HEAD")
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
        rs_exists, e = _commit_exists(ctx.root, rs)
        if e:
            errors.append(e)
            continue
        if not rs_exists:
            reasons.append(f"commit {sha} 的 Reviewed-SHA {rs} 找不到（該 commit 已不存在）")
            continue
        if not exists:
            continue
        rc2, _, err2 = _git(ctx.root, "merge-base", "--is-ancestor", red, rs)
        if rc2 == 1:
            continue
        if rc2 != 0:
            errors.append(f"git merge-base --is-ancestor {red} {rs} 失敗（結束碼 {rc2}）：{err2}")
            continue
        rc3, out3, err3 = _git(ctx.root, "log", "-1", "--format=%(trailers:key=Phase,valueonly,separator=%x1e)", red)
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
    rc, _, err = _git(ctx.root, "diff", "--quiet", rs, "HEAD", "--", *sources)
    if rc == 0:
        return {"notes": [f"- 紅燈 commit {red} 不是 HEAD 的祖先；經 squash commit {sha}（Phase {phase}、"
                          f"Reviewed-SHA {rs}）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同"],
                "fail": None, "errors": errors}
    if rc == 1:
        rc, names, err = _git(ctx.root, "diff", "--name-only", rs, "HEAD", "--", *sources)
        if rc != 0:
            errors.append(f"無法列出 Reviewed-SHA {rs} 與 HEAD 之間有差異的測試檔 git diff --name-only（結束碼 {rc}）：{err}")
            return {"notes": [], "fail": _errors_text(red, errors), "errors": errors}
        files = "、".join(names.split()) or "、".join(sources)
        return {"notes": [], "errors": errors,
                "fail": f"經 squash commit {sha}（Phase {phase}、Reviewed-SHA {rs}）追溯，但測試檔在 Reviewed-SHA 與 HEAD "
                        f"之間有差異，原證據不能沿用：{files}"}
    errors.append(f"無法比對 Reviewed-SHA {rs} 與 HEAD 的測試檔差異（結束碼 {rc}）：{err}")
    return {"notes": [], "fail": _errors_text(red, errors), "errors": errors}


def _errors_text(red: str, errors: list) -> str:
    return f"紅燈 commit {red} 的核對遇到 git 操作失敗，不能判定：" + "；".join(errors)


def bind_red_evidence(ctx: Context, evidence: list) -> tuple:
    """逐測試核對紅燈證據（設計 6.5）。evidence 為 [(傳入路徑, 證據區塊 dict)]。
    每個測試逐份檢查規格雜湊相符的報告，採用第一份符合完整綁定條件（含 commit 關係追溯）者；
    結果與 --red-evidence 的順序無關（多份都成立時取 head、路徑排序最前者）。
    回傳 (發現清單, 報告用的綁定說明行, {(案例 ID, 測試識別): (採用的報告路徑, 證據區塊)})。
    git 操作失敗一律是致命發現，不會被其他報告或後續追溯掩蓋。"""
    findings, notes = [], []
    approved = ctx.approval.spec_hash
    items = []  # (案例 ID, 測試識別, 原始檔, [(路徑, 證據區塊)])，後者為規格雜湊相符且 head 有效者
    for cid, case in ctx.spec.cases.items():
        if case.status != "新增" or cid in ctx.approval.exceptions:
            continue
        seen = set()
        for r in ctx.manifest:
            if r.case_id != cid or r.test_id in seen:
                continue
            seen.add(r.test_id)
            tid = r.test_id
            matches = [(p, d) for p, d in evidence if _covers(d, cid, tid)]
            valid = [(p, d) for p, d in matches if d.get("spec_hash") == approved]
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
                    f"{cid}：{tid} 找不到有效的紅燈紀錄（紅燈證據的規格雜湊 {hashes} 與核准紀錄 {approved} 不符）"))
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
    traces = {k: _trace_red(ctx, k[0], [k[1]]) for k in traces}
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


def case_views(ctx: Context, run: RunResult) -> list:
    """逐案例整理本次結果（判定與報告共用）。"""
    declared: dict = {}
    for d in run.data_sources:
        t = d.get("test")
        if isinstance(t, str) and d.get("mode") is not None:
            declared.setdefault(t, []).append(str(d["mode"]))
    views = []
    for cid, case in ctx.spec.cases.items():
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
            tests.append(TestView(tid, run.results.get(tid), declared.get(tid, []), src_of[tid], line))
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


def judge_run(ctx: Context, run: RunResult, views=None) -> list:
    """--run 的逐筆核對：案例結果、未登記、孤兒 ID、資料來源、核准例外、測試指令結束碼。
    不含紅燈證據綁定（Task 7）。"""
    views = views if views is not None else case_views(ctx, run)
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
    else:
        lines = ["# 回歸執行（未核對紅燈證據）", "",
                 "本次只執行測試並照常核對其餘規則，沒有核對紅燈證據，不能當成完整驗收。", ""]
    lines += ["## 結論與執行資訊", "", verdict, "",
              f"- 必驗案例 {len(required)} 個（規格共 {len(views)} 個案例，核准例外 {len(views) - len(required)} 個）："
              f"通過 {ok_n} 個、未通過 {len(required) - ok_n} 個"]
    lines += execution_info_lines(ctx, run, extra["info"])
    fatal = [f for f in findings if f.fatal]
    lines += ["", "## 未通過案例", ""]
    lines += ["- " + (f.detail if "\n" in f.detail else _one_line(f.detail)) for f in fatal] or ["- 無"]
    lines += ["", "## 核准例外", ""]
    by_id = {v.case.id: v for v in views}
    exc_rows = []
    for cid, (kind, risk) in ctx.approval.exceptions.items():
        v = by_id.get(cid)
        now = _case_label(v) if v else "規格沒有這個案例"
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
    elif mode in ("run", "regression"):
        lines = render_run_report(ctx, mode, findings, run, extra or {}, verdict)
    else:
        raise UsageError(f"尚未實作的報告模式：{mode}")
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
    p.add_argument("--regression", action="store_true")
    p.add_argument("--spec", required=True)
    p.add_argument("--approval", required=True)
    p.add_argument("--manifest", required=True)
    p.add_argument("--tests", required=True)
    p.add_argument("--exclude", nargs="+", action="extend", default=[], metavar="GLOB")
    p.add_argument("--report")
    p.add_argument("--cmd")
    p.add_argument("--red-evidence", nargs="+", action="extend", default=[], metavar="PATH")
    p.add_argument("--external-tool", nargs="+", action="extend", default=[], metavar="PATH")
    return p


def run(argv) -> int:
    args = build_parser().parse_args(argv)
    if args.regression and not args.run:
        raise UsageError("--regression 只能搭配 --run")
    executing = args.run or args.red is not None
    if executing and not args.cmd:
        raise UsageError("--red 與 --run 必須提供 --cmd")
    spec_path, approval_path = Path(args.spec), Path(args.approval)
    manifest_path, tests_dir = Path(args.manifest), Path(args.tests)
    if not tests_dir.is_dir():
        raise UsageError(f"找不到測試目錄：{tests_dir}")
    spec = parse_spec(spec_path)
    approval = parse_approval(approval_path)
    manifest = parse_manifest(manifest_path)
    root = Path(git_out(Path.cwd(), "rev-parse", "--show-toplevel"))
    spec_hash = git_out(spec_path.resolve().parent, "hash-object", str(spec_path.resolve()))
    ctx = Context(root=root, spec=spec, approval=approval, manifest=manifest,
                  args=args, spec_hash=spec_hash)
    if not executing:
        findings = coverage_findings(ctx)
        report = render_report(ctx, "coverage", findings)
    else:
        if args.red is not None:
            unknown = [c for c in args.red if c not in spec.cases]
            if unknown:
                raise UsageError("--red 指定的案例 ID 不在規格中：" + "、".join(unknown))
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
        findings = []
        if ctx.spec_hash != approval.spec_hash:
            findings.append(Finding(
                "spec-hash-mismatch", None,
                f"規格雜湊不符：核准紀錄 {approval.spec_hash}，目前檔案 {ctx.spec_hash}"))
        findings += execution_findings(run_result)
        extra = {"info": info}
        if args.run:
            views = case_views(ctx, run_result)
            findings += evidence_findings + judge_run(ctx, run_result, views)
            bind_notes, adopted = [], {}
            if not args.regression:
                bind_findings, bind_notes, adopted = bind_red_evidence(ctx, evidence)
                findings += bind_findings
            extra.update(views=views, adopted=adopted, bind_notes=bind_notes)
        if args.red is not None:
            findings += judge_red(ctx, run_result, args.red)
            evidence = red_evidence_block(ctx, run_result, args.red, info)
            extra.update(evidence=evidence, evidence_cases=evidence["cases"])
        mode = "red" if args.red is not None else ("regression" if args.regression else "run")
        report = render_report(ctx, mode, findings, run=run_result, extra=extra)
    sys.stdout.write(report)
    if args.report:
        out = Path(args.report)
        try:
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(report.encode("utf-8"))
        except OSError as e:
            raise UsageError(f"無法寫入報告 {out}：{e}")
    return 1 if any(f.fatal for f in findings) else 0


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
