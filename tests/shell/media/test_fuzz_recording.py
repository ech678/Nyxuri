import subprocess
import sys
import time
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

ROOT = REPO_ROOT
SHELL = ROOT / "shell"


class ProcessMatchHelperTest(unittest.TestCase):
    def test_exact_argument_match_handles_regex_characters(self):
        helper = SHELL / "scripts" / "system" / "process-match.py"
        marker = "/tmp/nyxuri+clip[1].mp4"
        child = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(5)", marker])
        try:
            time.sleep(0.2)
            match = subprocess.run([sys.executable, str(helper), "python3", marker], capture_output=True, text=True, timeout=10)
            self.assertEqual(match.returncode, 0)
            wrong = subprocess.run([sys.executable, str(helper), "python3", "/tmp/nyxuri+clip1.mp4"], capture_output=True, text=True, timeout=10)
            self.assertEqual(wrong.returncode, 1)
            wrong_name = subprocess.run([sys.executable, str(helper), "wf-recorder", marker], capture_output=True, text=True, timeout=10)
            self.assertEqual(wrong_name.returncode, 1)
        finally:
            child.terminate()
            child.wait(timeout=10)


class RecordingRegressionTest(unittest.TestCase):
    def read(self, relative):
        return (SHELL / relative).read_text(encoding="utf-8")

    def test_recording_state_machine_guards(self):
        video = self.read("services/media/RecordingService.qml")
        self.assertIn("function handleRecorderExit(exitCode)", video)
        self.assertIn("function beginOutputCheck(kind, path)", video)
        self.assertIn("outputCheck", video)
        self.assertIn("process-match.py", video)
        self.assertIn("_discard", video)
        self.assertNotIn("settleAfterExit()", video)
        self.assertNotIn("gifProbe", video)
        audio = self.read("services/media/AudioRecordingService.qml")
        self.assertIn("function handleRecorderExit(exitCode)", audio)
        self.assertIn("process-match.py", audio)
        self.assertNotIn("settleAfterExit()", audio)


if __name__ == "__main__":
    unittest.main()
