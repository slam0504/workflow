"""Regression checks for evidence binding and the local parallel test runner."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / "bdd-acceptance/tools"
sys.path[:0] = [str(TOOLS), str(TOOLS / "tests")]
try:
    import ac_trace as ac
    from helpers import FixtureProject, stage_with_red
finally:
    del sys.path[:2]


class BindingTests(unittest.TestCase):
    def setUp(self):
        cid = "INV_S01_1"
        manifest = [(cid, f"{name}.Tests::test_{name}", f"tests/{name}.py") for name in ("a", "b")]
        self.fx = fx = FixtureProject(self, [{"id": cid}], manifest)
        path, self.red_head, self.head = stage_with_red(fx)
        spec = ac.parse_spec(fx.spec_path)
        self.ctx = ac.Context(fx.root, spec, ac.parse_approval(fx.approval_path),
                              ac.parse_manifest(fx.root / "manifest.md"), None,
                              spec_repo=fx.root, fingerprints=ac.fingerprints(spec))
        self.red = ac.load_red_evidence(path)

    def bind(self):
        return ac.bind_red_evidence(self.ctx, [("red", self.red)])

    def test_reuse_is_local_and_diffs_stay_per_source(self):
        with patch.object(ac, "_git", wraps=ac._git) as git:
            for _ in range(2):
                git.reset_mock()
                findings, notes, adopted = self.bind()
                self.assertEqual(findings, [])
                self.assertEqual(len(adopted), 2)
                self.assertEqual(notes.count("    無差異"), 2)
                calls = [c.args[1:] for c in git.call_args_list]
                self.assertEqual([c for c in calls if c[0] == "merge-base"],
                                 [("merge-base", "--is-ancestor", self.red_head, self.head)])
                self.assertEqual([c[-1] for c in calls if c[0] == "diff"],
                                 [r.source for r in self.ctx.manifest])
        self.fx.remove_loose_object(self.red["spec_hash"])
        findings, _, adopted = self.bind()
        self.assertTrue(findings)
        self.assertFalse(adopted)

    def test_squash_history_read_once_for_two_files(self):
        self.fx.squash_into_integration(self.head, self.head)
        with patch.object(ac, "_git", wraps=ac._git) as git:
            findings, _, adopted = self.bind()
        self.assertEqual(findings, [])
        self.assertEqual(len(adopted), 2)
        logs = [c.args for c in git.call_args_list if c.args[1] == "log" and "-1" not in c.args]
        self.assertEqual([cmd[-1] for cmd in logs], [self.fx.head()])

    def check_mutation(self, mutate):
        raw = ac._git

        def changed(root, *args, **kwargs):
            result = raw(root, *args, **kwargs)
            if args[0] == "diff" and args[-1] == "tests/b.py":
                mutate()
            return result

        with patch.object(ac, "_git", changed):
            findings, notes, adopted = self.bind()
        self.assertTrue(any(f.fatal and f.code == "red-evidence-git-error" for f in findings))
        self.assertFalse(notes or adopted)

    def test_changed_head_invalidates_binding(self):
        self.fx.write("change", "moved")
        self.check_mutation(lambda: self.fx.commit("test: move HEAD"))

    def test_disappearing_object_invalidates_binding(self):
        self.check_mutation(lambda: self.fx.remove_loose_object(self.red_head))

    def test_spec_read_error_survives_duplicate_report(self):
        raw = subprocess.run
        for failure in ("launch", "exit"):
            with self.subTest(failure=failure):
                attempts = []

                def transient(cmd, **kwargs):
                    if cmd[-3:] == ["cat-file", "blob", self.red["spec_hash"]]:
                        attempts.append(cmd)
                        if len(attempts) == 1:
                            if failure == "launch":
                                raise OSError("temporary blob read failure")
                            return subprocess.CompletedProcess(cmd, 128, b"", b"temporary blob read failure")
                    return raw(cmd, **kwargs)

                with patch.object(subprocess, "run", transient):
                    findings, notes, adopted = ac.bind_red_evidence(
                        self.ctx, [("one", self.red), ("two", dict(self.red))])
                self.assertTrue(attempts)
                self.assertTrue(any(f.fatal and f.code == "red-evidence-git-error"
                                    and "temporary blob read failure" in f.detail for f in findings), findings)
                self.assertFalse(notes or adopted)
                findings, _, adopted = self.bind()
                self.assertEqual(findings, [])
                self.assertEqual(len(adopted), 2)

    def test_transient_error_is_fatal_and_not_reused(self):
        raw, attempts = ac._git, []

        def transient(root, *args, **kwargs):
            if args[0] == "merge-base":
                attempts.append(args)
                if len(attempts) == 1:
                    return 128, "", "temporary git failure"
            return raw(root, *args, **kwargs)

        with patch.object(ac, "_git", transient):
            findings, _, _ = self.bind()
        self.assertEqual(len(attempts), 2)
        self.assertTrue(any(f.fatal and "temporary git failure" in f.detail for f in findings))


@unittest.skipUnless(Path("/bin/bash").is_file(), "local Bash runner")
class ParallelTests(unittest.TestCase):
    def test_all_outputs_and_errors_survive_a_failed_worker(self):
        with tempfile.TemporaryDirectory(dir=os.environ.get("WORKFLOW_TEST_TMP") or ROOT) as tmp:
            d = Path(tmp)
            (d / "tests").mkdir()
            shutil.copy(ROOT / "tests/scan-quiet.sh", d / "tests")
            bodies = ["echo first; echo details >&2; exit 7", "echo 'bad substitution' >&2",
                      "echo 'Summary: 1 passed, 0 failed (EXPECTED=2)'", "echo last; exit 9"]
            names = []
            for i, body in enumerate(bodies):
                names.append(f"tests/suite {i}.sh")
                (d / names[-1]).write_text(body + "\n", encoding="utf-8")
            run = subprocess.run([sys.executable, str(ROOT / "tests/run_parallel.py"), "suites", *names],
                                 cwd=d, text=True, capture_output=True)
            self.assertEqual(run.returncode, 1, run.stderr)
            for text in ("first", "last", "EXPECTED=2"):
                self.assertIn(text, run.stdout)
            for text in ("details", "exit 7", "exit 9", "quiet-error", "assertion count"):
                self.assertIn(text, run.stderr)
