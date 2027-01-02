"""Contract tests for Mango WM adaptation in Nyxuri."""

import os
import shutil
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

from nyxuri.system.env import get_env
from nyxuri.deploy.manifest import discover_deployable_apps, discover_optional_apps, load_manifest
from nyxuri.deploy.templates import render_templates
from tests.utils import TempEnv

_REPO = Path(__file__).resolve().parents[2]


class TestMangoAdaptation(unittest.TestCase):
    def setUp(self):
        self.ctx = TempEnv()
        self.ctx.__enter__()
        self.mango_src = _REPO / "plugins" / "mango"

    def tearDown(self):
        self.ctx.__exit__()

    def test_mango_config_syntax_valid(self):
        """Validate config.conf syntax with mango -p if mango binary is available."""
        if not shutil.which("mango"):
            self.skipTest("mango binary not installed")
        conf_path = self.mango_src / "config.conf"
        self.assertTrue(conf_path.is_file())
        res = subprocess.run(["mango", "-c", str(conf_path), "-p"], capture_output=True, text=True)
        self.assertEqual(res.returncode, 0, f"mango -p failed: {res.stderr}")
    def test_mango_manifest_contract(self):
        """Verify manifest.toml parameters for mango."""
        m = load_manifest(self.mango_src)
        self.assertEqual(m.id, "mango")
        self.assertEqual(m.packages_repo, ["mangowm"])
        self.assertEqual(m.packages_aur, [])
        self.assertEqual(m.label, "Mango WM")
        self.assertIn("monitors.conf", m.preserve)
        self.assertIn("noctalia.conf", m.preserve)
        self.assertIn("scripts/*.sh", m.chmod)
        self.assertEqual(m.form_reload, ["mmsg", "dispatch", "reload_config"])
        self.assertTrue(m.is_deployable)
        self.assertTrue(m.is_optional)

    def test_mango_dual_axis_discovery(self):
        """Mango must be both deployable (axis A) and optional (axis B)."""
        deployable = discover_deployable_apps()
        self.assertIn("mango", deployable)

        optional = discover_optional_apps()
        self.assertIn("mango", optional)

    def test_compositor_discovery_root_injection_and_registry_reset(self):
        import tempfile
        from nyxuri.system.compositors import COMPOSITORS, discover_compositors

        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw)
            faux = root / "faux"
            faux.mkdir()
            (faux / "manifest.toml").write_text(
                'schemaVersion = 1\nid = "faux"\ncategory = "compositor"\n'
                'kinds = ["config"]\n[forms]\nreload = ["faux", "reload"]\n',
                encoding="utf-8",
            )
            (faux / "config.conf").write_text("x\n", encoding="utf-8")
            found = discover_compositors(root=root)
            self.assertEqual(set(found), {"faux"})
            self.assertEqual(found["faux"].config_relpath, "faux/config.conf")
            self.assertEqual(found["faux"].reload_argv, ("faux", "reload"))
            with patch("nyxuri.system.compositors.discover_compositors", side_effect=lambda: found) as disco:
                COMPOSITORS.reset()
                self.assertEqual(set(COMPOSITORS), {"faux"})
                self.assertEqual(set(COMPOSITORS), {"faux"})
                self.assertEqual(disco.call_count, 1)
                COMPOSITORS.refresh()
                self.assertEqual(disco.call_count, 2)
            COMPOSITORS.reset()
            self.assertIn("niri", COMPOSITORS)

    def test_mango_portals_conf_exists_and_routes_wlr(self):
        """Verify mango-portals.conf configures wlr screencast/screenshot."""
        portal_conf = _REPO / "plugins" / "xdg-desktop-portal" / "mango-portals.conf"
        self.assertTrue(portal_conf.is_file())
        content = portal_conf.read_text(encoding="utf-8")
        self.assertIn("org.freedesktop.impl.portal.ScreenCast=wlr;", content)
        self.assertIn("org.freedesktop.impl.portal.Screenshot=wlr;", content)

    def test_mango_template_rendering(self):
        """Verify /home/user is replaced with target $HOME in config.conf."""
        env = get_env()
        dest_mango = env.config_dir / "mango"
        dest_mango.mkdir(parents=True, exist_ok=True)
        (dest_mango / "config.conf").write_text(
            "exec=/home/user/.config/mango/scripts/session-shell.sh\n",
            encoding="utf-8",
        )
        render_templates(only_app="mango")
        rendered = (dest_mango / "config.conf").read_text(encoding="utf-8")
        self.assertNotIn("/home/user", rendered)
        self.assertIn(str(env.home), rendered)

    def test_theme_sync_calls_mmsg_reload(self):
        """Theme sync should dispatch mmsg reload_config when mmsg is available."""
        from nyxuri.host.theme import sync

        calls = []

        def fake_timed_run(cmd, *args, **kwargs):
            calls.append(cmd)
            return subprocess.CompletedProcess(cmd, 0)

        def fake_which(cmd):
            if cmd == "mmsg":
                return "/usr/bin/mmsg"
            return None

        with patch("nyxuri.host.theme.timed_run", side_effect=fake_timed_run), \
             patch("nyxuri.host.theme.shutil.which", side_effect=fake_which), \
             patch.dict("os.environ", {"XDG_CURRENT_DESKTOP": "mango", "XDG_RUNTIME_DIR": str(self.ctx.home)}):
            sync("dark")

        self.assertIn(["mmsg", "dispatch", "reload_config"], calls)

    def test_doctor_detects_running_mango(self):
        """Doctor should report mango as OK when XDG_CURRENT_DESKTOP is mango."""
        from io import StringIO
        import contextlib
        import os
        from nyxuri.system import i18n
        from nyxuri.host.doctor import _check_compositor

        i18n.set_lang("zh")  # the assertion matches the zh copy; never ambient LANG
        buf = StringIO()
        with patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "mango"}), \
             contextlib.redirect_stdout(buf):
            _check_compositor(self.ctx.env)

        out = buf.getvalue()
        self.assertIn("mango", out)
        self.assertIn("正在运行", out)

    def test_detect_preferred_wm(self):
        """detect_preferred_wm returns running desktop or fallback."""
        import os
        from nyxuri.system.compositors import detect_preferred_wm

        with patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "mango"}):
            self.assertEqual(detect_preferred_wm(), "mango")

        with patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "niri"}):
            self.assertEqual(detect_preferred_wm(), "niri")

    def test_compositor_registry_contract(self):
        """S0-5: WM membership reads the registry, no scattered tuples.

        The registry is the single place that knows which compositors
        exist; doctor/menus/workflows must not re-hardcode the pair.
        Membership mirrors the compositor blueprints under plugins/.
        """
        import tomllib
        from nyxuri.system.compositors import (
            COMPOSITORS,
            MAIN_WM,
            get_compositor,
            portal_conf_name,
            session_wm,
        )

        blueprints = {
            data["id"]
            for m in _REPO.glob("plugins/*/manifest.toml")
            if (data := tomllib.loads(m.read_text(encoding="utf-8"))).get("category") == "compositor"
        }
        self.assertEqual(set(COMPOSITORS), blueprints)
        self.assertIn("niri", COMPOSITORS)
        self.assertIn("mango", COMPOSITORS)
        self.assertIn("umbriel", COMPOSITORS)
        self.assertEqual(MAIN_WM, "umbriel")
        # Reload argv: parameter arrays, niri speaks niri msg, mango mmsg.
        self.assertEqual(COMPOSITORS["niri"].reload_argv,
                         ("niri", "msg", "action", "load-config-file"))
        self.assertEqual(COMPOSITORS["mango"].reload_argv,
                         ("mmsg", "dispatch", "reload_config"))
        # Enriched registry facts: config_relpath, scripts_subpath, essential_scripts
        self.assertEqual(COMPOSITORS["niri"].config_relpath, "niri/config.kdl")
        self.assertEqual(COMPOSITORS["mango"].config_relpath, "mango/config.conf")
        self.assertEqual(COMPOSITORS["niri"].scripts_subpath, "niri/scripts")
        self.assertEqual(COMPOSITORS["mango"].scripts_subpath, "mango/scripts")
        self.assertTrue(COMPOSITORS["niri"].has_glow_support)
        self.assertFalse(COMPOSITORS["mango"].has_glow_support)
        self.assertIn("toggle-eyecare.sh", COMPOSITORS["niri"].essential_scripts)
        self.assertIn("mango-brightness.sh", COMPOSITORS["mango"].essential_scripts)
        self.assertNotIn("session-shell.sh", COMPOSITORS["niri"].essential_scripts)
        self.assertNotIn("session-shell.sh", COMPOSITORS["mango"].essential_scripts)
        self.assertEqual(COMPOSITORS["niri"].outputs_cmd, ("niri", "msg", "outputs"))
        self.assertEqual(COMPOSITORS["niri"].start_cmd, "niri-session")
        self.assertFalse(COMPOSITORS["niri"].main)
        self.assertTrue(COMPOSITORS["umbriel"].main)
        self.assertEqual(COMPOSITORS["umbriel"].start_cmd, "umbriel")
        self.assertEqual(COMPOSITORS["umbriel"].support, "official")
        self.assertEqual(COMPOSITORS["umbriel"].outputs_cmd, ("umbriel", "outputs", "--json"))
        self.assertIsNone(COMPOSITORS["mango"].outputs_cmd)
        self.assertFalse(COMPOSITORS["mango"].main)
        self.assertEqual(COMPOSITORS["mango"].start_cmd, "mango")

        # Helper lookups. Unknown sessions resolve to the main WM, not the
        # ambient desktop — pin it so the host session can't leak in.
        with patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": ""}):
            self.assertEqual(get_compositor("niri").id, "niri")
            self.assertEqual(get_compositor("mango").id, "mango")
            self.assertEqual(get_compositor("unknown_wm").id, MAIN_WM)

            # Portal routing: known session -> own conf, unknown -> main.
            self.assertEqual(portal_conf_name("mango"), "mango-portals.conf")
            self.assertEqual(portal_conf_name("niri"), "niri-portals.conf")
            self.assertEqual(portal_conf_name("sway"), "umbriel-portals.conf")
            self.assertEqual(session_wm("mango"), "mango")
            self.assertEqual(session_wm("gnome"), MAIN_WM)
        with patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "mango"}):
            self.assertEqual(get_compositor().id, "mango")
            self.assertEqual(get_compositor("unknown_wm").id, MAIN_WM)
        # Death sentence: the old tuple must not resurface in the engine.
        import subprocess
        from pathlib import Path
        repo = Path(__file__).resolve().parents[2]
        result = subprocess.run(
            ["grep", "-rn", "SUPPORTED_WMS", str(repo / "nyxuri")],
            capture_output=True, text=True,
        )
        self.assertEqual(result.stdout.strip(), "", "SUPPORTED_WMS must stay dead")

        # Zero mango hardcoding in templates.py and theme.py
        templates_src = (repo / "nyxuri" / "deploy" / "templates.py").read_text(encoding="utf-8")
        self.assertNotIn('"mango"', templates_src, "templates.py must iterate COMPOSITORS polymorphically")
        self.assertNotIn("mango/config.conf", templates_src)

        theme_src = (repo / "nyxuri" / "host" / "theme.py").read_text(encoding="utf-8")
        self.assertNotIn('"mmsg"', theme_src, "theme.py must reload compositors through COMPOSITORS")

    def test_main_wm_follows_manifest_declaration(self):
        import tempfile
        from nyxuri.system.compositors import (
            COMPOSITORS,
            discover_compositors,
            get_compositor,
            get_main_wm,
        )

        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw)
            for cid, body in (
                ("alpha", '[compositor]\nmain = true\nstart_cmd = "alpha-session"\n'),
                ("beta", '[compositor]\noutputs_cmd = ["beta", "outputs"]\n'),
            ):
                plugin = root / cid
                plugin.mkdir()
                (plugin / "manifest.toml").write_text(
                    f'schemaVersion = 1\nid = "{cid}"\ncategory = "compositor"\n'
                    'kinds = ["config"]\n' + body,
                    encoding="utf-8",
                )
                (plugin / "config.conf").write_text("x\n", encoding="utf-8")
            found = discover_compositors(root=root)
            self.assertEqual(found["alpha"].start_cmd, "alpha-session")
            self.assertEqual(found["beta"].start_cmd, "beta")
            self.assertEqual(found["beta"].outputs_cmd, ("beta", "outputs"))
            with patch("nyxuri.system.compositors.discover_compositors", return_value=found):
                COMPOSITORS.reset()
                self.assertEqual(get_main_wm(), "alpha")
                with patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": ""}):
                    self.assertEqual(get_compositor("unknown_wm").id, "alpha")
                    self.assertEqual(get_compositor().id, "alpha")
            COMPOSITORS.reset()
            self.assertIn("niri", COMPOSITORS)

    def test_empty_compositor_registry_uses_generic_fallback(self):
        from nyxuri.system.compositors import (
            COMPOSITORS,
            FALLBACK_WM,
            get_compositor,
            get_main_wm,
        )

        with patch("nyxuri.system.compositors.discover_compositors", return_value={}):
            COMPOSITORS.reset()
            with patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": ""}):
                from nyxuri.system.compositors import MAIN_WM
                fallback = get_compositor()
                self.assertEqual(get_main_wm(), FALLBACK_WM)
                self.assertEqual(MAIN_WM, FALLBACK_WM)
                self.assertEqual(fallback.id, FALLBACK_WM)
                self.assertEqual(fallback.start_cmd, FALLBACK_WM)
                self.assertIsNone(fallback.outputs_cmd)
                self.assertFalse(fallback.main)
                self.assertEqual(get_compositor("unknown_wm").id, FALLBACK_WM)
            COMPOSITORS.reset()

    def test_multiple_main_declarations_rejected(self):
        import tempfile
        from nyxuri.system.compositors import discover_compositors

        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw)
            for cid in ("alpha", "beta"):
                plugin = root / cid
                plugin.mkdir()
                (plugin / "manifest.toml").write_text(
                    f'schemaVersion = 1\nid = "{cid}"\ncategory = "compositor"\n'
                    'kinds = ["config"]\n[compositor]\nmain = true\n',
                    encoding="utf-8",
                )
            with self.assertRaisesRegex(ValueError, "multiple compositors declare main = true"):
                discover_compositors(root=root)

    def test_doctor_bug_report_mango_outputs_probe_not_defined(self):
        import contextlib
        import io
        from nyxuri.host import doctor

        with patch("nyxuri.host.doctor.shutil.which", return_value=None), \
             patch("nyxuri.host.doctor.run_cmd", return_value=None), \
             patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "mango"}), \
             contextlib.redirect_stdout(io.StringIO()):
            report = doctor.generate_bug_report()
        self.assertIsNotNone(report)
        self.assertIn(
            "Mango WM (outputs probe not defined)",
            report.read_text(encoding="utf-8"),
        )

    def test_checkbox_list_radio_group_mutual_exclusion(self):
        """Line mode has no picker screen: selections resolve to the checked
        defaults, and radio groups contribute exactly one key (ask.checked_keys)."""
        from nyxuri.system.ask import CheckboxEntry, checked_keys

        entries = [
            CheckboxEntry(key="wm_niri", label="Niri", checked=True, radio_group="wm"),
            CheckboxEntry(key="wm_mango", label="Mango", checked=True, radio_group="wm"),
            CheckboxEntry(key="app_waybar", label="Waybar", checked=True),
        ]
        res = checked_keys(entries)
        wm_selected = [k for k in res if k.startswith("wm_")]
        self.assertEqual(len(wm_selected), 1)
        self.assertEqual(wm_selected[0], "wm_niri")
        self.assertIn("app_waybar", res)

        # A radio group with nothing checked contributes no key.
        self.assertEqual(checked_keys([
            CheckboxEntry(key="wm_niri", label="Niri", radio_group="wm"),
            CheckboxEntry(key="app_waybar", label="Waybar", checked=True),
        ]), ["app_waybar"])

    def test_run_master_component_menu_uses_radio_for_wms(self):
        """Master component menu creates radio entries for all supported WMs."""
        from nyxuri.host.workflows import run_master_component_menu
        from nyxuri.system.ask import CheckboxList
        import os

        captured_entries = []

        def fake_chk_run(self):
            captured_entries.extend(self.entries)
            # return default checked items
            return [e.key for e in self.entries if not e.is_separator and e.checked]

        with patch.object(CheckboxList, "run", fake_chk_run), \
             patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "mango"}):
            res = run_master_component_menu()

        self.assertIsNotNone(res)
        wm_entries = [e for e in captured_entries if e.key in ("config_niri", "config_mango")]
        self.assertEqual(len(wm_entries), 2)
        for e in wm_entries:
            self.assertEqual(e.radio_group, "wm")

        # Because XDG_CURRENT_DESKTOP=mango, config_mango should be checked and config_niri unchecked
        mango_entry = next(e for e in wm_entries if e.key == "config_mango")
        niri_entry = next(e for e in wm_entries if e.key == "config_niri")
        self.assertTrue(mango_entry.checked)
        self.assertFalse(niri_entry.checked)

        # In returned configs dict, only mango should be present, not niri
        self.assertIn("mango", res["configs"])
        self.assertNotIn("niri", res["configs"])


if __name__ == "__main__":
    unittest.main()
