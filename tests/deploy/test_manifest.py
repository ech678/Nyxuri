"""Contract tests for manifest.toml plugin manifests and plugin discovery.

Covers the schemaVersion-1 vocabulary (manifest-schema.md): schema defaults
(no file), the closed word table, identity fields, ui kinds / entryPoints,
settings & actions declarations, target plugins, and discovery filters.
"""

import tempfile
import unittest
import unittest.mock
from pathlib import Path

import tomllib

import nyxuri.deploy.manifest as manifest
from tests.utils import TempEnv
# Imports consolidated from the dissolved bugfix ledger.
import contextlib
import io


def _newform(plugin_id: str, body: str = "", kinds: str = '["config"]') -> str:
    """New-form manifest text: identity block + plugin-specific body."""
    return f'schemaVersion = 1\nid = "{plugin_id}"\nkinds = {kinds}\n' + body


def _bar_widget_manifest(
    plugin_id: str,
    bar: str,
    *,
    kinds: str = '["bar-widget"]',
    entry: str = '"bar-widget" = "Widget.qml"\n',
) -> str:
    """`[barWidget]` manifest text with an entryPoints table."""
    return _newform(plugin_id, "[entryPoints]\n" + entry + "\n[barWidget]\n" + bar, kinds=kinds)


def _compositor_manifest(
    plugin_id: str,
    body: str,
    *,
    category="compositor",
    kinds: str = '["service"]',
    entry: str = 'service = "Driver.qml"\n',
) -> str:
    """Compositor manifest text: optional category + service entry + session rules."""
    head = f'category = "{category}"\n' if category is not None else ""
    return _newform(plugin_id, head + "[entryPoints]\n" + entry + "\n" + body, kinds=kinds)


class TestManifestDefaults(unittest.TestCase):
    """No manifest file → every default derived from the plugin dir name."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self.env = self._ctx.env
        # Synthetic configs tree so we control layout precisely.
        self._sandbox = tempfile.TemporaryDirectory()
        self.env.plugins_src = Path(self._sandbox.name)

    def tearDown(self):
        self._sandbox.cleanup()
        self._ctx.__exit__()

    def _write(self, rel: str, content: str = "") -> Path:
        p = self.env.plugins_src / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(content)
        return p

    def _mkdir(self, rel: str) -> Path:
        d = self.env.plugins_src / rel
        d.mkdir(parents=True, exist_ok=True)
        return d

    def test_dir_unit_no_manifest_full_defaults(self):
        kitty = self._mkdir("kitty")
        (kitty / "kitty.conf").write_text("# conf")
        m = manifest.load_manifest(kitty)
        self.assertEqual(m.id, "kitty")
        self.assertEqual(m.kinds, ["config"])
        self.assertEqual(m.packages_repo, ["kitty"])
        self.assertEqual(m.packages_aur, [])
        self.assertEqual(m.preserve, [])
        self.assertEqual(m.chmod, [])
        self.assertEqual(m.label, "kitty")
        self.assertFalse(m.is_optional)
        self.assertEqual(m.target, "")
        self.assertTrue(m.is_deployable)

    def test_manifest_only_dir_not_deployable(self):
        # A dir whose only entry is manifest.toml → declaration-only unit
        # (greeter 形态：装包 + hooks + 落账，磁盘上没有生活区).
        plugin = self._mkdir("someunit")
        (plugin / "manifest.toml").write_text(_newform("someunit", "optional = true\n"))
        m = manifest.load_manifest(plugin)
        self.assertFalse(m.is_deployable)
        self.assertTrue(m.is_optional)
        self.assertEqual(m.packages_repo, ["someunit"])

    def test_dir_with_manifest_plus_config_is_deployable(self):
        niri = self._mkdir("niri")
        (niri / "config.kdl").write_text("# conf")
        (niri / "manifest.toml").write_text(_newform("niri", 'preserve = ["monitor.kdl"]\n'))
        m = manifest.load_manifest(niri)
        self.assertTrue(m.is_deployable)
        self.assertEqual(m.preserve, ["monitor.kdl"])

    def test_stray_top_level_file_is_not_a_unit(self):
        # configs/ is flat: every plugin is a directory. Stray files are ignored.
        self._write("stray.toml", "# junk")
        names = [n for n, _ in manifest.discover_manifest_apps()]
        self.assertNotIn("stray.toml", names)

    def test_discover_manifest_apps_accepts_explicit_root(self):
        self._mkdir("envplug")
        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw)
            rootapp = root / "rootapp"
            rootapp.mkdir()
            (rootapp / "cfg.conf").write_text("ok\n", encoding="utf-8")
            optunit = root / "optunit"
            optunit.mkdir()
            (optunit / "manifest.toml").write_text(
                _newform("optunit", "optional = true\n"), encoding="utf-8"
            )
            self.assertEqual(
                [name for name, _m in manifest.discover_manifest_apps(root=root)],
                ["optunit", "rootapp"],
            )
            self.assertEqual(manifest.discover_deployable_apps(root), ["rootapp"])
            self.assertEqual(manifest.discover_optional_apps(root), ["optunit"])
        self.assertEqual(
            [name for name, _m in manifest.discover_manifest_apps()],
            ["envplug"],
        )

    def test_clear_manifest_cache_reseeds_discovery(self):
        manifest.clear_manifest_cache()
        self.assertEqual(manifest.discover_manifest_apps(), [])
        self._mkdir("late")
        self.assertEqual(manifest.discover_manifest_apps(), [])
        manifest.clear_manifest_cache()
        self.assertEqual([name for name, _m in manifest.discover_manifest_apps()], ["late"])


class TestSchemaGate(unittest.TestCase):
    """S0-2 word table: identity fields, closed vocabulary, ui kinds."""

    def setUp(self):
        self._sandbox = tempfile.TemporaryDirectory()
        self.root = Path(self._sandbox.name)

    def tearDown(self):
        self._sandbox.cleanup()

    def _plugin(self, rel: str, text: str, entry: str = "") -> Path:
        plugin = self.root / rel
        plugin.mkdir(parents=True)
        (plugin / "manifest.toml").write_text(text, encoding="utf-8")
        if entry:
            (plugin / entry).write_text("// entry\n", encoding="utf-8")
        return plugin

    def test_schema_version_is_required_and_exact(self):
        plugin = self._plugin("bare", 'id = "bare"\nkinds = ["config"]\n')
        with self.assertRaisesRegex(ValueError, "schemaVersion"):
            manifest.load_manifest(plugin)
        plugin = self._plugin("future", 'schemaVersion = 2\nid = "future"\nkinds = ["config"]\n')
        with self.assertRaisesRegex(ValueError, "schemaVersion"):
            manifest.load_manifest(plugin)

    def test_id_must_match_the_registry_id(self):
        plugin = self._plugin("drift", _newform("other"))
        with self.assertRaisesRegex(ValueError, "registry id"):
            manifest.load_manifest(plugin)
        # The namespace prefix is part of the derived id (shell.* roots).
        (plugin / "manifest.toml").write_text(_newform("shell.drift"), encoding="utf-8")
        m = manifest.load_manifest(plugin, namespace="shell.")
        self.assertEqual(m.id, "shell.drift")

    def test_unknown_keys_are_a_parse_error(self):
        plugin = self._plugin("alien", _newform("alien", "warp = true\n"))
        with self.assertRaisesRegex(ValueError, "closed vocabulary"):
            manifest.load_manifest(plugin)

    def test_retired_keys_raise_on_parse(self):
        # 执法断言（KM1：删除不寄生于新增）：供给面处决的 ``deploy``/``detect``
        # 与杀词并轨的 ``runtime``/``merge`` 退役后，声明即解析错误。
        for key, value in (("deploy", "false"), ("detect", '"foo"'),
                           ("runtime", "true"), ("merge", "true")):
            plugin = self._plugin(f"dead-{key}", f"{key} = {value}\n")
            with self.assertRaises(ValueError, msg=key):
                manifest.load_manifest(plugin)

    def test_kinds_are_required_and_closed(self):
        plugin = self._plugin("nokinds", "schemaVersion = 1\nid = \"nokinds\"\n")
        with self.assertRaisesRegex(ValueError, "kinds"):
            manifest.load_manifest(plugin)
        plugin = self._plugin("alien-kind", _newform("alien-kind", kinds='["warp"]'))
        with self.assertRaisesRegex(ValueError, "unknown kind"):
            manifest.load_manifest(plugin)
        plugin = self._plugin("dup-kind", _newform("dup-kind", kinds='["config", "config"]'))
        with self.assertRaisesRegex(ValueError, "duplicate kinds"):
            manifest.load_manifest(plugin)

    def test_entry_points_cover_exactly_the_ui_kinds(self):
        plugin = self._plugin("panel", _newform("panel", "", kinds='["overlay"]'),
                              entry="Panel.qml")
        with self.assertRaisesRegex(ValueError, "entryPoints"):
            manifest.load_manifest(plugin)  # declared no entry point
        plugin = self._plugin(
            "panel2",
            _newform("panel2", '[entryPoints]\noverlay = "Panel.qml"\n', kinds='["overlay"]'),
            entry="Panel.qml")
        m = manifest.load_manifest(plugin)
        self.assertEqual(m.entry_points, {"overlay": "Panel.qml"})
        self.assertTrue(m.is_runtime, "ui kinds carry the ledger form")
        self.assertEqual(m.packages_repo, [], "ui kinds default to no packages")

    def test_entry_points_reject_escapes_and_missing_files(self):
        plugin = self._plugin(
            "escape",
            _newform("escape", '[entryPoints]\noverlay = "../../victim.qml"\n', kinds='["overlay"]'))
        with self.assertRaisesRegex(ValueError, "unsafe"):
            manifest.load_manifest(plugin)
        plugin = self._plugin(
            "ghost",
            _newform("ghost", '[entryPoints]\noverlay = "Ghost.qml"\n', kinds='["overlay"]'))
        with self.assertRaisesRegex(ValueError, "does not exist"):
            manifest.load_manifest(plugin)

    def test_morphology_is_config_only_vocabulary(self):
        plugin = self._plugin(
            "ui-morph",
            _newform("ui-morph", 'morphology = "merge"\n[entryPoints]\noverlay = "U.qml"\n',
                     kinds='["overlay"]'),
            entry="U.qml")
        with self.assertRaisesRegex(ValueError, "morphology"):
            manifest.load_manifest(plugin)
        plugin = self._plugin("config-morph",
                              _newform("config-morph", 'morphology = "merge"\n'))
        self.assertTrue(manifest.load_manifest(plugin).is_merge)

    def test_order_must_be_an_integer(self):
        plugin = self._plugin("bad-order", _newform("bad-order", 'order = "ten"\n'))
        with self.assertRaisesRegex(ValueError, "order"):
            manifest.load_manifest(plugin)

    def test_settings_declarations_weld_anchors_to_routes(self):
        body = (
            '[[settings]]\n'
            'id = "panel"\ntitle = "Panel"\ncontext = "PanelPage"\nicon = "widgets"\n'
            'source = "PanelPage.qml"\ndescription = "Panel options"\n'
            'group = "shell-ui"\norder = 10\n'
            '[[settings]]\n'
            'id = "panel.section.main"\nroute = "panel"\ntitle = "Main"\n'
            'context = "PanelPage"\nicon = "widgets"\n'
        )
        plugin = self._plugin("panel3", _newform("panel3", body), entry="PanelPage.qml")
        m = manifest.load_manifest(plugin)
        self.assertEqual([s["id"] for s in m.settings], ["panel", "panel.section.main"])
        self.assertEqual(m.settings[1]["route"], "panel")

    def test_settings_reject_orphans_duplicates_and_escapes(self):
        orphan = (
            '[[settings]]\n'
            'id = "panel.section"\nroute = "nowhere"\ntitle = "S"\n'
            'context = "C"\nicon = "i"\n'
        )
        plugin = self._plugin("orphan", _newform("orphan", orphan))
        with self.assertRaisesRegex(ValueError, "unknown route"):
            manifest.load_manifest(plugin)
        deep = (
            '[[settings]]\n'
            'id = "a"\ntitle = "A"\ncontext = "C"\nicon = "i"\n'
            'source = "A.qml"\ndescription = "d"\ngroup = "g"\n'
            '[[settings]]\n'
            'id = "a.b.c"\ntitle = "B"\ncontext = "C"\nicon = "i"\n'
            'source = "B.qml"\ndescription = "d"\ngroup = "g"\n'
        )
        plugin = self._plugin("deep", _newform("deep", deep), entry="A.qml")
        (plugin / "B.qml").write_text("// b\n", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "nests deeper"):
            manifest.load_manifest(plugin)

    def test_settings_controls_render_a_schema_route(self):
        body = (
            '[[settings]]\n'
            'id = "tuning"\ntitle = "Tuning"\ncontext = "TuningPage"\nicon = "tune"\n'
            'description = "Schema-declared controls"\ngroup = "shell-ui"\norder = 10\n'
            'controls = [\n'
            '  { key = "labels", type = "switch", title = "Labels", default = true },\n'
            '  { key = "mode", type = "select", title = "Mode", default = "fast", options = [{ value = "fast", label = "Fast" }, { value = "slow", label = "Slow" }] },\n'
            '  { key = "size", type = "slider", title = "Size", min = 0.0, max = 10.0, step = 0.5 },\n'
            '  { key = "count", type = "spin", title = "Count", min = 1, max = 9, default = 3 },\n'
            '  { key = "name", type = "text", title = "Name", description = "Shown in the bar" },\n'
            ']\n'
        )
        plugin = self._plugin("tuning", _newform("tuning", body))
        m = manifest.load_manifest(plugin)
        route = m.settings[0]
        self.assertNotIn("source", route)
        self.assertEqual(len(route["controls"]), 5)
        by_key = {c["key"]: c for c in route["controls"]}
        self.assertEqual(by_key["labels"]["default"], True)
        self.assertEqual(by_key["mode"]["default"], "fast")
        self.assertEqual([o["value"] for o in by_key["mode"]["options"]], ["fast", "slow"])
        self.assertEqual(by_key["size"]["step"], 0.5)
        self.assertEqual(by_key["count"]["default"], 3)
        self.assertEqual(by_key["size"]["min"], 0.0)

    def test_settings_controls_reject_vocabulary_violations(self):
        def rejects(label: str, controls: str, pattern: str):
            body = (
                '[[settings]]\n'
                'id = "tuning"\ntitle = "T"\ncontext = "C"\nicon = "i"\n'
                'description = "d"\ngroup = "g"\n'
                f'controls = [{controls}]\n'
            )
            plugin = self._plugin("tuning-" + label, _newform("tuning-" + label, body))
            with self.assertRaisesRegex(ValueError, pattern):
                manifest.load_manifest(plugin)

        rejects("unknown-key", '{ key = "a", type = "switch", title = "A", bogus = 1 }',
                "not in the vocabulary")
        rejects("bad-type", '{ key = "a", type = "dial", title = "A" }', "type must be one of")
        rejects("no-options", '{ key = "a", type = "select", title = "A" }', "non-empty options")
        rejects("bad-select-default",
                '{ key = "a", type = "select", title = "A", default = "x",'
                ' options = [{ value = "y", label = "Y" }] }',
                "not an option value")
        rejects("range-inverted", '{ key = "a", type = "slider", title = "A", min = 5, max = 1 }',
                "min must be below max")
        rejects("default-out-of-range",
                '{ key = "a", type = "spin", title = "A", min = 0, max = 5, default = 9 }',
                "outside")
        rejects("dotted-key", '{ key = "a.b", type = "switch", title = "A" }', "leaf name")
        rejects("switch-default-type", '{ key = "a", type = "switch", title = "A", default = "on" }',
                "wrong type|boolean")
        rejects("empty-controls", '', "non-empty array")

        both = (
            '[[settings]]\n'
            'id = "t"\ntitle = "T"\ncontext = "C"\nicon = "i"\n'
            'description = "d"\ngroup = "g"\n'
            'source = "A.qml"\n'
            'controls = [{ key = "a", type = "switch", title = "A" }]\n'
        )
        plugin = self._plugin("both-forms", _newform("both-forms", both), entry="A.qml")
        with self.assertRaisesRegex(ValueError, "exactly one of"):
            manifest.load_manifest(plugin)


        body = (
            '[[actions]]\n'
            'id = "nyxuri:panel:open"\ntarget = "panel"\nmethod = "open"\n'
            'args = []\nconfirmation = "none"\navailability = "always"\n'
            '[actions.search]\n'
            'title = "Open panel"\ndescription = "Show the panel"\n'
            'context = "Actions"\nicon = "widgets"\naliases = ["panel"]\n'
        )
        plugin = self._plugin("panel4", _newform("panel4", body))
        m = manifest.load_manifest(plugin)
        self.assertEqual(m.actions[0]["args"], [])
        self.assertEqual(m.actions[0]["search"]["aliases"], ["panel"])

    def test_actions_reject_unsafe_presets(self):
        base = (
            '[[actions]]\n'
            'id = "nyxuri:power-menu:off"\ntarget = "power-menu"\nmethod = "off"\n'
            'args = []\nconfirmation = "none"\n'
            '[actions.search]\n'
            'title = "Power off"\ndescription = "Shut down"\n'
            'context = "Actions"\nicon = "power"\n'
        )
        plugin = self._plugin("power", _newform("power", base))
        with self.assertRaisesRegex(ValueError, "confirmation"):
            manifest.load_manifest(plugin)
        bad = base.replace('confirmation = "none"', 'confirmation = "maybe"')
        plugin = self._plugin("power2", _newform("power2", bad))
        with self.assertRaises(ValueError):
            manifest.load_manifest(plugin)


class TestManifestOverrides(unittest.TestCase):
    """Each field can be overridden; fields are flat at the top level."""

    def setUp(self):
        self._sandbox = tempfile.TemporaryDirectory()
        self.root = Path(self._sandbox.name)

    def tearDown(self):
        self._sandbox.cleanup()

    def test_full_override(self):
        plugin = self.root / "xdp"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform(
            "xdp",
            'packages = ["xdg-desktop-portal"]\n'
            'preserve = ["portals.conf"]\n'
            'chmod = ["*.sh"]\n'
            'label = "XDG Portals"\n'))
        m = manifest.load_manifest(plugin)
        self.assertEqual(m.packages_repo, ["xdg-desktop-portal"])
        self.assertEqual(m.packages_aur, [])
        self.assertEqual(m.preserve, ["portals.conf"])
        self.assertEqual(m.chmod, ["*.sh"])
        self.assertEqual(m.label, "XDG Portals")

    def test_optional_flag_parsed(self):
        plugin = self.root / "lutris"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform(
            "lutris",
            'optional = true\npackages = ["lutris"]\nlabel = "Lutris"\ncategory = "game"\n'))
        m = manifest.load_manifest(plugin)
        self.assertTrue(m.is_optional)
        self.assertEqual(m.category, "game")

    def test_flatpak_axis_survives_parsing(self):
        # The Flathub channel is transaction-level schema (qq/wechat/spotify
        # 供给面已处决，通道保留): an explicit empty repo list plus flatpak IDs
        # must survive parsing, or pacman would be handed a nonexistent name.
        plugin = self.root / "someflatpak"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform(
            "someflatpak",
            'packages = []\npackages_flatpak = ["com.example.App"]\n'))
        m = manifest.load_manifest(plugin)
        self.assertEqual(m.packages_repo, [])
        self.assertEqual(m.packages_flatpak, ["com.example.App"])

    def test_target_single_file_unit(self):
        plugin = self.root / "starship"
        plugin.mkdir()
        (plugin / "starship.toml").write_text("# conf")
        (plugin / "manifest.toml").write_text(_newform("starship", 'target = "starship.toml"\n'))
        m = manifest.load_manifest(plugin)
        self.assertEqual(m.target, "starship.toml")
        self.assertEqual(m.packages_repo, ["starship"])
        self.assertTrue(m.is_deployable)

    def test_xdg_target_resolves_through_pics_dir(self):
        """#144: `xdg:PICTURES/<rest>` resolves via the XDG Pictures dir."""
        plugin = self.root / "wallpapers"
        plugin.mkdir()
        (plugin / "fallback.webp").write_bytes(b"img")
        (plugin / "manifest.toml").write_text(_newform(
            "wallpapers",
            'target = "xdg:PICTURES/Wallpapers"\nmorphology = "merge"\n'))
        m = manifest.load_manifest(plugin)
        pics = self.root / "MyPictures"
        with unittest.mock.patch("nyxuri.system.env.get_pics_dir", return_value=pics):
            resolved = manifest.living_path(m, Path("/sandbox/.config"))
        self.assertEqual(resolved, pics / "Wallpapers")

    def test_xdg_target_resolves_all_standard_categories(self):
        """R0-4: xdg:<KIND>/<rest> resolves against any standard XDG user dir."""
        plugin = self.root / "media"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform("media", 'target = "xdg:MUSIC/Playlists"\n'))
        m = manifest.load_manifest(plugin)
        music = self.root / "MyMusic"
        with unittest.mock.patch("nyxuri.system.env.get_xdg_user_dir", return_value=music):
            resolved = manifest.living_path(m, Path("/sandbox/.config"))
        self.assertEqual(resolved, music / "Playlists")

    def test_xdg_target_rejects_unknown_kind(self):
        """R0-4: an unknown xdg: category is refused, never guessed."""
        plugin = self.root / "weird"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform("weird", 'target = "xdg:UNKNOWN_CAT/Playlists"\n'))
        m = manifest.load_manifest(plugin)
        with self.assertRaises(ValueError):
            manifest.living_path(m, Path("/sandbox/.config"))

    def test_xdg_target_rejects_path_traversal(self):
        """R0-4: xdg: targets attempting path traversal are rejected."""
        plugin = self.root / "escaped"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform("escaped", 'target = "xdg:PICTURES/../../etc/shadow"\n'))
        m = manifest.load_manifest(plugin)
        with self.assertRaises(ValueError):
            manifest.living_path(m, Path("/sandbox/.config"))

    def test_living_path_rejects_relative_containment_violation(self):
        """R0-4: target escaping ~/.config is rejected."""
        plugin = self.root / "escaped"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform("escaped", 'target = "../../escaped"\n'))
        with self.assertRaises(ValueError):
            manifest.load_manifest(plugin)

    def test_manifest_rejects_unsafe_preserve_and_hooks(self):
        """R0-4: preserve paths and hook filenames cannot traverse outside boundaries."""
        plugin = self.root / "bad"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform("bad", 'preserve = ["../../victim"]\n'))
        with self.assertRaises(ValueError):
            manifest.load_manifest(plugin)

        (plugin / "manifest.toml").write_text(_newform("bad", 'post_install = "../bad_hook"\n'))
        with self.assertRaises(ValueError):
            manifest.load_manifest(plugin)

    def test_preserve_values_parsed(self):
        plugin = self.root / "noctalia"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform(
            "noctalia",
            'preserve_values = { "noctalia-config.toml" = ["enable_ddcutil"] }\n'))
        m = manifest.load_manifest(plugin)
        self.assertEqual(m.preserve_values, {"noctalia-config.toml": ["enable_ddcutil"]})
        self.assertEqual(m.preserve, [])

    def test_preserve_values_defaults_to_empty(self):
        plugin = self.root / "kitty"
        plugin.mkdir()
        (plugin / "kitty.conf").write_text("conf")
        self.assertEqual(manifest.load_manifest(plugin).preserve_values, {})

    def test_preserve_values_rejects_hostile_shapes(self):
        plugin = self.root / "weird2"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform(
            "weird2",
            'preserve_values = { "a.toml" = [], "b.toml" = "k", "c.toml" = [1, "k"] }\n'))
        self.assertEqual(manifest.load_manifest(plugin).preserve_values,
                         {"b.toml": ["k"], "c.toml": ["k"]})

    def test_preserve_values_non_table_falls_back(self):
        plugin = self.root / "odd"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform("odd", 'preserve_values = "nope"\n'))
        self.assertEqual(manifest.load_manifest(plugin).preserve_values, {})

    def test_aur_packages(self):
        plugin = self.root / "fcitx5-rime"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text(_newform(
            "fcitx5-rime",
            'packages = ["fcitx5", "fcitx5-rime"]\npackages_aur = ["rime-ice-git"]\n'))
        m = manifest.load_manifest(plugin)
        self.assertEqual(m.packages_repo, ["fcitx5", "fcitx5-rime"])
        self.assertEqual(m.packages_aur, ["rime-ice-git"])

    def test_bad_toml_raises(self):
        plugin = self.root / "bad"
        plugin.mkdir()
        (plugin / "manifest.toml").write_text("this is = = not toml [[[\n")
        with self.assertRaises(tomllib.TOMLDecodeError):
            manifest.load_manifest(plugin)


