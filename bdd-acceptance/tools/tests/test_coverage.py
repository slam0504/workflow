import os
import unittest

from helpers import (APPROVAL_FIELDS, FixtureProject, hash_object, lines_with,
                     output_of, result_of)

CASES = [{"id": "INV_S01_1"}, {"id": "INV_S01_2"}]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", "tests/test_fixture.py"),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", "tests/test_fixture.py"),
]


def make(tc, manifest=None):
    return FixtureProject(tc, CASES, manifest if manifest is not None else MANIFEST)


def to_crlf(path):
    data = path.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
    path.write_bytes(data)


def tree_listing(root):
    found = []
    for dirpath, dirnames, filenames in os.walk(root):
        if ".git" in dirnames:
            dirnames.remove(".git")
        for n in dirnames + filenames:
            found.append(os.path.relpath(os.path.join(dirpath, n), root))
    return sorted(found)


class CoverageOnlyTests(unittest.TestCase):
    def test_ACT_S02_1_all_match(self):
        fx = make(self)
        proc = fx.ac("--coverage-only")
        self.assertEqual(proc.returncode, 0, output_of(proc))
        # AC-ASSERT: ACT_S02_1 全部對得上時結論為通過
        self.assertEqual(result_of(proc), "結論：通過")
        # AC-ASSERT: ACT_S02_1 報告標題為 ID 對照檢查（非驗收）
        self.assertIn("# ID 對照檢查（非驗收）", proc.stdout)
        # AC-ASSERT: ACT_S02_1 報告註明只是原始碼層級對照
        self.assertIn("原始碼層級對照", proc.stdout)

    def test_ACT_S02_1_crlf_inputs_parse_same(self):
        fx = make(self)
        lf = fx.ac("--coverage-only")
        self.assertEqual(lf.returncode, 0, output_of(lf))
        to_crlf(fx.root / "spec.md")
        to_crlf(fx.root / "manifest.md")
        fx.commit("test: 規格與測試清單改為 CRLF")
        approval = fx.approve("v1", [])  # 雜湊以 CRLF 的 spec.md 重算
        to_crlf(approval)
        self.assertIn(b"\r\n", (fx.root / "spec.md").read_bytes())
        crlf = fx.ac("--coverage-only", "--approval", approval)
        self.assertEqual(crlf.returncode, 0, output_of(crlf))
        # AC-ASSERT: ACT_S02_1 CRLF 輸入的結論與 LF 相同
        self.assertEqual(result_of(crlf), result_of(lf))

    def test_ACT_S02_2_case_without_manifest_row(self):
        fx = make(self, MANIFEST[:1])
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S02_2 缺少測試時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S02_2 報告列出該案例 ID 為缺少測試
        self.assertTrue(lines_with(proc.stdout, "INV_S01_2", "缺少測試"), proc.stdout)

    def test_ACT_S02_3_source_file_missing(self):
        fx = make(self)
        (fx.root / "tests" / "test_fixture.py").unlink()
        fx.commit("test: 移除原始檔")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S02_3 原始檔不存在時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S02_3 報告列出該列，且該行指出找不到（原始檔不存在）
        self.assertTrue(lines_with(proc.stdout, "INV_S01_1", "tests/test_fixture.py", "找不到"), proc.stdout)

    def test_ACT_S02_3_name_not_in_source(self):
        fx = make(self)
        src = (fx.root / "tests" / "test_fixture.py").read_text(encoding="utf-8")
        fx.write("tests/test_fixture.py", src.replace("test_INV_S01_2_ok", "test_renamed"))
        fx.commit("test: 測試改名")
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S02_3 檔案中找不到測試名稱時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S02_3 報告列出該列，且該行指出找不到（測試名稱不在檔案中）
        self.assertTrue(lines_with(proc.stdout, "INV_S01_2", "test_INV_S01_2_ok", "找不到"), proc.stdout)

    def test_ACT_S02_4_spec_changed_after_approval(self):
        fx = make(self)
        approved_hash = hash_object(fx.root / "spec.md")
        spec = (fx.root / "spec.md").read_text(encoding="utf-8")
        fx.write("spec.md", spec + "\n核准後追加一行\n")
        fx.commit("docs: 核准後修改規格")
        changed_hash = hash_object(fx.root / "spec.md")
        self.assertNotEqual(approved_hash, changed_hash)
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S02_4 雜湊不符時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S02_4 報告寫出兩個雜湊
        self.assertIn(approved_hash, proc.stdout)
        self.assertIn(changed_hash, proc.stdout)

    def _check_missing_field(self, key):
        label = APPROVAL_FIELDS[key]
        fx = make(self)
        for override, how in ((None, "省略"), ("", "空白")):
            approval = fx.approve("v1", [], **{key: override})
            proc = fx.ac("--coverage-only", "--approval", approval)
            text = output_of(proc)
            self.assertEqual(proc.returncode, 2, "%s%s：%s" % (label, how, text))
            self.assertTrue(
                [ln for ln in lines_with(text, label)
                 if any(w in ln for w in ("缺少", "空白", "空"))],
                "%s%s：輸出沒有指出缺少的欄位\n%s" % (label, how, text))

    def test_ACT_S02_4_approval_missing_version(self):
        # AC-ASSERT: ACT_S02_4 核准紀錄「版本」缺少或空白時結束碼為 2，且輸出指出欄位名稱
        self._check_missing_field("version")

    def test_ACT_S02_4_approval_missing_spec_path(self):
        # AC-ASSERT: ACT_S02_4 核准紀錄「規格路徑」缺少或空白時結束碼為 2，且輸出指出欄位名稱
        self._check_missing_field("spec_path")

    def test_ACT_S02_4_approval_missing_spec_commit(self):
        # AC-ASSERT: ACT_S02_4 核准紀錄「規格 commit」缺少或空白時結束碼為 2，且輸出指出欄位名稱
        self._check_missing_field("spec_commit")

    def test_ACT_S02_4_approval_missing_spec_hash(self):
        # AC-ASSERT: ACT_S02_4 核准紀錄「規格雜湊」缺少或空白時結束碼為 2，且輸出指出欄位名稱
        self._check_missing_field("spec_hash")

    def test_ACT_S02_4_approval_missing_approved_on(self):
        # AC-ASSERT: ACT_S02_4 核准紀錄「核准日期」缺少或空白時結束碼為 2，且輸出指出欄位名稱
        self._check_missing_field("approved_on")

    def test_ACT_S02_4_approval_missing_user_quote(self):
        # AC-ASSERT: ACT_S02_4 核准紀錄「使用者原話」缺少或空白時結束碼為 2，且輸出指出欄位名稱
        self._check_missing_field("user_quote")

    def test_ACT_S02_4_approval_missing_scope(self):
        # AC-ASSERT: ACT_S02_4 核准紀錄「核准範圍」缺少或空白時結束碼為 2，且輸出指出欄位名稱
        self._check_missing_field("scope")

    def test_ACT_S02_5_orphan_id_in_manifest(self):
        manifest = MANIFEST + [
            ("INV_S09_9", "test_fixture.InvTests::test_INV_S09_9_ok", "tests/test_fixture.py")]
        fx = make(self, manifest)
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S02_5 測試清單有規格沒有的案例 ID 時失敗
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        # AC-ASSERT: ACT_S02_5 該 ID 標孤兒 ID
        self.assertTrue(lines_with(proc.stdout, "INV_S09_9", "孤兒 ID"), proc.stdout)

    def test_ACT_S02_6_read_only_without_report(self):
        fx = make(self)
        before = tree_listing(fx.root)
        proc = fx.ac("--coverage-only")
        self.assertEqual(proc.returncode, 0, output_of(proc))
        after = tree_listing(fx.root)
        # AC-ASSERT: ACT_S02_6 執行前後工作目錄的檔案清單完全相同
        self.assertEqual(after, before)
        # AC-ASSERT: ACT_S02_6 沒有建立 .scratch/
        self.assertNotIn(".scratch", after)
        self.assertTrue(proc.stdout.strip(), "結果應輸出到 stdout")


if __name__ == "__main__":
    unittest.main()
