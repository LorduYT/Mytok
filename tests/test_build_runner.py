import contextlib
import io
import json
import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "scripts"))
from run_build import run


class BuildRunnerTests(unittest.TestCase):
    def test_build_failure_is_preserved_and_report_contains_error_and_stage(self):
        with tempfile.TemporaryDirectory() as directory, contextlib.redirect_stdout(io.StringIO()):
            command = [sys.executable, "-c", "import sys; print('BUILD_STAGE: compile fixture.m'); print('fixture.m:1: error: synthetic error', file=sys.stderr); sys.exit(7)"]
            self.assertEqual(run(command, directory), 7)
            report = (pathlib.Path(directory) / "build/build-diagnostic.txt").read_text(encoding="utf-8")
            self.assertIn("Build status: FAILED", report)
            self.assertIn("Last stage: compile fixture.m", report)
            self.assertIn("synthetic error", report)

    def test_report_only_does_not_claim_build_success(self):
        with tempfile.TemporaryDirectory() as directory, contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(run([sys.executable, "-c", "raise SystemExit(4)"], directory, True), 0)
            value = json.loads((pathlib.Path(directory) / "build/build-diagnostic.json").read_text())
            self.assertEqual(value["build_status"], "FAILED")
            self.assertEqual(value["exit_code"], 4)
            self.assertTrue(value["report_only"])

    def test_success_is_saved(self):
        with tempfile.TemporaryDirectory() as directory, contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(run([sys.executable, "-c", "print('synthetic successful command')"], directory), 0)
            report = (pathlib.Path(directory) / "build/build-diagnostic.txt").read_text(encoding="utf-8")
            self.assertIn("Build status: OK", report)

    def test_missing_executable_creates_failure_report(self):
        with tempfile.TemporaryDirectory() as directory, contextlib.redirect_stdout(io.StringIO()):
            missing = str(pathlib.Path(directory) / "missing-build-program")
            self.assertEqual(run([missing], directory), 127)
            report = (pathlib.Path(directory) / "build/build-diagnostic.txt").read_text(encoding="utf-8")
            self.assertIn("Could not start build command", report)


if __name__ == "__main__":
    unittest.main()
