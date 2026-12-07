import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class TechnicalLimitGuards(unittest.TestCase):
    def test_noctalia_foreground_limitation_substituted(self):
        for name in ("gtk-3.0.css", "gtk-4.0.css"):
            with open(os.path.join(REPO_ROOT, "plugins", "theme", name), "r", encoding="utf-8") as handle:
                css = handle.read()
            self.assertNotIn("colors.foreground", css, name + " must use on_background (Noctalia engine limitation)")
            self.assertIn("colors.on_background", css)
        with open(os.path.join(REPO_ROOT, "plugins", "noctalia", "README.md"), "r", encoding="utf-8") as handle:
            readme = handle.read()
        self.assertIn("`foreground` token 不可用", readme)
        self.assertIn("on_background", readme)

    def test_quickshell_qs_import_limitation_solved_by_file_urls(self):
        shell = read("shell.qml")
        self.assertIn("source: modelData.entryUrl", shell)
        registry = read("services/PluginRegistry.qml")
        self.assertIn("absolute file://", registry)
        self.assertIn("loader-form.md", registry)

    def test_deferred_technical_decisions_are_documented(self):
        with open(os.path.join(REPO_ROOT, "llms-wiki", "delayed-decisions.md"), "r", encoding="utf-8") as handle:
            delayed = handle.read()
        self.assertIn("多合成器 (Multi-WM) 驱动抽象", delayed)
        self.assertIn("插件服务声明字段", delayed)
        self.assertIn("只声明事实", delayed)


if __name__ == "__main__":
    unittest.main()
