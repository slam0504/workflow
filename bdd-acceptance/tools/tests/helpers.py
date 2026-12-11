"""ac_trace 驗收測試共用輔助：fixture repo、CLI 呼叫、核准紀錄產生。只用標準函式庫。"""
import hashlib
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import unittest
import uuid
from pathlib import Path

TESTS_DIR = Path(__file__).resolve().parent
TOOLS_DIR = TESTS_DIR.parent
AC_TRACE = TOOLS_DIR / "ac_trace.py"
JUNIT_RUNNER = TOOLS_DIR / "junit_runner.py"
FAKE_RUNNER = TESTS_DIR / "fixtures" / "fake_runner.py"
SAMPLE_SUITE = TESTS_DIR / "fixtures" / "sample_suite"
JUNIT_SAMPLES = TESTS_DIR / "fixtures" / "junit"

RECORD_FORMAT_DEFAULT = "table"

GIT_ENV = {
    "GIT_AUTHOR_NAME": "ac-test",
    "GIT_AUTHOR_EMAIL": "ac-test@example.invalid",
    "GIT_COMMITTER_NAME": "ac-test",
    "GIT_COMMITTER_EMAIL": "ac-test@example.invalid",
    "GIT_CONFIG_GLOBAL": os.devnull,
    "GIT_CONFIG_NOSYSTEM": "1",
    "PYTHONDONTWRITEBYTECODE": "1",
}

# approve() 的覆寫鍵 -> 核准紀錄中的欄位名稱
APPROVAL_FIELDS = {
    "version": "版本",
    "spec_path": "規格路徑",
    "spec_commit": "規格 commit",
    "spec_hash": "規格雜湊",
    "approved_on": "核准日期",
    "user_quote": "使用者原話",
    "scope": "核准範圍",
}


def _git_toplevel():
    out = subprocess.run(
        ["git", "rev-parse", "--show-toplevel"], cwd=TESTS_DIR,
        capture_output=True, text=True, encoding="utf-8", check=True)
    return Path(out.stdout.strip())


def scratch_dir(tc):
    """在 <git toplevel>/.scratch/ac-tests/ 下建立隨機目錄，測試結束時刪除。"""
    base = _git_toplevel() / ".scratch" / "ac-tests"
    base.mkdir(parents=True, exist_ok=True)
    d = base / uuid.uuid4().hex[:10]
    d.mkdir()
    tc.addCleanup(_remove_if_empty, base)
    tc.addCleanup(shutil.rmtree, str(d), True)
    return d


def _remove_if_empty(path):
    try:
        path.rmdir()
    except OSError:
        pass


def run_cli(tc, script, args, cwd, env=None):
    """呼叫被測腳本；結束後若腳本不存在，以明確訊息讓測試失敗（紅燈）。"""
    merged = dict(os.environ)
    merged.update(GIT_ENV)
    if env:
        merged.update(env)
    proc = subprocess.run(
        [sys.executable, str(script), *[str(a) for a in args]],
        cwd=str(cwd), env=merged, capture_output=True, text=True, encoding="utf-8")
    if not Path(script).exists():
        tc.fail(f"被測腳本不存在：{script}")
    return proc


def git(cwd, *args, check=True):
    merged = dict(os.environ)
    merged.update(GIT_ENV)
    return subprocess.run(
        ["git", *args], cwd=str(cwd), env=merged, capture_output=True,
        text=True, encoding="utf-8", check=check)


def hash_object(path):
    return git(Path(path).parent, "hash-object", str(path)).stdout.strip()


def quote_path(p):
    if os.name == "nt":
        return '"%s"' % p
    return shlex.quote(str(p))


def result_of(proc):
    """報告（stdout）中第一個以 `結論：` 開頭的行；沒有時回傳空字串。"""
    for line in proc.stdout.splitlines():
        if line.startswith("結論："):
            return line.strip()
    return ""


