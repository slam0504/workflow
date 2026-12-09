import unittest


class FailOnlyTests(unittest.TestCase):
    def test_pass(self):
        self.assertTrue(True)

    def test_fail(self):
        self.fail("demo failure only")
