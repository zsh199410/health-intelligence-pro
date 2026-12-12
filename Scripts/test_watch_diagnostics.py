"""Fault-injection tests; these mocks are never delivered as simulator evidence."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parent


class WatchDiagnosticsTests(unittest.TestCase):
    def run_command(self, directory, command, timeout=3):
        return subprocess.run([sys.executable, str(ROOT / "watch_simulator_command.py"),
                               "--directory", directory, "--label", "fault", "--timeout", str(timeout),
                               "--", *command], capture_output=True, text=True)

    def test_raw_stderr_and_exit_code_are_not_lost(self):
        with tempfile.TemporaryDirectory() as directory:
            result = self.run_command(directory, [sys.executable, "-c", "import sys; print('FBSOpenApplicationErrorDomain: injected', file=sys.stderr); sys.exit(17)"])
            self.assertEqual(result.returncode, 17)
            self.assertIn("FBSOpenApplicationErrorDomain", result.stdout)
            self.assertEqual(json.loads((Path(directory) / "fault.json").read_text())["exitStatus"], 17)
            self.assertIn("injected", (Path(directory) / "fault.log").read_text())

    def test_hung_command_fails_with_evidence(self):
        with tempfile.TemporaryDirectory() as directory:
            result = self.run_command(directory, [sys.executable, "-c", "import time; print('before timeout', flush=True); time.sleep(10)"], timeout=0.1)
            self.assertEqual(result.returncode, 124)
            metadata = json.loads((Path(directory) / "fault.json").read_text())
            self.assertTrue(metadata["timedOut"])
            self.assertIn("before timeout", result.stdout)

    def test_capture_script_fails_first_launch_without_retry_and_collects(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            binary = root / "bin"; binary.mkdir()
            fake = binary / "xcrun"
            fake.write_text("""#!/usr/bin/env python3
import json, pathlib, sys
a = sys.argv[1:]
if a[:3] == ['simctl', 'list', 'devices']:
    print('-- watchOS 26.2 --\\n    Apple Watch Series 11 (42mm) (AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE) (Booted)')
elif a[:2] == ['simctl', 'launch']:
    print('FBSOpenApplicationErrorDomain: injected launch rejection', file=sys.stderr)
    sys.exit(17)
elif a[:2] == ['simctl', 'io']:
    pathlib.Path(a[-1]).write_text('unit-test placeholder, not a screenshot')
else:
    print('{}')
""")
            fake.chmod(0o755)
            xcode = binary / "xcodebuild"; xcode.write_text("#!/bin/sh\necho Xcode-test\n"); xcode.chmod(0o755)
            env = dict(os.environ, PATH=str(binary) + os.pathsep + os.environ["PATH"], HOME=str(root))
            output = root / "output"
            result = subprocess.run(["bash", str(ROOT / "capture_watch_screenshot.sh"), "mock.app", str(output)],
                                    env=env, capture_output=True, text=True, timeout=15)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("injected launch rejection", result.stdout)
            metadata = json.loads((output / "watch-diagnostics/launch-home.json").read_text())
            self.assertEqual(metadata["exitStatus"], 17)
            self.assertFalse((output / "watch-diagnostics/relaunch-home.json").exists())
            self.assertTrue((output / "watch-diagnostics/failure-logs.json").exists())
            self.assertFalse((output / "watch-manifest.json").exists())


if __name__ == "__main__":
    unittest.main()
