import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
MATH = REPO / "shell" / "services" / "net" / "NetworkMath.js"
SERVICE = REPO / "shell" / "services" / "net" / "NetworkService.qml"


def run_math(expr):
    lines = MATH.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    script = (
        "const NetworkMath = (() => {\n" + "\n".join(lines) + "\n"
        "return {wifiStrengthIcon, wifiIconName, describeDevice, describeWifiNetwork, describeProfile, describeWiredNetwork, resolveNativeNetwork, isPskSecurity, profileSnapshot, validIpv4, normalizedDns, utf8Length, profileMatchesExpected}; })();\n"
        "const {wifiStrengthIcon, wifiIconName, describeDevice, describeWifiNetwork, describeProfile, describeWiredNetwork, resolveNativeNetwork, isPskSecurity, profileSnapshot, validIpv4, normalizedDns, utf8Length, profileMatchesExpected} = NetworkMath;\n"
        + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


ENUMS = """
const WifiSecurityType = {Open: 0, Owe: 1, WpaPsk: 2, Wpa2Psk: 3, Sae: 4, toString: v => ["open", "owe", "wpa", "wpa2", "sae"][v] || "unknown"};
const ConnectionState = {toString: v => ["unknown", "activating", "activated", "deactivating", "down"][v] || "state" + v};
const DeviceType = {Wifi: 1, Wired: 2};
const enums = {wifiType: DeviceType.Wifi, wiredType: DeviceType.Wired, connectionState: ConnectionState, wifiSecurity: WifiSecurityType};
const wiredEnums = {wifiType: DeviceType.Wifi, wiredType: DeviceType.Wired, connectionState: ConnectionState, wifiSecurity: WifiSecurityType};
"""


class NetworkMathTest(unittest.TestCase):
    def test_icons_devices_and_enum_descriptions(self):
        out = run_math(ENUMS + """
const wifiDevice = {type: 1, name: "wlan0", address: "aa", connected: true, state: 2, nmManaged: true, autoconnect: false, hasLink: true, linkSpeed: 1000, network: {name: "wired-net", state: 2}};
const wiredDevice = {type: 2, name: "eth0", address: "bb", connected: true, state: 2, nmManaged: true, autoconnect: true, hasLink: true, linkSpeed: 2500, network: {name: "Ethernet", state: 2}};
const network = {
  name: "Cafe", signalStrength: 0.78, security: 3, known: true, connected: true, state: 2,
  stateChanging: true, nmSettings: [{uuid: "u1", id: "Cafe", read: () => ({connection: {autoconnect: false}, ipv4: {method: "manual", "ignore-auto-dns": true, "dns-data": ["1.1.1.1"]}})}]
};
const state = {passwordRequestSsid: "Cafe", passwordRequestDeviceName: "wlan0"};
const noPassword = {passwordRequestSsid: "Cafe", passwordRequestDeviceName: "other"};
console.log(JSON.stringify({
  strengths: [0, 17, 18, 33, 34, 50, 51, 67, 68, 83, 84, 100].map(wifiStrengthIcon),
  icons: [
    wifiIconName("lan", {wiredConnected: true}),
    wifiIconName("", {wiredConnected: true}),
    wifiIconName("lan", {wiredConnected: false, available: false, wifiEnabled: true}),
    wifiIconName("lan", {wiredConnected: false, available: true, wifiEnabled: false}),
    wifiIconName("lan", {wiredConnected: false, available: true, wifiEnabled: true, wifiConnecting: true}),
    wifiIconName("lan", {wiredConnected: false, available: true, wifiEnabled: true, wifiConnected: false}),
    wifiIconName("lan", {wiredConnected: false, available: true, wifiEnabled: true, wifiConnected: true, limitedConnectivity: true, signalStrength: 90}),
    wifiIconName("lan", {wiredConnected: false, available: true, wifiEnabled: true, wifiConnected: true, signalStrength: 60})
  ],
  deviceNull: describeDevice(null, enums),
  wifiDevice: describeDevice(wifiDevice, enums),
  wiredDevice: describeDevice(wiredDevice, enums),
  unknownDevice: describeDevice({type: 9, name: "x"}, enums),
  wifiNetwork: describeWifiNetwork(wifiDevice, network, state, enums),
  wifiNoPassword: describeWifiNetwork(wifiDevice, network, noPassword, enums).askingPassword,
  wiredNetwork: describeWiredNetwork(Object.assign({}, wiredDevice, {name: ""}), {name: "", connected: true, known: false, state: 2}, text => "T:" + text, {connectionState: ConnectionState}),
  profile: describeProfile(network.nmSettings[0], network, wifiDevice, "wifi", enums),
  psk: [isPskSecurity(2, WifiSecurityType), isPskSecurity(3, WifiSecurityType), isPskSecurity(4, WifiSecurityType), isPskSecurity(0, WifiSecurityType)]
}));
""")
        self.assertEqual(out["strengths"], [
            "signal_wifi_0_bar", "signal_wifi_0_bar", "network_wifi_1_bar", "network_wifi_1_bar",
            "network_wifi_2_bar", "network_wifi_2_bar", "network_wifi_3_bar", "network_wifi_3_bar",
            "network_wifi", "network_wifi", "signal_wifi_4_bar", "signal_wifi_4_bar",
        ])
        self.assertEqual(out["icons"], [
            "lan", "lan", "signal_wifi_off", "signal_wifi_off",
            "signal_wifi_statusbar_not_connected", "wifi_find", "signal_wifi_bad", "network_wifi_3_bar",
        ])
        self.assertEqual(out["deviceNull"], {})
        self.assertEqual(out["wifiDevice"]["type"], "wifi")
        self.assertTrue(out["wifiDevice"]["connected"])
        self.assertEqual(out["wifiDevice"]["state"], "activated")
        self.assertEqual(out["wifiDevice"]["linkSpeed"], 0)
        self.assertIsNone(out["wifiDevice"]["nativeNetwork"])
        self.assertEqual(out["wiredDevice"]["type"], "wired")
        self.assertEqual(out["wiredDevice"]["linkSpeed"], 2500)
        self.assertTrue(out["wiredDevice"]["hasLink"])
        self.assertEqual(out["unknownDevice"]["type"], "unknown")
        self.assertEqual(out["wifiNetwork"]["strength"], 78)
        self.assertEqual(out["wifiNetwork"]["security"], "wpa2")
        self.assertTrue(out["wifiNetwork"]["isSecure"])
        self.assertTrue(out["wifiNetwork"]["askingPassword"])
        self.assertFalse(out["wifiNoPassword"])
        self.assertEqual(out["wifiNetwork"]["profiles"][0]["autoconnect"], False)
        self.assertTrue(out["wifiNetwork"]["profiles"][0]["customDns"])
        self.assertEqual(out["wiredNetwork"]["name"], "T:Wired network")
        self.assertEqual(out["wiredNetwork"]["state"], "activated")
        self.assertEqual(out["profile"]["security"], "wpa2")
        self.assertTrue(out["profile"]["isSecure"])
        self.assertEqual(out["profile"]["ipv4Method"], "manual")
        self.assertEqual(out["psk"], [True, True, True, False])

    def test_resolution_snapshot_validation_and_dns(self):
        out = run_math(ENUMS + """
const wired = [{name: "eth0", network: {name: "lan"}}, {name: "eth1", network: {name: "lan2"}}];
const wifi = [{name: "wlan0", networks: {values: [{name: "Cafe"}, {name: "Home"}]}}];
const base = {
  connection: {autoconnect: false},
  ipv4: {method: "auto", "ignore-auto-dns": true, "address-data": [{address: "192.168.1.50", prefix: 24}], "dns-data": ["1.1.1.1", "8.8.8.8"], gateway: "192.168.1.1"}
};
const legacy = {
  connection: {},
  ipv4: {method: "manual", addresses: [[838969536, 24]], dns: [134744072], gateway: "10.0.0.1"}
};
const settings = map => ({uuid: "u", id: "id", read: () => map});
const uintToIpv4 = v => [v & 255, (v >>> 8) & 255, (v >>> 16) & 255, (v >>> 24) & 255].join(".");
const snapshot = profileSnapshot({nativeSettings: settings(base)}, uintToIpv4);
const legacySnap = profileSnapshot({nativeSettings: settings(legacy)}, uintToIpv4);
console.log(JSON.stringify({
  wiredResolve: [resolveNativeNetwork({type: "wired", deviceName: "eth1"}, wired, wifi), resolveNativeNetwork({type: "wired", deviceName: "missing"}, wired, wifi)],
  wifiResolve: [resolveNativeNetwork({type: "wifi", ssid: "Home", deviceName: "wlan0"}, wired, wifi).name, resolveNativeNetwork({ssid: "Cafe"}, wired, wifi).name, resolveNativeNetwork({type: "wifi", ssid: "Nope"}, wired, wifi)],
  nullResolve: resolveNativeNetwork(null, wired, wifi),
  snapshot,
  legacySnap,
  emptySnapshot: profileSnapshot({}, uintToIpv4),
  valid: ["1.2.3.4", "255.255.255.255", "1.2.3", "1.2.3.999", "", "a.b.c.d"].map(validIpv4),
  dns: normalizedDns(" 1.1.1.1, 8.8.8.8   9.9.9.9 "),
  emptyDns: normalizedDns(""),
  utf8: [utf8Length("abc"), utf8Length("天气"), utf8Length(""), utf8Length("é")],
  matches: [
    profileMatchesExpected(settings(base), {method: "auto-dns", address: "192.168.1.50/24", gateway: "192.168.1.1", dns: "1.1.1.1,8.8.8.8", autoconnect: false}, uintToIpv4, normalizedDns),
    profileMatchesExpected(settings(base), {method: "auto", address: "192.168.1.50/24", gateway: "192.168.1.1", dns: "1.1.1.1,8.8.8.8", autoconnect: false}, uintToIpv4, normalizedDns)
  ]
}));
""")
        self.assertEqual(out["wiredResolve"], [{"name": "lan2"}, None])
        self.assertEqual(out["wifiResolve"], ["Home", "Cafe", None])
        self.assertIsNone(out["nullResolve"])
        self.assertEqual(out["snapshot"], {
            "method": "auto-dns", "address": "192.168.1.50/24",
            "gateway": "192.168.1.1", "dns": "1.1.1.1, 8.8.8.8",
            "ignoreAutoDns": True, "autoconnect": False,
        })
        self.assertEqual(out["legacySnap"], {
            "method": "manual", "address": "192.168.1.50/24",
            "gateway": "10.0.0.1", "dns": "8.8.8.8",
            "ignoreAutoDns": False, "autoconnect": True,
        })
        self.assertIsNone(out["emptySnapshot"])
        self.assertEqual(out["valid"], [True, True, False, False, False, False])
        self.assertEqual(out["dns"], ["1.1.1.1", "8.8.8.8", "9.9.9.9"])
        self.assertEqual(out["emptyDns"], [])
        self.assertEqual(out["utf8"], [3, 6, 0, 2])
        self.assertEqual(out["matches"], [True, False])

    def test_service_delegates_and_keeps_ipv4_contract(self):
        service = SERVICE.read_text(encoding="utf-8")
        self.assertIn('import "NetworkMath.js" as NetworkMath', service)
        for call in (
            "return NetworkMath.wifiStrengthIcon(strength);",
            "return NetworkMath.wifiIconName(wiredIcon, {",
            "return NetworkMath.describeDevice(device, {",
            "return NetworkMath.describeWifiNetwork(device, network, {",
            "return NetworkMath.describeProfile(settings, network, device, type, {",
            "return NetworkMath.describeWiredNetwork(device, network, text => I18n.tr(text), {",
            "return NetworkMath.resolveNativeNetwork(network, root._nativeWiredDevices, root._nativeWifiDevices);",
            "return NetworkMath.isPskSecurity(securityType, WifiSecurityType);",
            "return NetworkMath.profileSnapshot(profile, value => root._uintToIpv4(value));",
            "return NetworkMath.profileMatchesExpected(settings, expected, value => root._uintToIpv4(value), value => root._normalizedDns(value));",
        ):
            self.assertIn(call, service)
        self.assertIn("function _ipv4ToUint(address) {", service)
        self.assertIn("function _uintToIpv4(value) {", service)


if __name__ == "__main__":
    unittest.main()
