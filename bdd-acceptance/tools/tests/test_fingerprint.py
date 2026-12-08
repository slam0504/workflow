import hashlib
import json
import re
import unittest

from helpers import (FixtureProject, output_of, parse_diff_rows,
                     parse_table_rows, section)

CASES = [
    {
        "id": "INV_S01_1", "desc": "案例一之一", "expected": "預期一之一",
        "kind": "正常", "status": "新增", "automation": "integration", "data_plan": "fake",
    },
    {
        "id": "INV_S01_2", "desc": "案例一之二", "expected": "預期一之二",
        "kind": "邊界", "status": "新增", "automation": "integration", "data_plan": "fake",
    },
    {
        "id": "INV_S02_1", "desc": "案例二之一", "expected": "預期二之一",
        "kind": "正常", "status": "新增", "automation": "integration", "data_plan": "fake",
    },
]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", "tests/test_fixture.py"),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", "tests/test_fixture.py"),
    ("INV_S02_1", "test_fixture.InvTests::test_INV_S02_1_ok", "tests/test_fixture.py"),
]

OTHER_SEPARATORS = [
    ("CR", "\r"),
    ("U+2028", "\u2028"),
    ("U+2029", "\u2029"),
    ("U+0085", "\u0085"),
    ("U+000B", "\x0b"),
    ("U+000C", "\x0c"),
    ("U+001C", "\x1c"),
    ("U+001D", "\x1d"),
    ("U+001E", "\x1e"),
]


def make(tc, cases=None, manifest=None, **kwargs):
    return FixtureProject(
        tc,
        cases if cases is not None else CASES,
        manifest if manifest is not None else MANIFEST,
        record_format="table",
        **kwargs,
    )


def _v1_table(fx):
    return parse_table_rows(fx.approval_path.read_text(encoding="utf-8"))


def _diff_by_item(rows):
    return {r["項目"]: r for r in rows}


def _find_section_diff(rows, sec_name):
    for r in rows:
        if r["項目"] in (sec_name, "區段：%s" % sec_name):
            return r
    return None


_CASE_ID_RE = re.compile(r"^[A-Z0-9]{2,6}_S\d{2}_\d+$")


def _spec_cells(line):
    """依 plan.md 指紋定義解析表格列（保留行尾 | 產生的空欄位）；不是表格列時回傳 None。"""
    first_pipe = line.find("|")
    if first_pipe == -1 or line[:first_pipe].strip(" \t") != "":
        return None
    return [c.strip(" \t") for c in line.split("|")[1:]]


def _parse_normalized_sections(spec_bytes):
    """依 plan.md 指紋定義解碼、切行、處理 fenced block 與區段，回傳 (區段標題, 正規化行清單) 清單。"""
    text = spec_bytes.decode("utf-8-sig")
    raw_lines = text.replace("\r\n", "\n").split("\n")
    sections = []
    cur_name = "開頭"
    cur_items = []
    in_fence = False

    for ln in raw_lines:
        if ln.strip(" \t").startswith("```"):
            in_fence = not in_fence
            cur_items.append((ln, True))
            continue
        if in_fence:
            cur_items.append((ln, True))
            continue
        if ln.startswith("## "):
            sections.append((cur_name, cur_items))
            cur_name = ln[3:].strip(" \t")
            cur_items = [(ln, False)]
            continue
        cells = _spec_cells(ln)
        cur_items.append((cells if cells is not None else ln, False))
    sections.append((cur_name, cur_items))

    normalized = []
    for name, items in sections:
        while (
            items
            and not items[-1][1]
            and isinstance(items[-1][0], str)
            and items[-1][0].strip(" \t") == ""
        ):
            items.pop()
        normalized.append((name, [val for val, _ in items]))
    return normalized


def _extract_case_inputs(spec_bytes, scenario_id, case_id):
    """擷取案例指紋的三項完整正規化輸入：(common_lines, scenario_lines_without_case_rows, row_cells)。"""
    sections = _parse_normalized_sections(spec_bytes)
    common_lines = []
    scenario_lines = None
    for name, lines in sections:
        if name == "共同約定":
            common_lines = list(lines)
        elif name == scenario_id or name.startswith(scenario_id + " ") or name.startswith(scenario_id + "\t"):
            scenario_lines = lines
    if scenario_lines is None:
        raise AssertionError("找不到情境區段：%s" % scenario_id)

    without_case_rows = []
    row_cells = None
    for item in scenario_lines:
        if isinstance(item, list) and item:
            cid = item[0].strip("`").strip(" \t")
            if _CASE_ID_RE.match(cid):
                if cid == case_id:
                    row_cells = list(item)
                continue
        without_case_rows.append(item)
    if row_cells is None:
        raise AssertionError("找不到案例列 %s：%r" % (case_id, scenario_lines))
    return common_lines, without_case_rows, row_cells


def _structured_case_fp(common_lines, scenario_lines, row_cells):
    """依 plan.md「指紋定義」計算結構化案例指紋。"""
    payload = json.dumps(
        ["case", common_lines, scenario_lines, row_cells],
        ensure_ascii=False,
        separators=(",", ":"),
    )
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def _flatten_full(common_lines, scenario_lines, row_cells):
    """把三項完整正規化輸入的所有 str 與表格欄位依序無邊界直接串接。"""
    parts = []
    for item in (*common_lines, *scenario_lines):
        if isinstance(item, list):
            parts.extend(item)
        else:
            parts.append(item)
    parts.extend(row_cells)
    return "".join(parts)