def lines_with(text, *needles):
    """含有全部 needles 的行。"""
    return [ln for ln in text.splitlines() if all(n in ln for n in needles)]


def scenario_tests(manifest, result="pass", message=""):
    """依 manifest 產生 fake_runner 的 tests 清單（全部同一種結果）。"""
    tests = []
    for _case, test_id, _src in manifest:
        classname, name = test_id.split("::", 1)
        tests.append({"classname": classname, "name": name, "result": result, "message": message})
    return tests


def output_of(proc):
    return proc.stdout + proc.stderr


class FixtureProject:
    def __init__(self, tc, cases, manifest, exceptions=(), dir_name="proj",
                 record_format=None, scenarios=None, sections=(),
                 common="- fixture 共同約定", spec_rel="spec.md"):
        self.tc = tc
        self.cases = cases
        self.manifest = manifest
        self.record_format = record_format or RECORD_FORMAT_DEFAULT
        self.scenarios = dict(scenarios) if scenarios else {}
        self.sections = list(sections)
        self.common = common
        self.spec_rel = spec_rel
        self.tmp = scratch_dir(tc)
        self.root = self.tmp / dir_name
        self.spec_path = self.root / spec_rel
        self.root.mkdir()
        self._scenario_n = 0
        prefix = cases[0]["id"].split("_")[0]
        git(self.root, "init", "-q")
        git(self.root, "symbolic-ref", "HEAD", "refs/heads/main")
        git(self.root, "config", "user.name", "ac-test")
        git(self.root, "config", "user.email", "ac-test@example.invalid")
        git(self.root, "config", "commit.gpgsign", "false")
        git(self.root, "config", "core.autocrlf", "false")
        self.write(self.spec_rel, self._spec_text(prefix))
        self.write("manifest.md", self._manifest_text())
        self._write_test_sources()
        self.init_sha = self.commit("test: fixture 初始內容")
        self.approval_path = self.approve("v1", list(exceptions))

    # ---- 產生內容 ----
    def _spec_text(self, prefix):
        lines = [
            "# 驗收規格：fixture",
            "",
            "- ID 前綴：%s" % prefix,
        ]
        if self.common:
            lines += ["", "## 共同約定", "", self.common]
        for sec_name, sec_body in self.sections:
            lines += ["", "## %s" % sec_name]
            if sec_body:
                lines += ["", sec_body]
        by_scenario = {}
        for c in self.cases:
            sid = "_".join(c["id"].split("_")[:2])
            by_scenario.setdefault(sid, []).append(c)
        for sid, sc_cases in by_scenario.items():
            info = self.scenarios.get(sid, {})
            title = info.get("title", "情境 %s" % sid)
            heading = "%s %s" % (sid, title) if title else sid
            gherkin = info.get("gherkin")
            if gherkin is None:
                gherkin = [
                    "Scenario: %s" % (title or sid),
                    "  Given 前置條件",
                    "  When 執行動作",
                    "  Then 預期結果",
                ]
            lines += ["", "## %s" % heading, "", "```gherkin", *gherkin, "```", ""]
            lines += [
                "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |",
                "|---|---|---|---|---|---|---|",
            ]
            for c in sc_cases:
                lines.append("| %s | %s | %s | %s | %s | %s | %s |" % (
                    c["id"], c.get("desc", "案例"), c.get("expected", "預期結果"),
                    c.get("kind", "正常"), c.get("status", "新增"),
                    c.get("automation", "integration"), c.get("data_plan", "fake")))
            extra = info.get("extra", "")
            if extra:
                lines += ["", extra]
        lines.append("")
        return "\n".join(lines)

    def _manifest_text(self):
        rows = ["| %s | %s | %s |" % row for row in self.manifest]
        return "\n".join([
            "# 測試清單", "",
            "| 案例 ID | 測試識別 | 原始檔 |", "|---|---|---|", *rows, ""])

    def _write_test_sources(self):
        files = {}
        for case_id, test_id, src in self.manifest:
            classname, name = test_id.split("::", 1)
            files.setdefault(src, {}).setdefault(classname, []).append((case_id, name))
        for src, classes in files.items():
            lines = ["import unittest", ""]
            for classname, tests in classes.items():
                lines += ["", "class %s(unittest.TestCase):" % classname.split(".")[-1]]
                for case_id, name in tests:
                    lines += [
                        "    def %s(self):" % name,
                        "        # AC-ASSERT: %s 範例斷言" % case_id,
                        "        self.assertTrue(True)", ""]
            self.write(src, "\n".join(lines) + "\n")

    # ---- 基本操作 ----
    def write(self, rel, text):
        p = self.root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(text.encode("utf-8"))
        return p

    def rewrite_spec(self, old, new):
        """以位元組 UTF-8 讀寫規格（不轉換換行），old 恰好出現 1 次否則 fail。"""
        text = self.spec_path.read_bytes().decode("utf-8")
        count = text.count(old)
        if count != 1:
            self.tc.fail("rewrite_spec 預期出現 1 次，實際 %d 次：%r" % (count, old))
        self.write(self.spec_rel, text.replace(old, new, 1))

    def write_spec_bytes(self, data):
        """直接寫入規格檔位元組（不 commit）。"""
        self.spec_path.parent.mkdir(parents=True, exist_ok=True)
        self.spec_path.write_bytes(data)

    def remove_loose_object(self, sha):
        """刪除 .git/objects/<前 2 碼>/<其餘>；不存在時讓測試失敗。"""
        common = Path(git(self.root, "rev-parse", "--git-common-dir").stdout.strip())
        git_dir = common if common.is_absolute() else (self.root / common)
        obj = git_dir / "objects" / sha[:2] / sha[2:]
        if not obj.is_file():
            self.tc.fail("找不到 loose object：%s" % obj)
        os.chmod(obj, 0o600)
        obj.unlink()

    def head(self):
        return git(self.root, "rev-parse", "HEAD").stdout.strip()

    def commit(self, msg, paths=None, phase="demo-p1"):
        git(self.root, "add", *(paths or ["-A"]))
        full = msg if phase is None else "%s\n\nPhase: %s" % (msg, phase)
        git(self.root, "commit", "-q", "-m", full)
        return self.head()

    def squash_into_integration(self, stage_head, reviewed_sha, phase="demo-p1", trailer_gap=False,
                                with_trailers=True, reviewed_gap=False):
        """從 fixture 的初始 commit 建立 integration 分支，squash 合併 stage_head 並以帶 trailer 的訊息 commit。
        with_trailers=False 時訊息完全沒有 trailer。
        reviewed_gap=True 時 Reviewed-SHA 單獨成段，被空行隔在最後一段 trailer（Refs、Phase）之前，git 讀不到它。"""
        git(self.root, "checkout", "-q", "-b", "integration", self.init_sha)
        git(self.root, "merge", "--squash", stage_head)
        trailers = ["Refs: demo-plan"]
        if phase is not None:
            trailers.append("Phase: %s" % phase)
        if trailer_gap:
            trailers.append("")
        trailers.append("Reviewed-SHA: %s" % reviewed_sha)
        msg = "feat: 階段 squash\n\n整合階段內容\n"
        if with_trailers and reviewed_gap:
            last = [t for t in trailers if t and not t.startswith("Reviewed-SHA:")]
            msg += "\nReviewed-SHA: %s\n\n%s\n" % (reviewed_sha, "\n".join(last))
        elif with_trailers:
            msg += "\n" + "\n".join(trailers) + "\n"
        msg_file = self.tmp / "squash-msg.txt"
        msg_file.write_text(msg, encoding="utf-8")
        git(self.root, "commit", "-q", "-F", str(msg_file))
        return self.head()

    def approve(self, record_version, exceptions, record_format=None, prev="auto",
                file_name=None, **overrides):
        """寫核准紀錄（在 repo 外）並回傳路徑。overrides 值為 None 表示省略欄位、"" 表示空白。"""
        fmt = record_format or self.record_format
        spec = self.spec_path
        values = {
            "version": record_version,
            "spec_path": self.spec_rel,
            "spec_commit": self.head(),
            "spec_hash": hash_object(spec),
            "approved_on": "2026-12-05",
            "user_quote": "「核准」",
            "scope": "全部案例",
        }
        prev_path = None
        if fmt == "table":
            m = re.match(r"^v(\d+)$", str(record_version))
            ver_num = int(m.group(1)) if m else 0
            if prev == "auto":
                prev_path = (self.tmp / ("approval-v%d.md" % (ver_num - 1))) if ver_num > 1 else None
            elif prev is not None:
                prev_path = Path(prev)
            if ver_num > 1:
                values["prev_version"] = "v%d" % (ver_num - 1)
                values["prev_hash"] = hash_object(prev_path) if (prev_path is not None and prev_path.exists()) else None
            else:
                values["prev_version"] = None
                values["prev_hash"] = None
            values.update(overrides)
            if "user_quote" not in overrides:
                ver = values["version"] if values["version"] is not None else record_version
                sc = values["spec_commit"] if values["spec_commit"] is not None else ""
                values["user_quote"] = "「核准 %s，規格 commit %s」" % (ver, sc[:7])
        else:
            values.update(overrides)
        lines = ["# 核准紀錄：fixture", ""]
        for key, label in APPROVAL_FIELDS.items():
            if values[key] is not None:
                lines.append("- %s：%s" % (label, values[key]))
            if key == "version" and fmt == "table":
                for pkey, plabel in (("prev_version", "前一版"), ("prev_hash", "前一版雜湊")):
                    if values.get(pkey) is not None:
                        lines.append("- %s：%s" % (plabel, values[pkey]))
        lines += ["", "## 接受的例外", "", "| 案例 ID | 例外種類 | 剩餘風險 |", "|---|---|---|"]
        for case_id, kind, risk in exceptions:
            lines.append("| %s | %s | %s |" % (case_id, kind, risk))
        text = "\n".join(lines) + "\n"
        if fmt == "table":
            proc = self.diff(prev_path)
            if proc.returncode != 0:
                self.tc.fail("差異輸出不可用（結束碼 %d）：%s" % (proc.returncode, output_of(proc)))
            if proc.stdout:
                if not proc.stdout.startswith("\n"):
                    text += "\n"
                text += proc.stdout
        out_name = file_name or ("approval-%s.md" % record_version)
        path = self.tmp / out_name
        path.write_bytes(text.encode("utf-8"))
        return path

    def install_tool(self, rel="tools/ac_trace.py"):
        """把被測腳本複製進 fixture repo 並 commit（模擬腳本位於受測工作目錄之內）。
        必須在第一次 run_cli 之後才能呼叫，否則違反「腳本缺少時的紅燈」規則。"""
        dest = self.root / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(AC_TRACE, dest)
        self.commit("chore: 腳本放進 repo")
        return dest

    # ---- 呼叫被測腳本 ----
    def cmd(self, **scenario):
        self._scenario_n += 1
        path = self.tmp / ("scenario-%d.json" % self._scenario_n)
        path.write_text(json.dumps(scenario, ensure_ascii=False), encoding="utf-8")
        return "%s %s --scenario %s --out {junit_dir}" % (
            quote_path(sys.executable), quote_path(FAKE_RUNNER), quote_path(path))

    def ac(self, *args, env=None, script=AC_TRACE):
        args = [str(a) for a in args]
        defaults = [
            ("--spec", self.spec_rel), ("--approval", str(self.approval_path)),
            ("--manifest", "manifest.md"), ("--tests", "tests")]
        full = list(args)
        for flag, value in defaults:
            if flag not in args:
                full += [flag, value]
        return run_cli(self.tc, script, full, self.root, env)

    def diff(self, prev=None, *extra, env=None, script=AC_TRACE):
        """經 run_cli 執行 --diff --spec <spec_rel> [--prev <prev>]。"""
        args = ["--diff", "--spec", self.spec_rel]
        if prev is not None:
            args += ["--prev", str(prev)]
        args += [str(a) for a in extra]
        return run_cli(self.tc, script, args, self.root, env)

    def verify_chain(self, *records, env=None, script=AC_TRACE):
        """經 run_cli 執行 --verify-chain <records...>。"""
        args = ["--verify-chain", *[str(r) for r in records]]
        return run_cli(self.tc, script, args, self.root, env)


