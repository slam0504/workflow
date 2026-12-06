import unittest


class MixedTests(unittest.TestCase):
    def test_pass(self):
        self.assertTrue(True)

    def test_fail(self):
        self.fail("demo failure\nsecond line")

    def test_error(self):
        raise ValueError("demo error")

    def test_skip(self):
        self.skipTest("AC-MISSING: demo token")
