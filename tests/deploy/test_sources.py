"""Third-party plugin lifecycle (S1): sources store + add / remove / update.

The engine is its own plugin manager (plugin-model.md §5). Everything here
runs offline: git transport is exercised against plain local paths and
``file://`` URLs, and validation goes through the real loader — no mocks on
the code under test.
"""

import unittest
from pathlib import Path
from unittest import mock

from nyxuri.state import store
from nyxuri.deploy import catalog, engine
from nyxuri.deploy import sources
from tests.utils import TempEnv


def _git(dir_: Path, *args: str):
    import subprocess

    return subprocess.run(
        ["git", "-C", str(dir_), *args],
        capture_output=True, text=True, check=False,
    )


CONFLICT_TOML = (
    '[[settings]]\n'
    'id = "bar"\n'
    'title = "Conflict"\n'
    'context = "ConflictPage"\n'
    'icon = "widgets"\n'
    'description = "Conflict route"\n'
    'group = "conflict"\n'
    'order = 10\n'
    'controls = [{ key = "enabled", type = "switch", title = "Enabled" }]\n'
    'aliases = ["pill", "general.bar"]\n'
    '[[actions]]\n'
    'id = "nyxuri:shortcut-map:open"\n'
    'target = "shortcut-map"\n'
    'method = "open"\n'
    '[actions.search]\n'
    'title = "Shortcut map"\n'
    'description = "Open shortcut map"\n'
    'context = "Actions"\n'
    'icon = "keyboard"\n'
)

LOCK_ACTION_TOML = (
    '[[actions]]\n'
    'id = "nyxuri:lock:open"\n'
    'target = "lock"\n'
    'method = "open"\n'
    '[actions.search]\n'
    'title = "Lock screen"\n'
    'description = "Lock the current session"\n'
    'context = "Actions"\n'
    'icon = "lock"\n'
)

KITTY_TARGET_TOML = (
    '[[actions]]\n'
    'id = "nyxuri:kitty:ping"\n'
    'target = "kitty"\n'
    'method = "ping"\n'
    '[actions.search]\n'
    'title = "Kitty"\n'
    'description = "Ping kitty"\n'
    'context = "Actions"\n'
    'icon = "terminal"\n'
)

SELF_CLAIMS_TOML = (
    '[[settings]]\n'
    'id = "self-route"\n'
    'title = "Self"\n'
    'context = "SelfPage"\n'
    'icon = "widgets"\n'
    'description = "Self route"\n'
    'group = "self"\n'
    'order = 10\n'
    'controls = [{ key = "enabled", type = "switch", title = "Enabled" }]\n'
    'aliases = ["self.alias"]\n'
    '[[actions]]\n'
    'id = "nyxuri:io.github.test.cool:ping"\n'
    'target = "io.github.test.cool"\n'
    'method = "ping"\n'
    '[actions.search]\n'
    'title = "Ping"\n'
    'description = "Ping self"\n'
    'context = "Actions"\n'
    'icon = "widgets"\n'
)

BEE_ROUTE_TOML = (
    '[[settings]]\n'
    'id = "bee-route"\n'
    'title = "Bee"\n'
    'context = "BeePage"\n'
    'icon = "widgets"\n'
    'description = "Bee route"\n'
    'group = "bee"\n'
    'order = 10\n'
    'controls = [{ key = "enabled", type = "switch", title = "Enabled" }]\n'
)


class SourceFixtureMixin:
    """Build disposable upstream plugin trees with real git history."""

    def _make_upstream(self, ctx, pid="io.github.test.cool", toml_body="") -> Path:
        src = ctx.home / "upstream" / pid
        src.mkdir(parents=True)
        (src / "manifest.toml").write_text(
            f'schemaVersion = 1\nid = "{pid}"\nkinds = ["config"]\n' + toml_body,
            encoding="utf-8",
        )
        (src / "payload.txt").write_text("v1\n", encoding="utf-8")
        (src / "Handler.qml").write_text(
            'import QtQuick\n'
            'import Quickshell.Io\n'
            'Item {\n'
            '    IpcHandler {\n'
            f'        target: "{pid}"\n'
            '        function ping(): string { return "pong"; }\n'
            '    }\n'
            '}\n',
            encoding="utf-8",
        )
        _git(src, "init", "-q")
        _git(src, "config", "user.email", "test@local")
        _git(src, "config", "user.name", "test")
        _git(src, "add", "-A")
        _git(src, "commit", "-q", "-m", "init")
        return src

    def _commit_upstream(self, src: Path, name: str, content: str) -> str:
        (src / name).write_text(content, encoding="utf-8")
        _git(src, "add", "-A")
        _git(src, "commit", "-q", "-m", f"add {name}")
        return _git(src, "rev-parse", "HEAD").stdout.strip()

    def _add_git(self, ctx, upstream: Path) -> dict:
        return sources.add(f"file://{upstream}")

    def _landed(self, ctx, pid: str) -> Path:
        return ctx.env.data_dir / "plugins" / pid


