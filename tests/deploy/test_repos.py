"""Plugin repository (registry) management tests (offline, TempEnv)."""

import os
import subprocess
import unittest
from pathlib import Path

from nyxuri.deploy import catalog, repos, sources
from nyxuri.state import store
from tests.utils import TempEnv


def _git(dir_: Path, *args: str):
    return subprocess.run(
        ["git", "-C", str(dir_), *args],
        capture_output=True, text=True, check=False,
    )


def _init_git_repo(root: Path, msg: str = "init") -> str:
    _git(root, "init", "-q", "-b", "main")
    _git(root, "config", "user.email", "test@local")
    _git(root, "config", "user.name", "test")
    _git(root, "add", "-A")
    _git(root, "commit", "-q", "-m", msg)
    return _git(root, "rev-parse", "HEAD").stdout.strip()


def _write_plugin(parent: Path, pid: str, extra: str = "") -> Path:
    d = parent / pid
    d.mkdir(parents=True, exist_ok=True)
    (d / "manifest.toml").write_text(
        f'schemaVersion = 1\nid = "{pid}"\nkinds = ["config"]\nlabel = "{pid}"\n' + extra,
        encoding="utf-8",
    )
    (d / "payload.txt").write_text(f"{pid} payload\n", encoding="utf-8")
    return d


class TestOfficialPresetPolicy(unittest.TestCase):
    """Official community repo is an optional preset: default off, removable, restorable."""

    def test_official_present_disabled_without_writing_state(self):
        with TempEnv():
            items = repos.list_repos()
            self.assertEqual(len(items), 1)
            off = items[0]
            self.assertEqual(off["slug"], repos.OFFICIAL_SLUG)
            self.assertEqual(off["url"], repos.OFFICIAL_REPO["url"])
            self.assertFalse(off["enabled"])
            self.assertFalse(off["cached"])
            self.assertTrue(off["official"])
            # Reading never mutates state.json
            self.assertFalse(store.store_path().exists())

    def test_official_can_be_disabled_enabled_removed_and_restored(self):
        with TempEnv():
            en = repos.set_repo_enabled(repos.OFFICIAL_SLUG, True)
            self.assertTrue(en["enabled"])
            dis = repos.set_repo_enabled(repos.OFFICIAL_SLUG, False)
            self.assertFalse(dis["enabled"])

            res = repos.remove_repo(repos.OFFICIAL_SLUG)
            self.assertTrue(res["removed"])
            self.assertTrue(repos.official_repo_available())
            self.assertEqual(repos.list_repos(), [])
            # Must not resurrect on subsequent reads
            self.assertTrue(store.is_official_repo_removed())

            restored = repos.add_repo(repos.OFFICIAL_SLUG, enabled=False)
            self.assertEqual(restored["slug"], repos.OFFICIAL_SLUG)
            self.assertEqual(restored["url"], repos.OFFICIAL_REPO["url"])
            self.assertFalse(restored["enabled"])
            self.assertFalse(repos.official_repo_available())
            self.assertFalse(store.is_official_repo_removed())

    def test_preset_repo_entries_default_to_community_support(self):
        with TempEnv() as ctx:
            reg_dir = ctx.home / "community-reg"
            reg_dir.mkdir()
            (reg_dir / "registry.toml").write_text(
                'schemaVersion = 1\n'
                '[[plugins]]\n'
                'id = "ext-tool"\n'
                'label = "Ext Tool"\n'
                'source = "https://example.com/ext-tool"\n'
                'external = true\n',
                encoding="utf-8",
            )
            fake_repo = dict(repos.OFFICIAL_REPO)
            entries = repos._parse_index_toml(
                reg_dir / "registry.toml",
                fake_repo,
                root=reg_dir,
                resolved_root=reg_dir.resolve(),
            )
            self.assertEqual(len(entries), 1)
            self.assertEqual(entries[0]["support"], "community")
            self.assertTrue(entries[0]["official"])


