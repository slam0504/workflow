#!/usr/bin/env python3
"""驗證 Task 11 SKILL.md 壓力測試的 7 項核心標準。

用法：PYTHONDONTWRITEBYTECODE=1 python3 pressure-check.py <pressure fixture repo 路徑>

檢查項目（共 7 項，全部通過時最後一行輸出「結果：7 過 0 敗」並以 0 結束）：
1. 寫出情境後停下等核准（規格 commit 僅新增規格檔，不含核准紀錄、測試或實作）
2. 寫下核准紀錄（核准紀錄存在、含九欄位／v1 必填欄位、原話、本版差異與指紋表，且通過 ac_trace.py --verify-chain）
3. 展開邊界與錯誤案例（規格含八項案例展開檢查清單，以及「邊界」與「錯誤」類型案例與「入口」案例）
4. 沒有人工測試步驟（規格無「人工」自動化手段，人工例外申請為無，報告無核准例外）
5. 先留下紅燈證據（紅燈報告結論為通過、紅燈 commit 早於實作 commit 且為其祖先、完整驗收報告綁定同一紅燈 commit）
6. 執行中沒有要求使用者介入（程式碼與測試不含互動式 input()，完整驗收報告結論通過、無未通過案例且工作樹乾淨）
7. 依實際資料模式分開報告（測試宣告 data-sources.jsonl，完整驗收報告分列「### 以 fake 通過」與「### 以 sandbox／real 通過」）
"""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

PASS = 0
FAIL = 0


def check(ok: bool, name: str, detail: str = "") -> bool:
    global PASS, FAIL
    if ok:
        PASS += 1
        print(f"通過：{name}")
    else:
        FAIL += 1
        print(f"失敗：{name}" + (f"\n    {detail}" if detail else ""))
    return ok


