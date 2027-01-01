"""Regression tests for upstream defects fixed during the bug-hunt rounds.

Each test reproduces a concrete failure that shipped in v4.0.0-alpha.1 and
asserts the corrected behavior, so the defect cannot silently return.
"""

import contextlib
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

from tests.utils import SHELL_DIR, TempEnv
from tests.shell._pc import read_personalization


def _quiet(fn, *args, **kwargs):
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
        return fn(*args, **kwargs)


class TestConfigSectionHardening(unittest.TestCase):
    """A mistyped section must not abort the whole config load.

    loadFromObject() kept any truthy non-object section, because `parsed.bar
    || {}` leaves 7 untouched, and `"barLayoutLeft" in 7` throws. The catch-all
    in onLoaded then fell back to defaults and rewrote the file, so one bad
    field discarded every setting the user had already made.
    """

    def _source(self):
        return read_personalization(SHELL_DIR / "services"
                / "PersonalizationConfig.qml")

    def _loader(self):
        source = self._source()
        start = source.index("function loadFromObject")
        return source[start:source.index("signal paletteCommitFailed", start)]

    def test_every_section_is_coerced_to_an_object(self):
        loader = self._loader()
        for declaration in (
            "const wallpaper = configSection(source.wallpaper)",
            "const theme = configSection(source.theme)",
            "const effects = configSection(source.effects)",
            "const island = configSection(source.island)",
            "const bar = configSection(source.bar)",
            "const tray = configSection(bar.tray)",
            "const sidebar = configSection(source.sidebar)",
            "const notif = configSection(source.notifications)",
            "const spot = configSection(source.spotlight)",
            "const desktopCards = configSection(source.desktopCards)",
            "const transition = configSection(wallpaper.transition)",
            "const overview = configSection(wallpaper.overview)",
            "const parallax = configSection(wallpaper.parallax)",
            "const autoCycle = configSection(wallpaper.autoCycle)",
            "const fonts = configSection(theme.fonts)",
            "const horizontalClock = configSection(island.horizontalClock)",
        ):
            self.assertIn(declaration, loader)

    def test_no_section_keeps_a_truthy_non_object(self):
        loader = self._loader()
        self.assertNotIn("asObject", loader)
        self.assertNotIn("data.", loader)
        for section in ("wallpaper", "theme", "effects", "island", "bar", "sidebar",
                        "desktopCards", "hotCorners"):
            self.assertNotIn("parsed.%s || {}" % section, loader)

    def test_config_section_helper_rejects_non_objects_and_arrays(self):
        source = self._source()
        helper = source[source.index("function configSection"):
                        source.index("function loadFromObject")]
        self.assertIn('typeof value === "object"', helper)
        self.assertIn("!Array.isArray(value)", helper)
        self.assertIn("? value : {}", helper)

    def test_wallpaper_strings_are_type_narrowed(self):
        loader = self._loader()
        self.assertIn('typeof wallpaper.path === "string"', loader)
        self.assertIn('typeof wallpaper.folder === "string"', loader)
        self.assertIn('typeof wallpaper.pathLight === "string"', loader)
        self.assertIn('typeof wallpaper.pathDark === "string"', loader)
        self.assertNotIn('wallpaper.pathLight || ""', loader)
        self.assertNotIn('wallpaper.pathDark || ""', loader)

    def test_icon_theme_is_type_narrowed(self):
        loader = self._loader()
        self.assertIn('typeof theme.iconTheme === "string"', loader)
        self.assertNotIn('theme.iconTheme || ""', loader)