def _flat_all_fp(common_lines, scenario_lines, row_cells):
    """拍平三項輸入邊界的對照雜湊（用於驗證正式指紋確實保留輸入邊界）。"""
    payload = json.dumps(
        ["case", *(common_lines + scenario_lines + row_cells)],
        ensure_ascii=False,
        separators=(",", ":"),
    )
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def _flat_common_scenario_fp(common_lines, scenario_lines, row_cells):
    """拍平共同約定與情境邊界的對照雜湊（用於驗證正式指紋確實保留兩區段邊界）。"""
    payload = json.dumps(
        ["case", common_lines + scenario_lines, row_cells],
        ensure_ascii=False,
        separators=(",", ":"),
    )
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def _flat_scenario_row_fp(common_lines, scenario_lines, row_cells):
    """拍平情境與案例列邊界的對照雜湊（用於驗證正式指紋確實保留情境與案例列邊界）。"""
    payload = json.dumps(
        ["case", common_lines, scenario_lines + row_cells],
        ensure_ascii=False,
        separators=(",", ":"),
    )
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def _raw_concat_fp(common_lines, scenario_lines, row_cells):
    """直接串接完整輸入字串後的雜湊（用於驗證正式指紋不等於無邊界拼接）。"""
    return hashlib.sha256(_flatten_full(common_lines, scenario_lines, row_cells).encode("utf-8")).hexdigest()