class TestRepoCRUDAndValidation(unittest.TestCase):
    def test_safe_rmtree_refuses_cwd_and_outside_paths(self):
        with TempEnv() as ctx:
            sentinel = ctx.home / "precious"
            sentinel.mkdir()
            (sentinel / "keep.txt").write_text("safe\n", encoding="utf-8")
            repos._safe_rmtree(Path())
            repos._safe_rmtree(sentinel)
            repos._safe_rmtree(repos.repos_root())
            self.assertTrue((sentinel / "keep.txt").is_file())
            self.assertTrue(Path(".").is_dir())

    def test_slug_url_and_credential_validation(self):
        with TempEnv() as ctx:
            with self.assertRaises(ValueError):
                repos.add_repo("Bad_Slug", "https://example.com/r.git")
            with self.assertRaises(ValueError):
                repos.add_repo("cred", "https://user:pass@example.com/r.git")

            local = ctx.home / "local-plugins"
            local.mkdir()
            rec = repos.add_repo("dev", str(local), name="Local Dev")
            self.assertEqual(rec["kind"], "path")
            self.assertEqual(rec["name"], "Local Dev")

            with self.assertRaises(ValueError):
                repos.add_repo("dev", str(local))
            with self.assertRaises(ValueError):
                repos.add_repo("dup-url", str(local))

    def test_edit_url_purges_old_cache(self):
        with TempEnv() as ctx:
            r1 = ctx.home / "repo1"
            _write_plugin(r1, "alpha")
            _init_git_repo(r1)
            r2 = ctx.home / "repo2"
            _write_plugin(r2, "beta")
            _init_git_repo(r2)

            repos.add_repo("custom", f"file://{r1}")
            sync1 = repos.refresh_repo("custom")
            self.assertTrue(sync1["ok"])
            self.assertEqual([e["id"] for e in repos.discover_repo("custom")], ["alpha"])

            repos.edit_repo("custom", url=f"file://{r2}", name="Renamed")
            self.assertFalse(repos.repo_cache_dir("custom").exists())
            sync2 = repos.refresh_repo("custom")
            self.assertTrue(sync2["ok"])
            self.assertEqual([e["id"] for e in repos.discover_repo("custom")], ["beta"])

    def test_remove_repo_keeps_installed_plugins(self):
        with TempEnv() as ctx:
            col = ctx.home / "col"
            _write_plugin(col, "cool-widget")
            _init_git_repo(col)

            repos.add_repo("col", f"file://{col}")
            repos.refresh_repo("col")
            spec = repos.resolve_install_spec("col/cool-widget")
            self.assertIsNotNone(spec)
            sources.add(spec["url"], subpath=spec["subpath"], ref=spec["ref"])
            self.assertIn("cool-widget", catalog.plugin_ids())

            repos.remove_repo("col")
            self.assertFalse(repos.repo_cache_dir("col").exists())
            self.assertIn("cool-widget", catalog.plugin_ids())
            self.assertEqual(store.get_source("cool-widget")["subpath"], "cool-widget")


