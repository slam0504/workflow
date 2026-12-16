"""Bounded parallel steps for tests/run-all.sh. Run from the repository root."""
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

WORKERS = 4


def shellcheck_groups(paths):
    groups = [[] for _ in range(min(WORKERS, len(paths)))]
    sizes = [0] * len(groups)
    for size, path in sorted(((os.path.getsize(p), p) for p in paths), reverse=True):
        i = sizes.index(min(sizes))
        groups[i].append(path)
        sizes[i] += size
    return groups


def run(cmd):
    try:
        return subprocess.run(cmd, capture_output=True)
    except OSError as exc:
        return subprocess.CompletedProcess(cmd, 127, b"", os.fsencode(str(exc)) + b"\n")


def main(mode, paths):
    if not paths or mode not in ("shellcheck", "suites"):
        return 2
    if mode == "shellcheck":
        jobs = [["shellcheck", "-S", "warning", *group] for group in shellcheck_groups(paths)]
    else:
        bash = "bash" if os.name == "nt" else "/bin/bash"
        jobs = [[bash, "tests/scan-quiet.sh", bash, path] for path in paths]

    failed = False
    with ThreadPoolExecutor(max_workers=WORKERS) as pool:
        # Emit complete streams in input order, even after an earlier failure.
        for result in pool.map(run, jobs):
            if mode == "suites":
                print(f"--- Running {result.args[-1]} ---", flush=True)
            sys.stdout.buffer.write(result.stdout)
            sys.stdout.flush()
            sys.stderr.buffer.write(result.stderr)
            sys.stderr.flush()
            if result.returncode:
                print(f"FAIL (exit {result.returncode}): {result.args}", file=sys.stderr)
                failed = True
            elif mode == "suites":
                lines = result.stdout.splitlines()
                summary = re.fullmatch(rb"Summary: (\d+) passed, 0 failed \(EXPECTED=\1\)", lines[-1]) if lines else None
                count = sum(line.startswith(b"[PASS] ") for line in lines)
                if not summary or not count or count != int(summary[1]):
                    print(f"FAIL assertion count: {result.args[-1]} ({count})", file=sys.stderr)
                    failed = True
    return int(failed)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2:]))
