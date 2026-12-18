import re
import subprocess
import unittest
from pathlib import Path

from tests.utils import TempEnv

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"


def read(relative):
    return (SHELL / relative).read_text(encoding="utf-8")


class ResidualNetworkUpdatesContracts(unittest.TestCase):
    def setUp(self):
        self._env = TempEnv()
        self._env.__enter__()

    def tearDown(self):
        self._env.__exit__(None, None, None)

    def test_ipv4_pack_unpack_roundtrip(self):
        source = read("services/NetworkService.qml")
        pack = re.search(r"    function _ipv4ToUint\(address\) \{.*?\n    \}", source, re.S).group(0)
        unpack = re.search(r"    function _uintToIpv4\(value\) \{.*?\n    \}", source, re.S).group(0)
        script = (
            pack + "\n" + unpack + "\n"
            + "const assert = require('assert');\n"
            + "assert.strictEqual(_ipv4ToUint('8.8.8.8'), 134744072);\n"
            + "assert.strictEqual(_ipv4ToUint('192.168.1.50'), 838969536);\n"
            + "assert.strictEqual(_uintToIpv4(134744072), '8.8.8.8');\n"
            + "assert.strictEqual(_uintToIpv4(838969536), '192.168.1.50');\n"
            + "assert.strictEqual(_ipv4ToUint('999.1.1.1'), 0);\n"
            + "assert.strictEqual(_ipv4ToUint('1.2.3'), 0);\n"
            + "console.log('ok');\n"
        )
        result = subprocess.run(["node", "-e", script], capture_output=True, text=True, timeout=20)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "ok")

    def test_add_wifi_validation_failure_clears_pending(self):
        source = read("services/NetworkService.qml")
        block = source[source.index("function addWifiNetwork"):]
        self.assertIn('root._finishAddWifi(false, null, I18n.tr("This network requires a valid Wi-Fi password"))', block)
        self.assertNotIn('root.addWifiFinished(false, null, I18n.tr("This network requires a valid Wi-Fi password"))', block)

    def test_network_manager_extras_preserves_ssid(self):
        source = read("services/NetworkManagerExtras.qml")
        self.assertIn('root._ssid = String(ssid || "");', source)
        self.assertNotIn('root._ssid = String(ssid || "").trim();', source)

    def test_application_action_command_is_guarded(self):
        source = read("services/ApplicationService.qml")
        self.assertIn("Array.isArray(action.command)", source)

    def test_updates_helper_failure_surfaces_error(self):
        source = read("services/UpdatesService.qml")
        finish = source[source.index("function finishAur"):source.index("Component.onCompleted:")]
        self.assertIn("if (exitCode !== -1 && exitCode !== 0 && exitCode !== 1 && exitCode !== 2)", finish)
        self.assertIn('root.errorMessage = I18n.tr("Update check failed");', finish)


if __name__ == "__main__":
    unittest.main()
