import os
import subprocess
import sys
import unittest

from helpers import (AC_TRACE, GIT_ENV, FixtureProject, edit_record, git,
                     hash_object, lines_with, output_of, parse_table_rows,
                     quote_path, result_of, section, tree_digest)

SRC = "tests/test_fixture.py"
CASES = [
    {"id": "INV_S01_1", "desc": "案例一之一", "expected": "預期一之一"},
    {"id": "INV_S01_2", "desc": "案例一之二", "expected": "預期一之二"},
    {"id": "INV_S02_1", "desc": "案例二之一", "expected": "預期二之一"},
]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", SRC),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", SRC),
    ("INV_S02_1", "test_fixture.InvTests::test_INV_S02_1_ok", SRC),
]


def make(tc, cases=None, manifest=None, **kwargs):
    c = cases if cases is not None else CASES
    m = manifest if manifest is not None else [
        (item["id"], "test_fixture.InvTests::test_%s_ok" % item["id"], SRC)
        for item in c
    ]
    return FixtureProject(tc, c, m, record_format="table", **kwargs)


def _advance_v2_v3(fx):
    v1 = fx.approval_path
    fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v2 |")
    fx.commit("docs: v2 規格")
    v2 = fx.approve("v2", [])
    fx.rewrite_spec("| 案例一之二 |", "| 案例一之二 v3 |")
    fx.commit("docs: v3 規格")
    v3 = fx.approve("v3", [])
    return v1, v2, v3


def _reverse_table_rows_in_section(text, sec_title):
    """將紀錄檔指定章節內 Markdown 表格的資料列順序反轉。"""
    lines = text.splitlines(keepends=True)
    in_sec = False
    tbl_start = None
    tbl_end = None
    sep_idx = None
    for i, ln in enumerate(lines):
        s = ln.strip()
        if s.startswith("## "):
            if in_sec:
                break
            in_sec = s[3:].startswith(sec_title)
            continue
        if in_sec and s.startswith("|"):
            if tbl_start is None:
                tbl_start = i
            elif sep_idx is None and "---" in s:
                sep_idx = i
            tbl_end = i + 1
        elif in_sec and tbl_start is not None:
            break
    data_start = sep_idx + 1
    data_rows = lines[data_start:tbl_end]
    return "".join(lines[:data_start] + list(reversed(data_rows)) + lines[tbl_end:])


def _shell_env():
    merged = dict(os.environ)
    merged.update(GIT_ENV)
    return merged