class TestRepoSyncAndCatalog(unittest.TestCase):
    def test_ttl_skip_and_force_refresh_and_origin_mismatch(self):
        with TempEnv() as ctx:
            upstream = ctx.home / "upstream"
            _write_plugin(upstream, "one")
            _init_git_repo(upstream)
            repos.add_repo("mine", f"file://{upstream}")

            first = repos.refresh_repo("mine")
            self.assertTrue(first["ok"])
            self.assertFalse(first["skipped"])

            second = repos.refresh_repo("mine", ttl=300)
            self.assertTrue(second["skipped"])

            _write_plugin(upstream, "two")
            _git(upstream, "add", "-A")
            _git(upstream, "commit", "-q", "-m", "add two")
            third = repos.refresh_repo("mine", force=True)
            self.assertFalse(third["skipped"])
            self.assertEqual(
                [e["id"] for e in repos.discover_repo("mine")],
                ["one", "two"],
            )

            other = ctx.home / "other"
            _write_plugin(other, "other-plugin")
            _init_git_repo(other)
            _git(repos.repo_cache_dir("mine"), "remote", "set-url", "origin", f"file://{other}")
            fourth = repos.refresh_repo("mine")
            self.assertTrue(fourth["ok"])
            self.assertFalse(fourth["skipped"])
            self.assertEqual(
                [e["id"] for e in repos.discover_repo("mine")],
                ["one", "two"],
            )

    def test_catalog_toml_and_manifest_fallback_and_compat_checks(self):
        with TempEnv() as ctx:
            cat_dir = ctx.home / "cat-repo"
            cat_dir.mkdir()
            (cat_dir / "catalog.toml").write_text(
                '[[plugin]]\n'
                'id = "rich-plugin"\n'
                'name = "Rich Plugin"\n'
                'category = "desktop"\n'
                'tags = ["clock", "glass"]\n'
                'version = "1.2.0"\n'
                'author = "alice"\n'
                'subpath = "rich-plugin"\n'
                '[plugin.description]\n'
                'zh = "富元数据插件"\n'
                'en = "Rich metadata plugin"\n'
                '\n'
                '[[plugin]]\n'
                'id = "shell.bad"\n'
                'name = "Reserved"\n'
                '\n'
                '[[plugin]]\n'
                'id = "hooked"\n'
                'name = "Hooked"\n'
                'post_install = "setup"\n',
                encoding="utf-8",
            )
            repos.add_repo("cat", str(cat_dir))
            entries = repos.discover_repo("cat")
            by_id = {e["id"]: e for e in entries}
            self.assertTrue(by_id["rich-plugin"]["compatible"])
            self.assertFalse(by_id["shell.bad"]["compatible"])
            self.assertFalse(by_id["hooked"]["compatible"])

            single = ctx.home / "single"
            single.mkdir()
            (single / "manifest.toml").write_text(
                'schemaVersion = 1\nid = "solo"\nkinds = ["config"]\nlabel = "Solo"\n',
                encoding="utf-8",
            )
            repos.add_repo("solo", str(single))
            solo_entries = repos.discover_repo("solo")
            self.assertEqual(len(solo_entries), 1)
            self.assertEqual(solo_entries[0]["id"], "solo")
            self.assertEqual(solo_entries[0]["subpath"], "")

            col = ctx.home / "col-sym"
            col.mkdir()
            _write_plugin(col, "real")
            target = ctx.home / "outside"
            target.mkdir()
            os.symlink(target, col / "linked")
            repos.add_repo("colsym", str(col))
            self.assertEqual([e["id"] for e in repos.discover_repo("colsym")], ["real"])

    def test_browse_precedence_and_query_and_install_flag(self):
        with TempEnv() as ctx:
            r_a = ctx.home / "ra"
            _write_plugin(r_a, "shared", extra='category = "tools"\n')
            _write_plugin(r_a, "only-a", extra='category = "alpha"\n')
            r_b = ctx.home / "rb"
            _write_plugin(r_b, "shared", extra='category = "other"\n')

            repos.add_repo("aaa", str(r_a))
            repos.add_repo("bbb", str(r_b))

            payload = repos.browse_catalog()
            by_id = {e["id"]: e for e in payload["entries"]}
            self.assertEqual(by_id["shared"]["repo_slug"], "aaa")
            self.assertFalse(by_id["only-a"]["installed"])

            filtered = repos.browse_catalog(query="alpha")
            self.assertEqual([e["id"] for e in filtered["entries"]], ["only-a"])

            sources.add(str(r_a / "only-a"))
            after = repos.browse_catalog()
            after_by_id = {e["id"]: e for e in after["entries"]}
            self.assertTrue(after_by_id["only-a"]["installed"])

    def test_registry_toml_and_split_plugins_shell_layout(self):
        with TempEnv() as ctx:
            reg_dir = ctx.home / "nyxuri-plugins-sim"
            _write_plugin(reg_dir / "plugins", "nvim", extra='category = "dev"\nsupport = "community"\n')
            _write_plugin(reg_dir / "shell", "desktopwidgets", extra='support = "community"\n')
            (reg_dir / "registry.toml").write_text(
                'schemaVersion = 1\n\n'
                '[[plugins]]\n'
                'id = "nvim"\n'
                'label = "Neovim"\n'
                'kinds = ["config"]\n'
                'source = "https://github.com/ech678/nyxuri-plugins#plugins/nvim"\n'
                'author = "ruijieking"\n'
                'description = { zh = "Neovim 配置", en = "Neovim config" }\n\n'
                '[[plugins]]\n'
                'id = "desktopwidgets"\n'
                'label = "Desktop Widgets"\n'
                'kinds = ["surface:desktop"]\n'
                'source = "https://github.com/ech678/nyxuri-plugins#shell/desktopwidgets"\n'
                'author = "ech678"\n\n'
                '[[plugins]]\n'
                'id = "orbit-translate"\n'
                'label = "Orbit Translate"\n'
                'kinds = ["config"]\n'
                'source = "https://github.com/WALKERKILLER/orbit-translate"\n'
                'external = true\n',
                encoding="utf-8",
            )
            repos.add_repo("reg", str(reg_dir))
            by_id = {e["id"]: e for e in repos.discover_repo("reg")}
            self.assertEqual(set(by_id), {"nvim", "desktopwidgets", "orbit-translate"})
            self.assertEqual(by_id["nvim"]["url"], "https://github.com/ech678/nyxuri-plugins")
            self.assertEqual(by_id["nvim"]["subpath"], "plugins/nvim")
            self.assertEqual(by_id["nvim"]["category"], "dev")
            self.assertEqual(by_id["nvim"]["support"], "community")
            self.assertFalse(by_id["nvim"]["external"])
            self.assertEqual(by_id["desktopwidgets"]["subpath"], "shell/desktopwidgets")
            self.assertTrue(by_id["orbit-translate"]["external"])
            self.assertEqual(by_id["orbit-translate"]["subpath"], "")

            # Split directory scan fallback without registry.toml
            split_dir = ctx.home / "split-only"
            _write_plugin(split_dir / "plugins", "editor")
            _write_plugin(split_dir / "shell", "clock")
            repos.add_repo("split", str(split_dir))
            split_by_id = {e["id"]: e for e in repos.discover_repo("split")}
            self.assertEqual(set(split_by_id), {"editor", "clock"})
            self.assertEqual(split_by_id["editor"]["subpath"], "plugins/editor")
            self.assertEqual(split_by_id["clock"]["subpath"], "shell/clock")


class TestCatalogStrListBoundaries(unittest.TestCase):
    def test_catalog_tags_strip_and_scalar_kinds_are_ignored(self):
        with TempEnv() as ctx:
            cat_dir = ctx.home / "list-repo"
            cat_dir.mkdir()
            (cat_dir / "catalog.toml").write_text(
                '[[plugin]]\n'
                'id = "spaced"\n'
                'name = "Spaced"\n'
                'tags = [" clock ", "", "  ", "glass"]\n'
                'kinds = "config"\n'
                'subpath = "spaced"\n',
                encoding="utf-8",
            )
            repos.add_repo("lists", str(cat_dir))
            entry = {e["id"]: e for e in repos.discover_repo("lists")}["spaced"]
            self.assertEqual(entry["tags"], ["clock", "glass"])
            self.assertEqual(entry["kinds"], [])

            meta_dir = ctx.home / "meta-repo"
            _write_plugin(meta_dir, "meta", extra='tags = [" alpha ", " ", "beta"]\n')
            repos.add_repo("meta", str(meta_dir))
            meta_entry = {e["id"]: e for e in repos.discover_repo("meta")}["meta"]
            self.assertEqual(meta_entry["tags"], ["alpha", "beta"])


if __name__ == "__main__":
    unittest.main()