class TestRealRepoManifests(unittest.TestCase):
    """The shipped manifests in the real configs/ tree parse as designed."""

    def setUp(self):
        manifest.clear_manifest_cache()
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self.env = self._ctx.env

    def tearDown(self):
        self._ctx.__exit__()
        manifest.clear_manifest_cache()

    def test_niri_manifest(self):
        m = manifest.load_manifest(self.env.plugins_src / "niri")
        self.assertEqual(m.preserve, ["monitor.kdl", "effects.kdl", "effects_normal.kdl", "glow.kdl", "colors.kdl", "noctalia.kdl", "eyecare_temp", "layout.kdl"])
        self.assertEqual(m.chmod, ["scripts/*.sh", "scripts/*.py"])
        self.assertTrue(m.is_deployable)
        self.assertIn("effects", m.forms)
        self.assertIn("glow", m.forms)
        self.assertIn("layout", m.forms)
        # dir name = package = binary → no packages override needed
        self.assertEqual(m.packages_repo, ["niri"])

    def test_noctalia_manifest_preserves_ddcutil(self):
        m = manifest.load_manifest(self.env.plugins_src / "noctalia")
        self.assertEqual(m.preserve_values,
                         {"noctalia-config.toml": ["enable_ddcutil"]})
        self.assertEqual(m.preserve, [])

    def test_starship_target_unit(self):
        m = manifest.load_manifest(self.env.plugins_src / "starship")
        self.assertEqual(m.target, "starship.toml")
        self.assertEqual(m.packages_repo, ["starship"])
        self.assertTrue(m.is_deployable)

    def test_retired_keys_are_dead_on_arrival(self):
        # 执法断言（KM1：删除不寄生于新增）：退役键不得再出现在任何在库
        # manifest——供给面处决的 ``deploy``/``detect`` 与杀词并轨的
        # ``runtime``/``merge`` 一并快照。
        roots = [self.env.plugins_src, self.env.shell_units_src]
        shipped = [p for root in roots for p in root.glob("*/manifest.toml")]
        self.assertTrue(shipped)
        for mpath in shipped:
            text = mpath.read_text()
            for dead in ("deploy", "detect", "runtime", "merge"):
                self.assertNotRegex(
                    text, rf"^\s*{dead}\s*=",
                    f"{mpath} still declares the retired key '{dead}'",
                )

    def test_every_shipped_manifest_is_new_form(self):
        """旧形态一处不留：两个蓝图根的 manifest 全部 schemaVersion 1 可解析。"""
        for root in (self.env.plugins_src, self.env.shell_units_src):
            for mpath in sorted(root.glob("*/manifest.toml")):
                namespace = "" if root == self.env.plugins_src else "shell."
                with self.subTest(manifest=str(mpath)):
                    m = manifest.load_manifest(mpath.parent, namespace=namespace)
                    self.assertEqual(m.id, namespace + mpath.parent.name)

    def test_optional_units_keep_manifest_declaration(self):
        opts = manifest.discover_optional_apps()
        for name in ("fcitx5-rime", "greeter", "mango", "zed"):
            self.assertIn(name, opts)

    def test_deployable_excludes_manifest_only(self):
        deployable = manifest.discover_deployable_apps()
        # The shipped config plugins are all present. `theme` is a merge plugin
        # (shared living area) — it deploys only through the transaction's
        # no-clobber path and never joins the atomic batch.
        for name in ("fastfetch", "fish", "kitty", "niri", "noctalia",
                     "starship", "xdg-desktop-portal", "zed", "mango",
                     "fcitx5-rime"):
            self.assertIn(name, deployable)
        self.assertNotIn("theme", deployable)
        merge_units = {name for name, m in manifest.discover_manifest_apps() if m.merge}
        self.assertIn("theme", merge_units)

    def test_stray_sidecar_files_are_gone(self):
        # KM1 ② enforcement: configs/ is a flat plugin directory — no sidecars.
        src = self.env.plugins_src
        self.assertFalse((src / ".optional-apps.toml").exists())
        self.assertFalse((src / "starship.toml").exists())
        self.assertEqual(list(src.glob("**/*.module.toml")), [])

    def test_fcitx5_rime_aur_packages(self):
        manifests = dict(manifest.discover_manifest_apps())
        m = manifests["fcitx5-rime"]
        self.assertEqual(m.packages_aur, ["rime-ice-git"])
        self.assertIn("fcitx5-rime", m.packages_repo)
        self.assertTrue(m.is_optional)
        # KM3: skin + profile live in the blueprint; hooks run the side domains.
        self.assertEqual(m.post_install, "activate")
        self.assertEqual(m.post_remove, "deactivate")
        self.assertIn("conf/classicui.conf", m.preserve)
        self.assertIn("profile", m.preserve)

    def test_privilege_declaration_parsed(self):
        """[privilege] declares root-level side effects (KM3: the greeter case)."""
        manifests = dict(manifest.discover_manifest_apps())
        m = manifests["greeter"]
        self.assertTrue(m.requires_root)
        self.assertTrue(any(p.startswith("/etc/greetd") for p in m.system_paths))
        self.assertEqual(m.post_install, "activate")
        self.assertEqual(m.post_remove, "deactivate")
        self.assertFalse(m.is_deployable, "manifest-only plugin stays non-deployable")
        # Plugins without the table default to unprivileged.
        self.assertFalse(manifests["kitty"].requires_root)
        self.assertEqual(manifests["kitty"].system_paths, [])

    def test_zed_optional_and_deployable(self):
        # zed ships config AND stays optional — both axes true at once.
        manifests = dict(manifest.discover_manifest_apps())
        m = manifests["zed"]
        self.assertTrue(m.is_optional)
        self.assertTrue(m.is_deployable)
        self.assertEqual(m.category, "dev")
        self.assertEqual(m.packages_repo, ["zed"])
        self.assertIn("zed", manifest.discover_optional_apps())
        self.assertIn("zed", manifest.discover_deployable_apps())

    def test_all_optional_units_categorized(self):
        known = {"dev", "system", "compositor"}
        for _name, m in manifest.discover_manifest_apps():
            if m.is_optional:
                self.assertIn(m.category, known, f"{_name} has unknown category")

    def test_merge_unit_excluded_from_atomic_batch(self):
        # The wallpapers plugin is a shared living area: it must never join
        # the atomic swap batch (a swap would clobber user content).
        names = [name for name, _m in manifest.discover_manifest_apps()]
        self.assertIn("wallpapers", names)
        self.assertNotIn("wallpapers", manifest.discover_deployable_apps())

    def test_wallpaper_target_and_hook_resolve_xdg(self):
        """#144: manifest target and the pack hook share the XDG Pictures dir."""
        m = manifest.load_manifest_for("wallpapers")
        self.assertEqual(m.target, "xdg:PICTURES/Wallpapers")
        self.assertTrue(m.merge)

        hook = (self.env.plugins_src / "wallpapers" / "hooks" / "install-pack").read_text()
        self.assertIn('NYXURI_UNIT_DEST', hook)
        self.assertIn("xdg-user-dir PICTURES", hook)
        self.assertNotIn("$HOME/Pictures/Wallpapers", hook)

    def test_theme_declares_adw_gtk3_package(self):
        """#146: the GTK3 theme Nyxuri sets must ship with its provider package."""
        m = manifest.load_manifest_for("theme")
        self.assertIn("adw-gtk-theme", m.packages_repo)

    def test_real_niri_manifest_has_slot_axes(self):
        m = manifest.load_manifest_for("niri")
        self.assertIn("effects", m.forms)
        self.assertEqual(m.forms["effects"]["target"], "effects_normal.kdl")
        self.assertIn("glow", m.forms)
        self.assertEqual(m.forms["glow"]["target"], "glow.kdl")
        self.assertIn("layout", m.forms)
        self.assertEqual(m.forms["layout"]["target"], "layout.kdl")
        self.assertEqual(m.forms["layout"]["default"], "expressive")

    def test_real_shell_compositor_manifests_declare_session_rules(self):
        expected = {
            "niri": [
                {"desktop": "niri", "env": ["NIRI_SOCKET"], "priority": 30},
                {"desktop": "niri", "priority": 5},
                {"env": ["NIRI_SOCKET"], "priority": 0},
            ],
            "umbriel": [
                {"env": ["UMBRIEL_SOCKET"], "priority": 10},
                {"desktop": "umbriel",
                 "env": ["XDG_RUNTIME_DIR", "WAYLAND_DISPLAY"],
                 "priority": 20},
                {"desktop": "umbriel", "priority": -5},
            ],
        }
        capabilities = {"niri": ["super-key-a11y"], "umbriel": []}
        for domain, rules in expected.items():
            with self.subTest(domain=domain):
                m = manifest.load_manifest(
                    self.env.shell_units_src / domain, namespace="shell."
                )
                self.assertEqual(m.id, f"shell.{domain}")
                self.assertEqual(m.category, "compositor")
                self.assertEqual(m.kinds, ["service"])
                expected_table = {"session": rules}
                if capabilities[domain]:
                    expected_table["capabilities"] = capabilities[domain]
                self.assertEqual(m.compositor, expected_table)

    def test_real_config_root_compositors_declare_engine_facts(self):
        niri = manifest.load_manifest(self.env.plugins_src / "niri")
        self.assertEqual(niri.origin, "official")
        self.assertEqual(niri.category, "compositor")
        self.assertEqual(niri.compositor, {
            "outputs_cmd": ["niri", "msg", "outputs"],
            "start_cmd": "niri-session",
            "capabilities": ["super-key-a11y"],
        })
        umbriel = manifest.load_manifest(self.env.plugins_src / "umbriel")
        self.assertEqual(umbriel.origin, "official")
        self.assertEqual(umbriel.category, "compositor")
        self.assertEqual(umbriel.compositor, {
            "outputs_cmd": ["umbriel", "outputs", "--json"],
            "main": True,
            "start_cmd": "umbriel",
        })
        mango = manifest.load_manifest(self.env.plugins_src / "mango")
        self.assertEqual(mango.origin, "official")
        self.assertEqual(mango.category, "compositor")
        self.assertIsNone(mango.compositor)

    def test_real_bar_widget_probe_manifest(self):
        fixture = (self.env.repo_dir / "shell" / "scripts" / "dev"
                   / "probe-thirdparty" / "probe.thirdparty")
        m = manifest.load_manifest(fixture)
        self.assertEqual(m.id, "probe.thirdparty")
        self.assertEqual(m.kinds, ["bar-widget"])
        self.assertEqual(m.entry_points, {"bar-widget": "ProbeBarWidgetState.qml"})
        self.assertEqual(m.bar_widget, {
            "icon": "science",
            "options": "ProbeBarOptions.qml",
            "orientations": ["horizontal"],
            "materialPill": True,
            "palette": "tertiary",
            "defaults": {"probeMode": "on"},
        })

    def test_real_noctalia_manifest_declares_tools(self):
        m = manifest.load_manifest_for("noctalia")
        self.assertEqual(
            [(tool["id"], tool["action"], tool["entry"]) for tool in m.tools],
            [
                ("orbit-launcher", "launcher", "tools/orbit-launcher.py"),
                ("wallpaper-picker", "wallpaper-picker", "tools/wallpaper-picker.py"),
            ],
        )


