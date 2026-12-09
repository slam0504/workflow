import unittest

from helpers import FixtureProject, edit_record, output_of, result_of

CASES = [{"id": "INV_S01_1"}, {"id": "INV_S01_2"}]
MANIFEST = [
    ("INV_S01_1", "test_fixture.InvTests::test_INV_S01_1_ok", "tests/test_fixture.py"),
    ("INV_S01_2", "test_fixture.InvTests::test_INV_S01_2_ok", "tests/test_fixture.py"),
]


def make(tc, **kwargs):
    return FixtureProject(tc, CASES, MANIFEST, record_format="table", **kwargs)


def _strip_fingerprint_table(path):
    text = path.read_text(encoding="utf-8")
    idx = text.index("## 指紋表")
    edit_record(path, text[idx:], "")


class ApprovalFormatTests(unittest.TestCase):
    def _assert_usage_error(self, proc):
        out = output_of(proc)
        self.assertEqual(proc.returncode, 2, out)
        self.assertNotIn("Traceback", proc.stderr)
        return out

    def test_ACT_S16_1_legacy_approval_rejected(self):
        fx = make(self)
        legacy = fx.approve("v1", [], record_format="legacy", file_name="legacy-v1.md")
        proc = fx.ac("--coverage-only", "--approval", legacy)
        # AC-ASSERT: ACT_S16_1 以舊格式核准紀錄作為目前核准紀錄時結束碼為 2 且訊息含需要新格式
        out = self._assert_usage_error(proc)
        self.assertIn("需要新格式", out)

    def test_ACT_S16_2_prev_field_without_fingerprint_table(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_1 | 案例 |", "| INV_S01_1 | 案例 v2 |")
        fx.commit("docs: v2 規格")
        v2 = fx.approve("v2", [])
        _strip_fingerprint_table(v2)
        updated = v2.read_text(encoding="utf-8")
        self.assertIn("- 前一版：", updated)
        self.assertNotIn("## 指紋表", updated)
        proc = fx.ac("--coverage-only", "--approval", v2)
        # AC-ASSERT: ACT_S16_2 核准紀錄有「前一版」欄卻沒有「指紋表」一節時結束碼為 2 且無 Traceback
        self._assert_usage_error(proc)

    def test_ACT_S16_3_duplicate_item_in_fingerprint_table(self):
        fx = make(self)
        row_prefix = "| INV_S01_1 |"
        lines = fx.approval_path.read_text(encoding="utf-8").splitlines()
        target = next(ln for ln in lines if ln.startswith(row_prefix))
        edit_record(fx.approval_path, target, target + "\n" + target)
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S16_3 指紋表同一項目出現兩列時結束碼為 2 且無 Traceback
        self._assert_usage_error(proc)

    def test_ACT_S16_3_invalid_status_in_fingerprint_table(self):
        fx = make(self)
        lines = fx.approval_path.read_text(encoding="utf-8").splitlines()
        target = next(ln for ln in lines if ln.startswith("| INV_S01_1 |"))
        edit_record(fx.approval_path, target, target.replace("| 有效 |", "| 待定 |", 1))
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S16_3 指紋表狀態不是有效或作廢時結束碼為 2 且無 Traceback
        self._assert_usage_error(proc)

    def test_ACT_S16_3_invalid_approved_in_format(self):
        fx = make(self)
        lines = fx.approval_path.read_text(encoding="utf-8").splitlines()
        target = next(ln for ln in lines if ln.startswith("| INV_S01_1 |"))
        edit_record(fx.approval_path, target, target.replace("| v1 |", "| r1 |", 1))
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S16_3 指紋表「核准於」不是 v<數字> 時結束碼為 2 且無 Traceback
        self._assert_usage_error(proc)

    def test_ACT_S16_3_approved_in_greater_than_record_version(self):
        fx = make(self)
        lines = fx.approval_path.read_text(encoding="utf-8").splitlines()
        target = next(ln for ln in lines if ln.startswith("| INV_S01_1 |"))
        edit_record(fx.approval_path, target, target.replace("| v1 |", "| v2 |", 1))
        proc = fx.ac("--coverage-only")
        # AC-ASSERT: ACT_S16_3 指紋表「核准於」大於本紀錄版本時結束碼為 2 且無 Traceback
        self._assert_usage_error(proc)

    def test_ACT_S16_4_v2_missing_prev_version(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_1 | 案例 |", "| INV_S01_1 | 案例 v2 |")
        fx.commit("docs: v2 規格")
        v2 = fx.approve("v2", [], prev_version=None)
        proc = fx.ac("--coverage-only", "--approval", v2)
        # AC-ASSERT: ACT_S16_4 v2 以後的紀錄缺「前一版」欄時結束碼為 2 且無 Traceback
        self._assert_usage_error(proc)

    def test_ACT_S16_4_v2_missing_or_empty_prev_hash(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_1 | 案例 |", "| INV_S01_1 | 案例 v2 |")
        fx.commit("docs: v2 規格")
        for idx, override in enumerate((None, ""), 1):
            v2 = fx.approve("v2", [], file_name="v2-bad-hash-%d.md" % idx, prev_hash=override)
            proc = fx.ac("--coverage-only", "--approval", v2)
            # AC-ASSERT: ACT_S16_4 v2 以後的紀錄缺「前一版雜湊」或值為空時各自結束碼為 2 且無 Traceback
            self._assert_usage_error(proc)

    def test_ACT_S16_4_v2_invalid_prev_hash(self):
        fx = make(self)
        fx.rewrite_spec("| INV_S01_1 | 案例 |", "| INV_S01_1 | 案例 v2 |")
        fx.commit("docs: v2 規格")
        for idx, bad_hash in enumerate(("1234567", "g" * 40), 1):
            v2 = fx.approve("v2", [], file_name="v2-nonhex-%d.md" % idx, prev_hash=bad_hash)
            proc = fx.ac("--coverage-only", "--approval", v2)
            # AC-ASSERT: ACT_S16_4 v2 以後的紀錄「前一版雜湊」不是 40 碼十六進位時結束碼為 2 且無 Traceback
            self._assert_usage_error(proc)

    def test_ACT_S16_5_invalid_spec_commit_hex(self):
        fx = make(self)
        for idx, bad_sha in enumerate(("1234567", "z" * 40), 1):
            bad = fx.approve("v1", [], file_name="bad-commit-%d.md" % idx, spec_commit=bad_sha)
            proc = fx.ac("--coverage-only", "--approval", bad)
            # AC-ASSERT: ACT_S16_5 「規格 commit」不是 40 碼十六進位時結束碼為 2 且無 Traceback
            self._assert_usage_error(proc)

    def test_ACT_S16_5_invalid_version_format(self):
        fx = make(self)
        for idx, bad_ver in enumerate(("r1", "v0"), 1):
            bad = fx.approve("v1", [], file_name="bad-ver-%d.md" % idx, version=bad_ver)
            proc = fx.ac("--coverage-only", "--approval", bad)
            # AC-ASSERT: ACT_S16_5 「版本」不是 v<數字> 時結束碼為 2 且無 Traceback
            self._assert_usage_error(proc)

    def test_ACT_S16_6_user_quote_missing_version(self):
        fx = make(self)
        sc7 = fx.head()[:7]
        bad = fx.approve(
            "v1", [], file_name="quote-no-v1.md",
            user_quote="「核准 v12，規格 commit %s」" % sc7,
        )
        proc = fx.ac("--coverage-only", "--approval", bad)
        # AC-ASSERT: ACT_S16_6 使用者原話含 v12 但缺少 v1 時失敗，標缺少版本號
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("缺少版本號", proc.stdout)

    def test_ACT_S16_6_user_quote_missing_spec_commit(self):
        fx = make(self)
        bad = fx.approve(
            "v1", [], file_name="quote-no-sha.md",
            user_quote="「核准 v1，未附規格 commit」",
        )
        proc = fx.ac("--coverage-only", "--approval", bad)
        # AC-ASSERT: ACT_S16_6 使用者原話缺少規格 commit 前 7 碼時失敗，標缺少規格 commit
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertEqual(result_of(proc), "結論：不通過")
        self.assertIn("缺少規格 commit", proc.stdout)


if __name__ == "__main__":
    unittest.main()
