#!/usr/bin/env python3
"""以 Python 標準函式庫執行 unittest 並輸出 JUnit XML。

用法：junit_runner.py --out DIR [--pattern GLOB] START_DIR
在 DIR 寫 junit.xml；未執行任何測試、有任一 failure 或 error 時結束碼為 1，否則為 0。
單一檔案、只用標準函式庫，可被複製到其他位置執行。
"""
import argparse
import sys
import time
import traceback
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path


class JunitResult(unittest.TestResult):
    def __init__(self):
        super().__init__()
        self.records = []  # (classname, name, seconds, kind, type, message, text)
        self._started = {}

    @staticmethod
    def _split(test):
        parts = test.id().rsplit(".", 1)
        if len(parts) == 1:
            return "", parts[0]
        return parts[0], parts[1]

    def startTest(self, test):
        super().startTest(test)
        self._started[test.id()] = time.monotonic()

    def _add(self, test, kind, type_="", message="", text=""):
        classname, name = self._split(test)
        began = self._started.pop(test.id(), None)
        seconds = 0.0 if began is None else time.monotonic() - began
        self.records.append((classname, name, seconds, kind, type_, message, text))

    def _add_exc(self, test, kind, err):
        exc_type, exc, _tb = err
        lines = str(exc).splitlines()
        self._add(test, kind, exc_type.__name__, lines[0] if lines else "",
                  "".join(traceback.format_exception(*err)))

    def addSuccess(self, test):
        super().addSuccess(test)
        self._add(test, "pass")

    def addFailure(self, test, err):
        super().addFailure(test, err)
        self._add_exc(test, "failure", err)

    def addError(self, test, err):
        super().addError(test, err)
        self._add_exc(test, "error", err)

    def addSkip(self, test, reason):
        super().addSkip(test, reason)
        self._add(test, "skipped", message=reason)

    def addExpectedFailure(self, test, err):
        super().addExpectedFailure(test, err)
        self._add(test, "skipped", message="expected failure: " + err[0].__name__)

    def addUnexpectedSuccess(self, test):
        super().addUnexpectedSuccess(test)
        self._add(test, "failure", "UnexpectedSuccess", "unexpected success",
                  "unexpected success\n")

    def addSubTest(self, test, subtest, err):
        super().addSubTest(test, subtest, err)
        if err is not None:
            kind = "failure" if issubclass(err[0], test.failureException) else "error"
            self._add_exc(subtest, kind, err)


def build_xml(records):
    failures = sum(1 for r in records if r[3] == "failure")
    errors = sum(1 for r in records if r[3] == "error")
    skipped = sum(1 for r in records if r[3] == "skipped")
    total = sum(r[2] for r in records)
    suite = ET.Element("testsuite", {
        "name": "unittest", "tests": str(len(records)), "failures": str(failures),
        "errors": str(errors), "skipped": str(skipped), "time": "%.3f" % total})
    for classname, name, seconds, kind, type_, message, text in records:
        case = ET.SubElement(suite, "testcase", {
            "classname": classname, "name": name, "time": "%.3f" % seconds})
        if kind == "skipped":
            ET.SubElement(case, "skipped", {"message": message})
        elif kind in ("failure", "error"):
            el = ET.SubElement(case, kind, {"type": type_, "message": message})
            el.text = text
    return ET.ElementTree(ET.Element("testsuites")), suite


def main(argv=None):
    parser = argparse.ArgumentParser(description="執行 unittest 並輸出 JUnit XML")
    parser.add_argument("--out", required=True, help="輸出目錄（寫入 junit.xml）")
    parser.add_argument("--pattern", default="test*.py", help="測試檔 glob（預設 test*.py）")
    parser.add_argument("start_dir", help="測試探索的起始目錄")
    args = parser.parse_args(argv)

    start_dir = str(Path(args.start_dir).resolve())
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)

    suite = unittest.TestLoader().discover(start_dir, args.pattern, top_level_dir=start_dir)
    result = JunitResult()
    suite.run(result)

    tree, testsuite = build_xml(result.records)
    tree.getroot().append(testsuite)
    ET.indent(tree, space="  ")
    tree.write(str(out_dir / "junit.xml"), encoding="utf-8", xml_declaration=True)

    failed = len(result.failures) + len(result.errors) + len(result.unexpectedSuccesses)
    print("Ran %d tests: %d failure(s), %d error(s), %d skipped"
          % (len(result.records), sum(1 for r in result.records if r[3] == "failure"),
             sum(1 for r in result.records if r[3] == "error"), int(testsuite.get("skipped"))))
    return 1 if not result.testsRun or failed or any(r[3] in ("failure", "error") for r in result.records) else 0


if __name__ == "__main__":
    sys.exit(main())