class TestManifestForms(unittest.TestCase):
    """Forms table parsing in manifest.toml (allow/standalone/inheritance)."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self.env = self._ctx.env
        self._sandbox = tempfile.TemporaryDirectory()
        self.env.plugins_src = Path(self._sandbox.name)

    def tearDown(self):
        self._sandbox.cleanup()
        self._ctx.__exit__()

    def _mkdir(self, rel: str) -> Path:
        d = self.env.plugins_src / rel
        d.mkdir(parents=True, exist_ok=True)
        return d

    def test_no_forms_table_defaults_to_safe(self):
        plugin = self._mkdir("myapp")
        (plugin / "config.conf").write_text("# conf")
        m = manifest.load_manifest(plugin)
        self.assertFalse(m.form_inherit)
        self.assertEqual(m.form_allow, [])
        self.assertEqual(m.form_standalone, [])
        self.assertEqual(m.form_include, [])
        self.assertEqual(m.form_exclude, [])

    def test_forms_table_parsed_correctly(self):
        plugin = self._mkdir("niri_test")
        (plugin / "config.kdl").write_text("# conf")
        (plugin / "manifest.toml").write_text(_newform("niri_test", """
preserve = ["monitor.kdl"]

[forms]
inherit = true
allow = ["glow", "compact"]
standalone = ["isolated"]
include = ["scripts/**", "*.kdl"]
exclude = ["scripts/debug.sh"]
"""))
        m = manifest.load_manifest(plugin)
        self.assertTrue(m.form_inherit)
        self.assertEqual(m.form_allow, ["glow", "compact"])
        self.assertEqual(m.form_standalone, ["isolated"])
        self.assertEqual(m.form_include, ["scripts/**", "*.kdl"])
        self.assertEqual(m.form_exclude, ["scripts/debug.sh"])

    def test_slot_targets_auto_included_in_preserve(self):
        plugin = self._mkdir("part_unit")
        (plugin / "config.kdl").write_text("# conf")
        (plugin / "manifest.toml").write_text(_newform("part_unit", """
preserve = ["explicit.kdl"]

[forms.theme]
target = "theme.kdl"

[forms.effects]
target = "effects.kdl"
"""))
        m = manifest.load_manifest(plugin)
        self.assertIn("explicit.kdl", m.preserve)
        self.assertIn("theme.kdl", m.preserve)
        self.assertIn("effects.kdl", m.preserve)
        # Ensure no duplicates if target was already explicitly declared
        (plugin / "manifest.toml").write_text(_newform("part_unit", """
preserve = ["theme.kdl"]

[forms.theme]
target = "theme.kdl"
"""))
        m2 = manifest.load_manifest(plugin)
        self.assertEqual(m2.preserve, ["theme.kdl"])


def _quiet(fn, *args, **kwargs):
    with contextlib.redirect_stdout(io.StringIO()):
        return fn(*args, **kwargs)


class TestManifestCoercion(unittest.TestCase):

    def _sandbox(self, ctx):
        ctx.env.plugins_src = Path(tempfile.mkdtemp())
        return ctx.env.plugins_src

    def test_scalar_package_fields_become_single_element_lists(self):
        from nyxuri.deploy.manifest import load_manifest
        with TempEnv() as ctx:
            src = self._sandbox(ctx) / "demo"
            src.mkdir(parents=True)
            (src / "config.conf").write_text("# conf\n", encoding="utf-8")
            (src / "manifest.toml").write_text(_newform(
                "demo",
                'packages = "kitty"\npackages_aur = "foo-bar"\npreserve = "single.conf"\n',
            ), encoding="utf-8")
            m = _quiet(load_manifest, src)
            self.assertEqual(m.packages_repo, ["kitty"])
            self.assertEqual(m.packages_aur, ["foo-bar"])
            self.assertEqual(m.preserve, ["single.conf"])

    def test_scalar_forms_entry_is_dropped(self):
        from nyxuri.deploy.manifest import load_manifest
        with TempEnv() as ctx:
            src = self._sandbox(ctx) / "demo2"
            src.mkdir(parents=True)
            (src / "config.conf").write_text("# conf\n", encoding="utf-8")
            (src / "manifest.toml").write_text(_newform(
                "demo2", '[forms]\ngood = { target = "a.conf" }\nbad = "oops"\n'
            ), encoding="utf-8")
            m = _quiet(load_manifest, src)
            self.assertEqual(sorted(m.forms), ["good"])

    def test_empty_packages_list_stays_empty(self):
        from nyxuri.deploy.manifest import load_manifest
        with TempEnv() as ctx:
            src = self._sandbox(ctx) / "flatpak-only"
            src.mkdir(parents=True)
            (src / "manifest.toml").write_text(_newform(
                "flatpak-only", 'packages = []\npackages_flatpak = ["com.example.App"]\n'
            ), encoding="utf-8")
            m = _quiet(load_manifest, src)
            self.assertEqual(m.packages_repo, [])

    def test_malformed_manifest_does_not_break_discovery(self):
        from nyxuri.deploy.manifest import discover_manifest_apps
        with TempEnv() as ctx:
            sandbox = self._sandbox(ctx)
            bad = sandbox / "bad-plugin"
            bad.mkdir()
            (bad / "manifest.toml").write_text("not = = toml\n", encoding="utf-8")
            good = sandbox / "good-plugin"
            good.mkdir()
            (good / "config.conf").write_text("# conf\n", encoding="utf-8")
            apps = _quiet(discover_manifest_apps)
            self.assertIsInstance(apps, list)
            self.assertEqual([n for n, _ in apps], ["good-plugin"])


class TestMorphologyMatrix(unittest.TestCase):
    """R0-3 morphology matrix: runtime / merge / atomic / hook-only."""

    def test_morphology_auto_inference(self):
        with TempEnv() as ctx:
            sandbox = ctx.home / "plugins_sandbox"
            # 1. atomic
            p_atomic = sandbox / "p_atomic"
            p_atomic.mkdir(parents=True)
            (p_atomic / "config.conf").write_text("x = 1\n", encoding="utf-8")
            m_atomic = manifest.load_manifest(p_atomic)
            self.assertEqual(m_atomic.morphology, manifest.MORPHOLOGY_ATOMIC)
            self.assertTrue(m_atomic.is_atomic)
            self.assertFalse(m_atomic.is_hook_only)

            # 2. hook-only (no deployable files, only hooks/ or manifest)
            p_hook = sandbox / "p_hook"
            p_hook.mkdir(parents=True)
            (p_hook / "hooks").mkdir()
            (p_hook / "hooks" / "activate").write_text("#!/bin/sh\n", encoding="utf-8")
            (p_hook / "manifest.toml").write_text(_newform("p_hook", "optional = true\n"),
                                                  encoding="utf-8")
            m_hook = manifest.load_manifest(p_hook)
            self.assertEqual(m_hook.morphology, manifest.MORPHOLOGY_HOOK_ONLY)
            self.assertTrue(m_hook.is_hook_only)
            self.assertFalse(m_hook.is_atomic)

            # 3. merge (shared living area — the morphology word, no merge key)
            p_merge = sandbox / "p_merge"
            p_merge.mkdir(parents=True)
            (p_merge / "manifest.toml").write_text(_newform("p_merge", 'morphology = "merge"\n'),
                                                   encoding="utf-8")
            m_merge = manifest.load_manifest(p_merge)
            self.assertEqual(m_merge.morphology, manifest.MORPHOLOGY_MERGE)
            self.assertTrue(m_merge.is_merge)

            # 4. runtime (ui kinds carry the ledger form in their kinds)
            p_runtime = sandbox / "p_runtime"
            p_runtime.mkdir(parents=True)
            (p_runtime / "Unit.qml").write_text("// u\n", encoding="utf-8")
            (p_runtime / "manifest.toml").write_text(_newform(
                "p_runtime", '[entryPoints]\noverlay = "Unit.qml"\n', kinds='["overlay"]'),
                encoding="utf-8")
            m_runtime = manifest.load_manifest(p_runtime)
            self.assertEqual(m_runtime.morphology, manifest.MORPHOLOGY_RUNTIME)
            self.assertTrue(m_runtime.is_runtime)

    def test_explicit_morphology_declaration(self):
        with TempEnv() as ctx:
            sandbox = ctx.home / "plugins_sandbox"
            p = sandbox / "explicit"
            p.mkdir(parents=True)
            (p / "manifest.toml").write_text(_newform("explicit", 'morphology = "hook-only"\n'),
                                             encoding="utf-8")
            m = manifest.load_manifest(p)
            self.assertEqual(m.morphology, "hook-only")
            self.assertTrue(m.is_hook_only)

    def test_unsupported_morphology_raises(self):
        with TempEnv() as ctx:
            sandbox = ctx.home / "plugins_sandbox"
            p = sandbox / "bad_morph"
            p.mkdir(parents=True)
            (p / "manifest.toml").write_text(_newform("bad_morph", 'morphology = "alien"\n'),
                                             encoding="utf-8")
            with self.assertRaises(ValueError):
                manifest.load_manifest(p)


class TestLivingPathDisplay(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self.env = self._ctx.env
        self._sandbox = tempfile.TemporaryDirectory()
        self.root = Path(self._sandbox.name)

    def tearDown(self):
        self._sandbox.cleanup()
        self._ctx.__exit__()

    def _load(self, plugin_id: str, body: str = "", *, origin: str = "official"):
        plugin = self.root / plugin_id
        plugin.mkdir(exist_ok=True)
        (plugin / "manifest.toml").write_text(_newform(plugin_id, body), encoding="utf-8")
        return manifest.load_manifest(plugin, origin=origin)

    def test_display_resolves_tilde_xdg_and_third_party_targets(self):
        theme = self._load("theme", 'target = "~/.config/nyxuri/templates"\n')
        self.assertEqual(manifest.living_path_display(theme), "~/.config/nyxuri/templates")

        pictures = self.env.home / "Pictures"
        wallpapers = self._load(
            "wallpapers",
            'target = "xdg:PICTURES/Wallpapers"\nmorphology = "merge"\n',
        )
        with unittest.mock.patch("nyxuri.system.env.get_pics_dir", return_value=pictures):
            self.assertEqual(manifest.living_path_display(wallpapers), "~/Pictures/Wallpapers")

        third_party = self._load("demo", "", origin="third-party")
        self.assertEqual(
            manifest.living_path_display(third_party),
            "~/.config/nyxuri/plugins/demo",
        )

        starship = self._load("starship", 'target = "starship.toml"\n')
        self.assertEqual(manifest.living_path_display(starship), "~/.config/starship.toml")


class _ExtensionSandboxMixin:
    """TempEnv + temp plugin tree for [barWidget] / [compositor] tests."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self.env = self._ctx.env
        self._sandbox = tempfile.TemporaryDirectory()
        self.root = Path(self._sandbox.name)

    def tearDown(self):
        self._sandbox.cleanup()
        self._ctx.__exit__()

    def _plugin(self, rel: str, text: str, files: tuple = ()) -> Path:
        plugin = self.root / rel
        plugin.mkdir(parents=True, exist_ok=True)
        (plugin / "manifest.toml").write_text(text, encoding="utf-8")
        for name in files:
            target = plugin / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text("// entry\n", encoding="utf-8")
        return plugin

    def _load(self, rel: str, text: str, *, files: tuple = (), **kwargs):
        return manifest.load_manifest(self._plugin(rel, text, files), **kwargs)

    def _rejects(self, rel: str, text: str, pattern: str, *, files: tuple = (), **kwargs):
        with self.assertRaisesRegex(ValueError, pattern):
            self._load(rel, text, files=files, **kwargs)


