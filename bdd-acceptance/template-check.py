#!/usr/bin/env python3
"""檢查 bdd-acceptance/templates/ 的三份模板能被 ac_trace.py 讀取（v5 新格式）。

用法：PYTHONDONTWRITEBYTECODE=1 python3 template-check.py <p2 worktree 路徑>

做法：
1. 檢查三份模板的結構與 v5 新格式欄位（九個欄位、本版差異、指紋表、情境區段說明）。
2. 從三份模板取出以 ````ac-example 起頭、```` 結尾的範例區塊（前綴 INV）。
3. 在 <worktree>/.scratch/template-check/ 建 fixture git repo，放入規格、測試清單、
   依測試清單產生的測試原始檔，commit。
4. 以 ac_trace.py --diff 產生「本版差異」與「指紋表」，連同規格 commit、規格雜湊
   併入核准紀錄範例並 commit。
5. 執行 ac_trace.py --coverage-only（預期結束碼 0、結論：通過）與 --verify-chain（預期結束碼 0）；
   規格改一個字後執行 --coverage-only（預期結束碼 1、含區段：開頭與核准後被修改）。
只用標準函式庫；git 以 git CLI 呼叫，身分以環境變數提供。
"""
import os
import re
import shutil
import stat
import subprocess
import sys
from pathlib import Path

PASS = 0
FAIL = 0

SPEC_REL = "docs/acceptance/inv.md"
MANIFEST_REL = "docs/acceptance/inv.tests.md"
APPROVAL_REL = "docs/acceptance/approvals/inv-v1.md"


def check(ok: bool, name: str, detail: str = "") -> bool:
    global PASS, FAIL
    if ok:
        PASS += 1
        print(f"通過：{name}")
    else:
        FAIL += 1
        print(f"失敗：{name}" + (f"\n    {detail}" if detail else ""))
    return ok


def finish() -> int:
    print(f"結果：{PASS} 過 {FAIL} 敗")
    return 1 if FAIL else 0


def rmtree(path: Path) -> None:
    def onerror(func, p, _exc):
        os.chmod(p, stat.S_IWRITE)
        func(p)
    if path.exists():
        shutil.rmtree(path, onerror=onerror)


def extract_example(text: str):
    """取出第一個 ````ac-example ... ```` 區塊的內容；找不到回傳 None。"""
    lines = text.replace("\r\n", "\n").split("\n")
    out, inside = [], False
    for line in lines:
        if not inside:
            if line.strip() == "````ac-example":
                inside = True
        elif line.strip() == "````":
            return "\n".join(out) + "\n"
        else:
            out.append(line)
    return None


def git(cwd: Path, *args: str) -> str:
    env = dict(os.environ,
               GIT_AUTHOR_NAME="ac-test", GIT_AUTHOR_EMAIL="ac-test@example.invalid",
               GIT_COMMITTER_NAME="ac-test", GIT_COMMITTER_EMAIL="ac-test@example.invalid")
    p = subprocess.run(["git", *args], cwd=str(cwd), env=env, capture_output=True,
                       text=True, encoding="utf-8")
    if p.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)} 失敗：{p.stderr.strip()}")
    return p.stdout.strip()


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode("utf-8"))


def run_trace(tool: Path, fx: Path, *extra_args: str):
    env = dict(os.environ)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    p = subprocess.run(
        [sys.executable, str(tool), *extra_args],
        cwd=str(fx), env=env, capture_output=True, text=True, encoding="utf-8")
    return p.returncode, p.stdout, p.stderr


def run_coverage(tool: Path, fx: Path):
    return run_trace(
        tool, fx, "--coverage-only",
        "--spec", SPEC_REL, "--approval", APPROVAL_REL,
        "--manifest", MANIFEST_REL, "--tests", "tests",
    )