# ---- Task 2 擴充：紅燈證據流程與報告解析（只新增，不改既有介面） ----
REPORT_FOOTER = ("本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；"
                 "測試是否真的驗證了預期行為，需由審查核對交付證據。")


def section(text, title):
    """報告中標題行為 `## <title>`（可帶後綴）的段落內容，到下一個 `## ` 標題或報告結尾說明為止；找不到時回傳空字串。"""
    lines = text.splitlines()
    out, inside = [], False
    for ln in lines:
        if ln.startswith("## "):
            if inside:
                break
            inside = ln[3:].startswith(title)
            continue
        if inside:
            if ln.startswith(REPORT_FOOTER[:10]):
                break
            out.append(ln)
    return "\n".join(out)


def evidence_block(text):
    """取出報告中資訊字串為 `json ac-trace-evidence` 的 fenced code block 並解析；數量不是一個就讓斷言失敗。"""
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
        raise AssertionError("證據區塊數量應為 1，實際為 %d" % len(blocks))
    return json.loads(blocks[0])


def rewrite_evidence(src, dst, mutate):
    """複製紅燈報告到 dst，並以 mutate(證據區塊 dict) 修改其中唯一的證據區塊。回傳 dst。"""
    lines, out, cur = Path(src).read_text(encoding="utf-8").splitlines(), [], None
    for ln in lines:
        if cur is None:
            out.append(ln)
            if ln.strip() == "```json ac-trace-evidence":
                cur = []
        elif ln.strip() == "```":
            block = json.loads("\n".join(cur))
            mutate(block)
            out += json.dumps(block, ensure_ascii=False, indent=2).splitlines() + [ln]
            cur = None
        else:
            cur.append(ln)
    Path(dst).write_text("\n".join(out) + "\n", encoding="utf-8")
    return dst