class VerifyChainTests(unittest.TestCase):
    # ---- ACT_S22_1 ----
    def test_ACT_S22_1_valid_chain(self):
        fx = make(self)
        v1, v2, v3 = _advance_v2_v3(fx)
        proc = fx.verify_chain(v1, v2, v3)
        # AC-ASSERT: ACT_S22_1 v1 至 v3 皆由差異輸出產生時成功，標題為 # 逐版核對且結論為通過
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")
        self.assertIn("# 逐版核對", proc.stdout.splitlines())

    def test_ACT_S22_1_read_only(self):
        fx = make(self)
        v1, v2, v3 = _advance_v2_v3(fx)
        fx.write(".scratch/existing.txt", "keep me\n")
        before = tree_digest(fx.root)
        self.assertIn(".scratch/existing.txt", before)
        proc = fx.verify_chain(v1, v2, v3)
        after = tree_digest(fx.root)
        # AC-ASSERT: ACT_S22_1 逐版核對執行前後工作目錄每個檔案的路徑與內容雜湊皆相同
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(after, before)

    # ---- ACT_S22_2 ----
    def test_ACT_S22_2_retired_row_deleted(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_2 | 案例一之二 | 預期一之二 | 正常 | 新增 | integration | fake |\n", "")
        fx.commit("docs: v2 移除 INV_S01_2")
        v2 = fx.approve("v2", [])
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v3 |")
        fx.commit("docs: v3 修改 INV_S01_1")
        v3 = fx.approve("v3", [])
        v3_text = v3.read_text(encoding="utf-8")
        retired_line = next(ln for ln in v3_text.splitlines() if ln.startswith("| INV_S01_2 |"))
        edit_record(v3, retired_line + "\n", "")
        proc = fx.verify_chain(fx.approval_path, v2, v3)
        # AC-ASSERT: ACT_S22_2 新紀錄刪掉前一版作廢列時逐版核對失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S22_2_unchanged_approved_in_tampered(self):
        fx = make(self)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v2 |")
        fx.commit("docs: v2 只修改 INV_S01_1")
        v2 = fx.approve("v2", [])
        v2_text = v2.read_text(encoding="utf-8")
        target = next(ln for ln in v2_text.splitlines() if ln.startswith("| INV_S01_2 |"))
        edit_record(v2, target, target.replace("| v1 |", "| v2 |", 1))
        proc = fx.verify_chain(fx.approval_path, v2)
        # AC-ASSERT: ACT_S22_2 把未變項目的「核准於」改成別的版本時逐版核對失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    # ---- ACT_S22_3 ----
    def test_ACT_S22_3_source_column_only(self):
        fx = make(self)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v2 |")
        fx.commit("docs: v2 修改 INV_S01_1")
        v2 = fx.approve("v2", [])
        v2_text = v2.read_text(encoding="utf-8")
        diff_line = next(ln for ln in v2_text.splitlines() if ln.startswith("| 修改 | INV_S01_1 |"))
        edit_record(v2, diff_line, "| 修改 | INV_S01_1 | 案例一之一 v2 | 使用者核准修訂 |")
        proc = fx.verify_chain(fx.approval_path, v2)
        # AC-ASSERT: ACT_S22_3 最新一版只有「來源」欄與重新輸出不同時仍成功
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")

    def test_ACT_S22_3_rows_reordered(self):
        fx = make(self)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v2 |")
        fx.rewrite_spec("| 案例一之二 |", "| 案例一之二 v2 |")
        fx.commit("docs: v2 修改兩筆案例")
        v2 = fx.approve("v2", [])
        text = v2.read_text(encoding="utf-8")
        reordered = _reverse_table_rows_in_section(text, "本版差異")
        reordered = _reverse_table_rows_in_section(reordered, "指紋表")
        v2.write_bytes(reordered.encode("utf-8"))
        proc = fx.verify_chain(fx.approval_path, v2)
        # AC-ASSERT: ACT_S22_3 指紋表與本版差異的列順序調換時仍成功
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")

    # ---- ACT_S22_4 ----
    def test_ACT_S22_4_older_source_edited(self):
        fx = make(self)
        v1, v2, v3 = _advance_v2_v3(fx)
        v2_text = v2.read_text(encoding="utf-8")
        diff_line = next(ln for ln in v2_text.splitlines() if ln.startswith("| 修改 | INV_S01_1 |"))
        edit_record(v2, diff_line, "| 修改 | INV_S01_1 | 案例一之一 v2 | 事後竄改來源 |")
        proc = fx.verify_chain(v1, v2, v3)
        # AC-ASSERT: ACT_S22_4 修改較早版本來源欄時失敗並標前一版雜湊不符
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertTrue(
            lines_with(proc.stdout, "v3", "前一版雜湊不符")
            or lines_with(proc.stdout, "v2", "前一版雜湊不符"),
            proc.stdout,
        )

    def test_ACT_S22_4_older_rewritten_then_regenerated(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_2 | 案例一之二 | 預期一之二 | 正常 | 新增 | integration | fake |\n", "")
        fx.commit("docs: v2 移除 INV_S01_2")
        v2 = fx.approve("v2", [])
        v2_text = v2.read_text(encoding="utf-8")
        retired_line = next(ln for ln in v2_text.splitlines() if ln.startswith("| INV_S01_2 |"))
        edit_record(v2, retired_line + "\n", "")
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v3 |")
        fx.commit("docs: v3 修改 INV_S01_1")
        v3 = fx.approve("v3", [], prev=v2)
        proc = fx.verify_chain(fx.approval_path, v2, v3)
        # AC-ASSERT: ACT_S22_4 刪掉較早版本作廢列後再用它產生下一版時失敗並指出對不上的版本
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("v2", proc.stdout)

    # ---- ACT_S22_5 ----
    def test_ACT_S22_5_tampered_retired_row_after_verify(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_2 | 案例一之二 | 預期一之二 | 正常 | 新增 | integration | fake |\n", "")
        manifest_text = (fx.root / "manifest.md").read_text(encoding="utf-8")
        fx.write("manifest.md", manifest_text.replace(
            "| INV_S01_2 | test_fixture.InvTests::test_INV_S01_2_ok | tests/test_fixture.py |\n", ""))
        fx.commit("docs: v2 移除 INV_S01_2")
        v2 = fx.approve("v2", [])
        ok = fx.verify_chain(fx.approval_path, v2)
        self.assertEqual(ok.returncode, 0, output_of(ok))
        v2_text = v2.read_text(encoding="utf-8")
        retired_line = next(ln for ln in v2_text.splitlines() if ln.startswith("| INV_S01_2 |"))
        edit_record(v2, retired_line + "\n", "")
        cov = fx.ac("--coverage-only", "--approval", v2)
        # AC-ASSERT: ACT_S22_5 改寫最新版作廢列後，--coverage-only 仍成功，再次逐版核對失敗
        self.assertEqual(cov.returncode, 0, output_of(cov))
        self.assertEqual(result_of(cov), "結論：通過")
        again = fx.verify_chain(fx.approval_path, v2)
        self.assertEqual(again.returncode, 1, output_of(again))
        self.assertEqual(result_of(again), "結論：不通過")

    # ---- ACT_S22_6 ----
    def test_ACT_S22_6_prev_points_to_non_adjacent(self):
        fx = make(self)
        v1, v2, v3 = _advance_v2_v3(fx)
        edit_record(v3, "- 前一版：v2", "- 前一版：v1")
        edit_record(v3, "- 前一版雜湊：%s" % hash_object(v2), "- 前一版雜湊：%s" % hash_object(v1))
        proc = fx.verify_chain(v1, v2, v3)
        # AC-ASSERT: ACT_S22_6 「前一版」指向不相鄰版本時逐版核對失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S22_6_version_not_incremented_by_one(self):
        fx = make(self)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一跳版 |")
        fx.commit("docs: 跳版修改規格")
        v3 = fx.approve(
            "v3", [], prev=fx.approval_path,
            prev_version="v1", prev_hash=hash_object(fx.approval_path),
        )
        proc = fx.verify_chain(fx.approval_path, v3)
        # AC-ASSERT: ACT_S22_6 版本號沒有逐版加一時逐版核對失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S22_6_missing_intermediate_version(self):
        fx = make(self)
        v1, _v2, v3 = _advance_v2_v3(fx)
        proc = fx.verify_chain(v1, v3)
        # AC-ASSERT: ACT_S22_6 少給中間一版時逐版核對失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S22_6_first_record_not_v1(self):
        fx = make(self)
        _v1, v2, _v3 = _advance_v2_v3(fx)
        proc = fx.verify_chain(v2)
        # AC-ASSERT: ACT_S22_6 第一份紀錄不是 v1 時逐版核對失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    # ---- ACT_S22_7 ----
    def test_ACT_S22_7_legacy_v1_hash_not_in_spec_commit(self):
        fx = make(self)
        commit_a = fx.head()
        blob_a = hash_object(fx.spec_path)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一第二版 |")
        fx.commit("docs: 產生不同規格 blob")
        blob_b = hash_object(fx.spec_path)
        self.assertNotEqual(blob_a, blob_b)
        legacy_v1 = fx.approve(
            "v1", [], record_format="legacy", file_name="legacy-v1.md",
            spec_commit=commit_a, spec_hash=blob_a, user_quote="「同意初版規格」",
        )
        v2 = fx.approve("v2", [], prev=legacy_v1)
        edit_record(legacy_v1, "- 規格雜湊：%s" % blob_a, "- 規格雜湊：%s" % blob_b)
        edit_record(
            v2,
            next(ln for ln in v2.read_text(encoding="utf-8").splitlines() if ln.startswith("- 前一版雜湊：")),
            "- 前一版雜湊：%s" % hash_object(legacy_v1),
        )
        proc = fx.verify_chain(legacy_v1, v2)
        # AC-ASSERT: ACT_S22_7 舊格式 v1 規格雜湊指向可解析但非規格 commit 中該路徑的 blob 時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S22_7_table_v1_has_retired_row(self):
        fx = make(self)
        v1 = fx.approval_path
        v1_text = v1.read_text(encoding="utf-8")
        sample_row = next(ln for ln in v1_text.splitlines() if ln.startswith("| INV_S01_1 |"))
        extra_retired = "| INV_S01_9 | %s | 作廢 | v1 |" % ("0" * 64)
        edit_record(v1, sample_row, sample_row + "\n" + extra_retired)
        proc = fx.verify_chain(v1)
        # AC-ASSERT: ACT_S22_7 新格式 v1 多出作廢列時逐版核對失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S22_7_table_v1_approved_in_not_v1(self):
        fx = make(self)
        v1 = fx.approval_path
        v1_text = v1.read_text(encoding="utf-8")
        target = next(ln for ln in v1_text.splitlines() if ln.startswith("| INV_S01_1 |"))
        edit_record(v1, target, target.replace("| v1 |", "| v2 |", 1))
        proc = fx.verify_chain(v1)
        # AC-ASSERT: ACT_S22_7 新格式 v1 有「核准於」不是 v1 的列時逐版核對失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    # ---- ACT_S22_8 ----
    def test_ACT_S22_8_legacy_v1_without_version_in_quote(self):
        fx = make(self)
        legacy_v1 = fx.approve(
            "v1", [], record_format="legacy", file_name="legacy-v1.md",
            user_quote="「同意初版規格」",
        )
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v2 |")
        fx.commit("docs: 舊格式 v1 之後修改規格")
        v2 = fx.approve("v2", [], prev=legacy_v1)
        proc = fx.verify_chain(legacy_v1, v2)
        # AC-ASSERT: ACT_S22_8 舊格式 v1（原話無版本字串）當第一份時逐版核對成功
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertEqual(result_of(proc), "結論：通過")

    def test_ACT_S22_8_table_record_quote_missing_version(self):
        fx = make(self)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v2 |")
        fx.commit("docs: v2 規格")
        sc7 = fx.head()[:7]
        v2 = fx.approve("v2", [], user_quote="「核准新版，規格 commit %s」" % sc7)
        proc = fx.verify_chain(fx.approval_path, v2)
        # AC-ASSERT: ACT_S22_8 新格式紀錄原話缺版本號時逐版核對失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("缺少版本號", proc.stdout)

    # ---- ACT_S22_9 ----
    def test_ACT_S22_9_record_file_missing(self):
        fx = make(self)
        v1, v2, v3 = _advance_v2_v3(fx)
        v2.unlink()
        proc = fx.verify_chain(v1, v2, v3)
        # AC-ASSERT: ACT_S22_9 某一版紀錄檔不存在時結束碼 1、結論不通過且訊息含該版本號
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("v2", proc.stdout)
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S22_9_spec_commit_missing(self):
        fx = make(self)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v2 |")
        fx.commit("docs: v2 規格")
        v2 = fx.approve("v2", [], spec_commit="0" * 40)
        proc = fx.verify_chain(fx.approval_path, v2)
        # AC-ASSERT: ACT_S22_9 某一版規格 commit 取不到時結束碼 1、結論不通過且訊息含該版本號
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("v2", proc.stdout)
        self.assertNotIn("Traceback", proc.stderr)

    def test_ACT_S22_9_spec_path_missing_in_commit(self):
        fx = make(self)
        git(fx.root, "checkout", "--orphan", "no-spec-branch")
        git(fx.root, "rm", "-rf", "--quiet", ".")
        fx.write("other.txt", "此 commit 不含規格檔\n")
        no_spec_sha = fx.commit("docs: 不含規格路徑的 commit")
        git(fx.root, "checkout", "-q", "main")
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v2 |")
        fx.commit("docs: v2 規格")
        v2 = fx.approve("v2", [], spec_commit=no_spec_sha)
        proc = fx.verify_chain(fx.approval_path, v2)
        # AC-ASSERT: ACT_S22_9 規格 commit 中沒有規格路徑檔時結束碼 1、結論不通過且訊息含該版本號
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("v2", proc.stdout)
        self.assertNotIn("Traceback", proc.stderr)

    # ---- ACT_S22_10 ----
    def test_ACT_S22_10_prev_field_without_fingerprint_table(self):
        fx = make(self)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v2 |")
        fx.commit("docs: v2 規格")
        v2 = fx.approve("v2", [])
        v2_text = v2.read_text(encoding="utf-8")
        edit_record(v2, v2_text[v2_text.index("## 指紋表"):], "")
        updated = v2.read_text(encoding="utf-8")
        self.assertIn("- 前一版：", updated)
        self.assertNotIn("## 指紋表", updated)
        proc = fx.verify_chain(fx.approval_path, v2)
        # AC-ASSERT: ACT_S22_10 鏈中有前一版欄卻無指紋表時結束碼為 2 且 stderr 無 Traceback
        self.assertEqual(proc.returncode, 2, output_of(proc))
        self.assertNotIn("Traceback", proc.stderr)

    # ---- ACT_S22_11 ----
    def test_ACT_S22_11_retired_scenario_reused(self):
        fx = make(self, cases=[CASES[0], CASES[2]])
        raw = fx.spec_path.read_bytes().decode("utf-8")
        s1_start = raw.index("## INV_S01 ")
        s2_start = raw.index("## INV_S02 ")
        fx.write(fx.spec_rel, raw[:s1_start] + raw[s2_start:])
        fx.commit("docs: v2 移除整個 INV_S01 情境")
        v2 = fx.approve("v2", [])
        reused = (
            "\n## INV_S01 重用已作廢情境\n\n"
            "```gherkin\n"
            "Scenario: 重用情境\n"
            "  Given 前置條件\n"
            "  When 執行動作\n"
            "  Then 預期結果\n"
            "```\n\n"
            "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |\n"
            "|---|---|---|---|---|---|---|\n"
            "| INV_S01_2 | 重用情境新增案例 | 預期結果 | 正常 | 新增 | integration | fake |\n"
        )
        fx.write(fx.spec_rel, fx.spec_path.read_bytes().decode("utf-8") + reused)
        v3_commit = fx.commit("docs: v3 重新使用已作廢情境 ID INV_S01")
        diff_v3_raw = fx.diff()
        self.assertEqual(diff_v3_raw.returncode, 0, output_of(diff_v3_raw))
        v3_fps = parse_table_rows(diff_v3_raw.stdout)
        v2_fps = parse_table_rows(v2.read_text(encoding="utf-8"))
        v3 = fx.tmp / "approval-v3.md"
        v3_lines = [
            "# 核准紀錄：fixture",
            "",
            "- 版本：v3",
            "- 前一版：v2",
            "- 前一版雜湊：%s" % hash_object(v2),
            "- 規格路徑：%s" % fx.spec_rel,
            "- 規格 commit：%s" % v3_commit,
            "- 規格雜湊：%s" % hash_object(fx.spec_path),
            "- 核准日期：2026-12-05",
            "- 使用者原話：「核准 v3，規格 commit %s」" % v3_commit[:7],
            "- 核准範圍：全部案例",
            "",
            "## 接受的例外",
            "",
            "| 案例 ID | 例外種類 | 剩餘風險 |",
            "|---|---|---|",
            "",
            "## 本版差異",
            "",
            "- 摘要：新增 1、修改 0、移除 0、未變 1；區段變動：無",
            "",
            "| 異動 | 項目 | 說明 | 來源 |",
            "|---|---|---|---|",
            "| 新增 | INV_S01_2 | 重用情境新增案例 | |",
            "",
            "## 指紋表",
            "",
            "| 項目 | 指紋 | 狀態 | 核准於 |",
            "|---|---|---|---|",
            "| INV_S01_1 | %s | 作廢 | v2 |" % v2_fps["INV_S01_1"]["指紋"],
            "| INV_S01_2 | %s | 有效 | v3 |" % v3_fps["INV_S01_2"]["指紋"],
            "| INV_S02_1 | %s | 有效 | v1 |" % v2_fps["INV_S02_1"]["指紋"],
            "| 區段：開頭 | %s | 有效 | v1 |" % v2_fps["區段：開頭"]["指紋"],
            "| 區段：共同約定 | %s | 有效 | v1 |" % v2_fps["區段：共同約定"]["指紋"],
        ]
        v3.write_bytes(("\n".join(v3_lines) + "\n").encode("utf-8"))
        proc = fx.verify_chain(fx.approval_path, v2, v3)
        # AC-ASSERT: ACT_S22_11 某一版重新使用前一版已作廢的情境 ID 時逐版核對失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")

    # ---- ACT_S22_12 ----
    def test_ACT_S22_12_no_verify_commit_on_chain_failure(self):
        fx = make(self)
        fx.rewrite_spec("| 案例一之一 |", "| 案例一之一 v2 |")
        fx.commit("docs: v2 規格")
        v2 = fx.approve("v2", [])
        v2_text = v2.read_text(encoding="utf-8")
        target = next(ln for ln in v2_text.splitlines() if ln.startswith("| INV_S01_2 |"))
        edit_record(v2, target, target.replace("| v1 |", "| v2 |", 1))
        before_head = fx.head()
        ac_cmd = "%s %s --verify-chain %s %s" % (
            quote_path(sys.executable),
            quote_path(AC_TRACE),
            quote_path(fx.approval_path),
            quote_path(v2),
        )
        commit_cmd = 'git commit --allow-empty -q -m "chore(verify): 驗收"'
        proc = subprocess.run(
            ac_cmd + " && " + commit_cmd,
            shell=True, cwd=str(fx.root), env=_shell_env(),
            capture_output=True, text=True, encoding="utf-8",
        )
        if not AC_TRACE.exists():
            self.fail("被測腳本不存在：%s" % AC_TRACE)
        # AC-ASSERT: ACT_S22_12 逐版核對失敗時接在建立 chore(verify) commit 指令前不會建立該 commit
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(fx.head(), before_head)
        self.assertNotIn("chore(verify)", git(fx.root, "log", "-1", "--format=%s").stdout)


if __name__ == "__main__":
    unittest.main()
