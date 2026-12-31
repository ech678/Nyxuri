import unittest
from unittest import mock

from nyxuri.deploy import engine
from nyxuri.system import i18n
from nyxuri.system.steps import describe_steps, format_steps, steps_succeeded
from tests.utils import TempEnv


class StepRenderingTest(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self._old_lang = i18n.get_lang()
        i18n.set_lang("en")

    def tearDown(self):
        i18n.set_lang(self._old_lang)
        self._ctx.__exit__()

    def test_missing_packages_is_fail(self):
        step = engine.Step("kitty", False, "missing-packages: kitty, fish")
        self.assertFalse(steps_succeeded([step]))
        self.assertEqual(
            describe_steps([step]),
            [("fail", "kitty: missing declared packages: kitty, fish")],
        )
        rendered = format_steps([step])
        self.assertIn("[✗]", rendered[0])
        self.assertNotIn("[✓]", rendered[0])

    def test_blocked_by_dependents_is_fail(self):
        step = engine.Step("kitty", False, "blocked-by-enabled-dependents: niri")
        self.assertEqual(describe_steps([step])[0][0], "fail")
        self.assertIn("[✗]", format_steps([step])[0])

    def test_hook_failed_note_is_not_dropped(self):
        step = engine.Step("app", True, "enabled; hook-failed: post_install", hook_failed=True)
        self.assertFalse(steps_succeeded([step]))
        described = describe_steps([step])
        self.assertEqual(described[0], ("ok", "app: enabled"))
        self.assertIn(("fail", "app: system configuration failed: post_install"), described)
        rendered = format_steps([step])
        self.assertEqual(len(rendered), 2)
        self.assertIn("[✗]", rendered[1])

    def test_hook_failed_head_is_fail(self):
        step = engine.Step("app", False, "hook-failed: post_install")
        self.assertEqual(
            describe_steps([step]),
            [("fail", "app: system configuration failed: post_install")],
        )

    def test_side_effect_notes_still_render_ok(self):
        step = engine.Step(
            "app",
            True,
            "disabled; archived: 2; drift-archived: 1; foreign-left: x, y; packages-left: pkg",
        )
        self.assertTrue(steps_succeeded([step]))
        described = describe_steps([step])
        self.assertEqual(len(described), 1)
        kind, line = described[0]
        self.assertEqual(kind, "ok")
        for token in (
            "archived 2 custom file(s)",
            "1 edited file(s) archived to drift",
            "foreign file(s) left untouched: x, y",
            "package(s) kept on the system: pkg",
        ):
            self.assertIn(token, line)


class EngineHookFailureSemanticsTest(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self._old_lang = i18n.get_lang()
        i18n.set_lang("en")
        self._missing = mock.patch.object(engine, "missing_packages", return_value=[])
        self._missing.start()
        self.addCleanup(self._missing.stop)

    def tearDown(self):
        i18n.set_lang(self._old_lang)
        self._ctx.__exit__()

    def _stage(self, uid, manifest):
        root = self._ctx.home / "configs-src"
        root.mkdir(exist_ok=True)
        plugin = root / uid
        plugin.mkdir(exist_ok=True)
        (plugin / "manifest.toml").write_text(
            f'schemaVersion = 1\nid = "{uid}"\nkinds = ["config"]\n' + manifest,
            encoding="utf-8",
        )
        (plugin / "a.conf").write_text("a\n", encoding="utf-8")
        self._ctx.env.plugins_src = root

    def test_on_hook_failure_marks_step_and_succeeds_visibly(self):
        self._stage("app", 'post_install = "nope"\n')
        steps = engine.plugin_on("app")
        self.assertTrue(steps[0].ok)
        self.assertTrue(steps[0].hook_failed)
        self.assertIn("hook-failed: nope", steps[0].detail)
        self.assertFalse(steps_succeeded(steps))
        self.assertTrue((self._ctx.home / ".config/app/a.conf").is_file())
        self.assertIn("fail", [kind for kind, _ in describe_steps(steps)])

    def test_off_hook_failure_marks_step_failed_but_disables(self):
        self._stage("app", 'post_remove = "nope"\n')
        self.assertTrue(steps_succeeded(engine.plugin_on("app")))
        steps = engine.plugin_off("app")
        self.assertTrue(steps[0].ok)
        self.assertTrue(steps[0].hook_failed)
        self.assertIn("hook-failed: nope", steps[0].detail)
        self.assertFalse(steps_succeeded(steps))
        self.assertFalse((self._ctx.home / ".config/app").exists())
        self.assertIn("fail", [kind for kind, _ in describe_steps(steps)])

    def test_on_without_hook_failure_stays_ok(self):
        self._stage("app", "")
        steps = engine.plugin_on("app")
        self.assertTrue(steps_succeeded(steps))
        self.assertFalse(steps[0].hook_failed)


if __name__ == "__main__":
    unittest.main()