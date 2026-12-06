import unittest

from helpers import (FixtureProject, JUNIT_SAMPLES, lines_with, output_of,
                     result_of)

CASES = [{"id": "INV_S01_1"}, {"id": "INV_S01_2"}, {"id": "INV_S01_3"}]

# 各樣本的測試識別（classname::name），依樣本檔實際內容，見 fixtures/junit/SOURCES.md
SAMPLE_IDS = {
    "pytest.xml": [
        "tests.test_inv.TestInvoice::test_INV_S01_1_pass",
        "tests.test_inv.TestInvoice::test_INV_S01_2_fail",
        "tests.test_inv.TestInvoice::test_INV_S01_3_skip"],
    "phpunit.xml": [
        "Tests.InvoiceTest::testINV_S01_1_pass",
        "Tests.InvoiceTest::testINV_S01_2_fail",
        "Tests.InvoiceTest::testINV_S01_3_skip"],
    "jest.xml": [
        "Invoice INV_S01_1 pass::Invoice INV_S01_1 pass",
        "Invoice INV_S01_2 fail::Invoice INV_S01_2 fail",
        "Invoice INV_S01_3 skip::Invoice INV_S01_3 skip"],
    "go.xml": [
        "example.com/inv::TestINV_S01_1_Pass",
        "example.com/inv::TestINV_S01_2_Fail",
        "example.com/inv::TestINV_S01_3_Skip"],
}


class FormatTests(unittest.TestCase):
    def check_sample(self, sample):
        ids = SAMPLE_IDS[sample]
        manifest = [("INV_S01_%d" % (i + 1), tid, "tests/test_fixture.py")
                    for i, tid in enumerate(ids)]
        fx = FixtureProject(self, CASES, manifest)
        cmd = fx.cmd(copy_samples=[str(JUNIT_SAMPLES / sample)], exit_code=1)
        proc = fx.ac("--run", "--regression", "--cmd", cmd)
        out = proc.stdout
        # 三個案例都有逐筆結果，沒有被誤判為「未執行」或「未登記」
        self.assertEqual(proc.returncode, 1, output_of(proc))
        self.assertFalse(lines_with(out, "未執行"), out)
        self.assertFalse(lines_with(out, "未登記"), out)
        # 通過的測試辨識為通過
        passed = [ln for ln in lines_with(out, "INV_S01_1", "通過")
                  if not any(w in ln for w in ("未通過", "失敗", "skip", "Skip"))]
        self.assertTrue(passed, out)
        # 失敗的測試辨識為失敗
        self.assertTrue(lines_with(out, "INV_S01_2", "失敗"), out)
        # skip 的測試辨識為 skip
        self.assertTrue([ln for ln in out.splitlines()
                         if "INV_S01_3" in ln and "skip" in ln.lower()], out)
        self.assertEqual(result_of(proc), "結論：不通過")

    def test_ACT_S11_1_pytest_sample(self):
        # AC-ASSERT: ACT_S11_1 pytest 樣本中通過、失敗、skip 的測試分別辨識為通過、失敗、skip
        self.check_sample("pytest.xml")

    def test_ACT_S11_2_phpunit_sample_nested_testsuite(self):
        # AC-ASSERT: ACT_S11_2 phpunit（巢狀 testsuite） 樣本中通過、失敗、skip 的測試分別辨識為通過、失敗、skip
        self.check_sample("phpunit.xml")

    def test_ACT_S11_3_jest_sample(self):
        # AC-ASSERT: ACT_S11_3 jest 樣本中通過、失敗、skip 的測試分別辨識為通過、失敗、skip
        self.check_sample("jest.xml")

    def test_ACT_S11_4_go_sample(self):
        # AC-ASSERT: ACT_S11_4 go 樣本中通過、失敗、skip 的測試分別辨識為通過、失敗、skip
        self.check_sample("go.xml")


if __name__ == "__main__":
    unittest.main()