def mark_red_commit(fx):
    """在 fixture 初始 commit 之後加一個紅燈基準 commit（整合分支從初始 commit 起算，不會含有它）。"""
    fx.write("stage-notes.txt", "紅燈基準 %s\n" % fx.head()[:12])
    return fx.commit("test: 紅燈基準")


def implement(fx):
    """加一個模擬實作的 commit（不碰測試檔）。"""
    fx.write("impl/feature.txt", "實作 %s\n" % fx.head()[:12])
    return fx.commit("feat: 實作")


def red_evidence(fx, case_ids=None):
    """對選定案例以 --red 產生紅燈報告（報告寫在 repo 外），回傳報告路徑。"""
    ids = case_ids or [
        c["id"] for c in fx.cases
        if c.get("status", "新增") == "新增" and c.get("automation", "integration") != "人工"]
    tests = scenario_tests([r for r in fx.manifest if r[0] in ids], "failure", "尚未實作")
    n = len(list(fx.tmp.glob("red-*.md"))) + 1
    path = fx.tmp / ("red-%d.md" % n)
    proc = fx.ac("--red", *ids, "--cmd", fx.cmd(tests=tests), "--report", str(path))
    fx.tc.assertEqual(proc.returncode, 0, output_of(proc))
    return path


def stage_with_red(fx, case_ids=None):
    """標準階段流程：紅燈基準 commit → 紅燈報告 → 實作 commit。回傳 (紅燈報告路徑, 紅燈 SHA, 實作 SHA)。"""
    red_sha = mark_red_commit(fx)
    report = red_evidence(fx, case_ids)
    impl_sha = implement(fx)
    return report, red_sha, impl_sha