class FingerprintTests(unittest.TestCase):
    def _assert_unchanged(self, diff_rows, new_table, old_table, items):
        by_item = _diff_by_item(diff_rows)
        for item in items:
            self.assertNotIn(item, by_item, "未變項目不應出現在本版差異：%s" % item)
            if item.startswith("區段："):
                self.assertNotIn(item[3:], by_item, "未變區段不應出現在本版差異：%s" % item)
            self.assertIn(item, new_table, "指紋表缺少項目：%s" % item)
            self.assertEqual(new_table[item]["指紋"], old_table[item]["指紋"], "指紋不應改變：%s" % item)
            self.assertEqual(new_table[item]["核准於"], old_table[item]["核准於"], "核准於不應改變：%s" % item)
            self.assertEqual(new_table[item]["狀態"], "有效", "狀態應維持有效：%s" % item)

    def _assert_modified(self, diff_rows, new_table, old_table, case_ids, expected_change="修改"):
        by_item = _diff_by_item(diff_rows)
        for cid in case_ids:
            self.assertIn(cid, by_item, "案例應出現在本版差異：%s" % cid)
            self.assertEqual(by_item[cid]["異動"], expected_change, "案例異動欄不符：%s" % cid)
            self.assertNotEqual(new_table[cid]["指紋"], old_table[cid]["指紋"], "案例指紋應改變：%s" % cid)
            self.assertEqual(new_table[cid]["核准於"], "v2", "案例核准於應為 v2：%s" % cid)
            self.assertEqual(new_table[cid]["狀態"], "有效", "案例狀態應為有效：%s" % cid)

    # ---- ACT_S13_1 ----
    def test_ACT_S13_1_row_added(self):
        fx = make(self)
        old_table = _v1_table(fx)
        row2 = "| INV_S01_2 | 案例一之二 | 預期一之二 | 邊界 | 新增 | integration | fake |"
        row3 = "| INV_S01_3 | 新增案例 | 預期新增 | 正常 | 新增 | integration | fake |"
        fx.rewrite_spec(row2, row2 + "\n" + row3)
        fx.commit("docs: 同一情境新增一列")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_1 同一情境新增一列時，新列列為新增，其餘案例不出現在本版差異且指紋與核准於與前一版相同
        self.assertEqual(len(diff_rows), 1, diff_rows)
        self.assertEqual(diff_rows[0]["項目"], "INV_S01_3")
        self.assertEqual(diff_rows[0]["異動"], "新增")
        self.assertEqual(new_table["INV_S01_3"]["核准於"], "v2")
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2", "INV_S02_1"])

    def test_ACT_S13_1_row_removed(self):
        fx = make(self)
        old_table = _v1_table(fx)
        fx.rewrite_spec("| INV_S01_2 | 案例一之二 | 預期一之二 | 邊界 | 新增 | integration | fake |\n", "")
        fx.commit("docs: 同一情境移除一列")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_1 同一情境移除一列時，被移除列列為移除且作廢，其餘案例指紋與核准於與前一版相同
        self.assertEqual(len(diff_rows), 1, diff_rows)
        self.assertEqual(diff_rows[0]["項目"], "INV_S01_2")
        self.assertEqual(diff_rows[0]["異動"], "移除")
        self.assertEqual(new_table["INV_S01_2"]["狀態"], "作廢")
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S02_1"])

    def test_ACT_S13_1_rows_swapped(self):
        fx = make(self)
        old_table = _v1_table(fx)
        row1 = "| INV_S01_1 | 案例一之一 | 預期一之一 | 正常 | 新增 | integration | fake |"
        row2 = "| INV_S01_2 | 案例一之二 | 預期一之二 | 邊界 | 新增 | integration | fake |"
        fx.rewrite_spec(row1 + "\n" + row2, row2 + "\n" + row1)
        fx.commit("docs: 調換同一情境兩列順序")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_1 調換同情境兩列順序時沒有異動，所有案例指紋與核准於與前一版相同
        self.assertEqual(diff_rows, [], diff_rows)
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2", "INV_S02_1"])

    def test_ACT_S13_1_scenario_appended_after_last(self):
        fx = make(self)
        old_table = _v1_table(fx)
        new_scenario = (
            "\n## INV_S03 接在最後的新情境\n\n"
            "```gherkin\n"
            "Scenario: 新情境\n"
            "  Given 前置條件\n"
            "  When 執行動作\n"
            "  Then 預期結果\n"
            "```\n\n"
            "| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |\n"
            "|---|---|---|---|---|---|---|\n"
            "| INV_S03_1 | 新情境案例 | 新情境預期 | 正常 | 新增 | integration | fake |\n"
        )
        raw = fx.spec_path.read_bytes().decode("utf-8")
        fx.write(fx.spec_rel, raw + new_scenario)
        fx.commit("docs: 在最後一個情境後面新增情境")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_1 在最後一個情境後面新增情境時，原最後情境與其餘案例指紋與核准於皆與前一版相同
        self.assertEqual(len(diff_rows), 1, diff_rows)
        self.assertEqual(diff_rows[0]["項目"], "INV_S03_1")
        self.assertEqual(diff_rows[0]["異動"], "新增")
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2", "INV_S02_1"])

    # ---- ACT_S13_2 ----
    def test_ACT_S13_2_title(self):
        fx = make(self)
        old_table = _v1_table(fx)
        fx.rewrite_spec("## INV_S01 情境 INV_S01", "## INV_S01 修改後的情境標題")
        fx.commit("docs: 修改情境標題")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_2 修改情境標題時，該情境全部案例列為修改，其他情境不受影響
        self.assertEqual(len(diff_rows), 2, diff_rows)
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S02_1"])

    def test_ACT_S13_2_gherkin(self):
        fx = make(self, scenarios={
            "INV_S01": {"gherkin": ["Scenario: S01", "  Given S01 原條件", "  When 執行", "  Then 結果"]},
            "INV_S02": {"gherkin": ["Scenario: S02", "  Given S02 原條件", "  When 執行", "  Then 結果"]},
        })
        old_table = _v1_table(fx)
        fx.rewrite_spec("Given S01 原條件", "Given S01 新條件")
        fx.commit("docs: 修改情境 Gherkin 文字")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_2 修改情境 Gherkin 文字時，該情境全部案例列為修改，其他情境不受影響
        self.assertEqual(len(diff_rows), 2, diff_rows)
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S02_1"])

    def test_ACT_S13_2_header_row(self):
        fx = make(self, scenarios={
            "INV_S01": {"gherkin": ["Scenario: S01專屬"]},
            "INV_S02": {"gherkin": ["Scenario: S02專屬"]},
        })
        old_table = _v1_table(fx)
        fx.rewrite_spec(
            "Scenario: S01專屬\n```\n\n| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |",
            "Scenario: S01專屬\n```\n\n| 案例 ID | 案例描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |",
        )
        fx.commit("docs: 修改案例表表頭列")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_2 修改案例表表頭列時，該情境全部案例列為修改，其他情境不受影響
        self.assertEqual(len(diff_rows), 2, diff_rows)
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S02_1"])

    def test_ACT_S13_2_other_text(self):
        fx = make(self, scenarios={
            "INV_S01": {"extra": "S01 區段內補充說明原文"},
            "INV_S02": {"extra": "S02 區段內補充說明原文"},
        })
        old_table = _v1_table(fx)
        fx.rewrite_spec("S01 區段內補充說明原文", "S01 區段內補充說明新版")
        fx.commit("docs: 修改情境區段內其他文字")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_2 修改情境區段內其他文字時，該情境全部案例列為修改，其他情境不受影響
        self.assertEqual(len(diff_rows), 2, diff_rows)
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S02_1"])

    def test_ACT_S13_2_fenced_lines_are_verbatim(self):
        fx = make(self, scenarios={
            "INV_S01": {
                "gherkin": [
                    "Scenario Outline: 區塊內有管線與二級標題",
                    "  Given 輸入 <x>",
                    "## 假二級標題",
                    "  Examples:",
                    "    | x | y |",
                    "    | 1 | 2 |",
                ],
            },
        })
        old_table = _v1_table(fx)
        # AC-ASSERT: ACT_S13_2 fenced code block 內的 ## 行不被當成區段標題
        self.assertNotIn("區段：假二級標題", old_table)
        fx.rewrite_spec("    | 1 | 2 |", "    |  1  |  2  |")
        fx.commit("docs: 在 Gherkin 區塊內表格行補空白")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_2 fenced code block 內的 | 行原樣計入，補空白改變該情境案例指紋且不影響其他情境
        self.assertEqual(len(diff_rows), 2, diff_rows)
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S02_1"])
        self.assertNotIn("區段：假二級標題", new_table)

    # ---- ACT_S13_3 ----
    def _check_single_column_change(self, old_cell, new_cell, cases=None):
        fx = make(self, cases=cases)
        old_table = _v1_table(fx)
        fx.rewrite_spec(old_cell, new_cell)
        fx.commit("docs: 只修改單一案例一欄")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        self.assertEqual(len(diff_rows), 1, diff_rows)
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S01_2", "INV_S02_1"])

    def test_ACT_S13_3_desc(self):
        # AC-ASSERT: ACT_S13_3 只修改描述欄時只有該案例列為修改，其餘案例未變
        self._check_single_column_change("| 案例一之一 |", "| 案例一之一修改 |")

    def test_ACT_S13_3_expected(self):
        # AC-ASSERT: ACT_S13_3 只修改預期結果欄時只有該案例列為修改，其餘案例未變
        self._check_single_column_change("| 預期一之一 |", "| 預期一之一修改 |")

    def test_ACT_S13_3_kind(self):
        # AC-ASSERT: ACT_S13_3 只修改類型欄時只有該案例列為修改，其餘案例未變
        self._check_single_column_change(
            "| 預期一之一 | 正常 | 新增 |",
            "| 預期一之一 | 錯誤 | 新增 |",
        )

    def test_ACT_S13_3_status(self):
        cases = [dict(c) for c in CASES]
        cases[0]["status"] = "既有"
        # AC-ASSERT: ACT_S13_3 只修改行為狀態欄時只有該案例列為修改，其餘案例未變
        self._check_single_column_change(
            "| 預期一之一 | 正常 | 既有 | integration |",
            "| 預期一之一 | 正常 | 新增 | integration |",
            cases=cases,
        )

    def test_ACT_S13_3_automation(self):
        # AC-ASSERT: ACT_S13_3 只修改自動化手段欄時只有該案例列為修改，其餘案例未變
        self._check_single_column_change(
            "| 預期一之一 | 正常 | 新增 | integration | fake |",
            "| 預期一之一 | 正常 | 新增 | unit | fake |",
        )

    def test_ACT_S13_3_data_plan(self):
        # AC-ASSERT: ACT_S13_3 只修改資料計畫欄時只有該案例列為修改，其餘案例未變
        self._check_single_column_change(
            "| 預期一之一 | 正常 | 新增 | integration | fake |",
            "| 預期一之一 | 正常 | 新增 | integration | sandbox |",
        )

    # ---- ACT_S13_4 ----
    def test_ACT_S13_4_crlf(self):
        fx = make(self)
        old_table = _v1_table(fx)
        raw = fx.spec_path.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
        fx.write_spec_bytes(raw)
        self.assertIn(b"\r\n", fx.spec_path.read_bytes())
        fx.commit("docs: 換行由 LF 改成 CRLF")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_4 換行由 LF 改成 CRLF 時沒有任何異動
        self.assertEqual(diff_rows, [], diff_rows)
        self._assert_unchanged(diff_rows, new_table, old_table, list(old_table.keys()))

    def test_ACT_S13_4_cell_padding(self):
        fx = make(self)
        old_table = _v1_table(fx)
        fx.rewrite_spec(
            "| INV_S01_1 | 案例一之一 | 預期一之一 | 正常 | 新增 | integration | fake |",
            " \t|  INV_S01_1\t|   案例一之一  |\t預期一之一 | 正常   | 新增 | integration\t|  fake  |",
        )
        fx.commit("docs: 表格欄位前後補半形空格與 Tab")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_4 表格欄位前後補半形空格或 Tab 時沒有任何異動
        self.assertEqual(diff_rows, [], diff_rows)
        self._assert_unchanged(diff_rows, new_table, old_table, list(old_table.keys()))

    def test_ACT_S13_4_trailing_blank_lines(self):
        fx = make(self)
        old_table = _v1_table(fx)
        fx.rewrite_spec(
            "| INV_S01_2 | 案例一之二 | 預期一之二 | 邊界 | 新增 | integration | fake |\n\n## INV_S02",
            "| INV_S01_2 | 案例一之二 | 預期一之二 | 邊界 | 新增 | integration | fake |\n \t \n\n\n## INV_S02",
        )
        fx.write_spec_bytes(fx.spec_path.read_bytes().rstrip(b"\n"))
        self.assertFalse(fx.spec_path.read_bytes().endswith(b"\n"))
        fx.commit("docs: 區段結尾加空白行並刪除檔尾換行")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_4 區段結尾增減空白行（含只含半形空格與 Tab 的行）與檔尾換行時沒有任何異動
        self.assertEqual(diff_rows, [], diff_rows)
        self._assert_unchanged(diff_rows, new_table, old_table, list(old_table.keys()))

    def test_ACT_S13_4_bom_added(self):
        fx = make(self)
        old_table = _v1_table(fx)
        raw = fx.spec_path.read_bytes()
        fx.write_spec_bytes(b"\xef\xbb\xbf" + raw)
        self.assertTrue(fx.spec_path.read_bytes().startswith(b"\xef\xbb\xbf"))
        fx.commit("docs: 檔案開頭加上 UTF-8 BOM")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_4 檔案開頭加上 BOM 時沒有任何異動
        self.assertEqual(diff_rows, [], diff_rows)
        self._assert_unchanged(diff_rows, new_table, old_table, list(old_table.keys()))

    def test_ACT_S13_4_inner_space(self):
        fx = make(self)
        old_table = _v1_table(fx)
        fx.rewrite_spec("| 案例一之一 |", "| 案例 一之一 |")
        fx.commit("docs: 欄位文字中間多一個空白")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_4 欄位文字中間多一個空白時只有該案例列為修改，其餘未變
        self.assertEqual(len(diff_rows), 1, diff_rows)
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S01_2", "INV_S02_1"])

    def test_ACT_S13_4_blank_line_mid_section(self):
        fx = make(self, scenarios={
            "INV_S01": {"gherkin": ["Scenario: S01區段中間測試"]},
            "INV_S02": {"gherkin": ["Scenario: S02對照情境"]},
        })
        old_table = _v1_table(fx)
        fx.rewrite_spec(
            "Scenario: S01區段中間測試\n```\n\n| 案例 ID |",
            "Scenario: S01區段中間測試\n```\n\n\n| 案例 ID |",
        )
        fx.commit("docs: 情境區段中間增空白行")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_4 區段中間增減空白行時該情境全部案例列為修改，其他情境未變
        self.assertEqual(len(diff_rows), 2, diff_rows)
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S02_1"])

    def test_ACT_S13_4_blank_line_in_fence(self):
        fx = make(self, scenarios={
            "INV_S01": {"gherkin": ["Scenario: S01區塊內測試", "  Given 條件一", "  Then 結果一"]},
            "INV_S02": {"gherkin": ["Scenario: S02對照情境", "  Given 條件二", "  Then 結果二"]},
        })
        old_table = _v1_table(fx)
        fx.rewrite_spec("  Given 條件一\n  Then 結果一", "  Given 條件一\n\n  Then 結果一")
        fx.commit("docs: Gherkin 區塊內加一行空白行")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_4 Gherkin 區塊內增減空白行時該情境全部案例列為修改，其他情境未變
        self.assertEqual(len(diff_rows), 2, diff_rows)
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S02_1"])

    def test_ACT_S13_4_other_line_separators(self):
        sections = [("分隔-%s" % label, "甲行-%s\n乙行-%s" % (label, label)) for label, _ in OTHER_SEPARATORS]
        sections.append(("對照區段", "對照甲\n對照乙"))
        fx = make(
            self,
            sections=sections,
            scenarios={
                "INV_S01": {"extra": "情境附註甲\n情境附註乙"},
                "INV_S02": {"extra": "對照情境附註甲\n對照情境附註乙"},
            },
        )
        old_table = _v1_table(fx)
        for label, ch in OTHER_SEPARATORS:
            fx.rewrite_spec(
                "甲行-%s\n乙行-%s" % (label, label),
                "甲行-%s%s乙行-%s" % (label, ch, label),
            )
        fx.rewrite_spec("情境附註甲\n情境附註乙", "情境附註甲\u2028情境附註乙")
        fx.commit("docs: 把換行改為九種其他分隔字元")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_4 九種非 LF/CRLF 分隔字元各自使對應非情境區段列為區段修改
        for label, _ch in OTHER_SEPARATORS:
            sec_name = "分隔-%s" % label
            row = _find_section_diff(diff_rows, sec_name)
            self.assertIsNotNone(row, "分隔字元 %s 未觸發區段修改：%r" % (label, diff_rows))
            self.assertEqual(row["異動"], "區段修改", "分隔字元 %s 異動欄不符：%r" % (label, row))
            self.assertNotEqual(
                new_table["區段：%s" % sec_name]["指紋"],
                old_table["區段：%s" % sec_name]["指紋"],
                "分隔字元 %s 區段指紋未改變" % label,
            )
        # AC-ASSERT: ACT_S13_4 情境內換行改為 U+2028 時該情境全部案例列為修改，對照區段與其他情境未變
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["區段：對照區段", "INV_S02_1"])

    def test_ACT_S13_4_fullwidth_space(self):
        cases = [
            {"id": "INV_S01_1", "desc": "案例一之一"},
            {"id": "INV_S01_2", "desc": "案例一之二"},
            {"id": "INV_S02_1", "desc": "案例二之一"},
            {"id": "INV_S02_2", "desc": "案例二之二"},
            {"id": "INV_S03_1", "desc": "案例三之一"},
        ]
        manifest = [
            (c["id"], "test_fixture.InvTests::test_%s_ok" % c["id"], "tests/test_fixture.py")
            for c in cases
        ]
        fx = make(self, cases=cases, manifest=manifest)
        old_table = _v1_table(fx)
        fx.rewrite_spec("| 案例一之一 |", "| \u3000案例一之一\u3000 |")
        fx.rewrite_spec(
            "| INV_S02_2 | 案例二之二 | 預期結果 | 正常 | 新增 | integration | fake |\n\n## INV_S03",
            "| INV_S02_2 | 案例二之二 | 預期結果 | 正常 | 新增 | integration | fake |\n\u3000\n\n## INV_S03",
        )
        fx.commit("docs: 欄位前後補全形空白與區段結尾加全形空白行")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_4 欄位前後補全形空白只影響該案例，區段結尾加只含全形空白的行影響該情境全部案例，其餘未變
        self.assertEqual(len(diff_rows), 3, diff_rows)
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S02_1", "INV_S02_2"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S01_2", "INV_S03_1"])

    # ---- ACT_S13_5 ----
    def test_ACT_S13_5_common_modified(self):
        fx = make(self)
        old_table = _v1_table(fx)
        fx.rewrite_spec("- fixture 共同約定", "- fixture 共同約定修訂版")
        fx.commit("docs: 修改共同約定")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_5 修改共同約定時全部案例列為修改，另列共同約定為區段修改且說明為全部案例的指紋隨之改變
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2", "INV_S02_1"])
        sec_row = _find_section_diff(diff_rows, "共同約定")
        self.assertIsNotNone(sec_row, diff_rows)
        self.assertEqual(sec_row["異動"], "區段修改")
        self.assertEqual(sec_row["說明"], "全部案例的指紋隨之改變")
        self.assertNotEqual(new_table["區段：共同約定"]["指紋"], old_table["區段：共同約定"]["指紋"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["區段：開頭"])

    # ---- ACT_S13_6 ----
    def test_ACT_S13_6_gherkin_to_row(self):
        cases = [
            {**CASES[0], "desc": "CD"},
            dict(CASES[1]),
            {**CASES[2], "desc": "XY", "expected": "Z"},
            {
                "id": "INV_S03_1", "desc": "案例三之一", "expected": "預期三之一",
                "kind": "正常", "status": "新增", "automation": "integration", "data_plan": "fake",
            },
        ]
        manifest = [
            (c["id"], "test_fixture.InvTests::test_%s_ok" % c["id"], "tests/test_fixture.py")
            for c in cases
        ]
        fx = make(self, cases=cases, manifest=manifest, scenarios={
            "INV_S01": {"gherkin": ["Scenario: 邊界測試", "  Given AB"]},
            "INV_S02": {"gherkin": ["Scenario: 欄位邊界", "  Given 條件二"]},
            "INV_S03": {"gherkin": ["Scenario: 對照情境", "  Given 原狀"]},
        })
        old_table = _v1_table(fx)
        v1_bytes = fx.spec_path.read_bytes()
        fx.rewrite_spec("  Given AB", "  Given A")
        fx.rewrite_spec("| INV_S01_1 | CD |", "| INV_S01_1 | BCD |")
        fx.rewrite_spec("| INV_S02_1 | XY | Z |", "| INV_S02_1 | X | YZ |")
        v2_bytes = fx.spec_path.read_bytes()

        # 完整正規化輸入（含標題、圍欄、表頭與分隔列）：
        # 1) INV_S01_1 驗證跨「情境內容 vs 案例列」結構邊界的三段序列化指紋。
        v1_common, v1_s01_lines, v1_s01_cells = _extract_case_inputs(v1_bytes, "INV_S01", "INV_S01_1")
        v2_common, v2_s01_lines, v2_s01_cells = _extract_case_inputs(v2_bytes, "INV_S01", "INV_S01_1")
        self.assertEqual(v1_common, v2_common)
        self.assertEqual(v1_common[0], "## 共同約定")
        self.assertEqual(v1_s01_lines[0], "## INV_S01 情境 INV_S01")
        self.assertIn("```gherkin", v1_s01_lines)
        self.assertIn("```", v1_s01_lines)
        self.assertIn(["案例 ID", "描述", "預期結果", "類型", "行為狀態", "自動化手段", "資料計畫", ""], v1_s01_lines)
        self.assertIn(["---", "---", "---", "---", "---", "---", "---", ""], v1_s01_lines)
        self.assertNotEqual(v1_s01_lines, v2_s01_lines)
        self.assertNotEqual(v1_s01_cells, v2_s01_cells)
        self.assertIn("  Given AB", v1_s01_lines)
        self.assertIn("  Given A", v2_s01_lines)
        self.assertEqual(v1_s01_cells[1], "CD")
        self.assertEqual(v2_s01_cells[1], "BCD")

        v1_s01_fp = _structured_case_fp(v1_common, v1_s01_lines, v1_s01_cells)
        v2_s01_fp = _structured_case_fp(v2_common, v2_s01_lines, v2_s01_cells)
        self.assertNotEqual(v1_s01_fp, v2_s01_fp)
        self.assertNotEqual(v1_s01_fp, _flat_scenario_row_fp(v1_common, v1_s01_lines, v1_s01_cells))
        self.assertNotEqual(v2_s01_fp, _flat_scenario_row_fp(v2_common, v2_s01_lines, v2_s01_cells))
        self.assertNotEqual(v1_s01_fp, _flat_all_fp(v1_common, v1_s01_lines, v1_s01_cells))
        self.assertNotEqual(v2_s01_fp, _flat_all_fp(v2_common, v2_s01_lines, v2_s01_cells))
        self.assertNotEqual(v1_s01_fp, _raw_concat_fp(v1_common, v1_s01_lines, v1_s01_cells))
        self.assertNotEqual(v2_s01_fp, _raw_concat_fp(v2_common, v2_s01_lines, v2_s01_cells))

        # 2) INV_S02_1 驗證完整正規化輸入在忽略所有邊界後 100% 相等，但結構化指紋仍不同。
        v1_s02_common, v1_s02_lines, v1_s02_cells = _extract_case_inputs(v1_bytes, "INV_S02", "INV_S02_1")
        v2_s02_common, v2_s02_lines, v2_s02_cells = _extract_case_inputs(v2_bytes, "INV_S02", "INV_S02_1")
        self.assertEqual(v1_s02_common, v2_s02_common)
        self.assertEqual(v1_s02_lines, v2_s02_lines)
        self.assertEqual(v1_s02_lines[0], "## INV_S02 情境 INV_S02")
        self.assertNotEqual(v1_s02_cells, v2_s02_cells)
        self.assertEqual(
            _flatten_full(v1_s02_common, v1_s02_lines, v1_s02_cells),
            _flatten_full(v2_s02_common, v2_s02_lines, v2_s02_cells),
        )
        v1_s02_fp = _structured_case_fp(v1_s02_common, v1_s02_lines, v1_s02_cells)
        v2_s02_fp = _structured_case_fp(v2_s02_common, v2_s02_lines, v2_s02_cells)
        self.assertNotEqual(v1_s02_fp, v2_s02_fp)
        self.assertNotEqual(v1_s02_fp, _flat_scenario_row_fp(v1_s02_common, v1_s02_lines, v1_s02_cells))
        self.assertNotEqual(v2_s02_fp, _flat_scenario_row_fp(v2_s02_common, v2_s02_lines, v2_s02_cells))
        self.assertNotEqual(v1_s02_fp, _flat_all_fp(v1_s02_common, v1_s02_lines, v1_s02_cells))
        self.assertNotEqual(v2_s02_fp, _flat_all_fp(v2_s02_common, v2_s02_lines, v2_s02_cells))
        self.assertNotEqual(v1_s02_fp, _raw_concat_fp(v1_s02_common, v1_s02_lines, v1_s02_cells))
        self.assertNotEqual(v2_s02_fp, _raw_concat_fp(v2_s02_common, v2_s02_lines, v2_s02_cells))

        fx.commit("docs: 文字在 Gherkin 與案例列及欄位之間搬移")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_6 文字在 Gherkin 區塊與案例列之間搬移且拼起來相同時，相關案例仍列為修改
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2", "INV_S02_1"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S03_1"])
        self.assertEqual(old_table["INV_S01_1"]["指紋"], v1_s01_fp)
        self.assertEqual(new_table["INV_S01_1"]["指紋"], v2_s01_fp)
        self.assertEqual(old_table["INV_S02_1"]["指紋"], v1_s02_fp)
        self.assertEqual(new_table["INV_S02_1"]["指紋"], v2_s02_fp)

    def test_ACT_S13_6_common_to_scenario(self):
        fx = make(
            self,
            common="- 共用A\n- 搬移B",
            scenarios={"INV_S01": {"title": "情境一"}},
        )
        fx.rewrite_spec("## 共同約定\n\n- 共用A\n- 搬移B", "## 共同約定\n- 共用A\n- 搬移B")
        fx.rewrite_spec("## INV_S01 情境一\n\n```gherkin", "## INV_S01 情境一\n- 情境C\n\n```gherkin")
        fx.commit("docs: 建立共同約定與情境交界 v1")
        fx.approval_path = fx.approve("v1", [])
        old_table = _v1_table(fx)
        v1_bytes = fx.spec_path.read_bytes()

        fx.rewrite_spec("## 共同約定\n- 共用A\n- 搬移B", "## 共同約定\n- 共用A")
        fx.rewrite_spec("## INV_S01 情境一\n- 情境C", "## INV_S01 情境一\n- 搬移B\n- 情境C")
        v2_bytes = fx.spec_path.read_bytes()

        # 直接從實際規格取出完整正規化輸入（包含 ## 共同約定 標題、## INV_S01 標題、圍欄、表頭與分隔列）
        v1_common, v1_s01_lines, v1_s01_cells = _extract_case_inputs(v1_bytes, "INV_S01", "INV_S01_1")
        v2_common, v2_s01_lines, v2_s01_cells = _extract_case_inputs(v2_bytes, "INV_S01", "INV_S01_1")
        self.assertEqual(v1_common, ["## 共同約定", "- 共用A", "- 搬移B"])
        self.assertEqual(v2_common, ["## 共同約定", "- 共用A"])
        self.assertNotEqual(v1_common, v2_common)
        self.assertNotEqual(v1_s01_lines, v2_s01_lines)
        self.assertEqual(v1_s01_lines[0], "## INV_S01 情境一")
        self.assertEqual(v2_s01_lines[0], "## INV_S01 情境一")
        self.assertIn("- 搬移B", v1_common)
        self.assertNotIn("- 搬移B", v1_s01_lines)
        self.assertNotIn("- 搬移B", v2_common)
        self.assertIn("- 搬移B", v2_s01_lines)
        self.assertIn("```gherkin", v1_s01_lines)
        self.assertIn("```", v1_s01_lines)
        self.assertIn(["案例 ID", "描述", "預期結果", "類型", "行為狀態", "自動化手段", "資料計畫", ""], v1_s01_lines)
        self.assertIn(["---", "---", "---", "---", "---", "---", "---", ""], v1_s01_lines)
        self.assertEqual(v1_s01_cells, v2_s01_cells)

        v1_fp = _structured_case_fp(v1_common, v1_s01_lines, v1_s01_cells)
        v2_fp = _structured_case_fp(v2_common, v2_s01_lines, v2_s01_cells)
        self.assertNotEqual(v1_fp, v2_fp)
        self.assertNotEqual(v1_fp, _flat_common_scenario_fp(v1_common, v1_s01_lines, v1_s01_cells))
        self.assertNotEqual(v2_fp, _flat_common_scenario_fp(v2_common, v2_s01_lines, v2_s01_cells))
        self.assertNotEqual(v1_fp, _flat_all_fp(v1_common, v1_s01_lines, v1_s01_cells))
        self.assertNotEqual(v2_fp, _flat_all_fp(v2_common, v2_s01_lines, v2_s01_cells))
        self.assertNotEqual(v1_fp, _raw_concat_fp(v1_common, v1_s01_lines, v1_s01_cells))
        self.assertNotEqual(v2_fp, _raw_concat_fp(v2_common, v2_s01_lines, v2_s01_cells))

        fx.commit("docs: 文字在共同約定與情境之間搬移")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_6 文字在共同約定與情境之間搬移且拼起來相同時，相關案例仍列為修改
        self._assert_modified(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2", "INV_S02_1"])
        self.assertEqual(old_table["INV_S01_1"]["指紋"], v1_fp)
        self.assertEqual(new_table["INV_S01_1"]["指紋"], v2_fp)
        sec_row = _find_section_diff(diff_rows, "共同約定")
        self.assertIsNotNone(sec_row, diff_rows)
        self.assertEqual(sec_row["異動"], "區段修改")
        self.assertNotEqual(new_table["區段：共同約定"]["指紋"], old_table["區段：共同約定"]["指紋"])
        self._assert_unchanged(diff_rows, new_table, old_table, ["區段：開頭"])

    # ---- ACT_S13_7 ----
    def test_ACT_S13_7_no_common_section(self):
        fx = make(self, common="")
        proc = fx.diff()
        # AC-ASSERT: ACT_S13_7 規格沒有共同約定區段時正常輸出且結束碼為 0
        self.assertEqual(proc.returncode, 0, output_of(proc))
        self.assertTrue(section(proc.stdout, "本版差異").strip(), proc.stdout)
        table = parse_table_rows(proc.stdout)
        self.assertNotIn("區段：共同約定", table)
        for cid in ("INV_S01_1", "INV_S01_2", "INV_S02_1"):
            self.assertIn(cid, table)
            self.assertEqual(table[cid]["狀態"], "有效")

    # ---- ACT_S13_8 ----
    def test_ACT_S13_8_preamble(self):
        fx = make(self)
        old_table = _v1_table(fx)
        fx.rewrite_spec("# 驗收規格：fixture", "# 驗收規格：fixture 修訂")
        fx.commit("docs: 修改開頭內容")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_8 修改開頭內容時列一筆區段修改且案例全部未變
        self.assertEqual(len(diff_rows), 1, diff_rows)
        sec_row = _find_section_diff(diff_rows, "開頭")
        self.assertIsNotNone(sec_row, diff_rows)
        self.assertEqual(sec_row["異動"], "區段修改")
        self.assertEqual(sec_row["說明"], "不影響案例指紋")
        self.assertNotEqual(new_table["區段：開頭"]["指紋"], old_table["區段：開頭"]["指紋"])
        self.assertEqual(new_table["區段：開頭"]["核准於"], "v2")
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2", "INV_S02_1"])

    def test_ACT_S13_8_section_added(self):
        fx = make(self)
        old_table = _v1_table(fx)
        fx.rewrite_spec("## INV_S01", "## 備註\n\n補充說明。\n\n## INV_S01")
        fx.commit("docs: 新增非情境區段")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_8 新增非情境區段時列一筆區段新增且案例全部未變
        self.assertEqual(len(diff_rows), 1, diff_rows)
        sec_row = _find_section_diff(diff_rows, "備註")
        self.assertIsNotNone(sec_row, diff_rows)
        self.assertEqual(sec_row["異動"], "區段新增")
        self.assertEqual(sec_row["說明"], "不影響案例指紋")
        self.assertIn("區段：備註", new_table)
        self.assertEqual(new_table["區段：備註"]["核准於"], "v2")
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2", "INV_S02_1"])

    def test_ACT_S13_8_section_removed(self):
        fx = make(self, sections=[("備註", "舊備註內容。")])
        old_table = _v1_table(fx)
        fx.rewrite_spec("\n\n## 備註\n\n舊備註內容。", "")
        fx.commit("docs: 移除非情境區段")
        proc = fx.diff(fx.approval_path)
        self.assertEqual(proc.returncode, 0, output_of(proc))
        diff_rows = parse_diff_rows(proc.stdout)
        new_table = parse_table_rows(proc.stdout)
        # AC-ASSERT: ACT_S13_8 移除非情境區段時列一筆區段移除且案例全部未變
        self.assertEqual(len(diff_rows), 1, diff_rows)
        sec_row = _find_section_diff(diff_rows, "備註")
        self.assertIsNotNone(sec_row, diff_rows)
        self.assertEqual(sec_row["異動"], "區段移除")
        self.assertEqual(sec_row["說明"], "不影響案例指紋")
        self.assertNotIn("區段：備註", new_table)
        self._assert_unchanged(diff_rows, new_table, old_table, ["INV_S01_1", "INV_S01_2", "INV_S02_1"])


if __name__ == "__main__":
    unittest.main()