class TestSourcesStore(unittest.TestCase):
    """``sources`` top-level key + forget_plugin (store single truth, no sidecar)."""

    def test_source_roundtrip_and_added_stamp(self):
        with TempEnv() as ctx:
            self.assertIsNone(store.get_source("io.github.test.cool"))
            first = store.set_source(
                "io.github.test.cool", url="file:///x", ref="main", commit="abc"
            )
            self.assertEqual(first["url"], "file:///x")
            added = first["added"]
            second = store.set_source(
                "io.github.test.cool", url="file:///y", ref="main", commit="def"
            )
            self.assertEqual(second["url"], "file:///y")
            self.assertEqual(second["added"], added, "added stamps only the first install")

    def test_forget_plugin_erases_every_trace(self):
        with TempEnv() as ctx:
            store.set_plugin(
                "io.github.test.cool", state="disabled", vault=None
            )
            store.set_source(
                "io.github.test.cool", url="u", ref="main", commit="c"
            )
            store.set_form_slot("io.github.test.cool", "glow", "off")
            store.forget_plugin("io.github.test.cool")
            self.assertIsNone(store.get_plugin("io.github.test.cool"))
            self.assertIsNone(store.get_source("io.github.test.cool"))
            self.assertEqual(store.get_form_slots("io.github.test.cool"), {})