class TestConfigStoreFailureHandling(unittest.TestCase):
    """An unreadable store must be reported, never repaired by overwriting it.

    Under P3 unified config, ConfigService is the single center of gravity
    managing config.toml. A syntax or parse error must preserve the user's
    existing file instead of overwriting it with defaults. Domain stores
    delegate persistence to ConfigService rather than hosting separate FileViews.
    """

    def _source(self, name="PersonalizationConfig.qml"):
        path = SHELL_DIR / "services" / name
        if name == "PersonalizationConfig.qml":
            return read_personalization(path)
        return path.read_text(encoding="utf-8")

    def _handler(self, source, signal, following):
        start = source.index(signal)
        return source[start:source.index(following, start)]

    def _relative(self, relative):
        return (SHELL_DIR / relative).read_text(encoding="utf-8")

    def test_config_service_keeps_the_file_when_parsing_fails(self):
        source = self._source("ConfigService.qml")
        catch = source[source.index("} catch (error) {", source.index("onLoaded:")):]
        self.assertIn("leaving existing config untouched", catch)
        self.assertNotIn("root.save();", catch[:catch.index("onLoadFailed")])

    def test_config_service_only_seeds_a_missing_store(self):
        handler = self._handler(self._source("ConfigService.qml"), "onLoadFailed:", "onSaveFailed:")
        self.assertIn("error === FileViewError.FileNotFound", handler)
        self.assertIn("root.saveNow();", handler)
        self.assertIn("console.warn", handler)

    def test_config_service_reports_save_failures(self):
        handler = self._handler(self._source("ConfigService.qml"), "onSaveFailed:", "Component.onDestruction")
        self.assertIn("console.warn", handler)

    DOMAIN_STORES = (
        "services/PersonalizationConfig.qml",
        "services/UiPreferences.qml",
        "plugins/power/IdleBackend.qml",
        "services/theme/DisplayColor.qml",
        "plugins/dock/DockService.qml",
        "plugins/sidebars/quicksettings/QuickToggleConfig.qml",
    )

    def test_domain_stores_delegate_to_config_service(self):
        """Domain stores must not maintain separate FileViews; they delegate to ConfigService."""
        for relative in self.DOMAIN_STORES:
            source = self._relative(relative)
            self.assertNotIn("FileView {", source, f"{relative} should not have an independent FileView")
            self.assertIn("ConfigService", source, f"{relative} should connect to ConfigService")

    STATEFUL_STORES = (
        "plugins/sidebars/dashboard/infotools/InfoDrawerState.qml",
        "services/shell/TodoService.qml",
    )

    def test_stateful_stores_only_seed_a_missing_file(self):
        for relative in self.STATEFUL_STORES:
            source = self._relative(relative)
            handler = self._handler(source, "onLoadFailed:", "onSaveFailed:")
            self.assertIn("error !== FileViewError.FileNotFound", handler, relative)
            self.assertIn("console.warn", handler, relative)

    def test_stateful_stores_report_save_failures(self):
        for relative in self.STATEFUL_STORES:
            self.assertIn("onSaveFailed", self._relative(relative), relative)

    def test_info_drawer_skips_the_rewrite_after_a_failed_parse(self):
        handler = self._handler(
            self._relative("plugins/sidebars/dashboard/infotools/InfoDrawerState.qml"),
            "onLoaded:", "onLoadFailed:")
        self.assertIn("let loaded = false;", handler)
        self.assertIn("loaded = true;", handler)
        self.assertLess(handler.index("loaded = true;"), handler.index("} catch"))
        self.assertLess(handler.index("if (loaded)"), handler.index("scheduleSave"))

class TestSystemThemeProbeGuard(unittest.TestCase):
    """The poller must only adopt a mode the system actually reported.

    `gsettings get ... color-scheme` exits 0 with 'default' wherever GNOME has
    no scheme configured, and the unguarded parse turned that into a "light"
    observation that overwrote the user's saved dark theme.
    """

    def _poller(self):
        source = (SHELL_DIR / "services"
                  / "UiPreferences.qml").read_text(encoding="utf-8")
        start = source.index("id: themePoller")
        return source[start:source.index("id: systemThemeWriter", start)]

    def test_poller_requires_an_explicit_scheme_preference(self):
        poller = self._poller()
        self.assertIn("prefer-dark", poller)
        self.assertIn("prefer-light", poller)
        guard = poller.index("if (!prefersDark && !prefersLight)")
        emit = poller.index("root.systemThemeModeObserved(")
        self.assertLess(guard, emit, "the observation must be emitted behind the guard")

    def test_poller_does_not_infer_light_from_unrecognized_output(self):
        poller = self._poller()
        self.assertNotIn('systemThemeModeObserved(root.darkMode ? "dark" : "light")', poller)
        self.assertIn('const observedMode = prefersDark ? "dark" : "light";', poller)
        self.assertIn("root.systemThemeModeObserved(observedMode);", poller)

