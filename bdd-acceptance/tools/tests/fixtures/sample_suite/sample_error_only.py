import unittest


class ErrorOnlyTests(unittest.TestCase):
    def test_pass(self):
        self.assertTrue(True)

    def test_error(self):
        raise ValueError("demo error only")
