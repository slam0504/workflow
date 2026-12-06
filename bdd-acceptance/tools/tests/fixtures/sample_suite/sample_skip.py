import unittest


class SkipTests(unittest.TestCase):
    def test_skip_one(self):
        self.skipTest("AC-MISSING: demo one")

    def test_skip_two(self):
        self.skipTest("AC-MISSING: demo two")