class TestBarWidgetSchema(_ExtensionSandboxMixin, unittest.TestCase):
    """[barWidget]: third-party bar widget kind, closed vocabulary, normalisation."""

    def test_extension_fields_are_none_without_declarations(self):
        m = self._load("plain", _newform("plain"), files=("config.conf",))
        self.assertIsNone(m.bar_widget)
        self.assertIsNone(m.compositor)

    def test_minimal_bar_widget_normalizes_defaults(self):
        m = self._load(
            "probe.min",
            _bar_widget_manifest("probe.min", 'icon = "science"\n'),
            files=("Widget.qml",),
        )
        self.assertEqual(m.kinds, ["bar-widget"])
        self.assertEqual(m.entry_points, {"bar-widget": "Widget.qml"})
        self.assertEqual(m.bar_widget, {
            "icon": "science",
            "orientations": ["horizontal"],
            "defaults": {},
            "materialPill": True,
            "palette": "default",
        })
        self.assertNotIn("options", m.bar_widget)
        self.assertNotIn("verticalMode", m.bar_widget)
        self.assertTrue(m.is_runtime)
        self.assertEqual(m.morphology, manifest.MORPHOLOGY_RUNTIME)
        self.assertEqual(m.packages_repo, [])
        self.assertFalse(m.is_deployable)

    def test_full_bar_widget_keeps_options_scalars_and_types(self):
        bar = (
            'icon = "widgets"\n'
            'options = "assets/options.json"\n'
            'orientations = ["horizontal", "vertical"]\n'
            'verticalMode = "iconPopup"\n'
            'materialPill = false\n'
            'palette = "secondary"\n'
            'defaults = { flag = true, count = 3, ratio = 0.5, label = "hi", '
            'tags = ["a", "b"], empty = [] }\n'
        )
        m = self._load(
            "io.example.full",
            _bar_widget_manifest("io.example.full", bar),
            files=("Widget.qml", "assets/options.json"),
        )
        self.assertEqual(m.bar_widget, {
            "icon": "widgets",
            "orientations": ["horizontal", "vertical"],
            "defaults": {
                "flag": True,
                "count": 3,
                "ratio": 0.5,
                "label": "hi",
                "tags": ["a", "b"],
                "empty": [],
            },
            "options": "assets/options.json",
            "verticalMode": "iconPopup",
            "materialPill": False,
            "palette": "secondary",
        })
        self.assertNotIn("optionsUrl", m.bar_widget)
        self.assertIs(m.bar_widget["defaults"]["flag"], True)
        self.assertIsInstance(m.bar_widget["defaults"]["count"], int)
        self.assertIsInstance(m.bar_widget["defaults"]["ratio"], float)

    def test_bar_widget_composes_with_other_ui_kinds(self):
        text = _newform(
            "probe.multi",
            '[entryPoints]\noverlay = "Overlay.qml"\n"bar-widget" = "Widget.qml"\n\n'
            '[barWidget]\nicon = "science"\n',
            kinds='["overlay", "bar-widget"]',
        )
        m = self._load("probe.multi", text, files=("Overlay.qml", "Widget.qml"))
        self.assertEqual(m.entry_points, {
            "overlay": "Overlay.qml",
            "bar-widget": "Widget.qml",
        })
        self.assertEqual(m.bar_widget["icon"], "science")

    def test_options_path_must_be_safe_and_exist(self):
        ok = self._load(
            "probe.options.ok",
            _bar_widget_manifest(
                "probe.options.ok", 'icon = "x"\noptions = "nested/options.json"\n'
            ),
            files=("Widget.qml", "nested/options.json"),
        )
        self.assertEqual(ok.bar_widget["options"], "nested/options.json")
        self._rejects(
            "probe.options.missing",
            _bar_widget_manifest(
                "probe.options.missing", 'icon = "x"\noptions = "Missing.json"\n'
            ),
            "does not exist",
            files=("Widget.qml",),
        )
        for rel, value in (("probe.options.escape", "../outside.json"),
                           ("probe.options.absolute", "/etc/passwd")):
            with self.subTest(rel=rel):
                self._rejects(
                    rel,
                    _bar_widget_manifest(rel, f'icon = "x"\noptions = "{value}"\n'),
                    "unsafe|safe relative path",
                    files=("Widget.qml",),
                )
        self._rejects(
            "probe.options.type",
            _bar_widget_manifest("probe.options.type", 'icon = "x"\noptions = 5\n'),
            "safe relative path",
            files=("Widget.qml",),
        )

    def test_orientations_and_vertical_mode_rules(self):
        vertical = self._load(
            "probe.vertical",
            _bar_widget_manifest(
                "probe.vertical",
                'icon = "x"\norientations = ["vertical"]\nverticalMode = "stack"\n',
            ),
            files=("Widget.qml",),
        )
        self.assertEqual(vertical.bar_widget["orientations"], ["vertical"])
        self.assertEqual(vertical.bar_widget["verticalMode"], "stack")
        both = self._load(
            "probe.both",
            _bar_widget_manifest(
                "probe.both",
                'icon = "x"\norientations = ["horizontal", "vertical"]\n'
                'verticalMode = "rotate"\n',
            ),
            files=("Widget.qml",),
        )
        self.assertEqual(both.bar_widget["orientations"], ["horizontal", "vertical"])
        self.assertEqual(both.bar_widget["verticalMode"], "rotate")
        cases = [
            ("orient-empty", 'icon = "x"\norientations = []\n', "non-empty array"),
            ("orient-string", 'icon = "x"\norientations = "horizontal"\n', "non-empty array"),
            ("orient-bad", 'icon = "x"\norientations = ["diagonal"]\n',
             "invalid or duplicate"),
            ("orient-dup", 'icon = "x"\norientations = ["horizontal", "horizontal"]\n',
             "invalid or duplicate"),
            ("vertical-missing", 'icon = "x"\norientations = ["vertical"]\n',
             "verticalMode.*required"),
            ("vertical-bad",
             'icon = "x"\norientations = ["vertical"]\nverticalMode = "sideways"\n',
             "verticalMode.*must be one of"),
            ("vertical-without",
             'icon = "x"\norientations = ["horizontal"]\nverticalMode = "stack"\n',
             "requires vertical orientation"),
            ("vertical-default", 'icon = "x"\nverticalMode = "stack"\n',
             "requires vertical orientation"),
            ("vertical-type",
             'icon = "x"\norientations = ["vertical"]\nverticalMode = 1\n',
             "verticalMode"),
        ]
        for name, bar, pattern in cases:
            with self.subTest(case=name):
                self._rejects(
                    "probe." + name,
                    _bar_widget_manifest("probe." + name, bar),
                    pattern,
                    files=("Widget.qml",),
                )

    def test_defaults_accept_scalars_and_string_arrays(self):
        bar = (
            'icon = "x"\n'
            'defaults = { enabled = true, count = 0, ratio = -1.5, text = "", '
            'tags = ["a", "b"], empty = [] }\n'
        )
        m = self._load(
            "probe.defaults",
            _bar_widget_manifest("probe.defaults", bar),
            files=("Widget.qml",),
        )
        self.assertEqual(m.bar_widget["defaults"], {
            "enabled": True,
            "count": 0,
            "ratio": -1.5,
            "text": "",
            "tags": ["a", "b"],
            "empty": [],
        })
        self.assertIs(m.bar_widget["defaults"]["enabled"], True)
        self.assertIsInstance(m.bar_widget["defaults"]["ratio"], float)

    def test_defaults_reject_bad_keys_and_values(self):
        cases = [
            ("key-dash", 'icon = "x"\ndefaults = { "bad-key" = 1 }\n', "leaf name"),
            ("key-digit", 'icon = "x"\ndefaults = { "1bad" = 1 }\n', "leaf name"),
            ("value-table", 'icon = "x"\ndefaults = { nested = { a = 1 } }\n',
             "scalar or string array"),
            ("value-list-mixed", 'icon = "x"\ndefaults = { tags = ["a", 1] }\n',
             "array values must be strings"),
            ("value-list-nested", 'icon = "x"\ndefaults = { tags = [["a"]] }\n',
             "array values must be strings"),
            ("not-table-array", 'icon = "x"\ndefaults = []\n', "defaults must be a table"),
            ("not-table-string", 'icon = "x"\ndefaults = "x"\n', "defaults must be a table"),
        ]
        for name, bar, pattern in cases:
            with self.subTest(case=name):
                self._rejects(
                    "probe.dflt." + name,
                    _bar_widget_manifest("probe.dflt." + name, bar),
                    pattern,
                    files=("Widget.qml",),
                )

    def test_material_pill_and_palette_defaults_and_overrides(self):
        default = self._load(
            "probe.pill.default",
            _bar_widget_manifest("probe.pill.default", 'icon = "x"\n'),
            files=("Widget.qml",),
        )
        self.assertIs(default.bar_widget["materialPill"], True)
        self.assertEqual(default.bar_widget["palette"], "default")
        cases = [
            ('materialPill = false\npalette = "primary"\n', False, "primary"),
            ('materialPill = true\npalette = "secondary"\n', True, "secondary"),
            ('materialPill = false\npalette = "tertiary"\n', False, "tertiary"),
            ('materialPill = true\npalette = "default"\n', True, "default"),
        ]
        for index, (extra, pill, palette) in enumerate(cases):
            rel = f"probe.pill.{index}"
            with self.subTest(rel=rel):
                m = self._load(
                    rel,
                    _bar_widget_manifest(rel, 'icon = "x"\n' + extra),
                    files=("Widget.qml",),
                )
                self.assertIs(m.bar_widget["materialPill"], pill)
                self.assertEqual(m.bar_widget["palette"], palette)
                self.assertIs(m.bar_widgets[0]["materialPill"], pill)
                self.assertEqual(m.bar_widgets[0]["palette"], palette)

    def test_material_pill_and_palette_reject_bad_values(self):
        cases = [
            ("pill-string", 'icon = "x"\nmaterialPill = "yes"\n',
             "materialPill must be a boolean"),
            ("pill-int", 'icon = "x"\nmaterialPill = 1\n',
             "materialPill must be a boolean"),
            ("palette-unknown", 'icon = "x"\npalette = "hotpink"\n',
             "palette.*must be one of"),
            ("palette-type", 'icon = "x"\npalette = 1\n',
             "palette.*must be one of"),
            ("palette-empty", 'icon = "x"\npalette = ""\n',
             "palette.*must be one of"),
            ("palette-case", 'icon = "x"\npalette = "Primary"\n',
             "palette.*must be one of"),
        ]
        for name, bar, pattern in cases:
            rel = "probe.badpill." + name
            with self.subTest(case=name):
                self._rejects(
                    rel,
                    _bar_widget_manifest(rel, bar),
                    pattern,
                    files=("Widget.qml",),
                )

    def test_bar_widget_kind_coupling(self):
        orphan = _newform("probe.orphan", 'barWidget = { icon = "x" }\n', kinds='["config"]')
        self._rejects("probe.orphan", orphan, "requires the bar-widget kind")
        missing = _newform(
            "probe.notable",
            '[entryPoints]\n"bar-widget" = "Widget.qml"\n',
            kinds='["bar-widget"]',
        )
        self._rejects(
            "probe.notable", missing, r"bar-widget kind requires a \[barWidget\] table",
            files=("Widget.qml",),
        )
        not_table = _newform(
            "probe.table",
            'barWidget = "nope"\n[entryPoints]\n"bar-widget" = "Widget.qml"\n',
            kinds='["bar-widget"]',
        )
        self._rejects(
            "probe.table", not_table, "barWidget must be a table", files=("Widget.qml",)
        )

    def test_bar_widget_vocabulary_and_identity(self):
        self._rejects(
            "probe.unknown",
            _bar_widget_manifest("probe.unknown", 'icon = "x"\nbogus = 1\n'),
            "unknown barWidget key",
            files=("Widget.qml",),
        )
        for rel, bar in (("probe.noicon", ""),
                         ("probe.emptyicon", 'icon = ""\n'),
                         ("probe.badicon", "icon = 5\n")):
            with self.subTest(case=rel):
                self._rejects(
                    rel,
                    _bar_widget_manifest(rel, bar),
                    "barWidget.icon",
                    files=("Widget.qml",),
                )
        self._rejects(
            "widget",
            _bar_widget_manifest("widget", 'icon = "x"\n'),
            "namespaced",
            files=("Widget.qml",),
        )

    def test_bar_widget_requires_bar_widget_entry_point(self):
        no_entries = _newform(
            "probe.noentries",
            '[barWidget]\nicon = "x"\n',
            kinds='["bar-widget"]',
        )
        self._rejects("probe.noentries", no_entries, "entryPoints")
        wrong_entry = _newform(
            "probe.wrongentry",
            '[entryPoints]\noverlay = "Widget.qml"\n\n[barWidget]\nicon = "x"\n',
            kinds='["bar-widget"]',
        )
        self._rejects(
            "probe.wrongentry", wrong_entry, "entryPoints", files=("Widget.qml",)
        )
        self._rejects(
            "probe.ghost",
            _bar_widget_manifest("probe.ghost", 'icon = "x"\n'),
            "does not exist",
        )