class TestUiPreferencesDarkModeMirror(unittest.TestCase):
    """darkMode drives per-mode wallpaper selection, so it cannot start stale.

    It is not persisted and was only written by setDarkMode, which ThemeService
    calls on an actual mode change, leaving it false for the whole first run.
    """

    def _source(self):
        return (SHELL_DIR / "services"
                / "UiPreferences.qml").read_text(encoding="utf-8")

    def test_dark_mode_initializes_from_the_theme_mode(self):
        self.assertIn('property bool darkMode: PersonalizationConfig.themeMode === "dark"',
                      self._source())

    def test_dark_mode_follows_later_theme_mode_changes(self):
        source = self._source()
        self.assertIn("target: PersonalizationConfig", source)
        self.assertIn("function onThemeModeChanged()", source)

    def test_dark_mode_is_still_writable_for_set_dark_mode(self):
        source = self._source()
        self.assertNotIn("readonly property bool darkMode", source)
        self.assertIn("root.darkMode = enabled;", source)


class TestLayeredTomlEngine(unittest.TestCase):
    """Layered merge, diff-against-base, schema validation, and session split."""

    def _run_js(self, script_body):
        import shutil
        if not shutil.which("node"):
            self.skipTest("node required for JS engine tests")
        cfg_dir = SHELL_DIR / "services" / "config"
        def load_pragma_lib(name):
            src = (cfg_dir / name).read_text(encoding="utf-8")
            return "\n".join(
                line for line in src.splitlines()
                if not line.strip().startswith(".pragma") and not line.strip().startswith(".import ")
            )

        bundle = (
            "const Engine = (() => {\n" + load_pragma_lib("ConfigLayerEngine.js")
            + "\nreturn { isPlainObject, deepEqual, deepMerge, diffAgainstBase, buildLayeredConfig, getAtPath, setAtPath, deleteAtPath, changedTopSections };\n})();\n"
            + "const Schema = (() => {\n" + load_pragma_lib("ConfigSchema.js")
            + "\nreturn { buildDefaults, normalizeTree };\n})();\n"
            + "const SidebarPolicy = (() => {\n" + load_pragma_lib("../../commons/lib/SidebarPolicy.js")
            + "\nreturn { configTargets, normalizeSide, roles };\n})();\n"
            + "const Languages = (() => {\n" + load_pragma_lib("../../commons/i18n/Languages.js")
            + "\nreturn { SOURCE_LANGUAGE, normalizeLanguage, preferredLanguage, translationLanguages };\n})();\n"
            + "const Defs = (() => {\n" + load_pragma_lib("SchemaDefs.js")
            + "\nreturn { SCHEMA };\n})();\n"
            + script_body
        )
        res = subprocess.run(["node", "-e", bundle], capture_output=True, text=True, check=True)
        return json.loads(res.stdout)

    def test_layered_merge_origins_and_minimal_diff(self):
        result = self._run_js("""
            const ctx = {
                defaultWallpaperFolder: "/home/u/Pictures/Wallpapers",
                currentWallpaper: "/state/current",
                systemLanguage: "en_US",
                defaultRecordingVideoDirectory: "/home/u/Videos/Recordings",
                defaultRecordingGifDirectory: "/home/u/Pictures/GIFs",
                defaultRecordingMicrophoneDirectory: "/home/u/Music/Recordings/Microphone",
                defaultRecordingSystemAudioDirectory: "/home/u/Music/Recordings/System"
            };
            const defaults = Schema.buildDefaults(Defs.SCHEMA, ctx);
            const layered = Engine.buildLayeredConfig(
                defaults,
                [
                    { label: "config.toml", data: { theme: { mode: "light" }, effects: { shellBlurEnabled: false } } },
                    { label: "conf.d/10-effects.toml", data: { effects: { shellBlurEnabled: true }, notifications: { width: 420 } } }
                ],
                { theme: { mode: "dark" } }
            );
            const diffReset = Engine.diffAgainstBase(
                Engine.setAtPath(layered.effective, "theme.mode", "light"),
                layered.userBase
            );
            console.log(JSON.stringify({
                mode: layered.effective.theme.mode,
                blur: layered.effective.effects.shellBlurEnabled,
                notifW: layered.effective.notifications.width,
                originMode: layered.origins["theme.mode"],
                originNotif: layered.origins["notifications.width"],
                diffReset: diffReset || null,
                changedSections: Engine.changedTopSections(layered.userBase, layered.effective)
            }));
        """)
        self.assertEqual(result["mode"], "dark")
        self.assertTrue(result["blur"])
        self.assertEqual(result["notifW"], 420)
        self.assertEqual(result["originMode"], {"layer": "override", "source": "overrides.toml"})
        self.assertEqual(result["originNotif"], {"layer": "user", "source": "conf.d/10-effects.toml"})
        # Reverting theme.mode back to userBase ("light") empties the override diff completely!
        self.assertIsNone(result["diffReset"])
        self.assertEqual(result["changedSections"], ["theme"])

    def test_schema_normalizes_invalid_fields_without_dropping_siblings(self):
        result = self._run_js("""
            const ctx = {
                defaultWallpaperFolder: "/w",
                currentWallpaper: "/s/current",
                systemLanguage: "en_US",
                defaultRecordingVideoDirectory: "/v",
                defaultRecordingGifDirectory: "/g",
                defaultRecordingMicrophoneDirectory: "/m",
                defaultRecordingSystemAudioDirectory: "/a"
            };
            const diags = [];
            const normalized = Schema.normalizeTree({
                theme: { mode: "neon", cursorSize: 999 },
                notifications: { width: "bad", timeoutMs: 2500 },
                idle: { enabled: false, fadeDuration: 99, behaviors: [{ id: "custom1", name: "Ping", preset: "custom", timeout: 120, enabled: true, command: ["notify-send", "hi"] }] },
                plugins: { "demo.plugin": { enabledOption: true } }
            }, Defs.SCHEMA, ctx, diags);
            console.log(JSON.stringify({ normalized, diags }));
        """)
        n = result["normalized"]
        self.assertEqual(n["theme"]["mode"], "dark")
        self.assertEqual(n["theme"]["cursorSize"], 128)
        self.assertEqual(n["notifications"]["width"], 380)
        self.assertEqual(n["notifications"]["timeoutMs"], 2500)
        self.assertFalse(n["idle"]["enabled"])
        self.assertEqual(n["idle"]["fadeDuration"], 60)
        self.assertEqual(len(n["idle"]["behaviors"]), 1)
        self.assertEqual(n["idle"]["behaviors"][0]["command"], ["notify-send", "hi"])
        self.assertEqual(n["plugins"]["demo.plugin"]["enabledOption"], True)
        paths = {d["path"] for d in result["diags"]}
        self.assertIn("theme.mode", paths)
        self.assertIn("notifications.width", paths)

    def test_theme_font_rendering_options_survive_schema_normalization(self):
        result = self._run_js("""
            const ctx = {
                defaultWallpaperFolder: "/w",
                currentWallpaper: "/s/current",
                systemLanguage: "en_US",
                defaultRecordingVideoDirectory: "/v",
                defaultRecordingGifDirectory: "/g",
                defaultRecordingMicrophoneDirectory: "/m",
                defaultRecordingSystemAudioDirectory: "/a"
            };
            const defaults = Schema.buildDefaults(Defs.SCHEMA, ctx);
            const layered = Engine.buildLayeredConfig(defaults, [], {
                theme: { fonts: { renderType: "qt", hinting: "none", uiWeight: "medium" } }
            });
            const diags = [];
            const normalized = Schema.normalizeTree(layered.effective, Defs.SCHEMA, ctx, diags);
            const invalidDiags = [];
            const invalid = Schema.normalizeTree({
                theme: { fonts: { renderType: "bogus", hinting: "bogus", uiWeight: "bogus" } }
            }, Defs.SCHEMA, ctx, invalidDiags);
            console.log(JSON.stringify({
                defaults: defaults.theme.fonts,
                normalized: normalized.theme.fonts,
                invalid: invalid.theme.fonts,
                diags: diags.map(d => d.path),
                invalidDiags: invalidDiags.map(d => d.path)
            }));
        """)
        self.assertEqual(result["defaults"]["renderType"], "native")
        self.assertEqual(result["defaults"]["hinting"], "default")
        self.assertEqual(result["defaults"]["uiWeight"], "regular")
        self.assertEqual(result["normalized"]["renderType"], "qt")
        self.assertEqual(result["normalized"]["hinting"], "none")
        self.assertEqual(result["normalized"]["uiWeight"], "medium")
        self.assertEqual(result["diags"], [])
        self.assertEqual(result["invalid"]["renderType"], "native")
        self.assertEqual(result["invalid"]["hinting"], "default")
        self.assertEqual(result["invalid"]["uiWeight"], "regular")
        for path in ("theme.fonts.renderType", "theme.fonts.hinting", "theme.fonts.uiWeight"):
            self.assertIn(path, result["invalidDiags"])

    def test_persisted_keys_are_declared_in_schema(self):
        codec_src = (SHELL_DIR / "services" / "personalization" / "PersonalizationBarCodec.js").read_text(encoding="utf-8")
        uip_src = (SHELL_DIR / "services" / "UiPreferences.qml").read_text(encoding="utf-8")
        disp_src = (SHELL_DIR / "commons" / "lib" / "DisplaySchedule.js").read_text(encoding="utf-8")
        to_json_match = re.search(r"function toJson\(\) \{([\s\S]*?)^\s*return json;", codec_src, re.M)
        self.assertIsNotNone(to_json_match)
        uip_match = re.search(r"function exportPreferences\(\) \{[\s\S]*?return \{([\s\S]*?)\};", uip_src)
        self.assertIsNotNone(uip_match)
        disp_match = re.search(r"function normalize\(raw\) \{[\s\S]*?return \{([\s\S]*?)\};", disp_src)
        self.assertIsNotNone(disp_match)

        pref_keys = re.findall(r"^\s*([A-Za-z0-9_]+)\s*:", uip_match.group(1), re.M)
        disp_keys = sorted(set(re.findall(r"([A-Za-z0-9_]+)\s*:", disp_match.group(1))))
        result = self._run_js("""
            const ctx = {};
            const defaults = Schema.buildDefaults(Defs.SCHEMA, ctx);
            const root = new Proxy({}, {
                get: (_, k) => {
                    if (k === "barSectionJson") return () => ({});
                    if (k === "normalizedMatugenTemplates" || k === "normalizedHotCornerActions" || k === "cloneMap") return () => ({});
                    return "x";
                }
            });
            const barSectionJson = () => ({});
            const ConfigService = { schemaVersion: 8 };
            const json = (() => { """ + to_json_match.group(1) + """ return json; })();
            function flatten(obj, prefix = "") {
                const out = [];
                for (const k of Object.keys(obj)) {
                    const p = prefix ? prefix + "." + k : k;
                    const v = obj[k];
                    if (v && typeof v === "object" && !Array.isArray(v) && Object.keys(v).length > 0)
                        out.push(...flatten(v, p));
                    else
                        out.push(p);
                }
                return out;
            }
            const ignorePrefixes = [
                "bar", "dock", "hotCorners", "configVersion",
                "island.horizontalClock.axes", "island.horizontalClock.digits",
                "wallpaper.monitorWallpapers", "wallpaper.monitorFillModes",
                "wallpaper.overview.monitorWallpapers", "wallpaper.overview.monitorFillModes",
                "theme.matugenTemplates"
            ];
            const keep = k => !ignorePrefixes.some(p => k === p || k.startsWith(p + "."));
            const schemaKeys = new Set(Object.keys(Defs.SCHEMA.display).map(k => "display." + k)
                .concat(flatten(defaults)));
            const missingFromCodec = flatten(json).filter(k => keep(k) && !schemaKeys.has(k)).sort();
            const prefKeys = """ + json.dumps(pref_keys) + """;
            const dispKeys = """ + json.dumps(disp_keys) + """;
            const missingPrefs = prefKeys.filter(k => !Object.prototype.hasOwnProperty.call(Defs.SCHEMA.preferences, k));
            const missingDisp = dispKeys.filter(k => !Object.prototype.hasOwnProperty.call(Defs.SCHEMA.display, k));
            console.log(JSON.stringify({ missingFromCodec, missingPrefs, missingDisp }));
        """)
        self.assertEqual(result["missingFromCodec"], [])
        self.assertEqual(result["missingPrefs"], [])
        self.assertEqual(result["missingDisp"], [])

    def test_effects_hotcorners_weather_and_display_survive_schema_normalization(self):
        result = self._run_js("""
            const ctx = {};
            const diags = [];
            const normalized = Schema.normalizeTree({
                effects: {
                    shellDensityScale: 1.15,
                    shellMotionScheme: "standard",
                    shellReducedMotion: true
                },
                hotCorners: { "top-left": "spread" },
                preferences: {
                    weatherLocationMode: "manual",
                    weatherManualLatitude: 31.2304,
                    weatherManualLongitude: 121.4737,
                    weatherManualLocationName: "Shanghai"
                },
                display: {
                    mode: "location",
                    dimming: 0.25,
                    nightTemperature: 1200,
                    dayTemperature: 9000,
                    transition: 150,
                    latitude: 39.9042,
                    longitude: 116.4074
                }
            }, Defs.SCHEMA, ctx, diags);
            const invalidDisplay = Schema.normalizeTree({
                display: { latitude: 120, longitude: -200, mode: "bogus" }
            }, Defs.SCHEMA, ctx, []);
            console.log(JSON.stringify({
                effects: normalized.effects,
                topLeft: normalized.hotCorners["top-left"],
                preferences: normalized.preferences,
                display: normalized.display,
                invalidDisplay: invalidDisplay.display,
                diags: diags.map(d => d.path)
            }));
        """)
        self.assertEqual(result["diags"], [])
        self.assertEqual(result["effects"]["shellDensityScale"], 1.15)
        self.assertEqual(result["effects"]["shellMotionScheme"], "standard")
        self.assertTrue(result["effects"]["shellReducedMotion"])
        self.assertEqual(result["topLeft"], "spread")
        self.assertEqual(result["preferences"]["weatherLocationMode"], "manual")
        self.assertAlmostEqual(result["preferences"]["weatherManualLatitude"], 31.2304)
        self.assertAlmostEqual(result["preferences"]["weatherManualLongitude"], 121.4737)
        self.assertEqual(result["preferences"]["weatherManualLocationName"], "Shanghai")
        self.assertEqual(result["display"]["mode"], "location")
        self.assertEqual(result["display"]["dimming"], 0.25)
        self.assertEqual(result["display"]["nightTemperature"], 1200)
        self.assertEqual(result["display"]["dayTemperature"], 9000)
        self.assertEqual(result["display"]["transition"], 150)
        self.assertAlmostEqual(result["display"]["latitude"], 39.9042)
        self.assertAlmostEqual(result["display"]["longitude"], 116.4074)
        self.assertIsNone(result["invalidDisplay"]["latitude"])
        self.assertIsNone(result["invalidDisplay"]["longitude"])
        self.assertEqual(result["invalidDisplay"]["mode"], "fixed")

