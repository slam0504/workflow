#!/usr/bin/env python3
"""逐筆比對原始紅燈紀錄（unittest -v 輸出）與事後回放紅燈報告（證據區塊）。只用標準函式庫。

用法：compare-red.py <ac-trace-red-bootstrap.txt> <red-p1-replay.md> <test-manifest.md> <輸出.md>
正規化只做一件事：把兩個 worktree 的絕對路徑換成 <WT>；時間戳不參與比對。
"""
import json
import re
import sys
from pathlib import Path

WT_PATHS = ["/Users/eason/playground/workflow-bdd-p1", "/Users/eason/playground/workflow-bdd-replay"]
SCRIPT_RE = re.compile(r"^<WT>/bdd-acceptance/tools/(ac_trace|junit_runner)\.py$")
RESULT_MAP = {"FAIL": "failure", "ERROR": "error"}


def norm(s):
    for p in WT_PATHS:
        s = s.replace(p, "<WT>")
    return s


def parse_bootstrap(text):
    """回傳 {測試識別: (結果類型, 例外類型, 訊息)}；測試識別轉成 <模組>.<類別>::<方法>。"""
    lines = text.splitlines()
    results = {}
    for ln in lines:
        m = re.match(r"^(\S+) \(([\w.]+)\) \.\.\. (FAIL|ERROR|ok|skipped.*)$", ln)
        if m:
            results[m.group(2)] = RESULT_MAP.get(m.group(3), m.group(3))
    out = {}
    i = 0
    while i < len(lines):
        m = re.match(r"^(FAIL|ERROR): (\S+) \(([\w.]+)\)$", lines[i])
        if not m:
            i += 1
            continue
        kind, dotted = m.group(1), m.group(3)
        j = i + 1
        while j < len(lines) and not lines[j].startswith("Traceback (most recent call last):"):
            j += 1
        k = j + 1
        # traceback 的堆疊列以空白開頭；第一個不以空白開頭的行是例外行
        while k < len(lines) and lines[k].startswith(" "):
            k += 1
        exc = [lines[k]]
        k += 1
        while k < len(lines) and not lines[k].startswith("=" * 20) and not lines[k].startswith("-" * 20):
            exc.append(lines[k])
            k += 1
        while exc and exc[-1] == "":
            exc.pop()
        etype, _, msg = "\n".join(exc).partition(": ")
        cls, _, meth = dotted.rpartition(".")
        out[f"{cls}::{meth}"] = (RESULT_MAP[kind], etype, msg)
        i = k
    # 結果列與區塊必須一致
    listed = {k.rpartition(".")[0] + "::" + k.rpartition(".")[2]: v for k, v in results.items()}
    return out, listed


def parse_replay(text):
    blocks = re.findall(r"```json ac-trace-evidence\n(.*?)\n```", text, re.S)
    if len(blocks) != 1:
        raise SystemExit(f"證據區塊數量不是 1：{len(blocks)}")
    d = json.loads(blocks[0])
    out = {}
    for tests in d["cases"].values():
        for t in tests:
            if t["test"] in out:
                raise SystemExit(f"證據區塊重複測試：{t['test']}")
            out[t["test"]] = (t["result"], t["type"], t["message"])
    return out


def manifest_tests(text):
    s = set()
    for ln in text.splitlines():
        cells = [c.strip() for c in ln.strip().strip("|").split("|")]
        if len(cells) >= 3 and cells[0].startswith("ACT_S"):
            s.add(cells[1])
    return s


def script_of(msg):
    m = re.match(r"^被測腳本不存在：(.*)$", msg, re.S)
    return m.group(1) if m else "(非「被測腳本不存在」)"


def main():
    boot_p, replay_p, man_p, out_p = map(Path, sys.argv[1:5])
    boot, listed = parse_bootstrap(boot_p.read_text(encoding="utf-8"))
    rep = parse_replay(replay_p.read_text(encoding="utf-8"))
    man = manifest_tests(man_p.read_text(encoding="utf-8"))

    problems = []
    sets = {"原始紀錄區塊": set(boot), "原始紀錄結果列": set(listed), "回放證據": set(rep), "測試清單": man}
    base = sets["測試清單"]
    for name, s in sets.items():
        if s != base:
            problems.append(f"測試集合不同：{name} {len(s)} 筆，測試清單 {len(base)} 筆；"
                            f"只在{name}：{sorted(s - base)}；只在測試清單：{sorted(base - s)}")
    if listed and any(listed[k] != boot[k][0] for k in boot if k in listed):
        problems.append("原始紀錄結果列與錯誤區塊的結果類型不同")

    rows = []
    bad = 0
    for t in sorted(base):
        b = boot.get(t)
        r = rep.get(t)
        if b is None or r is None:
            rows.append(f"| {t} | 缺資料 | 缺資料 | 否 |")
            bad += 1
            continue
        bn = (b[0], b[1], norm(b[2]))
        rn = (r[0], r[1], norm(r[2]))
        bs, rs = script_of(bn[2]), script_of(rn[2])
        checks = [
            bn[0] == rn[0],
            bn[1] == rn[1],
            bs == rs and bool(SCRIPT_RE.match(bs)),
            bn[2] == rn[2],
        ]
        ok = all(checks)
        bad += 0 if ok else 1
        rows.append(f"| {t} | 原始：{bn[0]}／{bn[1]}／{bs}／訊息全文相同={checks[3]} | "
                    f"回放：{rn[0]}／{rn[1]}／{rs} | {'是' if ok else '否'} |")
        if not ok:
            rows.append(f"|  | 原始訊息：{bn[2]!r} | 回放訊息：{rn[2]!r} | |")
    bad += len(problems)

    o = ["# 紅燈紀錄逐筆比對（p1）", "",
         f"- 原始紀錄：{boot_p}", f"- 回放報告：{replay_p}", f"- 測試清單：{man_p}",
         "- 正規化：只把 `/Users/eason/playground/workflow-bdd-p1`、`/Users/eason/playground/workflow-bdd-replay` 換成 `<WT>`；時間戳不比對，其餘文字原樣比較。",
         "- 每筆核對四項：結果類型、例外類型、缺少的腳本路徑（須為 `<WT>/bdd-acceptance/tools/ac_trace.py` 或 `junit_runner.py`）、正規化後訊息全文。",
         f"- 測試數：原始紀錄 {len(boot)}、回放 {len(rep)}、測試清單 {len(man)}", ""]
    if problems:
        o += ["## 集合問題", ""] + [f"- {p}" for p in problems] + [""]
    o += ["| 測試識別 | 原始紀錄 | 回放報告 | 相符 |", "|---|---|---|---|"] + rows + [""]
    o.append("比對結論：一致" if bad == 0 else f"比對結論：不一致（{bad} 筆）")
    out_p.write_text("\n".join(o) + "\n", encoding="utf-8")
    print(o[-1])
    return 0 if bad == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
