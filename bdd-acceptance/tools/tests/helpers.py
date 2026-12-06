"""ac_trace 驗收測試共用輔助：fixture repo、CLI 呼叫、核准紀錄產生。只用標準函式庫。"""
import json
import os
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
    def __init__(self, tc, cases, manifest, exceptions=(), dir_name="proj"):
        self.tc = tc
        self.cases = cases
        self.manifest = manifest
        self.tmp = scratch_dir(tc)
        self.root = self.tmp / dir_name
        self.root.mkdir()
        self._scenario_n = 0
        prefix = cases[0]["id"].split("_")[0]
        git(self.root, "init", "-q")
        git(self.root, "symbolic-ref", "HEAD", "refs/heads/main")
        git(self.root, "config", "user.name", "ac-test")
        git(self.root, "config", "user.email", "ac-test@example.invalid")
        git(self.root, "config", "commit.gpgsign", "false")
        git(self.root, "config", "core.autocrlf", "false")
        self.write("spec.md", self._spec_text(prefix))
        self.write("manifest.md", self._manifest_text())
        self._write_test_sources()
        self.init_sha = self.commit("test: fixture 初始內容")
        self.approval_path = self.approve("v1", list(exceptions))

    # ---- 產生內容 ----
    def _spec_text(self, prefix):
        rows = []
        for c in self.cases:
            rows.append("| %s | %s | %s | %s | %s | %s | %s |" % (
                c["id"], c.get("desc", "案例"), c.get("expected", "預期結果"),
                c.get("kind", "正常"), c.get("status", "新增"),
                c.get("automation", "integration"), c.get("data_plan", "fake")))
        return "\n".join([
            "# 驗收規格：fixture", "",
            "- ID 前綴：%s" % prefix, "",
            "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |",
            "|---|---|---|---|---|---|---|",
            *rows, ""])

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

    def approve(self, record_version, exceptions, **overrides):
        """寫 approval-<record_version>.md（在 repo 外）並回傳路徑。overrides 值為 None 表示省略欄位、"" 表示空白。"""
        spec = self.root / "spec.md"
        values = {
            "version": record_version,
            "spec_path": "spec.md",
            "spec_commit": self.head(),
            "spec_hash": hash_object(spec),
            "approved_on": "2026-12-05",
            "user_quote": "「核准」",
            "scope": "全部案例",
        }
        values.update(overrides)
        lines = ["# 核准紀錄：fixture", ""]
        for key, label in APPROVAL_FIELDS.items():
            if values[key] is not None:
                lines.append("- %s：%s" % (label, values[key]))
        lines += ["", "## 接受的例外", "", "| 案例 ID | 例外種類 | 剩餘風險 |", "|---|---|---|"]
        for case_id, kind, risk in exceptions:
            lines.append("| %s | %s | %s |" % (case_id, kind, risk))
        path = self.tmp / ("approval-%s.md" % record_version)
        path.write_bytes(("\n".join(lines) + "\n").encode("utf-8"))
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
            ("--spec", "spec.md"), ("--approval", str(self.approval_path)),
            ("--manifest", "manifest.md"), ("--tests", "tests")]
        full = list(args)
        for flag, value in defaults:
            if flag not in args:
                full += [flag, value]
        return run_cli(self.tc, script, full, self.root, env)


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
    fx.write("stage-notes.txt", "紅燈基準\n")
    return fx.commit("test: 紅燈基準")


def implement(fx):
    """加一個模擬實作的 commit（不碰測試檔）。"""
    fx.write("impl/feature.txt", "實作\n")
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