class TestAdd(SourceFixtureMixin, unittest.TestCase):
    """add: land → validate through the loader → record origin. Default OFF."""

    def test_add_from_git_url_lands_and_records(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            result = self._add_git(ctx, upstream)
            pid = "io.github.test.cool"
            self.assertEqual(result["id"], pid)
            landed = self._landed(ctx, pid)
            self.assertTrue(landed.is_dir())
            self.assertIn(pid, catalog.plugin_ids())
            self.assertEqual(catalog.plugin_origin(pid), "third-party")
            origin = store.get_source(pid)
            self.assertEqual(origin["url"], f"file://{upstream}")
            upstream_ref = _git(upstream, "rev-parse", "--abbrev-ref", "HEAD").stdout.strip()
            self.assertEqual(origin["ref"], upstream_ref)
            self.assertEqual(
                origin["commit"], _git(upstream, "rev-parse", "HEAD").stdout.strip()
            )
            # Default OFF: installing never switches anything on.
            self.assertIsNone(store.get_plugin(pid))
            # A git-routed install keeps its transport.
            self.assertTrue((landed / ".git").exists())

    def test_add_from_local_dir_copies_without_git(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            result = sources.add(str(upstream))
            pid = result["id"]
            landed = self._landed(ctx, pid)
            self.assertTrue(landed.is_dir())
            self.assertFalse((landed / ".git").exists(), "local install strips transport")
            self.assertEqual(store.get_source(pid)["ref"], "")

    def test_add_conflict_refused(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            self._add_git(ctx, upstream)
            with self.assertRaisesRegex(ValueError, "already exists"):
                self._add_git(ctx, upstream)
            # The original install is untouched.
            self.assertIn("io.github.test.cool", catalog.plugin_ids())

    def test_add_shape_refusals(self):
        with TempEnv() as ctx:
            for bad in ("shell.evil", "nyxuri.evil", "../evil", "bad/slash"):
                src = self._make_upstream(ctx, pid=bad)
                with self.assertRaises(ValueError):
                    self._add_git(ctx, src)
            self.assertEqual(
                [i for i in catalog.plugin_ids() if i.startswith("shell.evil")], []
            )
            self.assertEqual(
                [i for i in catalog.plugin_ids() if i.startswith("nyxuri.evil")], []
            )

    def test_add_bare_name_accepted(self):
        with TempEnv() as ctx:
            src = self._make_upstream(ctx, pid="cool-tool")
            res = self._add_git(ctx, src)
            self.assertEqual(res["id"], "cool-tool")
            self.assertIn("cool-tool", catalog.plugin_ids())

    def test_add_hook_declaration_refused_and_rolled_back(self):
        """v1 三方拒钩子: the loader gate fires and the landing is undone."""
        with TempEnv() as ctx:
            upstream = self._make_upstream(
                ctx, toml_body='post_install = "setup"\n'
            )
            with self.assertRaisesRegex(ValueError, "lifecycle hooks"):
                self._add_git(ctx, upstream)
            self.assertFalse(
                self._landed(ctx, "io.github.test.cool").exists(),
                "a refused plugin must not leave a half-installed tree",
            )
            self.assertNotIn("io.github.test.cool", catalog.plugin_ids())

    def test_add_staging_never_leaks_into_catalog(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            self._add_git(ctx, upstream)
            leftovers = [
                p.name for p in (ctx.env.data_dir / "staging").iterdir()
            ] if (ctx.env.data_dir / "staging").is_dir() else []
            self.assertEqual(leftovers, [], "staging is cleaned up after landing")

    def test_add_first_party_domain_collision_refused_without_residue(self):
        with TempEnv() as ctx:
            for pid in ("lock", "bar", "settings"):
                upstream = self._make_upstream(ctx, pid=pid)
                with self.assertRaisesRegex(ValueError, "host contract conflict") as raised:
                    self._add_git(ctx, upstream)
                self.assertIn(
                    f"plugin id '{pid}' collides with a first-party domain",
                    str(raised.exception),
                )
                self.assertFalse(self._landed(ctx, pid).exists())
                self.assertNotIn(pid, catalog.plugin_ids())
                self.assertIsNone(store.get_source(pid))
            staging = ctx.env.data_dir / "staging"
            leftovers = [p.name for p in staging.iterdir()] if staging.is_dir() else []
            self.assertEqual(leftovers, [])

    def test_add_reserved_prefix_refused_without_residue(self):
        with TempEnv() as ctx:
            for pid in ("shell.evil", "nyxuri.evil"):
                upstream = self._make_upstream(ctx, pid=pid)
                with self.assertRaisesRegex(ValueError, "reserved"):
                    self._add_git(ctx, upstream)
                self.assertFalse((ctx.env.data_dir / "plugins" / pid).exists())
                self.assertIsNone(store.get_source(pid))
            staging = ctx.env.data_dir / "staging"
            leftovers = [p.name for p in staging.iterdir()] if staging.is_dir() else []
            self.assertEqual(leftovers, [])

    def test_add_host_contract_conflict_aggregates_and_leaves_no_residue(self):
        with TempEnv() as ctx:
            pid = "io.github.test.conflict"
            upstream = self._make_upstream(ctx, pid=pid, toml_body=CONFLICT_TOML)
            with self.assertRaisesRegex(ValueError, "host contract conflict") as raised:
                self._add_git(ctx, upstream)
            message = str(raised.exception)
            self.assertIn(
                "settings id 'bar' conflicts with existing settings id owned by 'shell.bar'",
                message,
            )
            self.assertIn(
                "alias 'pill' conflicts with existing alias owned by 'shell.bar'", message
            )
            self.assertIn(
                "alias 'general.bar' conflicts with existing alias owned by 'shell.bar'",
                message,
            )
            self.assertIn(
                "action id 'nyxuri:shortcut-map:open' conflicts with existing action id "
                "owned by 'shell.settings'",
                message,
            )
            self.assertIn(
                "action 'nyxuri:shortcut-map:open' target 'shortcut-map' is reserved "
                "for first-party plugins",
                message,
            )
            self.assertFalse(self._landed(ctx, pid).exists())
            self.assertNotIn(pid, catalog.plugin_ids())
            self.assertIsNone(store.get_source(pid))
            self.assertNotIn(pid, store.all_sources())
            staging = ctx.env.data_dir / "staging"
            leftovers = [p.name for p in staging.iterdir()] if staging.is_dir() else []
            self.assertEqual(leftovers, [])

    def test_add_conflict_with_official_ui_action_and_reserved_target(self):
        with TempEnv() as ctx:
            pid = "io.github.test.locker"
            upstream = self._make_upstream(ctx, pid=pid, toml_body=LOCK_ACTION_TOML)
            with self.assertRaisesRegex(ValueError, "host contract conflict") as raised:
                self._add_git(ctx, upstream)
            message = str(raised.exception)
            self.assertIn(
                "action id 'nyxuri:lock:open' conflicts with existing action id "
                "owned by 'shell.lock'",
                message,
            )
            self.assertIn(
                "action 'nyxuri:lock:open' target 'lock' is reserved for first-party plugins",
                message,
            )
            self.assertFalse(self._landed(ctx, pid).exists())
            self.assertIsNone(store.get_source(pid))

    def test_add_conflict_with_official_config_record_target(self):
        with TempEnv() as ctx:
            pid = "io.github.test.kitty-target"
            upstream = self._make_upstream(ctx, pid=pid, toml_body=KITTY_TARGET_TOML)
            with self.assertRaisesRegex(ValueError, "host contract conflict") as raised:
                self._add_git(ctx, upstream)
            self.assertIn(
                "action 'nyxuri:kitty:ping' target 'kitty' conflicts with existing "
                "owner 'kitty'",
                str(raised.exception),
            )
            self.assertFalse(self._landed(ctx, pid).exists())
            self.assertIsNone(store.get_source(pid))

    def test_add_conflict_checks_disabled_third_party_records(self):
        with TempEnv() as ctx:
            beta = "io.github.plug.beta"
            gamma = "io.github.plug.gamma"
            up_beta = self._make_upstream(ctx, pid=beta, toml_body=BEE_ROUTE_TOML)
            up_gamma = self._make_upstream(ctx, pid=gamma, toml_body=BEE_ROUTE_TOML)
            self._add_git(ctx, up_beta)
            store.set_plugin(beta, state="disabled")
            with self.assertRaisesRegex(ValueError, "host contract conflict") as raised:
                self._add_git(ctx, up_gamma)
            self.assertIn(
                f"settings id 'bee-route' conflicts with existing settings id owned by '{beta}'",
                str(raised.exception),
            )
            self.assertFalse(self._landed(ctx, gamma).exists())
            self.assertIsNone(store.get_source(gamma))
            self.assertIn(beta, catalog.plugin_ids())
            self.assertEqual(store.get_plugin(beta)["state"], "disabled")

    def test_add_skips_unloadable_existing_plugin_with_warning(self):
        with TempEnv() as ctx:
            broken = ctx.env.data_dir / "plugins" / "broken-existing"
            broken.mkdir(parents=True)
            (broken / "manifest.toml").write_text(
                'schemaVersion = 1\nid = "broken-existing"\nkinds = ["config"]\nboom = 1\n',
                encoding="utf-8",
            )
            upstream = self._make_upstream(ctx)
            with mock.patch("nyxuri.deploy.sources.log_msg") as warn:
                result = self._add_git(ctx, upstream)
            self.assertEqual(result["id"], "io.github.test.cool")
            self.assertTrue(any(
                "broken-existing" in " ".join(str(arg) for arg in call.args)
                for call in warn.call_args_list
            ))
            self.assertTrue(broken.is_dir())
            self.assertIn("io.github.test.cool", catalog.plugin_ids())

    def test_add_rejects_action_without_handler(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(
                ctx, toml_body=SELF_CLAIMS_TOML.replace('method = "ping"', 'method = "missing"')
            )
            with self.assertRaisesRegex(ValueError, "host contract conflict") as raised:
                self._add_git(ctx, upstream)
            self.assertIn("has no IpcHandler method 'missing'", str(raised.exception))
            self.assertFalse(self._landed(ctx, "io.github.test.cool").exists())
            self.assertIsNone(store.get_source("io.github.test.cool"))

    def test_add_rejects_handler_target_collision_with_existing(self):
        with TempEnv() as ctx:
            alpha = "io.github.plug.alpha"
            beta = "io.github.plug.beta"
            self._add_git(ctx, self._make_upstream(ctx, pid=alpha))
            upstream = self._make_upstream(ctx, pid=beta)
            self._commit_upstream(
                upstream,
                "Handler.qml",
                'import QtQuick\nimport Quickshell.Io\nItem {\n'
                '    IpcHandler {\n'
                f'        target: "{alpha}"\n'
                '        function ping(): string { return "pong"; }\n'
                '    }\n'
                '}\n',
            )
            with self.assertRaisesRegex(ValueError, "host contract conflict") as raised:
                self._add_git(ctx, upstream)
            self.assertIn(
                f"IpcHandler target '{alpha}' conflicts with existing owner '{alpha}'",
                str(raised.exception),
            )
            self.assertFalse(self._landed(ctx, beta).exists())

    def test_add_rejects_duplicate_and_reserved_handler_targets(self):
        with TempEnv() as ctx:
            for pid, body, pattern in (
                (
                    "io.github.plug.dup",
                    'import QtQuick\nimport Quickshell.Io\nItem {\n'
                    '    IpcHandler { target: "io.github.plug.dup"\n'
                    '        function ping(): string { return "pong"; } }\n'
                    '    IpcHandler { target: "io.github.plug.dup"\n'
                    '        function pong(): string { return "ping"; } }\n'
                    '}\n',
                    "duplicate IpcHandler target 'io.github.plug.dup'",
                ),
                (
                    "io.github.plug.reserved",
                    'import QtQuick\nimport Quickshell.Io\nItem {\n'
                    '    IpcHandler { target: "settings"\n'
                    '        function ping(): string { return "pong"; } }\n'
                    '}\n',
                    "IpcHandler target 'settings' is reserved for first-party plugins",
                ),
            ):
                upstream = self._make_upstream(ctx, pid=pid)
                self._commit_upstream(upstream, "Handler.qml", body)
                with self.assertRaisesRegex(ValueError, "host contract conflict") as raised:
                    self._add_git(ctx, upstream)
                self.assertIn(pattern, str(raised.exception))
                self.assertFalse(self._landed(ctx, pid).exists())

    def test_add_rejects_oversized_handler_source(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx, pid="io.github.plug.huge")
            self._commit_upstream(
                upstream, "Handler.qml", "//" + ("x" * (2 * 1024 * 1024 + 16)) + "\n"
            )
            with self.assertRaisesRegex(ValueError, "host contract conflict") as raised:
                self._add_git(ctx, upstream)
            self.assertIn("static handler scan limit", str(raised.exception))
            self.assertFalse(self._landed(ctx, "io.github.plug.huge").exists())

    def test_add_rejects_config_root_plugin_ids(self):
        with TempEnv() as ctx:
            for pid in ("kitty", "fastfetch", "theme"):
                upstream = self._make_upstream(ctx, pid=pid)
                with self.assertRaisesRegex(ValueError, "already exists"):
                    self._add_git(ctx, upstream)
                self.assertFalse(self._landed(ctx, pid).exists())
                self.assertIsNone(store.get_source(pid))


class TestRemove(SourceFixtureMixin, unittest.TestCase):
    """remove: off → withdraw → timestamp backup for non-pristine trees."""

    def test_remove_pristine_git_tree_leaves_no_debris(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            self._add_git(ctx, upstream)
            result = sources.remove("io.github.test.cool")
            self.assertIsNone(result["backup"])
            self.assertFalse(self._landed(ctx, "io.github.test.cool").exists())
            self.assertNotIn("io.github.test.cool", catalog.plugin_ids())
            self.assertIsNone(store.get_source("io.github.test.cool"))

    def test_remove_dirty_git_tree_timestamp_backup(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            self._add_git(ctx, upstream)
            landed = self._landed(ctx, "io.github.test.cool")
            (landed / "local-edit.txt").write_text("mine\n", encoding="utf-8")
            result = sources.remove("io.github.test.cool")
            backup = Path(result["backup"])
            self.assertTrue(backup.is_dir())
            self.assertTrue((backup / "local-edit.txt").exists())
            self.assertFalse(landed.exists())

    def test_remove_local_install_always_backed_up(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            sources.add(str(upstream))
            result = sources.remove("io.github.test.cool")
            self.assertTrue(Path(result["backup"]).is_dir())

    def test_remove_official_refused(self):
        with TempEnv() as ctx:
            with self.assertRaisesRegex(ValueError, "not a third-party plugin"):
                sources.remove("kitty")

    def test_remove_enabled_plugin_runs_off_first(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx, toml_body="packages = []\n")
            self._add_git(ctx, upstream)
            store.set_plugin("io.github.test.cool", state="enabled")
            result = sources.remove("io.github.test.cool")
            self.assertFalse(result["off_failed"])
            self.assertIsNone(store.get_plugin("io.github.test.cool"))
            self.assertFalse(self._landed(ctx, "io.github.test.cool").exists())

    def test_remove_reports_off_steps_and_keeps_vault(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx, toml_body="packages = []\n")
            self._add_git(ctx, upstream)
            pid = "io.github.test.cool"
            steps = engine.plugin_on(pid, install_packages=None)
            self.assertTrue(steps and all(s.ok for s in steps))
            from nyxuri.deploy.manifest import living_path

            dest = living_path(catalog.load_plugin(pid), ctx.env.config_dir)
            (dest / "__custom__.conf").write_text("mine\n", encoding="utf-8")
            result = sources.remove(pid)
            self.assertFalse(result["off_failed"])
            self.assertTrue(result["off_steps"])
            self.assertIn("archived: 1", result["off_steps"][0].detail)
            vault = Path(result["vault"])
            self.assertTrue(vault.is_dir(), "remove must report, not delete, the Vault")
            self.assertTrue((vault / "__custom__.conf").is_file())
            self.assertIsNone(store.get_plugin(pid))
            self.assertIsNone(store.get_source(pid))


class TestUpdate(SourceFixtureMixin, unittest.TestCase):
    """update: ff-only gate → diff preview → loader validation → rollback."""

    def test_update_disabled_plugin_applies_and_records(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            self._add_git(ctx, upstream)
            new_commit = self._commit_upstream(upstream, "extra.txt", "v2\n")
            preview = sources.update("io.github.test.cool")
            self.assertIn("extra.txt", preview["diff"])
            applied = sources.update_apply("io.github.test.cool", preview)
            self.assertFalse(applied["redeployed"], "disabled plugins are not redeployed")
            landed = self._landed(ctx, "io.github.test.cool")
            self.assertTrue((landed / "extra.txt").exists())
            self.assertEqual(store.get_source("io.github.test.cool")["commit"], new_commit)

    def test_update_enabled_plugin_redeploys_through_engine(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx, toml_body="packages = []\n")
            self._add_git(ctx, upstream)
            steps = engine.plugin_on("io.github.test.cool", install_packages=None)
            self.assertTrue(steps and all(s.ok for s in steps))
            self.assertTrue(steps and all(s.ok for s in steps))
            from nyxuri.deploy.deploy import config_item_dest
            living = config_item_dest("io.github.test.cool")
            self.assertTrue(living.is_dir(), "baseline deploy must exist first")
            self._commit_upstream(upstream, "extra.txt", "v2\n")
            preview = sources.update("io.github.test.cool")
            applied = sources.update_apply("io.github.test.cool", preview)
            self.assertTrue(applied["redeployed"])
            self.assertIs(applied["redeploy_ok"], True)
            self.assertTrue(applied["redeploy_steps"])
            self.assertTrue(
                (living / "extra.txt").exists(),
                "the single activation pipeline re-applied the new blueprint",
            )

    def test_update_apply_reports_failed_redeploy(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx, toml_body="packages = []\n")
            self._add_git(ctx, upstream)
            self.assertTrue(engine.plugin_on("io.github.test.cool", install_packages=None))
            self._commit_upstream(upstream, "extra.txt", "v2\n")
            preview = sources.update("io.github.test.cool")
            failed = [engine.Step("io.github.test.cool", False, "missing-packages: foo")]
            with mock.patch.object(sources.engine, "plugin_on", return_value=failed):
                applied = sources.update_apply("io.github.test.cool", preview)
            self.assertTrue(applied["applied"])
            self.assertFalse(applied["redeployed"])
            self.assertIs(applied["redeploy_ok"], False)
            self.assertEqual(applied["redeploy_steps"], failed)

    def test_update_refuses_non_fast_forward(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            self._add_git(ctx, upstream)
            landed = self._landed(ctx, "io.github.test.cool")
            # A LOCAL commit diverges the installed tree from its origin —
            # upstream history never rewrites itself in this scenario.
            _git(landed, "config", "user.email", "local@local")
            _git(landed, "config", "user.name", "local")
            (landed / "local.txt").write_text("mine\n", encoding="utf-8")
            _git(landed, "add", "-A")
            _git(landed, "commit", "-q", "-m", "local")
            local_head = _git(landed, "rev-parse", "HEAD").stdout.strip()
            self._commit_upstream(upstream, "extra.txt", "v2\n")
            with self.assertRaisesRegex(ValueError, "not a fast-forward"):
                sources.update("io.github.test.cool")
            self.assertEqual(
                _git(landed, "rev-parse", "HEAD").stdout.strip(), local_head
            )

    def test_update_validation_failure_rolls_back(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            self._add_git(ctx, upstream)
            old = _git(upstream, "rev-parse", "HEAD").stdout.strip()
            # Upstream breaks its own manifest: unknown key → loader refuses.
            bad = self._commit_upstream(
                upstream, "manifest.toml",
                'schemaVersion = 1\nid = "io.github.test.cool"\nkinds = ["config"]\nboom = 1\n',
            )
            del bad
            preview = sources.update("io.github.test.cool")
            with self.assertRaisesRegex(ValueError, "rolled back"):
                sources.update_apply("io.github.test.cool", preview)
            landed = self._landed(ctx, "io.github.test.cool")
            self.assertEqual(
                _git(landed, "rev-parse", "HEAD").stdout.strip(), old,
                "the tree must be back on the last validated commit",
            )
            (landed / "manifest.toml").read_text(encoding="utf-8")  # intact tree

    def test_update_local_install_refused(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            sources.add(str(upstream))
            with self.assertRaisesRegex(ValueError, "local directory"):
                sources.update("io.github.test.cool")

    def test_update_host_contract_conflict_rolls_back(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx)
            self._add_git(ctx, upstream)
            old = _git(upstream, "rev-parse", "HEAD").stdout.strip()
            self._commit_upstream(
                upstream, "manifest.toml",
                'schemaVersion = 1\nid = "io.github.test.cool"\nkinds = ["config"]\n'
                + CONFLICT_TOML,
            )
            preview = sources.update("io.github.test.cool")
            with self.assertRaisesRegex(ValueError, "rolled back") as raised:
                sources.update_apply("io.github.test.cool", preview)
            message = str(raised.exception)
            self.assertIn("host contract conflict", message)
            self.assertIn(
                "settings id 'bar' conflicts with existing settings id owned by 'shell.bar'",
                message,
            )
            self.assertIn(f"rolled back to {old[:8]}", message)
            landed = self._landed(ctx, "io.github.test.cool")
            self.assertEqual(_git(landed, "rev-parse", "HEAD").stdout.strip(), old)
            self.assertEqual(store.get_source("io.github.test.cool")["commit"], old)
            self.assertNotIn(
                "shortcut-map", (landed / "manifest.toml").read_text(encoding="utf-8")
            )

    def test_update_self_claims_are_excluded(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx, toml_body=SELF_CLAIMS_TOML)
            self._add_git(ctx, upstream)
            new_commit = self._commit_upstream(upstream, "extra.txt", "v2\n")
            preview = sources.update("io.github.test.cool")
            applied = sources.update_apply("io.github.test.cool", preview)
            self.assertTrue(applied["applied"])
            landed = self._landed(ctx, "io.github.test.cool")
            self.assertTrue((landed / "extra.txt").is_file())
            self.assertEqual(store.get_source("io.github.test.cool")["commit"], new_commit)

    def test_update_conflicts_with_installed_third_party(self):
        with TempEnv() as ctx:
            alpha = "io.github.plug.alpha"
            beta = "io.github.plug.beta"
            up_alpha = self._make_upstream(ctx, pid=alpha)
            up_beta = self._make_upstream(ctx, pid=beta, toml_body=BEE_ROUTE_TOML)
            self._add_git(ctx, up_alpha)
            self._add_git(ctx, up_beta)
            old = _git(up_alpha, "rev-parse", "HEAD").stdout.strip()
            self._commit_upstream(
                up_alpha, "manifest.toml",
                f'schemaVersion = 1\nid = "{alpha}"\nkinds = ["config"]\n' + BEE_ROUTE_TOML,
            )
            preview = sources.update(alpha)
            with self.assertRaisesRegex(ValueError, "rolled back") as raised:
                sources.update_apply(alpha, preview)
            self.assertIn(
                f"settings id 'bee-route' conflicts with existing settings id owned by '{beta}'",
                str(raised.exception),
            )
            self.assertEqual(
                _git(self._landed(ctx, alpha), "rev-parse", "HEAD").stdout.strip(), old
            )
            self.assertEqual(store.get_source(alpha)["commit"], old)


class TestCollectionRepoAndPayload(unittest.TestCase):
    """Collection monorepo (#subpath), directory target, and payload whitelist."""

    def _make_collection(self, ctx) -> Path:
        repo = ctx.home / "nyxuri-plugins"
        nvim = repo / "plugins" / "nvim"
        nvim.mkdir(parents=True)
        (nvim / "manifest.toml").write_text(
            'schemaVersion = 1\n'
            'id = "nvim"\n'
            'kinds = ["config"]\n'
            'target = "nvim"\n'
            'packages = []\n'
            'preserve = ["lazy-lock.json"]\n',
            encoding="utf-8",
        )
        (nvim / "init.lua").write_text("-- nvim v1\n", encoding="utf-8")
        (nvim / "lazy-lock.json").write_text("{}\n", encoding="utf-8")

        dw = repo / "shell" / "desktopwidgets"
        dw.mkdir(parents=True)
        (dw / "manifest.toml").write_text(
            'schemaVersion = 1\n'
            'id = "desktopwidgets"\n'
            'kinds = ["surface:desktop"]\n'
            '[entryPoints]\n'
            '"surface:desktop" = "Host.qml"\n',
            encoding="utf-8",
        )
        (dw / "Host.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")

        (repo / "README.md").write_text("# Nyxuri Plugins\n", encoding="utf-8")
        _git(repo, "init", "-q")
        _git(repo, "config", "user.email", "test@local")
        _git(repo, "config", "user.name", "test")
        _git(repo, "add", "-A")
        _git(repo, "commit", "-q", "-m", "init collection")
        return repo

    def _commit(self, repo: Path, rel: str, content: str) -> str:
        p = repo / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(content, encoding="utf-8")
        _git(repo, "add", "-A")
        _git(repo, "commit", "-q", "-m", f"update {rel}")
        return _git(repo, "rev-parse", "HEAD").stdout.strip()

    def test_collection_subpath_add_on_preserve_off_remove_and_update(self):
        with TempEnv() as ctx:
            repo = self._make_collection(ctx)

            # 1. Install directory-target nvim via #subpath
            res = sources.add(f"file://{repo}#plugins/nvim")
            self.assertEqual(res["id"], "nvim")
            origin = store.get_source("nvim")
            self.assertEqual(origin["subpath"], "plugins/nvim")
            self.assertEqual(origin["url"], f"file://{repo}")

            # 2. Install UI plugin via explicit subpath=
            res_dw = sources.add(f"file://{repo}", subpath="shell/desktopwidgets")
            self.assertEqual(res_dw["id"], "desktopwidgets")
            self.assertEqual(store.get_source("desktopwidgets")["subpath"], "shell/desktopwidgets")

            # 3. Enable directory-target nvim -> lands at ~/.config/nvim (NOT nyxuri/plugins/nvim)
            steps = engine.plugin_on("nvim", install_packages=None)
            self.assertTrue(steps and all(s.ok for s in steps))
            living = ctx.env.config_dir / "nvim"
            self.assertTrue((living / "init.lua").is_file())
            self.assertFalse((ctx.env.config_dir / "nyxuri" / "plugins" / "nvim").exists())

            # 4. User edits preserved file; update affects only subpath diff
            (living / "lazy-lock.json").write_text('{"pinned": true}\n', encoding="utf-8")
            self._commit(repo, "shell/desktopwidgets/extra.txt", "dw change\n")
            new_commit = self._commit(repo, "plugins/nvim/init.lua", "-- nvim v2\n")
            preview = sources.update("nvim")
            self.assertIn("plugins/nvim/init.lua", preview["diff"])
            self.assertNotIn("desktopwidgets", preview["diff"])
            applied = sources.update_apply("nvim", preview)
            self.assertTrue(applied["redeployed"])
            self.assertEqual(store.get_source("nvim")["commit"], new_commit)
            self.assertEqual((living / "init.lua").read_text(encoding="utf-8"), "-- nvim v2\n")
            self.assertEqual((living / "lazy-lock.json").read_text(encoding="utf-8"), '{"pinned": true}\n')

            # 5. Off archives preserved file to Vault and wipes managed files
            steps_off = engine.plugin_off("nvim")
            self.assertTrue(steps_off and all(s.ok for s in steps_off))
            self.assertFalse((living / "init.lua").exists())
            self.assertTrue((engine.vault_dir("nvim") / "lazy-lock.json").is_file())

            # 6. Clean remove of subpath git install leaves no trash backup
            rm_nvim = sources.remove("nvim")
            self.assertIsNone(rm_nvim["backup"])
            self.assertFalse((ctx.env.data_dir / "plugins" / "nvim").exists())
            self.assertIsNone(store.get_source("nvim"))

            # 7. Validation failure on subpath update rolls back cleanly
            old_dw_commit = store.get_source("desktopwidgets")["commit"]
            self._commit(
                repo, "shell/desktopwidgets/manifest.toml",
                'schemaVersion = 1\nid = "desktopwidgets"\nkinds = ["surface:desktop"]\nboom = 1\n'
                '[entryPoints]\n"surface:desktop" = "Host.qml"\n',
            )
            dw_preview = sources.update("desktopwidgets")
            with self.assertRaisesRegex(ValueError, "rolled back"):
                sources.update_apply("desktopwidgets", dw_preview)
            self.assertEqual(store.get_source("desktopwidgets")["commit"], old_dw_commit)
            self.assertIn("desktopwidgets", catalog.plugin_ids())

    def test_deploy_strips_git_and_honours_payload_whitelist(self):
        with TempEnv() as ctx:
            upstream = ctx.home / "orbit-repo"
            (upstream / "orbit_translate").mkdir(parents=True)
            (upstream / "config").mkdir(parents=True)
            (upstream / "tests").mkdir(parents=True)
            (upstream / "humans-wiki").mkdir(parents=True)
            (upstream / ".github").mkdir(parents=True)
            (upstream / "manifest.toml").write_text(
                'schemaVersion = 1\n'
                'id = "orbit-translate"\n'
                'kinds = ["config"]\n'
                'packages = []\n'
                'payload = ["orbit-translate.py", "orbit_translate", "config"]\n'
                'chmod = ["orbit-translate.py"]\n',
                encoding="utf-8",
            )
            (upstream / "orbit-translate.py").write_text("#!/bin/sh\n", encoding="utf-8")
            (upstream / "orbit_translate" / "__init__.py").write_text("", encoding="utf-8")
            (upstream / "config" / "orbit-translate__custom__.toml").write_text("# cfg\n", encoding="utf-8")
            (upstream / "tests" / "test_x.py").write_text("# test\n", encoding="utf-8")
            (upstream / "humans-wiki" / "Home.md").write_text("# wiki\n", encoding="utf-8")
            (upstream / ".github" / "ci.yml").write_text("name: ci\n", encoding="utf-8")
            (upstream / "README.md").write_text("# readme\n", encoding="utf-8")
            _git(upstream, "init", "-q")
            _git(upstream, "config", "user.email", "test@local")
            _git(upstream, "config", "user.name", "test")
            _git(upstream, "add", "-A")
            _git(upstream, "commit", "-q", "-m", "init orbit")

            sources.add(f"file://{upstream}")
            steps = engine.plugin_on("orbit-translate", install_packages=None)
            self.assertTrue(steps and all(s.ok for s in steps))

            dest = ctx.env.config_dir / "nyxuri" / "plugins" / "orbit-translate"
            self.assertTrue((dest / "orbit-translate.py").is_file())
            self.assertTrue((dest / "orbit_translate" / "__init__.py").is_file())
            self.assertTrue((dest / "config" / "orbit-translate__custom__.toml").is_file())
            self.assertFalse((dest / ".git").exists())
            self.assertFalse((dest / ".github").exists())
            self.assertFalse((dest / "tests").exists())
            self.assertFalse((dest / "humans-wiki").exists())
            self.assertFalse((dest / "README.md").exists())
            rec = store.get_plugin("orbit-translate")
            self.assertFalse(any(k.startswith(".git") for k in rec["files"]))
            self.assertFalse(any(k.startswith("tests/") for k in rec["files"]))

    def test_subpath_update_host_contract_conflict_rolls_back(self):
        with TempEnv() as ctx:
            repo = self._make_collection(ctx)
            sources.add(f"file://{repo}#plugins/nvim")
            old_commit = store.get_source("nvim")["commit"]
            landed = ctx.env.data_dir / "plugins" / "nvim"
            old_manifest = (landed / "manifest.toml").read_text(encoding="utf-8")
            self._commit(
                repo, "plugins/nvim/manifest.toml",
                'schemaVersion = 1\nid = "nvim"\nkinds = ["config"]\ntarget = "nvim"\n'
                'packages = []\npreserve = ["lazy-lock.json"]\n' + CONFLICT_TOML,
            )
            preview = sources.update("nvim")
            with self.assertRaisesRegex(ValueError, "rolled back") as raised:
                sources.update_apply("nvim", preview)
            message = str(raised.exception)
            self.assertIn("host contract conflict", message)
            self.assertIn(
                "settings id 'bar' conflicts with existing settings id owned by 'shell.bar'",
                message,
            )
            self.assertIn(f"rolled back to {old_commit[:8]}", message)
            self.assertEqual(
                (landed / "manifest.toml").read_text(encoding="utf-8"), old_manifest
            )
            self.assertEqual(store.get_source("nvim")["commit"], old_commit)
            self.assertIn("nvim", catalog.plugin_ids())
            staging = ctx.env.data_dir / "staging"
            leftovers = [p.name for p in staging.iterdir()] if staging.is_dir() else []
            self.assertEqual(leftovers, [])


class TestBatchAndInspection(SourceFixtureMixin, unittest.TestCase):
    """check_updates, update_all, add(ref=...), and describe_sources."""

    def test_add_with_explicit_ref(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx, pid="branch-plugin")
            _git(upstream, "checkout", "-q", "-b", "v2")
            self._commit_upstream(upstream, "marker.txt", "from-v2\n")
            _git(upstream, "checkout", "-q", "main")

            res = sources.add(f"file://{upstream}", ref="v2")
            self.assertEqual(res["id"], "branch-plugin")
            self.assertEqual(store.get_source("branch-plugin")["ref"], "v2")
            self.assertTrue((self._landed(ctx, "branch-plugin") / "marker.txt").is_file())

    def test_check_updates_non_mutating_and_update_all(self):
        with TempEnv() as ctx:
            up1 = self._make_upstream(ctx, pid="plug-one")
            up2 = self._make_upstream(ctx, pid="plug-two")
            local_dir = ctx.home / "local-only"
            local_dir.mkdir()
            (local_dir / "manifest.toml").write_text(
                'schemaVersion = 1\nid = "plug-local"\nkinds = ["config"]\n',
                encoding="utf-8",
            )
            (local_dir / "a.txt").write_text("hi\n", encoding="utf-8")

            self._add_git(ctx, up1)
            self._add_git(ctx, up2)
            sources.add(str(local_dir))

            self._commit_upstream(up1, "payload.txt", "v2\n")
            checks = {r["id"]: r for r in sources.check_updates()}
            self.assertTrue(checks["plug-one"]["has_update"])
            self.assertFalse(checks["plug-two"]["has_update"])
            self.assertTrue(checks["plug-local"]["local_only"])
            self.assertEqual((self._landed(ctx, "plug-one") / "payload.txt").read_text(), "v1\n")

            meta = sources.describe_sources()
            self.assertTrue(meta["plug-one"]["is_git"])
            self.assertTrue(meta["plug-local"]["local_only"])

            results = {r["id"]: r for r in sources.update_all()}
            self.assertEqual(results["plug-one"]["status"], "updated")
            self.assertEqual(results["plug-two"]["status"], "up-to-date")
            self.assertEqual(results["plug-local"]["status"], "skipped")
            self.assertEqual((self._landed(ctx, "plug-one") / "payload.txt").read_text(), "v2\n")

    def test_update_all_isolates_host_contract_conflict(self):
        with TempEnv() as ctx:
            up_a = self._make_upstream(ctx, pid="plug-alpha")
            up_b = self._make_upstream(ctx, pid="plug-beta")
            self._add_git(ctx, up_a)
            self._add_git(ctx, up_b)
            old_a = _git(up_a, "rev-parse", "HEAD").stdout.strip()
            self._commit_upstream(
                up_a, "manifest.toml",
                'schemaVersion = 1\nid = "plug-alpha"\nkinds = ["config"]\n'
                + CONFLICT_TOML,
            )
            self._commit_upstream(up_b, "extra.txt", "v2\n")
            results = {r["id"]: r for r in sources.update_all()}
            self.assertEqual(results["plug-alpha"]["status"], "error")
            self.assertIn("host contract conflict", results["plug-alpha"]["error"])
            self.assertIn("rolled back", results["plug-alpha"]["error"])
            self.assertEqual(results["plug-beta"]["status"], "updated")
            self.assertEqual(
                _git(self._landed(ctx, "plug-alpha"), "rev-parse", "HEAD").stdout.strip(),
                old_a,
            )
            self.assertTrue((self._landed(ctx, "plug-beta") / "extra.txt").is_file())

    def test_update_all_reports_failed_redeploy(self):
        with TempEnv() as ctx:
            upstream = self._make_upstream(ctx, pid="plug-fail", toml_body="packages = []\n")
            self._add_git(ctx, upstream)
            self.assertTrue(engine.plugin_on("plug-fail", install_packages=None))
            self._commit_upstream(upstream, "extra.txt", "v2\n")
            failed = [engine.Step("plug-fail", False, "missing-packages: foo")]
            with mock.patch.object(sources.engine, "plugin_on", return_value=failed):
                results = {r["id"]: r for r in sources.update_all()}
            row = results["plug-fail"]
            self.assertEqual(row["status"], "updated")
            self.assertFalse(row["redeployed"])
            self.assertIs(row["redeploy_ok"], False)
            self.assertIn("missing declared packages: foo", row["redeploy_error"])


if __name__ == "__main__":
    unittest.main()
