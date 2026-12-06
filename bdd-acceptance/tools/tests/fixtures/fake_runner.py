"""測試用的假測試指令：依情境檔在 --out 目錄產生 JUnit 檔。只用標準函式庫。"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

DEFAULT_TYPES = {"failure": "AssertionError", "error": "RuntimeError"}


def build_xml(tests):
    suite = ET.Element("testsuite", name="fake", tests=str(len(tests)))
    for t in tests:
        case = ET.SubElement(suite, "testcase", classname=t["classname"], name=t["name"])
        result = t.get("result", "pass")
        message = t.get("message", "")
        if result in ("failure", "error"):
            ET.SubElement(
                case, result,
                type=t.get("type", DEFAULT_TYPES[result]),
                message=message or "demo %s" % result,
            ).text = "Traceback (fake)\n%s: %s" % (DEFAULT_TYPES[result], message)
        elif result == "skipped":
            ET.SubElement(case, "skipped", message=message)
    root = ET.Element("testsuites")
    root.append(suite)
    return ET.ElementTree(root)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--scenario", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    sc = json.loads(Path(args.scenario).read_text(encoding="utf-8"))
    out = Path(args.out)
    written = []

    if sc.get("echo_env"):
        with open(sc["echo_env"], "a", encoding="utf-8") as f:
            f.write(json.dumps({"AC_RUN_DIR": os.environ.get("AC_RUN_DIR"), "out": args.out}) + "\n")

    all_tests = []
    if sc.get("corrupt"):
        (out / "junit.xml").write_text("<testsuites><testsuite", encoding="utf-8")
        written.append(out / "junit.xml")
    elif not sc.get("no_junit"):
        groups = sc["files"] if "files" in sc else [sc.get("tests", [])]
        for i, tests in enumerate(groups, 1):
            name = "junit.xml" if "files" not in sc else "junit-%d.xml" % i
            build_xml(tests).write(str(out / name), encoding="utf-8", xml_declaration=True)
            written.append(out / name)
            all_tests.extend(tests)
    for sample in sc.get("copy_samples", []):
        dest = out / Path(sample).name
        shutil.copyfile(sample, dest)
        written.append(dest)

    if "mtime_offset" in sc:
        stamp = time.time() - sc["mtime_offset"]
        for p in written:
            os.utime(p, (stamp, stamp))

    if sc.get("data_sources"):
        run_dir = Path(os.environ.get("AC_RUN_DIR") or args.out)
        with open(run_dir / "data-sources.jsonl", "w", encoding="utf-8") as f:
            for row in sc["data_sources"]:
                f.write(json.dumps(row, ensure_ascii=False) + "\n")

    if sc.get("side_effect") == "commit":
        subprocess.run(
            ["git", "-c", "user.name=ac-test", "-c", "user.email=ac-test@example.invalid",
             "commit", "--allow-empty", "-q", "-m", "side effect"],
            check=True)
    elif sc.get("side_effect") == "untracked":
        Path("untracked-by-test.txt").write_text("left behind\n", encoding="utf-8")

    if "exit_code" in sc:
        code = sc["exit_code"]
    else:
        code = 1 if any(t.get("result") in ("failure", "error") for t in all_tests) else 0
    return code


if __name__ == "__main__":
    sys.exit(main())