class TestDependenciesSchema(_ExtensionSandboxMixin, unittest.TestCase):

    def test_defaults_and_safe_ids_accepted(self):
        m = self._load("probe.base", _newform("probe.base"))
        self.assertEqual(m.dependencies, [])
        deps = 'dependencies = ["fastfetch", "shell.bar", "io.github.tool", "plain-name"]\n'
        m = self._load("probe.dep", _newform("probe.dep", deps))
        self.assertEqual(
            m.dependencies, ["fastfetch", "shell.bar", "io.github.tool", "plain-name"]
        )
        m = self._load("probe.empty", _newform("probe.empty", "dependencies = []\n"))
        self.assertEqual(m.dependencies, [])

    def test_malformed_dependencies_rejected(self):
        cases = [
            ("scalar", 'dependencies = "base"\n', "array of plugin ids"),
            ("nested", 'dependencies = [["base"]]\n', "non-empty strings"),
            ("number", "dependencies = [1]\n", "non-empty strings"),
            ("empty", 'dependencies = [""]\n', "non-empty strings"),
            ("escape", 'dependencies = ["../escape"]\n', "invalid dependency"),
            ("space", 'dependencies = ["bad id"]\n', "invalid dependency"),
            ("colon", 'dependencies = [":bad"]\n', "invalid dependency"),
            ("duplicate", 'dependencies = ["base", "base"]\n', "duplicate dependency"),
        ]
        for name, body, pattern in cases:
            with self.subTest(case=name):
                self._rejects("probe." + name, _newform("probe." + name, body), pattern)
        self._rejects(
            "probe.self",
            _newform("probe.self", 'dependencies = ["probe.self"]\n'),
            "plugin itself",
        )