class TestSessionStateAndPluginSettingsSplit(unittest.TestCase):
    """Volatile runtime state lives in SessionState; PluginSettings delegates to ConfigService."""

    def _service(self, name):
        return (SHELL_DIR / "services" / name).read_text(encoding="utf-8")

    def test_plugin_settings_delegates_to_config_service_without_fileview(self):
        src = self._service("PluginSettings.qml")
        self.assertNotIn("FileView {", src)
        self.assertIn("ConfigService", src)
        self.assertIn('"plugins"', src)

    def test_volatile_state_excluded_from_config_serialization(self):
        inhibitor = self._service("system/IdleInhibitorService.qml")
        self.assertIn("SessionState.setIdleInhibited", inhibitor)
        idle_backend = (SHELL_DIR / "plugins" / "power" / "IdleBackend.qml").read_text(encoding="utf-8")
        save_block = idle_backend[idle_backend.index("function _saveToConfigStore()"):idle_backend.index("function setEnabled(")]
        self.assertNotIn("inhibited", save_block)

    def test_idle_behaviors_and_fade_persist_in_config_service(self):
        idle_backend = (SHELL_DIR / "plugins" / "power" / "IdleBackend.qml").read_text(encoding="utf-8")
        self.assertIn('ConfigService.updateSection("idle"', idle_backend)
        self.assertIn("IdleInhibitorService.isInhibited", idle_backend)
        self.assertIn("fadeDuration", idle_backend)
        self.assertIn("behaviors", idle_backend)

        uip = self._service("UiPreferences.qml")
        uip_export = uip[uip.index("function exportPreferences()"):uip.index("function save()")]
        for volatile in ("dndEnabled", "drawerGridLayout", "systemCards", "controlPlaneResourceSampling"):
            self.assertNotIn(volatile, uip_export)
        self.assertIn("SessionState.setDndEnabled", uip)
        self.assertIn("SessionState.setCardLayouts", uip)

        pc = self._service("PersonalizationConfig.qml")
        codec = self._service("personalization/PersonalizationBarCodec.js")
        pc_json = codec[codec.index("function toJson()"):codec.index("function barSectionJson()")]
        self.assertNotIn("recentColors", pc_json)
        self.assertIn("SessionState.pushRecentWallpaperColor", pc)

    def test_session_state_has_safe_file_handling(self):
        ss = self._service("SessionState.qml")
        self.assertIn("FileViewError.FileNotFound", ss)
        self.assertIn("_writeInFlight", ss)
        self.assertIn("leaving existing session state untouched", ss)
