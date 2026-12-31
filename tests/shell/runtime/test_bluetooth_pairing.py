import os
import unittest
from tests.utils import REPO_ROOT as REPO_ROOT_PATH

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class BluetoothPairingContracts(unittest.TestCase):
    def test_agent_service(self):
        source = read("services/net/BluetoothPairingAgent.qml")
        for token in (
            "pragma Singleton",
            "NYXURI_BLUETOOTH_AGENT_CMD",
            "bluetoothctl",
            "stdinEnabled: true",
            "agentProcess.write(",
            "SplitParser",
            "Confirm passkey",
            "Enter passkey",
            "Enter PIN code",
            "Pairing successful",
            "function accept(",
            "function reject(",
            "function submitPasskey(",
            "function submitPin(",
            "Component.onDestruction",
        ):
            self.assertIn(token, source, "BluetoothPairingAgent missing " + token)

    def test_agent_starts_on_pair_operation(self):
        source = read("services/net/BluetoothPairingAgent.qml")
        self.assertIn("target: BluetoothService", source)
        self.assertIn('if (operation === "pair")', source)

    def test_prompt_window_and_host(self):
        prompt = read("plugins/bar/host/BluetoothPairingPrompt.qml")
        for token in (
            "PanelWindow",
            "BluetoothPairingAgent.promptActive",
            "BluetoothPairingAgent.requestLabel",
            "BluetoothPairingAgent.passkey",
            "BluetoothPairingAgent.submitPasskey(",
            "BluetoothPairingAgent.accept()",
            "BluetoothPairingAgent.reject()",
            "MouseArea",
            "M3.TextField",
        ):
            self.assertIn(token, prompt, "prompt window missing " + token)
        bar = read("plugins/bar/Bar.qml")
        self.assertIn("BluetoothPairingPrompt {}", bar)
        ipc = read("plugins/bar/host/BarIpc.qml")
        self.assertIn("BarIpc {", bar)
        self.assertIn('target: "bluetoothPairing"', ipc)
        for function in ("function start(", "function accept(", "function reject(", "function passkey(", "function pin("):
            self.assertIn(function, ipc)

    def test_settings_page_prompt(self):
        page = read("plugins/settings/pages/BluetoothPairingPage.qml")
        self.assertIn("BluetoothPairingAgent.promptActive", page)
        self.assertIn("BluetoothPairingAgent.submitPasskey", page)
        self.assertIn("onOperationStarted(operation)", page)


if __name__ == "__main__":
    unittest.main()