class TestBarWidgetsSchema(_ExtensionSandboxMixin, unittest.TestCase):

    def test_legacy_bar_widget_projects_normalized_list(self):
        m = self._load(
            "probe.legacy",
            _bar_widget_manifest(
                "probe.legacy", 'icon = "science"\noptions = "Options.json"\n'
            ),
            files=("Widget.qml", "Options.json"),
        )
        self.assertEqual(m.bar_widgets, [{
            "id": "probe.legacy",
            "icon": "science",
            "entry": "Widget.qml",
            "orientations": ["horizontal"],
            "defaults": {},
            "materialPill": True,
            "palette": "default",
            "singleton": False,
            "options": "Options.json",
        }])
        self.assertEqual(m.bar_widget["icon"], "science")
        self.assertEqual(m.bar_widget["options"], "Options.json")

    def test_multi_widgets_normalize_without_bar_widget_entry_point(self):
        text = _newform(
            "io.example.multi",
            '[entryPoints]\noverlay = "Overlay.qml"\n\n'
            "[[barWidgets]]\n"
            'id = "io.example.multi.clock"\n'
            'icon = "schedule"\n'
            'entry = "Clock.qml"\n'
            'options = "ClockOptions.qml"\n'
            'orientations = ["horizontal", "vertical"]\n'
            'verticalMode = "stack"\n'
            'defaults = { format = "24h", showSeconds = true }\n'
            'materialPill = false\n'
            'palette = "primary"\n'
            "singleton = true\n\n"
            "[[barWidgets]]\n"
            'id = "io.example.multi"\n'
            'icon = "widgets"\n'
            'entry = "Main.qml"\n',
            kinds='["overlay", "bar-widget"]',
        )
        m = self._load(
            "io.example.multi",
            text,
            files=("Overlay.qml", "Clock.qml", "Main.qml", "ClockOptions.qml"),
        )
        self.assertEqual(m.entry_points, {"overlay": "Overlay.qml"})
        self.assertEqual(m.bar_widgets, [
            {
                "id": "io.example.multi.clock",
                "icon": "schedule",
                "entry": "Clock.qml",
                "orientations": ["horizontal", "vertical"],
                "defaults": {"format": "24h", "showSeconds": True},
                "materialPill": False,
                "palette": "primary",
                "singleton": True,
                "options": "ClockOptions.qml",
                "verticalMode": "stack",
            },
            {
                "id": "io.example.multi",
                "icon": "widgets",
                "entry": "Main.qml",
                "orientations": ["horizontal"],
                "defaults": {},
                "materialPill": True,
                "palette": "default",
                "singleton": False,
            },
        ])
        self.assertEqual(m.bar_widget["icon"], "schedule")
        self.assertEqual(m.bar_widget["options"], "ClockOptions.qml")

    def test_multi_widget_material_pill_and_palette_validation(self):
        def manifest(rel: str, extra: str) -> str:
            return _newform(
                rel,
                "[[barWidgets]]\n"
                f'id = "{rel}"\n'
                'icon = "x"\n'
                'entry = "Widget.qml"\n' + extra,
                kinds='["bar-widget"]',
            )

        m = self._load(
            "io.example.pills",
            manifest("io.example.pills",
                     'materialPill = false\npalette = "secondary"\n'),
            files=("Widget.qml",),
        )
        self.assertIs(m.bar_widgets[0]["materialPill"], False)
        self.assertEqual(m.bar_widgets[0]["palette"], "secondary")
        self.assertIs(m.bar_widget["materialPill"], False)
        self.assertEqual(m.bar_widget["palette"], "secondary")
        cases = [
            ('materialPill = "no"\n', "materialPill must be a boolean"),
            ("materialPill = 1\n", "materialPill must be a boolean"),
            ('palette = "pink"\n', "palette.*must be one of"),
            ("palette = true\n", "palette.*must be one of"),
        ]
        for extra, pattern in cases:
            rel = "io.example.badpills"
            with self.subTest(extra=extra):
                self._rejects(rel, manifest(rel, extra), pattern, files=("Widget.qml",))

    def test_single_widget_multi_form_and_entry_point_semantics(self):
        text = _newform(
            "probe.solo",
            "[[barWidgets]]\n"
            'id = "probe.solo"\n'
            'icon = "widgets"\n'
            'entry = "Widget.qml"\n',
            kinds='["bar-widget"]',
        )
        m = self._load("probe.solo", text, files=("Widget.qml",))
        self.assertEqual(m.entry_points, {})
        self.assertEqual(m.bar_widgets[0]["id"], "probe.solo")
        self.assertEqual(m.bar_widgets[0]["singleton"], False)
        forbidden = _newform(
            "probe.forbidden",
            '[entryPoints]\n"bar-widget" = "Other.qml"\n\n'
            "[[barWidgets]]\n"
            'id = "probe.forbidden"\n'
            'icon = "widgets"\n'
            'entry = "Widget.qml"\n',
            kinds='["bar-widget"]',
        )
        self._rejects(
            "probe.forbidden",
            forbidden,
            "must not declare 'bar-widget'",
            files=("Widget.qml", "Other.qml"),
        )

    def test_mutual_exclusion_and_kind_coupling(self):
        both = _newform(
            "probe.both",
            '[entryPoints]\n"bar-widget" = "Widget.qml"\n\n'
            '[barWidget]\nicon = "x"\n\n'
            "[[barWidgets]]\n"
            'id = "probe.both"\n'
            'icon = "y"\n'
            'entry = "Widget.qml"\n',
            kinds='["bar-widget"]',
        )
        self._rejects(
            "probe.both", both, "mutually exclusive", files=("Widget.qml",)
        )
        orphan = _newform(
            "probe.orphan",
            "[[barWidgets]]\n"
            'id = "probe.orphan"\n'
            'icon = "x"\n'
            'entry = "Widget.qml"\n',
            kinds='["config"]',
        )
        self._rejects(
            "probe.orphan", orphan, "requires the bar-widget kind", files=("Widget.qml",)
        )
        missing = _newform("probe.missing", "", kinds='["bar-widget"]')
        self._rejects(
            "probe.missing",
            missing,
            r"bar-widget kind requires a \[barWidget\] table",
            files=("Widget.qml",),
        )
        empty = _newform("probe.empty", "barWidgets = []\n", kinds='["bar-widget"]')
        self._rejects(
            "probe.empty", empty, "non-empty array of tables", files=("Widget.qml",)
        )
        not_list = _newform("probe.notlist", 'barWidgets = "x"\n', kinds='["bar-widget"]')
        self._rejects(
            "probe.notlist", not_list, "non-empty array of tables", files=("Widget.qml",)
        )
        namespaced = _newform(
            "widget",
            "[[barWidgets]]\n"
            'id = "widget"\n'
            'icon = "x"\n'
            'entry = "Widget.qml"\n',
            kinds='["bar-widget"]',
        )
        self._rejects(
            "widget", namespaced, "namespaced", files=("Widget.qml",)
        )

    def test_widget_identity_vocabulary_and_entries(self):
        def manifest(rel: str, items: str) -> str:
            return _newform(rel, "[[barWidgets]]\n" + items, kinds='["bar-widget"]')

        def widget(rel: str, extra: str = 'entry = "Widget.qml"\n') -> str:
            return f'id = "{rel}"\nicon = "x"\n' + extra

        cases = [
            ("probe.unknown", "unknown", 'id = "probe.unknown"\nicon = "x"\nentry = "Widget.qml"\nbogus = 1\n', "unknown \\[\\[barWidgets\\]\\] key"),
            ("probe.noid", "no-id", 'icon = "x"\nentry = "Widget.qml"\n', "barWidgets.id"),
            ("probe.badid", "bad-id", 'id = "probe.!bad"\nicon = "x"\nentry = "Widget.qml"\n', "invalid bar widget id"),
            ("probe.bareid", "bare-id", 'id = "clock"\nicon = "x"\nentry = "Widget.qml"\n', "namespaced"),
            ("probe.foreign", "foreign-id", 'id = "other.plugin"\nicon = "x"\nentry = "Widget.qml"\n', "must be"),
            ("probe.trailing", "trailing-dot", 'id = "probe.trailing."\nicon = "x"\nentry = "Widget.qml"\n', "must be"),
            ("probe.noicon", "no-icon", 'id = "probe.noicon"\nentry = "Widget.qml"\n', "icon"),
            ("probe.emptyicon", "empty-icon", 'id = "probe.emptyicon"\nicon = " "\nentry = "Widget.qml"\n', "icon"),
            ("probe.noentry", "no-entry", 'id = "probe.noentry"\nicon = "x"\n', "entry must be a safe relative path"),
            ("probe.jsentry", "js-entry", 'id = "probe.jsentry"\nicon = "x"\nentry = "Widget.js"\n', r"\.qml"),
            ("probe.escape", "escape-entry", 'id = "probe.escape"\nicon = "x"\nentry = "../Widget.qml"\n', "entry"),
            ("probe.singleton", "odd-singleton", 'id = "probe.singleton"\nicon = "x"\nentry = "Widget.qml"\nsingleton = "yes"\n', "singleton"),
            ("probe.options", "bad-options", 'id = "probe.options"\nicon = "x"\nentry = "Widget.qml"\noptions = "../o.json"\n', "options"),
            ("probe.vert", "vert-missing", 'id = "probe.vert"\nicon = "x"\nentry = "Widget.qml"\norientations = ["vertical"]\n', "verticalMode"),
            ("probe.vert2", "vert-without", 'id = "probe.vert2"\nicon = "x"\nentry = "Widget.qml"\nverticalMode = "stack"\n', "requires vertical orientation"),
            ("probe.dflt", "bad-defaults", 'id = "probe.dflt"\nicon = "x"\nentry = "Widget.qml"\ndefaults = { "bad-key" = 1 }\n', "leaf name"),
        ]
        for rel, name, body, pattern in cases:
            with self.subTest(case=name):
                self._rejects(rel, manifest(rel, body), pattern, files=("Widget.qml",))
        duplicate = widget("probe.duplicate")
        self._rejects(
            "probe.duplicate",
            manifest("probe.duplicate", duplicate + "\n[[barWidgets]]\n" + duplicate),
            "duplicate bar widget id",
            files=("Widget.qml",),
        )
        self._rejects(
            "probe.ghost",
            manifest("probe.ghost", widget("probe.ghost", 'entry = "Ghost.qml"\n')),
            "does not exist",
            files=("Widget.qml",),
        )
        self._rejects(
            "probe.opts",
            manifest("probe.opts", widget("probe.opts", 'entry = "Widget.qml"\noptions = "Options.json"\n')),
            "does not exist",
            files=("Widget.qml",),
        )

    def test_widget_entry_and_options_symlinks_rejected(self):
        outside = self.root / "outside"
        outside.mkdir()
        target = outside / "Target.qml"
        target.write_text("import QtQuick\nItem {}\n", encoding="utf-8")
        plugin = self.root / "probe.links"
        plugin.mkdir(parents=True)
        (plugin / "manifest.toml").write_text(
            _newform(
                "probe.links",
                "[[barWidgets]]\n"
                'id = "probe.links"\n'
                'icon = "x"\n'
                'entry = "Widget.qml"\n'
                'options = "Options.json"\n',
                kinds='["bar-widget"]',
            ),
            encoding="utf-8",
        )
        (plugin / "Widget.qml").symlink_to(target)
        with self.assertRaisesRegex(ValueError, "symlink"):
            manifest.load_manifest(plugin)
        (plugin / "Widget.qml").unlink()
        (plugin / "Widget.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
        (plugin / "Options.json").symlink_to(outside / "missing.json")
        with self.assertRaisesRegex(ValueError, "symlink"):
            manifest.load_manifest(plugin)


class TestSidebarSchema(_ExtensionSandboxMixin, unittest.TestCase):

    def _sidebar_manifest(
        self,
        plugin_id: str,
        sidebar: str,
        *,
        kinds: str = '["sidebar"]',
        entry: str = 'sidebar = "Panel.qml"\n',
    ) -> str:
        return _newform(plugin_id, "[entryPoints]\n" + entry + "\n[sidebar]\n" + sidebar, kinds=kinds)

    def test_minimal_sidebar_normalizes_defaults(self):
        m = self._load(
            "probe.side",
            self._sidebar_manifest("probe.side", 'icon = "notes"\nside = "left"\n'),
            files=("Panel.qml",),
        )
        self.assertEqual(m.kinds, ["sidebar"])
        self.assertEqual(m.entry_points, {"sidebar": "Panel.qml"})
        self.assertEqual(m.sidebar, {
            "id": "probe.side",
            "icon": "notes",
            "side": "left",
            "aliases": [],
            "width": 420,
        })
        self.assertTrue(m.is_runtime)
        self.assertFalse(m.is_deployable)

    def test_full_sidebar_normalizes_values(self):
        m = self._load(
            "probe.fullside",
            self._sidebar_manifest(
                "probe.fullside",
                'id = "probe.fullside.notes"\n'
                'icon = "sticky_note_2"\n'
                'side = "right"\n'
                'aliases = ["notes", "notebook"]\n'
                "width = 600\n",
            ),
            files=("Panel.qml",),
        )
        self.assertEqual(m.sidebar, {
            "id": "probe.fullside.notes",
            "icon": "sticky_note_2",
            "side": "right",
            "aliases": ["notes", "notebook"],
            "width": 600,
        })

    def test_sidebar_id_namespace_rules(self):
        m = self._load(
            "notes",
            self._sidebar_manifest(
                "notes", 'id = "notes.panel"\nicon = "notes"\nside = "left"\n'
            ),
            files=("Panel.qml",),
        )
        self.assertEqual(m.sidebar["id"], "notes.panel")
        bare_default = self._sidebar_manifest("notes", 'icon = "notes"\nside = "left"\n')
        self._rejects("notes", bare_default, "namespaced", files=("Panel.qml",))
        for name, value in (("bad", "probe.!bad"), ("space", "probe.bad id"),
                            ("empty", "")):
            with self.subTest(case=name):
                self._rejects(
                    "probe." + name,
                    self._sidebar_manifest(
                        "probe." + name,
                        f'id = "{value}"\nicon = "notes"\nside = "left"\n',
                    ),
                    "sidebar.id|namespaced",
                    files=("Panel.qml",),
                )
        self._rejects(
            "probe.builtin",
            self._sidebar_manifest(
                "probe.builtin", 'id = "dashboard"\nicon = "notes"\nside = "left"\n'
            ),
            "built-in sidebar role",
            files=("Panel.qml",),
        )

    def test_sidebar_aliases_rules(self):
        for alias in manifest.SIDEBAR_BUILTIN_VOCABULARY:
            with self.subTest(alias=alias):
                self._rejects(
                    "probe.alias." + alias.replace("-", "_"),
                    self._sidebar_manifest(
                        "probe.alias." + alias.replace("-", "_"),
                        f'icon = "notes"\nside = "left"\naliases = ["{alias}"]\n',
                    ),
                    "built-in sidebar role",
                    files=("Panel.qml",),
                )
        cases = [
            ("empty", 'aliases = []\n', "non-empty array"),
            ("string", 'aliases = "notes"\n', "non-empty array"),
            ("upper", 'aliases = ["Notes"]\n', "lowercase"),
            ("space", 'aliases = ["my notes"]\n', "invalid sidebar alias"),
            ("slash", 'aliases = ["a/b"]\n', "invalid sidebar alias"),
            ("dash", 'aliases = ["-notes"]\n', "invalid sidebar alias"),
            ("number", "aliases = [1]\n", "non-empty strings"),
            ("duplicate", 'aliases = ["notes", "notes"]\n', "duplicate sidebar alias"),
        ]
        for name, body, pattern in cases:
            with self.subTest(case=name):
                self._rejects(
                    "probe.side." + name,
                    self._sidebar_manifest(
                        "probe.side." + name, 'icon = "notes"\nside = "left"\n' + body
                    ),
                    pattern,
                    files=("Panel.qml",),
                )

    def test_sidebar_vocabulary_and_range_validation(self):
        cases = [
            ("unknown", 'icon = "x"\nside = "left"\nbogus = 1\n', "unknown sidebar key"),
            ("no-icon", 'side = "left"\n', "sidebar.icon"),
            ("empty-icon", 'icon = ""\nside = "left"\n', "sidebar.icon"),
            ("no-side", 'icon = "x"\n', "sidebar.side"),
            ("bad-side", 'icon = "x"\nside = "top"\n', "sidebar.side"),
            ("width-low", 'icon = "x"\nside = "left"\nwidth = 279\n', "between 280 and 720"),
            ("width-high", 'icon = "x"\nside = "left"\nwidth = 721\n', "between 280 and 720"),
            ("width-bool", 'icon = "x"\nside = "left"\nwidth = true\n', "must be an integer"),
            ("width-float", 'icon = "x"\nside = "left"\nwidth = 420.5\n', "must be an integer"),
            ("width-string", 'icon = "x"\nside = "left"\nwidth = "420"\n', "must be an integer"),
        ]
        for name, body, pattern in cases:
            with self.subTest(case=name):
                self._rejects(
                    "probe.v." + name,
                    self._sidebar_manifest("probe.v." + name, body),
                    pattern,
                    files=("Panel.qml",),
                )
        for width in (280, 720):
            with self.subTest(width=width):
                m = self._load(
                    f"probe.width{width}",
                    self._sidebar_manifest(
                        f"probe.width{width}",
                        f'icon = "x"\nside = "left"\nwidth = {width}\n',
                    ),
                    files=("Panel.qml",),
                )
                self.assertEqual(m.sidebar["width"], width)

    def test_sidebar_kind_coupling_and_entry_point(self):
        orphan = _newform(
            "probe.orphan",
            '[sidebar]\nicon = "notes"\nside = "left"\n',
            kinds='["overlay"]',
        )
        self._rejects(
            "probe.orphan", orphan, "requires the sidebar kind", files=("Panel.qml",)
        )
        missing_table = _newform(
            "probe.notable", '[entryPoints]\nsidebar = "Panel.qml"\n', kinds='["sidebar"]'
        )
        self._rejects(
            "probe.notable",
            missing_table,
            r"sidebar kind requires a \[sidebar\] table",
            files=("Panel.qml",),
        )
        missing_entry = _newform(
            "probe.noentry",
            '[sidebar]\nicon = "notes"\nside = "left"\n',
            kinds='["sidebar"]',
        )
        self._rejects("probe.noentry", missing_entry, "entryPoints", files=("Panel.qml",))
        wrong_entry = _newform(
            "probe.wrong",
            '[entryPoints]\noverlay = "Panel.qml"\n\n[sidebar]\nicon = "notes"\nside = "left"\n',
            kinds='["sidebar"]',
        )
        self._rejects("probe.wrong", wrong_entry, "entryPoints", files=("Panel.qml",))
        ghost = _newform(
            "probe.ghost",
            '[entryPoints]\nsidebar = "Ghost.qml"\n\n[sidebar]\nicon = "notes"\nside = "left"\n',
            kinds='["sidebar"]',
        )
        self._rejects("probe.ghost", ghost, "does not exist", files=("Panel.qml",))
        not_table = _newform(
            "probe.table",
            'sidebar = "x"\n[entryPoints]\nsidebar = "Panel.qml"\n',
            kinds='["sidebar"]',
        )
        self._rejects("probe.table", not_table, "sidebar must be a table", files=("Panel.qml",))
        compose = _newform(
            "probe.compose",
            '[entryPoints]\noverlay = "Overlay.qml"\nsidebar = "Panel.qml"\n\n'
            '[sidebar]\nicon = "notes"\nside = "left"\n',
            kinds='["overlay", "sidebar"]',
        )
        m = self._load(
            "probe.compose", compose, files=("Overlay.qml", "Panel.qml")
        )
        self.assertEqual(m.entry_points, {"overlay": "Overlay.qml", "sidebar": "Panel.qml"})
        self.assertEqual(m.sidebar["id"], "probe.compose")


class TestSidebarMultiSchema(_ExtensionSandboxMixin, unittest.TestCase):

    def _multi_manifest(
        self,
        plugin_id: str,
        panels: str,
        *,
        kinds: str = '["sidebar"]',
        extra: str = "",
    ) -> str:
        return _newform(plugin_id, extra + panels, kinds=kinds)

    def test_multi_sidebar_normalizes_panels_and_projects_first(self):
        body = (
            '[[sidebars]]\nid = "probe.multi.one"\nicon = "notes"\n'
            'side = "left"\naliases = ["multi-one"]\nwidth = 360\nentry = "One.qml"\n\n'
            '[[sidebars]]\nid = "probe.multi.two"\nicon = "widgets"\n'
            'side = "right"\nentry = "Two.qml"\n'
        )
        m = self._load(
            "probe.multi",
            self._multi_manifest("probe.multi", body),
            files=("One.qml", "Two.qml"),
        )
        self.assertEqual(m.entry_points, {})
        self.assertEqual(m.sidebars, [
            {
                "id": "probe.multi.one",
                "icon": "notes",
                "side": "left",
                "aliases": ["multi-one"],
                "width": 360,
                "entry": "One.qml",
            },
            {
                "id": "probe.multi.two",
                "icon": "widgets",
                "side": "right",
                "aliases": [],
                "width": 420,
                "entry": "Two.qml",
            },
        ])
        self.assertEqual(m.sidebar, {
            "id": "probe.multi.one",
            "icon": "notes",
            "side": "left",
            "aliases": ["multi-one"],
            "width": 360,
        })

    def test_multi_sidebar_allows_bare_plugin_id_with_namespaced_panels(self):
        body = (
            '[[sidebars]]\nid = "notes.one"\nicon = "notes"\nside = "left"\nentry = "One.qml"\n'
        )
        m = self._load("notes", self._multi_manifest("notes", body), files=("One.qml",))
        self.assertEqual([panel["id"] for panel in m.sidebars], ["notes.one"])
        self.assertEqual(m.sidebar["id"], "notes.one")

    def test_multi_sidebar_rules(self):
        both = _newform(
            "probe.both",
            '[entryPoints]\nsidebar = "One.qml"\n\n[sidebar]\nicon = "notes"\nside = "left"\n\n'
            '[[sidebars]]\nid = "probe.both.one"\nicon = "notes"\nside = "left"\nentry = "One.qml"\n',
            kinds='["sidebar"]',
        )
        self._rejects("probe.both", both, "mutually exclusive", files=("One.qml",))
        orphan = _newform(
            "probe.orphan",
            '[[sidebars]]\nid = "probe.orphan.one"\nicon = "notes"\nside = "left"\nentry = "One.qml"\n',
            kinds='["overlay"]',
        )
        self._rejects("probe.orphan", orphan, "requires the sidebar kind", files=("One.qml",))
        no_entry = self._multi_manifest(
            "probe.noentry",
            '[[sidebars]]\nid = "probe.noentry.one"\nicon = "notes"\nside = "left"\n',
        )
        self._rejects("probe.noentry", no_entry, "entry", files=("One.qml",))
        bad_prefix = self._multi_manifest(
            "probe.prefix",
            '[[sidebars]]\nid = "other.panel"\nicon = "notes"\nside = "left"\nentry = "One.qml"\n',
        )
        self._rejects("probe.prefix", bad_prefix, "must be 'probe.prefix' or", files=("One.qml",))
        dup = self._multi_manifest(
            "probe.dup",
            '[[sidebars]]\nid = "probe.dup.one"\nicon = "notes"\nside = "left"\nentry = "One.qml"\n\n'
            '[[sidebars]]\nid = "probe.dup.one"\nicon = "notes"\nside = "right"\nentry = "One.qml"\n',
        )
        self._rejects("probe.dup", dup, "duplicate sidebar id", files=("One.qml",))
        with_entry = _newform(
            "probe.withentry",
            '[entryPoints]\nsidebar = "One.qml"\n\n'
            '[[sidebars]]\nid = "probe.withentry.one"\nicon = "notes"\nside = "left"\nentry = "One.qml"\n',
            kinds='["sidebar"]',
        )
        self._rejects("probe.withentry", with_entry, "must not declare 'sidebar'", files=("One.qml",))
        ghost = self._multi_manifest(
            "probe.ghost",
            '[[sidebars]]\nid = "probe.ghost.one"\nicon = "notes"\nside = "left"\nentry = "Ghost.qml"\n',
        )
        self._rejects("probe.ghost", ghost, "does not exist", files=("One.qml",))
        suffix = self._multi_manifest(
            "probe.suffix",
            '[[sidebars]]\nid = "probe.suffix.one"\nicon = "notes"\nside = "left"\nentry = "One.txt"\n',
        )
        self._rejects("probe.suffix", suffix, ".qml", files=("One.txt",))
        unknown = self._multi_manifest(
            "probe.unknown",
            '[[sidebars]]\nid = "probe.unknown.one"\nicon = "notes"\nside = "left"\nentry = "One.qml"\nbogus = 1\n',
        )
        self._rejects("probe.unknown", unknown, "unknown \\[\\[sidebars\\]\\] key", files=("One.qml",))
        empty = _newform("probe.empty", "sidebars = []\n", kinds='["sidebar"]')
        self._rejects("probe.empty", empty, "non-empty array", files=("One.qml",))


class TestServiceSchema(_ExtensionSandboxMixin, unittest.TestCase):

    def _manifest(self, rel: str, table: str = "", *, entry: str = 'service = "Driver.qml"\n') -> str:
        body = "[entryPoints]\n" + entry + ("\n" + table if table else "")
        return _newform(rel, body, kinds='["service"]')

    def test_missing_service_table_keeps_legacy_behavior(self):
        m = self._load("probe.legacy", self._manifest("probe.legacy"), files=("Driver.qml",))
        self.assertEqual(m.kinds, ["service"])
        self.assertEqual(m.entry_points, {"service": "Driver.qml"})
        self.assertIsNone(m.service)
        for name in ("niri", "umbriel", "power"):
            with self.subTest(plugin=name):
                real = manifest.load_manifest(
                    self.env.repo_dir / "shell" / "plugins" / name, namespace="shell."
                )
                self.assertIsNone(real.service)

    def test_service_table_defaults_and_overrides(self):
        m = self._load(
            "probe.empty",
            self._manifest("probe.empty", "[service]\n"),
            files=("Driver.qml",),
        )
        self.assertEqual(m.service, {
            "readyProperty": "serviceReady",
            "errorProperty": "serviceError",
            "healthTimeoutMs": 5000,
            "restart": "on-error",
            "maxRestarts": 3,
            "backoffMs": 0,
        })
        m = self._load(
            "probe.custom",
            self._manifest(
                "probe.custom",
                "[service]\n"
                'readyProperty = "healthReady"\n'
                'errorProperty = "healthError"\n'
                "healthTimeoutMs = 12000\n"
                'restart = "none"\n'
                "maxRestarts = 7\n"
                "backoffMs = 750\n",
            ),
            files=("Driver.qml",),
        )
        self.assertEqual(m.service, {
            "readyProperty": "healthReady",
            "errorProperty": "healthError",
            "healthTimeoutMs": 12000,
            "restart": "none",
            "maxRestarts": 7,
            "backoffMs": 750,
        })
        m = self._load(
            "probe.ready",
            self._manifest("probe.ready", '[service]\nreadyProperty = "okReady"\n'),
            files=("Driver.qml",),
        )
        self.assertEqual(m.service, {
            "readyProperty": "okReady",
            "errorProperty": "serviceError",
            "healthTimeoutMs": 5000,
            "restart": "on-error",
            "maxRestarts": 3,
            "backoffMs": 0,
        })
        m = self._load(
            "probe.error",
            self._manifest("probe.error", '[service]\nerrorProperty = "okError"\n'),
            files=("Driver.qml",),
        )
        self.assertEqual(m.service["readyProperty"], "serviceReady")
        self.assertEqual(m.service["errorProperty"], "okError")

    def test_service_vocabulary_and_bounds(self):
        cases = [
            ("unknown", 'bogus = 1\n', "unknown service key"),
            ("ready-dash", 'readyProperty = "bad-name"\n', "service.readyProperty"),
            ("ready-digit", 'readyProperty = "1bad"\n', "service.readyProperty"),
            ("ready-upper", 'readyProperty = "Ready"\n', "service.readyProperty"),
            ("ready-empty", 'readyProperty = ""\n', "service.readyProperty"),
            ("ready-number", "readyProperty = 5\n", "service.readyProperty"),
            ("error-dash", 'errorProperty = "bad-name"\n', "service.errorProperty"),
            ("same-prop", 'readyProperty = "same"\nerrorProperty = "same"\n', "must differ"),
            ("timeout-low", "healthTimeoutMs = 499\n", "between 500 and 60000"),
            ("timeout-high", "healthTimeoutMs = 60001\n", "between 500 and 60000"),
            ("timeout-bool", "healthTimeoutMs = true\n", "must be an integer"),
            ("timeout-float", "healthTimeoutMs = 500.5\n", "must be an integer"),
            ("timeout-string", 'healthTimeoutMs = "500"\n', "must be an integer"),
            ("restart-bad", 'restart = "always"\n', "service.restart"),
            ("restart-number", "restart = 1\n", "service.restart"),
            ("max-low", "maxRestarts = 0\n", "between 1 and 10"),
            ("max-high", "maxRestarts = 11\n", "between 1 and 10"),
            ("max-bool", "maxRestarts = true\n", "must be an integer"),
            ("max-float", "maxRestarts = 2.5\n", "must be an integer"),
            ("max-string", 'maxRestarts = "3"\n', "must be an integer"),
            ("backoff-low", "backoffMs = -1\n", "between 0 and 60000"),
            ("backoff-high", "backoffMs = 60001\n", "between 0 and 60000"),
            ("backoff-bool", "backoffMs = false\n", "must be an integer"),
            ("backoff-float", "backoffMs = 100.5\n", "must be an integer"),
            ("backoff-string", 'backoffMs = "100"\n', "must be an integer"),
        ]
        for name, body, pattern in cases:
            with self.subTest(case=name):
                self._rejects(
                    "probe.svc." + name,
                    self._manifest("probe.svc." + name, "[service]\n" + body),
                    pattern,
                    files=("Driver.qml",),
                )
        for timeout in (500, 60000):
            with self.subTest(timeout=timeout):
                m = self._load(
                    f"probe.svc{timeout}",
                    self._manifest(
                        f"probe.svc{timeout}",
                        "[service]\n" f"healthTimeoutMs = {timeout}\n",
                    ),
                    files=("Driver.qml",),
                )
                self.assertEqual(m.service["healthTimeoutMs"], timeout)
        for max_restarts, backoff in ((1, 0), (10, 60000)):
            with self.subTest(max_restarts=max_restarts, backoff=backoff):
                m = self._load(
                    f"probe.svclimits{max_restarts}",
                    self._manifest(
                        f"probe.svclimits{max_restarts}",
                        "[service]\n"
                        f"maxRestarts = {max_restarts}\n"
                        f"backoffMs = {backoff}\n",
                    ),
                    files=("Driver.qml",),
                )
                self.assertEqual(m.service["maxRestarts"], max_restarts)
                self.assertEqual(m.service["backoffMs"], backoff)

    def test_service_kind_coupling_and_table_shape(self):
        orphan = _newform(
            "probe.orphan",
            '[service]\nrestart = "none"\n',
            kinds='["overlay"]',
        )
        self._rejects("probe.orphan", orphan, "requires the service kind")
        not_table = _newform(
            "probe.notable",
            'service = "x"\n[entryPoints]\nservice = "Driver.qml"\n',
            kinds='["service"]',
        )
        self._rejects(
            "probe.notable", not_table, "service must be a table", files=("Driver.qml",)
        )
        compose = _newform(
            "probe.compose",
            '[entryPoints]\noverlay = "Overlay.qml"\nservice = "Driver.qml"\n\n'
            '[service]\nrestart = "none"\n',
            kinds='["overlay", "service"]',
        )
        m = self._load(
            "probe.compose", compose, files=("Overlay.qml", "Driver.qml")
        )
        self.assertEqual(m.entry_points, {"overlay": "Overlay.qml", "service": "Driver.qml"})
        self.assertEqual(m.service["restart"], "none")


class TestCompositorSchema(_ExtensionSandboxMixin, unittest.TestCase):
    """[compositor]: session rules, category gate, root-dependent obligation."""

    def test_shell_compositor_normalizes_session_rules(self):
        body = (
            '[[compositor.session]]\n'
            'desktop = "niri"\n'
            'env = ["NIRI_SOCKET"]\n'
            'priority = 30\n'
            '[[compositor.session]]\n'
            'desktop = "niri"\n'
            'priority = 0\n'
            '[[compositor.session]]\n'
            'env = ["NIRI_SOCKET", "_XDG2"]\n'
        )
        m = self._load(
            "comp",
            _compositor_manifest("shell.comp", body),
            files=("Driver.qml",),
            namespace="shell.",
        )
        self.assertEqual(m.id, "shell.comp")
        self.assertEqual(m.category, "compositor")
        self.assertEqual(m.compositor, {"session": [
            {"desktop": "niri", "env": ["NIRI_SOCKET"], "priority": 30},
            {"desktop": "niri", "priority": 0},
            {"env": ["NIRI_SOCKET", "_XDG2"]},
        ]})
        self.assertNotIn("env", m.compositor["session"][1])
        self.assertNotIn("desktop", m.compositor["session"][2])
        self.assertNotIn("priority", m.compositor["session"][2])

    def test_third_party_compositor_infers_origin_and_normalizes_rules(self):
        plugin = self.env.data_dir / "plugins" / "io.example.wm"
        plugin.mkdir(parents=True)
        (plugin / "Driver.qml").write_text("// d\n", encoding="utf-8")
        text = _newform(
            "io.example.wm",
            'category = "compositor"\n'
            '[entryPoints]\nservice = "Driver.qml"\n'
            '[[compositor.session]]\ndesktop = "wm"\nenv = ["WM_SOCKET"]\n',
            kinds='["service"]',
        )
        (plugin / "manifest.toml").write_text(text, encoding="utf-8")
        m = manifest.load_manifest(plugin)
        self.assertEqual(m.origin, "third-party")
        self.assertEqual(m.compositor, {
            "session": [{"desktop": "wm", "env": ["WM_SOCKET"]}],
        })
        self.assertNotIn("priority", m.compositor["session"][0])

    def test_config_root_official_compositor_may_omit_table(self):
        m = self._load("fakewm", _newform("fakewm", 'category = "compositor"\n'))
        self.assertEqual(m.origin, "official")
        self.assertEqual(m.category, "compositor")
        self.assertIsNone(m.compositor)
        with_table = self._load(
            "fakewm2",
            _newform(
                "fakewm2",
                'category = "compositor"\n'
                '[[compositor.session]]\ndesktop = "fakewm"\npriority = 1\n',
            ),
        )
        self.assertEqual(with_table.compositor, {
            "session": [{"desktop": "fakewm", "priority": 1}],
        })

    def test_config_root_official_compositor_declares_engine_facts(self):
        m = self._load(
            "fakewm",
            _newform(
                "fakewm",
                'category = "compositor"\n'
                '[compositor]\n'
                'outputs_cmd = ["fakewm", "outputs"]\n'
                'main = true\n'
                'start_cmd = "fakewm-session"\n',
            ),
        )
        self.assertEqual(m.origin, "official")
        self.assertEqual(m.compositor, {
            "outputs_cmd": ["fakewm", "outputs"],
            "main": True,
            "start_cmd": "fakewm-session",
        })

    def test_shell_compositor_keeps_engine_facts_alongside_session(self):
        body = (
            "[compositor]\n"
            'outputs_cmd = ["probe", "outputs"]\n'
            "main = false\n"
            'start_cmd = "probe-session"\n'
            '[[compositor.session]]\ndesktop = "probe"\n'
        )
        m = self._load(
            "comp",
            _compositor_manifest("shell.comp", body),
            files=("Driver.qml",),
            namespace="shell.",
        )
        self.assertEqual(m.compositor, {
            "session": [{"desktop": "probe"}],
            "outputs_cmd": ["probe", "outputs"],
            "main": False,
            "start_cmd": "probe-session",
        })

    def test_shell_and_third_party_compositors_require_rules(self):
        for rel, plugin_id, body, pattern, kwargs in (
            ("comp", "shell.comp", "", "compositor plugins must declare",
             {"namespace": "shell."}),
            ("comp", "shell.comp", "[compositor]\n",
             "compositor.session must be a non-empty array", {"namespace": "shell."}),
            ("comp", "shell.comp", "[compositor]\nsession = []\n",
             "compositor.session must be a non-empty array", {"namespace": "shell."}),
            ("io.example.wm", "io.example.wm", "", "compositor plugins must declare",
             {"origin": "third-party"}),
            ("io.example.wm", "io.example.wm", "[compositor]\nsession = []\n",
             "compositor.session must be a non-empty array", {"origin": "third-party"}),
            ("comp", "shell.comp", '[compositor]\noutputs_cmd = ["probe", "outputs"]\n',
             "compositor.session must be a non-empty array", {"namespace": "shell."}),
            ("io.example.wm", "io.example.wm", "[compositor]\nmain = true\n",
             "compositor.session must be a non-empty array", {"origin": "third-party"}),
        ):
            with self.subTest(rel=rel, body=body, kwargs=kwargs):
                self._rejects(
                    rel,
                    _compositor_manifest(plugin_id, body),
                    pattern,
                    files=("Driver.qml",),
                    **kwargs,
                )
        auto = self.env.data_dir / "plugins" / "io.example.auto"
        auto.mkdir(parents=True)
        (auto / "Driver.qml").write_text("// d\n", encoding="utf-8")
        (auto / "manifest.toml").write_text(
            _compositor_manifest("io.example.auto", ""), encoding="utf-8"
        )
        with self.assertRaisesRegex(ValueError, "compositor plugins must declare"):
            manifest.load_manifest(auto)
        self._rejects(
            "fakewm3",
            _newform("fakewm3", 'category = "compositor"\n[compositor]\n'),
            "compositor.session must be a non-empty array",
        )

    def test_compositor_table_requires_compositor_category(self):
        for category in ("dev", None):
            with self.subTest(category=category):
                self._rejects(
                    "comp",
                    _compositor_manifest(
                        "shell.comp",
                        '[[compositor.session]]\ndesktop = "niri"\n',
                        category=category,
                    ),
                    "requires category",
                    files=("Driver.qml",),
                    namespace="shell.",
                )
        self._rejects(
            "comp",
            _newform(
                "shell.comp",
                'category = "compositor"\ncompositor = "niri"\n'
                '[entryPoints]\nservice = "Driver.qml"\n',
                kinds='["service"]',
            ),
            "compositor must be a table",
            files=("Driver.qml",),
            namespace="shell.",
        )

    def test_compositor_session_and_rule_vocabulary(self):
        cases = [
            ("unknown-key",
             '[compositor]\nbogus = 1\n[[compositor.session]]\ndesktop = "niri"\n',
             "unknown compositor key"),
            ("session-string", '[compositor]\nsession = "niri"\n', "non-empty array"),
            ("session-empty", "[compositor]\nsession = []\n", "non-empty array"),
            ("session-table", '[compositor]\nsession = { desktop = "niri" }\n',
             "non-empty array"),
            ("rule-not-table", '[compositor]\nsession = ["niri"]\n',
             "rules must be tables"),
            ("rule-unknown",
             '[[compositor.session]]\ndesktop = "niri"\nbogus = 1\n',
             "unknown compositor.session rule key"),
            ("desktop-empty",
             '[[compositor.session]]\ndesktop = ""\nenv = ["NIRI_SOCKET"]\n',
             "desktop must be a non-empty string"),
            ("desktop-type", '[[compositor.session]]\ndesktop = 5\n',
             "desktop must be a non-empty string"),
            ("env-empty", '[[compositor.session]]\ndesktop = "niri"\nenv = []\n',
             "env must be a non-empty array"),
            ("env-string", '[[compositor.session]]\nenv = "NIRI_SOCKET"\n',
             "env must be a non-empty array"),
            ("neither", "[[compositor.session]]\npriority = 1\n",
             "needs desktop or env"),
        ]
        for name, body, pattern in cases:
            with self.subTest(case=name):
                self._rejects(
                    "comp",
                    _compositor_manifest("shell.comp", body),
                    pattern,
                    files=("Driver.qml",),
                    namespace="shell.",
                )

    def test_compositor_env_names_and_priority_types(self):
        for name in ("1BAD", "BAD-NAME", "bad name", ""):
            with self.subTest(env=name):
                self._rejects(
                    "comp",
                    _compositor_manifest(
                        "shell.comp", f'[[compositor.session]]\nenv = ["{name}"]\n'
                    ),
                    "env name.*invalid",
                    files=("Driver.qml",),
                    namespace="shell.",
                )
        for value in ("true", "1.5", '"high"'):
            with self.subTest(priority=value):
                self._rejects(
                    "comp",
                    _compositor_manifest(
                        "shell.comp",
                        f'[[compositor.session]]\ndesktop = "niri"\npriority = {value}\n',
                    ),
                    "priority must be an integer",
                    files=("Driver.qml",),
                    namespace="shell.",
                )

    def test_compositor_engine_facts_vocabulary(self):
        cases = [
            ("outputs-string", '[compositor]\noutputs_cmd = "niri"\n',
             "outputs_cmd must be a non-empty array"),
            ("outputs-empty", "[compositor]\noutputs_cmd = []\n",
             "outputs_cmd must be a non-empty array"),
            ("outputs-int", "[compositor]\noutputs_cmd = [1]\n",
             "entries must be non-empty strings"),
            ("outputs-blank", '[compositor]\noutputs_cmd = ["niri", " "]\n',
             "entries must be non-empty strings"),
            ("main-string", '[compositor]\nmain = "true"\n',
             "main must be a boolean"),
            ("main-int", "[compositor]\nmain = 1\n",
             "main must be a boolean"),
            ("start-empty", '[compositor]\nstart_cmd = ""\n',
             "start_cmd must be a non-empty string"),
            ("start-blank", '[compositor]\nstart_cmd = "   "\n',
             "start_cmd must be a non-empty string"),
            ("start-int", "[compositor]\nstart_cmd = 5\n",
             "start_cmd must be a non-empty string"),
        ]
        for name, body, pattern in cases:
            with self.subTest(case=name):
                self._rejects(
                    "fakewm",
                    _newform("fakewm", 'category = "compositor"\n' + body),
                    pattern,
                )

    def test_compositor_capabilities_vocabulary(self):
        m = self._load(
            "fakewm",
            _newform(
                "fakewm",
                'category = "compositor"\n'
                '[compositor]\ncapabilities = ["super-key-a11y"]\n',
            ),
        )
        self.assertEqual(m.compositor, {"capabilities": ["super-key-a11y"]})
        cases = [
            ("empty", "capabilities = []", "non-empty array"),
            ("string", 'capabilities = "super-key-a11y"', "non-empty array"),
            ("unknown", 'capabilities = ["teleport"]', "unknown compositor capability"),
            ("duplicate",
             'capabilities = ["super-key-a11y", "super-key-a11y"]',
             "duplicate compositor capability"),
            ("nonstring", "capabilities = [1]", "unknown compositor capability"),
        ]
        for name, body, pattern in cases:
            with self.subTest(case=name):
                self._rejects(
                    "fakewm",
                    _newform("fakewm", 'category = "compositor"\n[compositor]\n' + body + "\n"),
                    pattern,
                )

    def test_multiple_main_compositor_declarations_rejected(self):
        self._plugin("wmone", _newform(
            "wmone", 'category = "compositor"\n[compositor]\nmain = true\n'))
        self._plugin("wmtwo", _newform(
            "wmtwo", 'category = "compositor"\n[compositor]\nmain = true\n'))
        with self.assertRaisesRegex(ValueError, "multiple compositors declare main = true"):
            manifest.discover_manifest_apps(root=self.root)

    def test_single_main_compositor_declaration_accepted(self):
        self._plugin("wmone", _newform(
            "wmone", 'category = "compositor"\n[compositor]\nmain = true\n'))
        self._plugin("wmtwo", _newform(
            "wmtwo", 'category = "compositor"\n[compositor]\nmain = false\n'))
        self.assertEqual(
            [name for name, _ in manifest.discover_manifest_apps(root=self.root)],
            ["wmone", "wmtwo"],
        )


class TestManifestRuntimeParityHardening(unittest.TestCase):

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self.root = self._ctx.home / "hardening"
        self.root.mkdir(parents=True, exist_ok=True)

    def tearDown(self):
        self._ctx.__exit__(None, None, None)

    def _plugin(self, rel: str, text: str, files: tuple = ()):
        plugin = self.root / rel
        plugin.mkdir(parents=True)
        (plugin / "manifest.toml").write_text(text, encoding="utf-8")
        for name in files:
            path = plugin / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("// file\n", encoding="utf-8")
        return plugin

    def test_entry_points_require_qml_suffix(self):
        plugin = self._plugin(
            "suffix",
            _newform("suffix", '[entryPoints]\noverlay = "Panel.js"\n', kinds='["overlay"]'),
            files=("Panel.js",),
        )
        with self.assertRaisesRegex(ValueError, r"\.qml"):
            manifest.load_manifest(plugin)

    def test_entry_point_symlink_rejected(self):
        outside = self.root / "outside.qml"
        outside.write_text("// outside\n", encoding="utf-8")
        plugin = self._plugin(
            "link-entry",
            _newform("link-entry", '[entryPoints]\noverlay = "Panel.qml"\n', kinds='["overlay"]'),
        )
        (plugin / "Panel.qml").symlink_to(outside)
        with self.assertRaisesRegex(ValueError, "symlink"):
            manifest.load_manifest(plugin)

    def test_settings_source_symlink_rejected(self):
        outside = self.root / "outside-page.qml"
        outside.write_text("// outside\n", encoding="utf-8")
        body = (
            '[[settings]]\n'
            'id = "page"\n'
            'title = "Page"\n'
            'context = "Page"\n'
            'icon = "icon"\n'
            'description = "d"\n'
            'group = "g"\n'
            'source = "Page.qml"\n'
        )
        plugin = self._plugin("link-source", _newform("link-source", body))
        (plugin / "Page.qml").symlink_to(outside)
        with self.assertRaisesRegex(ValueError, "symlink"):
            manifest.load_manifest(plugin)

    def test_bar_widget_options_symlink_rejected(self):
        outside = self.root / "outside.json"
        outside.write_text("{}\n", encoding="utf-8")
        plugin = self._plugin(
            "probe.options",
            _bar_widget_manifest("probe.options", 'icon = "x"\noptions = "Options.json"\n'),
            files=("Widget.qml",),
        )
        (plugin / "Options.json").symlink_to(outside)
        with self.assertRaisesRegex(ValueError, "symlink"):
            manifest.load_manifest(plugin)

    def test_manifest_symlink_rejected(self):
        plugin = self.root / "link-manifest"
        plugin.mkdir(parents=True)
        real = self.root / "real-manifest.toml"
        real.write_text(_newform("link-manifest"), encoding="utf-8")
        (plugin / "manifest.toml").symlink_to(real)
        with self.assertRaisesRegex(ValueError, "symlink"):
            manifest.load_manifest(plugin)

    def test_control_keys_unique_across_routes(self):
        body = (
            '[[settings]]\n'
            'id = "one"\n'
            'title = "One"\n'
            'context = "One"\n'
            'icon = "icon"\n'
            'description = "d"\n'
            'group = "g"\n'
            'order = 1\n'
            'controls = [{ key = "enabled", type = "switch", title = "Enabled" }]\n'
            '[[settings]]\n'
            'id = "two"\n'
            'title = "Two"\n'
            'context = "Two"\n'
            'icon = "icon"\n'
            'description = "d"\n'
            'group = "g"\n'
            'order = 2\n'
            'controls = [{ key = "enabled", type = "switch", title = "Enabled" }]\n'
        )
        plugin = self._plugin("dup-control", _newform("dup-control", body))
        with self.assertRaisesRegex(ValueError, "already declared"):
            manifest.load_manifest(plugin)

    def test_power_menu_confirmation_requires_power_menu_target(self):
        base = (
            '[[actions]]\n'
            'id = "nyxuri:probe.menu:open"\n'
            'target = "probe.menu"\n'
            'method = "open"\n'
            'confirmation = "power-menu"\n'
            '[actions.search]\n'
            'title = "Open"\ndescription = "Open"\ncontext = "Actions"\nicon = "power"\n'
        )
        plugin = self._plugin("bad-confirm", _newform("bad-confirm", base))
        with self.assertRaisesRegex(ValueError, "confirmation"):
            manifest.load_manifest(plugin)
        good = (
            '[[actions]]\n'
            'id = "nyxuri:power-menu:open"\n'
            'target = "power-menu"\n'
            'method = "open"\n'
            'confirmation = "power-menu"\n'
            '[actions.search]\n'
            'title = "Power menu"\ndescription = "Open"\ncontext = "Actions"\nicon = "power"\n'
        )
        ok = self._plugin("good-confirm", _newform("good-confirm", good))
        self.assertEqual(manifest.load_manifest(ok).actions[0]["confirmation"], "power-menu")

    def test_availability_dock_previews_removed(self):
        body = (
            '[[actions]]\n'
            'id = "nyxuri:probe.dock:open"\n'
            'target = "probe.dock"\n'
            'method = "open"\n'
            'availability = "dock-previews"\n'
            '[actions.search]\n'
            'title = "Open"\ndescription = "Open"\ncontext = "Actions"\nicon = "dock"\n'
        )
        plugin = self._plugin("dock-availability", _newform("dock-availability", body))
        with self.assertRaisesRegex(ValueError, "availability"):
            manifest.load_manifest(plugin)


class TestToolsSchema(_ExtensionSandboxMixin, unittest.TestCase):

    def test_tools_normalize_optional_fields_and_defaults(self):
        body = (
            '[[tools]]\n'
            'id = "probe-launch"\n'
            'action = "launcher"\n'
            'entry = "tools/run.py"\n'
            'args = ["--flag", "value"]\n'
            'label = "Probe Launcher"\n'
            'description = "Launch the probe"\n'
        )
        m = self._load("probe.tools", _newform("probe.tools", body), files=("tools/run.py",))
        self.assertEqual(m.tools, [{
            "id": "probe-launch",
            "action": "launcher",
            "entry": "tools/run.py",
            "args": ["--flag", "value"],
            "label": "Probe Launcher",
            "description": "Launch the probe",
        }])
        minimal = self._load(
            "probe.min",
            _newform(
                "probe.min",
                '[[tools]]\nid = "probe-translate"\naction = "translate"\n'
                'entry = "run.sh"\n',
            ),
            files=("run.sh",),
        )
        self.assertEqual(minimal.tools, [{
            "id": "probe-translate",
            "action": "translate",
            "entry": "run.sh",
            "args": [],
        }])

    def test_tools_vocabulary_and_path_safety(self):
        cases = [
            ("not-array", 'tools = "x"\n', "array of tables"),
            ("not-table", 'tools = ["x"]\n', "must be a table"),
            ("unknown-key",
             '[[tools]]\nid = "t"\naction = "launcher"\nentry = "run.py"\nbogus = 1\n',
             "unknown \\[\\[tools\\]\\] key"),
            ("missing-id", '[[tools]]\naction = "launcher"\nentry = "run.py"\n',
             "tools.id"),
            ("bad-id", '[[tools]]\nid = "../t"\naction = "launcher"\nentry = "run.py"\n',
             "invalid stable id"),
            ("missing-action", '[[tools]]\nid = "t"\nentry = "run.py"\n',
             "action"),
            ("unknown-action",
             '[[tools]]\nid = "t"\naction = "teleport"\nentry = "run.py"\n',
             "not in the vocabulary"),
            ("missing-entry", '[[tools]]\nid = "t"\naction = "launcher"\n',
             "entry"),
            ("traversal",
             '[[tools]]\nid = "t"\naction = "launcher"\nentry = "../run.py"\n',
             "unsafe relative path"),
            ("absolute",
             '[[tools]]\nid = "t"\naction = "launcher"\nentry = "/run.py"\n',
             "unsafe relative path"),
            ("missing-file",
             '[[tools]]\nid = "t"\naction = "launcher"\nentry = "tools/run.py"\n',
             "does not exist"),
            ("args-type",
             '[[tools]]\nid = "t"\naction = "launcher"\nentry = "run.py"\n'
             'args = "--flag"\n',
             "array of strings"),
            ("args-item",
             '[[tools]]\nid = "t"\naction = "launcher"\nentry = "run.py"\n'
             'args = [1]\n',
             "array of strings"),
            ("label-empty",
             '[[tools]]\nid = "t"\naction = "launcher"\nentry = "run.py"\nlabel = ""\n',
             "label"),
            ("description-empty",
             '[[tools]]\nid = "t"\naction = "launcher"\nentry = "run.py"\n'
             'description = "  "\n',
             "description"),
            ("duplicate-id",
             '[[tools]]\nid = "t"\naction = "launcher"\nentry = "run.py"\n'
             '[[tools]]\nid = "t"\naction = "translate"\nentry = "run.py"\n',
             "duplicate tool id"),
            ("duplicate-action",
             '[[tools]]\nid = "one"\naction = "launcher"\nentry = "run.py"\n'
             '[[tools]]\nid = "two"\naction = "launcher"\nentry = "run.py"\n',
             "duplicate tool action"),
        ]
        for name, body, pattern in cases:
            with self.subTest(case=name):
                self._rejects(
                    "probe.tools",
                    _newform("probe.tools", body),
                    pattern,
                    files=("run.py",),
                )

    def test_tool_entry_symlink_rejected(self):
        outside = self.root / "outside.py"
        outside.write_text("#!/bin/sh\n", encoding="utf-8")
        plugin = self._plugin(
            "probe.link",
            _newform(
                "probe.link",
                '[[tools]]\nid = "t"\naction = "launcher"\nentry = "run.py"\n',
            ),
        )
        (plugin / "run.py").symlink_to(outside)
        with self.assertRaisesRegex(ValueError, "symlink"):
            manifest.load_manifest(plugin)


if __name__ == "__main__":
    unittest.main()