def run_full(fx, red=None, regression=False, extra=(), **scenario):
    """以 --run 執行；scenario 預設為 manifest 全部通過。red 為紅燈報告路徑（或路徑清單）。"""
    scenario.setdefault("tests", scenario_tests(fx.manifest))
    args = ["--run"]
    if regression:
        args.append("--regression")
    elif red is not None:
        reds = red if isinstance(red, (list, tuple)) else [red]
        args += ["--red-evidence", *[str(r) for r in reds]]
    args += ["--cmd", fx.cmd(**scenario), *extra]
    return fx.ac(*args)


def add_test(fx, case_id, classname, name, src="tests/test_fixture.py"):
    """事後新增一個已登記的測試（改測試清單與原始檔）。不 commit。"""
    manifest = (fx.root / "manifest.md").read_text(encoding="utf-8")
    fx.write("manifest.md", manifest + "| %s | %s::%s | %s |\n" % (case_id, classname, name, src))
    source = (fx.root / src).read_text(encoding="utf-8")
    fx.write(src, source + "\n\nclass %s(unittest.TestCase):\n    def %s(self):\n"
             "        # AC-ASSERT: %s 事後新增\n        self.assertTrue(True)\n" % (
                 classname.split(".")[-1], name, case_id))


# ---- p3 擴充：樹摘要、表格解析、核准紀錄改寫 ----
def tree_digest(root):
    """走訪 root 下 .git 以外所有檔案（含被忽略路徑），回傳 POSIX 相對路徑 -> 內容 SHA-256 hex dict。"""
    root = Path(root)
    digests = {}
    for dirpath, dirnames, filenames in os.walk(root):
        if ".git" in dirnames:
            dirnames.remove(".git")
        for name in filenames:
            p = Path(dirpath) / name
            rel = p.relative_to(root).as_posix()
            digests[rel] = hashlib.sha256(p.read_bytes()).hexdigest()
    return digests