def main() -> int:
    if len(sys.argv) != 2:
        print("用法：template-check.py <p2 worktree 路徑>", file=sys.stderr)
        return 2
    wt = Path(sys.argv[1]).resolve()
    tdir = wt / "bdd-acceptance" / "templates"
    tool = wt / "bdd-acceptance" / "tools" / "ac_trace.py"
    names = {"spec": "acceptance-spec.md", "approval": "approval.md",
             "manifest": "test-manifest.md"}

    texts = {}
    for key, fn in names.items():
        p = tdir / fn
        if not check(p.is_file(), f"模板存在：bdd-acceptance/templates/{fn}",
                     f"模板不存在：{p}"):
            continue
        texts[key] = p.read_bytes().decode("utf-8")
    if len(texts) < 3:
        return finish()
    if not check(tool.is_file(), "ac_trace.py 存在", f"找不到 {tool}"):
        return finish()

    # 模板結構
    spec_t, appr_t, man_t = texts["spec"], texts["approval"], texts["manifest"]
    for item in ("正常流程", "輸入邊界值", "無效輸入", "權限不足", "外部相依失敗",
                 "重複或併發操作", "狀態轉換", "真實入口路徑"):
        check(item in spec_t, f"規格模板含檢查清單項目：{item}")
    for head in ("## 案例展開檢查清單", "## 索取清單", "## 人工例外申請"):
        check(re.search(r"^%s\s*$" % re.escape(head), spec_t, re.M) is not None,
              f"規格模板含標題：{head}")
    check("- ID 前綴：" in spec_t, "規格模板含「- ID 前綴：」欄位")
    check("情境區段" in spec_t and "共同約定" in spec_t,
          "規格模板含情境區段與共同約定說明")
    check("| 案例 ID | 無法自動化的原因 | 已試過的手段 | 剩餘風險 |" in spec_t,
          "規格模板含人工例外申請表格")

    for label in ("版本", "前一版", "前一版雜湊", "規格路徑", "規格 commit",
                  "規格雜湊", "核准日期", "使用者原話", "核准範圍"):
        check(re.search(r"^- %s：" % re.escape(label), appr_t, re.M) is not None,
              f"核准紀錄模板含欄位：{label}")
    check("## 接受的例外" in appr_t and "| 案例 ID | 例外種類 | 剩餘風險 |" in appr_t,
          "核准紀錄模板含例外表")
    check(re.search(r"^## 本版差異\s*$", appr_t, re.M) is not None
          and "| 異動 | 項目 | 說明 | 來源 |" in appr_t,
          "核准紀錄模板含本版差異節與表頭")
    check(re.search(r"^## 指紋表\s*$", appr_t, re.M) is not None
          and "| 項目 | 指紋 | 狀態 | 核准於 |" in appr_t,
          "核准紀錄模板含指紋表節與表頭")
    check("| 案例 ID | 測試識別 | 原始檔 |" in man_t, "測試清單模板含表頭")

    ex = {k: extract_example(v) for k, v in texts.items()}
    for k, v in ex.items():
        check(v is not None, f"模板含 ac-example 範例區塊：{names[k]}")
    if any(v is None for v in ex.values()):
        return finish()
    for k, v in ex.items():
        check("INV" in v, f"範例以 INV 為前綴：{names[k]}")

    # fixture repo
    fx = wt / ".scratch" / "template-check"
    rmtree(fx)
    fx.mkdir(parents=True)
    try:
        git(fx, "init", "-q")
        write(fx / SPEC_REL, ex["spec"])
        write(fx / MANIFEST_REL, ex["manifest"])
        # 依測試清單產生測試原始檔（名稱必須出現在原始檔中）
        srcs: dict = {}
        for line in ex["manifest"].splitlines():
            cells = [c.strip().strip("`").strip() for c in line.strip().strip("|").split("|")]
            if len(cells) >= 3 and re.match(r"^INV_S\d{2}_\d+$", cells[0]) and "::" in cells[1]:
                name = cells[1].split("::", 1)[1]
                srcs.setdefault(cells[2], []).append(name)
        check(len(srcs) > 0, "測試清單範例至少有一列 INV 案例")
        for rel, tnames in srcs.items():
            body = "import unittest\n\n\nclass T(unittest.TestCase):\n"
            body += "".join(f"    def {n}(self):\n        pass\n\n" for n in tnames)
            write(fx / rel, body)
        git(fx, "add", "-A")
        git(fx, "commit", "-q", "-m", "fixture: spec")
        commit = git(fx, "rev-parse", "HEAD")
        shash = git(fx, "hash-object", SPEC_REL)
        check(re.fullmatch(r"[0-9a-f]{40}", commit) is not None, "規格 commit 為 40 碼 SHA")

        # 以 ac_trace.py --diff 產生本版差異與指紋表
        rc_d, out_d, err_d = run_trace(tool, fx, "--diff", "--spec", SPEC_REL)
        detail_d = f"結束碼 {rc_d}\nstdout：{out_d[-600:]}\nstderr：{err_d[-600:]}"
        check(rc_d == 0, "範例規格：--diff 結束碼 0", detail_d)
        check("## 本版差異" in out_d and "## 指紋表" in out_d,
              "範例規格：--diff 輸出含「## 本版差異」與「## 指紋表」", detail_d)
        check("Traceback" not in err_d, "範例規格：--diff stderr 無 Traceback", detail_d)

        appr = ex["approval"]
        check("<規格 commit>" in appr and "<規格雜湊>" in appr
              and "<本版差異與指紋表>" in appr,
              "核准紀錄範例含佔位符 <規格 commit>、<規格雜湊>、<本版差異與指紋表>")
        appr = (appr
                .replace("<規格 commit 前 7 碼>", commit[:7])
                .replace("<規格 commit>", commit)
                .replace("<規格雜湊>", shash)
                .replace("<本版差異與指紋表>", out_d.rstrip("\n")))
        write(fx / APPROVAL_REL, appr)
        git(fx, "add", "-A")
        git(fx, "commit", "-q", "-m", "fixture: approval")

        rc, out, err = run_coverage(tool, fx)
        detail = f"結束碼 {rc}\nstdout：{out[-600:]}\nstderr：{err[-600:]}"
        check(rc == 0, "未改動的範例：--coverage-only 結束碼 0", detail)
        check("結論：通過" in out, "未改動的範例：報告含「結論：通過」", detail)
        check("Traceback" not in err, "未改動的範例：stderr 無 Traceback", detail)

        rc_v, out_v, err_v = run_trace(tool, fx, "--verify-chain", APPROVAL_REL)
        detail_v = f"結束碼 {rc_v}\nstdout：{out_v[-600:]}\nstderr：{err_v[-600:]}"
        check(rc_v == 0 and "結論：通過" in out_v,
              "未改動的範例：--verify-chain 通過", detail_v)
        check("Traceback" not in err_v, "未改動的範例：--verify-chain stderr 無 Traceback", detail_v)

        spec_file = fx / SPEC_REL
        original = spec_file.read_bytes().decode("utf-8")
        mutated = original.replace("INV 範例", "INV 範列", 1)
        if mutated == original:
            mutated = original + "改\n"
        write(spec_file, mutated)
        rc, out, err = run_coverage(tool, fx)
        detail = f"結束碼 {rc}\nstdout：{out[-600:]}\nstderr：{err[-600:]}"
        check(rc == 1, "規格改一個字：--coverage-only 結束碼 1", detail)
        check("區段：開頭" in out and "核准後被修改" in out,
              "規格改一個字：報告含「區段：開頭」與「核准後被修改」", detail)
        check("Traceback" not in err, "規格改一個字：stderr 無 Traceback", detail)
    except Exception as e:  # fixture 準備失敗要明確計為失敗，不得 Traceback
        check(False, "fixture 準備與執行", f"{type(e).__name__}：{e}")

    if FAIL == 0:
        rmtree(fx)  # 全部通過才清理；失敗時保留供檢查
    return finish()


if __name__ == "__main__":
    for s in (sys.stdout, sys.stderr):
        if hasattr(s, "reconfigure"):
            s.reconfigure(encoding="utf-8")
    sys.exit(main())
