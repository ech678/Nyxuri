"""Unit tests for Nyxuri Shell lifecycle and side-effect auditor (audit-lifecycle.py)."""

import importlib.util
import os
import sys
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT, SHELL_DIR, TESTS_SHELL_DIR

# Load audit-lifecycle module dynamically
repo_root = REPO_ROOT
script_path = repo_root / "shell" / "scripts" / "dev" / "audit-lifecycle.py"
spec = importlib.util.spec_from_file_location("audit_lifecycle", script_path)
audit = importlib.util.module_from_spec(spec)
sys.modules["audit_lifecycle"] = audit
spec.loader.exec_module(audit)


class TestLifecycleAudit(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.shell_root = SHELL_DIR
        cls.fixtures_dir = TESTS_SHELL_DIR / "fixtures" / "lifecycle"

    def test_clean_fixture_passes(self):
        clean_file = self.fixtures_dir / "valid" / "CleanComponent.qml"
        self.assertTrue(clean_file.is_file(), f"Fixture missing: {clean_file}")
        violations = audit.check_file_violations(clean_file, self.shell_root, force=True)
        self.assertEqual(violations, [], f"Expected clean fixture to pass, got: {violations}")

    def test_life001_missing_owner(self):
        target = self.fixtures_dir / "invalid" / "life001_missing_owner.qml"
        violations = audit.check_file_violations(target, self.shell_root, force=True)
        codes = [v.code for v in violations]
        self.assertIn("LIFE001", codes)
        v = next(v for v in violations if v.code == "LIFE001")
        self.assertEqual(v.line_number, 8)
        self.assertIn("Missing resource owner", v.message)

    def test_life002_missing_teardown(self):
        target = self.fixtures_dir / "invalid" / "life002_missing_teardown.qml"
        violations = audit.check_file_violations(target, self.shell_root, force=True)
        codes = [v.code for v in violations]
        self.assertIn("LIFE002", codes)
        v = next(v for v in violations if v.code == "LIFE002")
        self.assertIn(v.line_number, (7, 14))
        self.assertIn("Missing destruction/teardown path", v.message)

    def test_life003_shared_sideeffects(self):
        target = self.fixtures_dir / "invalid" / "life003_shared_sideeffect.qml"
        violations = audit.check_file_violations(target, self.shell_root, force=True, is_shared_override=True)
        codes = [v.code for v in violations]
        self.assertIn("LIFE003", codes)
        life003_list = [v for v in violations if v.code == "LIFE003"]
        messages = " ".join(v.message for v in life003_list)
        self.assertIn("Process is prohibited in commons/ui/", messages)
        self.assertIn("importing services is prohibited in commons/ui/", messages)

    def test_life004_direct_exec(self):
        target = self.fixtures_dir / "invalid" / "life004_direct_exec.qml"
        violations = audit.check_file_violations(target, self.shell_root, force=True)
        codes = [v.code for v in violations]
        self.assertIn("LIFE004", codes)
        v = next(v for v in violations if v.code == "LIFE004")
        self.assertEqual(v.line_number, 8)
        self.assertIn("Direct external command", v.message)

    def test_life005_no_fallback(self):
        target = self.fixtures_dir / "invalid" / "life005_no_fallback.qml"
        violations = audit.check_file_violations(target, self.shell_root, force=True)
        codes = [v.code for v in violations]
        self.assertIn("LIFE005", codes)
        v = next(v for v in violations if v.code == "LIFE005")
        self.assertEqual(v.line_number, 2)
        self.assertIn("Optional dependency without fallback", v.message)

    def test_life006_visible_only(self):
        target = self.fixtures_dir / "invalid" / "life006_visible_only.qml"
        violations = audit.check_file_violations(target, self.shell_root, force=True)
        codes = [v.code for v in violations]
        self.assertIn("LIFE006", codes)
        v = next(v for v in violations if v.code == "LIFE006")
        self.assertEqual(v.line_number, 9)
        self.assertIn("Deactivation only via visible", v.message)

    def test_life008_ui_layer_io(self):
        target = self.fixtures_dir / "invalid" / "life008_ui_io.qml"
        violations = audit.check_file_violations(target, self.shell_root, force=True, ui_layer_override=True)
        codes = [v.code for v in violations]
        self.assertIn("LIFE008", codes)
        v = next(v for v in violations if v.code == "LIFE008")
        self.assertIn("UI-layer direct I/O", v.message)

    def test_life008_service_suffix_allowed(self):
        target = self.fixtures_dir / "valid" / "CleanService.qml"
        violations = audit.check_file_violations(target, self.shell_root, force=True, ui_layer_override=True)
        codes = [v.code for v in violations]
        self.assertNotIn("LIFE008", codes)

    def test_arch001_cross_domain(self):
        target = self.fixtures_dir / "invalid" / "arch001_cross_domain.qml"
        violations = audit.check_file_violations(
            target, self.shell_root, force=True, module_domain_override="launcher"
        )
        codes = [v.code for v in violations]
        self.assertIn("ARCH001", codes)
        v = next(v for v in violations if v.code == "ARCH001")
        self.assertEqual(v.line_number, 2)
        self.assertIn("Forbidden cross-domain import", v.message)
        self.assertIn("Domain 'launcher' cannot import domain 'settings'", v.message)

    def test_arch001_cross_domain_relative_form(self):
        # S0-2: plugins speak relative directory imports; the cross-domain
        # gate sees through the path form just the same.
        target = self.fixtures_dir / "invalid" / "arch001_cross_domain_relative.qml"
        violations = audit.check_file_violations(
            target, self.shell_root, force=True, module_domain_override="launcher"
        )
        codes = [v.code for v in violations]
        self.assertIn("ARCH001", codes)
        v = next(v for v in violations if v.code == "ARCH001")
        self.assertEqual(v.line_number, 2)
        self.assertIn("Domain 'launcher' cannot import domain 'settings'", v.message)

    def test_arch002_cross_domain_dynamic_load(self):
        target = self.fixtures_dir / "invalid" / "arch002_cross_domain_loader.qml"
        violations = audit.check_file_violations(
            target, self.shell_root, force=True, module_domain_override="launcher"
        )
        codes = [v.code for v in violations]
        self.assertIn("ARCH002", codes)
        v = next(v for v in violations if v.code == "ARCH002")
        self.assertEqual(v.line_number, 5)
        self.assertIn("Domain 'launcher' cannot load plugin domain 'settings'", v.message)

    def test_arch002_host_dynamic_load_is_rejected(self):
        target = self.fixtures_dir / "invalid" / "arch002_cross_domain_loader.qml"
        violations = audit.check_file_violations(target, self.shell_root, force=True)
        codes = [v.code for v in violations]
        self.assertIn("ARCH002", codes)
        v = next(v for v in violations if v.code == "ARCH002")
        self.assertIn("Host cannot load plugin domain 'settings'", v.message)

    def test_arch002_shared_layer_load_is_clean(self):
        target = self.fixtures_dir / "invalid" / "arch002_cross_domain_loader.qml"
        violations = audit.check_file_violations(
            target, self.shell_root, force=True, module_domain_override="settings"
        )
        codes = [v.code for v in violations]
        self.assertNotIn("ARCH002", codes)

    def test_excluded_paths(self):
        self.assertTrue(audit.is_path_excluded("references/clavis-15403b9/AppShell.qml"))
        self.assertTrue(audit.is_path_excluded("vendor/somelib/Module.qml"))
        self.assertTrue(audit.is_path_excluded("tests/fixtures/lifecycle/invalid/life001.qml"))
        self.assertTrue(audit.is_path_excluded("build/qml/Module.qml"))
        self.assertFalse(audit.is_path_excluded("services/system/SystemMonitorService.qml"))
        self.assertFalse(audit.is_path_excluded("plugins/bar/Bar.qml"))
        self.assertFalse(audit.is_path_excluded("ui/RippleButton.qml"))
        self.assertFalse(audit.is_path_excluded("services/I18nService.qml"))

        vendor_fixture = self.fixtures_dir / "excluded" / "vendor" / "IgnoredVendor.qml"
        violations = audit.check_file_violations(vendor_fixture, self.shell_root, force=False)
        self.assertEqual(violations, [], "Excluded vendor files must be ignored without force flag")

    def test_stable_sorting(self):
        v1 = audit.AuditViolation("LIFE002", "plugins/b.qml", 20, "msg2")
        v2 = audit.AuditViolation("LIFE001", "plugins/b.qml", 10, "msg1")
        v3 = audit.AuditViolation("LIFE004", "app/a.qml", 5, "msg0")
        sorted_list = sorted([v1, v2, v3], key=lambda v: v.to_tuple())
        self.assertEqual(sorted_list, [v3, v2, v1])

    def test_inventory_extraction(self):
        clean_file = self.fixtures_dir / "valid" / "CleanComponent.qml"
        entries = audit.build_inventory_entry(clean_file, self.shell_root)
        self.assertEqual(entries, [], "Fixtures are excluded from inventory")

        shell_root_file = self.shell_root / "shell.qml"
        entries = audit.build_inventory_entry(shell_root_file, self.shell_root)
        types = [e["resource_type"] for e in entries]
        self.assertNotIn("NativeConsumer", types)
        self.assertIn("IPC", types)

        i18n_service = self.shell_root / "services" / "I18nService.qml"
        i18n_entries = audit.build_inventory_entry(i18n_service, self.shell_root)
        i18n_types = [e["resource_type"] for e in i18n_entries]
        self.assertNotIn("NativeConsumer", i18n_types)

        gateway = self.shell_root / "services" / "ActionGateway.qml"
        gateway_entries = audit.build_inventory_entry(gateway, self.shell_root)
        gateway_types = [e["resource_type"] for e in gateway_entries]
        self.assertIn("ExternalCommand", gateway_types)

    def test_life007_catches_ternary_zero_interval(self):
        from tests.utils import TempEnv
        with TempEnv() as env:
            bad = env.home / "TernaryZeroTimer.qml"
            bad.write_text(
                "import QtQuick\nItem {\n"
                "    property bool urgent: false\n"
                "    Timer {\n"
                "        interval: urgent ? 0 : 1000\n"
                "        repeat: false\n"
                "    }\n"
                "}\n",
                encoding="utf-8",
            )
            violations = audit.check_file_violations(bad, env.home, force=True)
            self.assertIn("LIFE007", [v.code for v in violations])

            good = env.home / "PositiveTimer.qml"
            good.write_text(
                "import QtQuick\nItem {\n"
                "    Timer {\n"
                "        interval: Math.max(1, 500)\n"
                "        repeat: false\n"
                "    }\n"
                "}\n",
                encoding="utf-8",
            )
            violations_good = audit.check_file_violations(good, env.home, force=True)
            self.assertNotIn("LIFE007", [v.code for v in violations_good])

    def test_life009_dynamic_create_component_requires_destroy(self):
        from tests.utils import TempEnv
        with TempEnv() as env:
            bad = env.home / "LeakComponent.qml"
            bad.write_text(
                "import QtQuick\nItem {\n"
                "    function load(url) { return Qt.createComponent(url, Component.Asynchronous); }\n"
                "}\n",
                encoding="utf-8",
            )
            violations = audit.check_file_violations(bad, env.home, force=True)
            self.assertIn("LIFE009", [v.code for v in violations])

            good = env.home / "CleanComponentLoader.qml"
            good.write_text(
                "import QtQuick\nItem {\n"
                "    property var comp: null\n"
                "    function load(url) { comp = Qt.createComponent(url, Component.Asynchronous); }\n"
                "    Component.onDestruction: { if (comp) comp.destroy(); }\n"
                "}\n",
                encoding="utf-8",
            )
            violations_good = audit.check_file_violations(good, env.home, force=True)
            self.assertNotIn("LIFE009", [v.code for v in violations_good])


if __name__ == "__main__":
    unittest.main()