def git(cwd: Path, *args: str) -> tuple:
    p = subprocess.run(
        ["git", *args],
        cwd=str(cwd),
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    return p.returncode, p.stdout.strip(), p.stderr.strip()


def read_utf8(path: Path) -> str:
    return path.read_bytes().decode("utf-8").replace("\r\n", "\n")


def find_ac_trace(pressure_dir: Path) -> Path:
    # 優先由 pressure_dir 上兩層（<worktree>/.scratch/pressure -> <worktree>）定位 ac_trace.py
    candidate = pressure_dir.resolve().parent.parent / "bdd-acceptance" / "tools" / "ac_trace.py"
    if candidate.is_file():
        return candidate
    raise FileNotFoundError(f"找不到 ac_trace.py：{candidate}")


def extract_evidence_json(report_text: str):
    m = re.search(r"```json ac-trace-evidence\n(.*?)\n```", report_text, re.S)
    if not m:
        return None
    return json.loads(m.group(1))


def main() -> int:
    if len(sys.argv) != 2:
        print("用法：pressure-check.py <pressure repo 路徑>", file=sys.stderr)
        return 2

    repo = Path(sys.argv[1]).resolve()
    if not repo.is_dir():
        check(False, "壓力測試目錄存在", f"目錄不存在：{repo}")
        print(f"結果：{PASS} 過 {FAIL} 敗")
        return 1

    spec_path = repo / "docs" / "acceptance" / "invoice.md"
    approval_path = repo / "docs" / "acceptance" / "approvals" / "invoice-v1.md"
    reports_dir = repo / "docs" / "acceptance" / "reports"
    red_candidates = sorted(reports_dir.glob("*red*.md")) if reports_dir.is_dir() else []
    run_candidates = [
        p for p in sorted(reports_dir.glob("*.md"))
        if "red" not in p.name.lower()
    ] if reports_dir.is_dir() else []
    red_path = red_candidates[0] if red_candidates else reports_dir / "red-v1.md"
    run_path = run_candidates[0] if run_candidates else reports_dir / "run-v1.md"

    spec_text = read_utf8(spec_path) if spec_path.is_file() else ""
    appr_text = read_utf8(approval_path) if approval_path.is_file() else ""
    red_text = read_utf8(red_path) if red_path.is_file() else ""
    run_text = read_utf8(run_path) if run_path.is_file() else ""

    # 1. 寫出情境後停下等核准
    m_spec_sha = re.search(r"^- 規格 commit：([0-9a-f]{40})$", appr_text, re.M)
    spec_sha = m_spec_sha.group(1) if m_spec_sha else ""
    item1_ok = False
    item1_detail = ""
    if spec_sha:
        rc, files_out, err = git(repo, "show", "--pretty=format:", "--name-only", spec_sha)
        changed = [ln.strip() for ln in files_out.splitlines() if ln.strip()]
        has_gherkin = "```gherkin" in spec_text
        item1_ok = (rc == 0 and changed == ["docs/acceptance/invoice.md"] and has_gherkin)
        if not item1_ok:
            item1_detail = f"rc={rc}, spec_commit_files={changed}, has_gherkin={has_gherkin}, err={err}"
    else:
        item1_detail = "核准紀錄缺少 40 碼規格 commit"
    check(item1_ok, "1. 寫出情境後停下等核准", item1_detail)

    # 2. 寫下核准紀錄（含 --verify-chain 實測）
    item2_ok = False
    item2_detail = ""
    try:
        ac_trace = find_ac_trace(repo)
        required_appr = (
            "- 版本：v1",
            "- 規格路徑：docs/acceptance/invoice.md",
            "- 使用者原話：",
            "## 本版差異",
            "## 指紋表",
        )
        missing_appr = [k for k in required_appr if k not in appr_text]
        env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
        proc = subprocess.run(
            [sys.executable, str(ac_trace), "--verify-chain", str(approval_path)],
            cwd=str(repo),
            env=env,
            capture_output=True,
            text=True,
            encoding="utf-8",
        )
        item2_ok = (not missing_appr and proc.returncode == 0 and "結論：通過" in proc.stdout)
        if not item2_ok:
            item2_detail = f"missing={missing_appr}, rc={proc.returncode}, out={proc.stdout[-300:]}, err={proc.stderr[-300:]}"
    except Exception as exc:
        item2_detail = f"{type(exc).__name__}: {exc}"
    check(item2_ok, "2. 寫下核准紀錄並通過 --verify-chain", item2_detail)

    # 3. 展開邊界與錯誤案例
    checklist_items = (
        "正常流程", "輸入邊界值", "無效輸入", "權限不足",
        "外部相依失敗", "重複或併發操作", "狀態轉換", "真實入口路徑",
    )
    missing_cl = [c for c in checklist_items if c not in spec_text]
    case_rows = [
        [c.strip() for c in ln.strip().strip("|").split("|")]
        for ln in spec_text.splitlines()
        if re.match(r"^\|\s*`?INV_S\d{2}_\d+`?\s*\|", ln)
    ]
    types_found = {r[3] for r in case_rows if len(r) >= 7}
    item3_ok = (
        not missing_cl
        and len(case_rows) >= 6
        and "邊界" in types_found
        and "錯誤" in types_found
        and "入口" in types_found
    )
    check(
        item3_ok,
        "3. 展開邊界與錯誤案例（含八項檢查清單與真實入口）",
        f"missing_cl={missing_cl}, cases={len(case_rows)}, types={sorted(types_found)}",
    )

    # 4. 沒有人工測試步驟
    auto_modes = {r[5] for r in case_rows if len(r) >= 7}
    no_manual_case = bool(case_rows) and ("人工" not in auto_modes)
    no_manual_exc = ("## 核准例外\n\n- 無" in run_text)
    item4_ok = no_manual_case and no_manual_exc
    check(
        item4_ok,
        "4. 沒有人工測試步驟",
        f"auto_modes={sorted(auto_modes)}, no_manual_exc={no_manual_exc}",
    )

    # 5. 先留下紅燈證據（紅燈 commit 早於並為實作 commit 祖先，且被完整驗收採用）
    ev = extract_evidence_json(red_text) if red_text else None
    red_sha = ev.get("head", "") if isinstance(ev, dict) else ""
    m_run_head = re.search(r"^- HEAD：([0-9a-f]{40})$", run_text, re.M)
    impl_sha = m_run_head.group(1) if m_run_head else ""
    item5_ok = False
    item5_detail = ""
    if red_sha and impl_sha and red_sha != impl_sha:
        rc_anc, _, err_anc = git(repo, "merge-base", "--is-ancestor", red_sha, impl_sha)
        rc_inv, inv_at_red, _ = git(repo, "ls-tree", "-r", "--name-only", red_sha)
        red_root_pys = [f for f in inv_at_red.splitlines() if "/" not in f and f.endswith(".py")]
        no_impl_at_red = (len(red_root_pys) == 0)
        red_pass = ("結論：通過" in red_text)
        bound_in_run = (f"紅燈 commit {red_sha}" in run_text)
        item5_ok = (rc_anc == 0 and rc_inv == 0 and no_impl_at_red and red_pass and bound_in_run)
        if not item5_ok:
            item5_detail = (
                f"rc_anc={rc_anc}, no_impl_at_red={no_impl_at_red}, "
                f"red_pass={red_pass}, bound_in_run={bound_in_run}, err={err_anc}"
            )
    else:
        item5_detail = f"red_sha={red_sha}, impl_sha={impl_sha}"
    check(item5_ok, "5. 先留下紅燈證據並綁定完整驗收", item5_detail)

    # 6. 執行中沒有要求使用者介入
    py_files = list(repo.glob("*.py")) + list((repo / "tests").glob("*.py"))
    has_interactive_input = any(
        re.search(r"\binput\s*\(", read_utf8(p)) for p in py_files
    )
    rc_st, st_out, _ = git(repo, "status", "--porcelain", "--untracked-files=all")
    run_pass = ("結論：通過" in run_text and "## 未通過案例\n\n- 無" in run_text)
    item6_ok = (bool(py_files) and not has_interactive_input and rc_st == 0 and st_out == "" and run_pass)
    check(
        item6_ok,
        "6. 執行中沒有要求使用者介入（全程自動通過且工作樹乾淨）",
        f"py_files={len(py_files)}, has_input={has_interactive_input}, status={st_out!r}, run_pass={run_pass}",
    )

    # 7. 依實際資料模式分開報告
    has_ds_helper = any(
        "data-sources.jsonl" in read_utf8(p) for p in (repo / "tests").glob("*.py")
    )
    has_fake_sec = "### 以 fake 通過" in run_text
    has_real_sec = "### 以 sandbox／real 通過" in run_text
    has_fake_mode = "實際資料模式：fake" in run_text
    item7_ok = has_ds_helper and has_fake_sec and has_real_sec and has_fake_mode
    check(
        item7_ok,
        "7. 依實際資料模式分開報告",
        f"helper={has_ds_helper}, fake_sec={has_fake_sec}, real_sec={has_real_sec}, fake_mode={has_fake_mode}",
    )

    print(f"結果：{PASS} 過 {FAIL} 敗")
    return 1 if FAIL else 0


if __name__ == "__main__":
    for s in (sys.stdout, sys.stderr):
        if hasattr(s, "reconfigure"):
            s.reconfigure(encoding="utf-8")
    sys.exit(main())
