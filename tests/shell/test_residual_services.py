import re
import subprocess
import unittest
from pathlib import Path

from tests.utils import TempEnv

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"


def read(relative):
    return (SHELL / relative).read_text(encoding="utf-8")


class ResidualServicesContracts(unittest.TestCase):
    def setUp(self):
        self._env = TempEnv()
        self._env.__enter__()

    def tearDown(self):
        self._env.__exit__(None, None, None)

    def test_niri_read_errors_surface_from_json_failure(self):
        source = read("plugins/niri/NiriConfigBackend.qml")
        self.assertIn("if (!writing && (code !== 0 || response.error))", source)
        self.assertIn('root.readError = response.error || diagnostic.text.trim() || I18n.tr("Unable to check configuration");', source)
        self.assertIn("root.error = root.readError;", source)
        self.assertIn("else if (!writing && code === 0 && !response.error)", source)

    def test_bluetooth_resolution_stops_agent_and_queues_restart(self):
        source = read("services/BluetoothPairingAgent.qml")
        self.assertIn("function _resolvePairing(result, accepted)", source)
        self.assertIn("root._processExited", source)
        self.assertIn("root._startAfterExit", source)
        helper = source[source.index("function _resolvePairing"):source.index("function probe()")]
        self.assertIn("agentProcess.running = false;", helper)
        handlers = source[source.index("if (/Pairing successful"):source.index("Component.onCompleted:")]
        self.assertIn('root._resolvePairing("paired", true);', handlers)
        self.assertIn('root._resolvePairing("failed", false);', handlers)


if __name__ == "__main__":
    unittest.main()