def _parse_md_table(text):
    """解析 Markdown 區段內的第一個表格，以表頭為鍵回傳列 dict 清單。"""
    headers = None
    sep_seen = False
    rows = []
    for ln in text.splitlines():
        s = ln.strip()
        if not s.startswith("|"):
            if headers is not None and sep_seen:
                break
            continue
        if s.endswith("|"):
            s = s[:-1]
        cells = [c.strip() for c in s[1:].split("|")]
        if headers is None:
            headers = cells
            continue
        if not sep_seen and cells and all(re.match(r"^:?-+:?$", c) for c in cells):
            sep_seen = True
            continue
        rows.append({headers[i]: (cells[i] if i < len(cells) else "") for i in range(len(headers))})
    return rows


def parse_diff_rows(stdout):
    """解析 ## 本版差異 的 Markdown 表格（表頭為鍵）。"""
    return _parse_md_table(section(stdout, "本版差異"))


def parse_table_rows(stdout_or_text):
    """解析 ## 指紋表 的 Markdown 表格（表頭為鍵，以「項目」欄為外層鍵）。"""
    return {row["項目"]: row for row in _parse_md_table(section(stdout_or_text, "指紋表")) if "項目" in row}


def edit_record(path, old, new):
    """以位元組 UTF-8 讀寫核准紀錄（不轉換換行），old 恰好出現 1 次否則拋 AssertionError。"""
    p = Path(path)
    text = p.read_bytes().decode("utf-8")
    count = text.count(old)
    if count != 1:
        raise AssertionError("edit_record 預期出現 1 次，實際 %d 次：%r" % (count, old))
    p.write_bytes(text.replace(old, new, 1).encode("utf-8"))
