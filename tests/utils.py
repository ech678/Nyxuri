"""Shared test utilities: environment isolation, temp HOME, subprocess mocks.

Design principle: tests must NEVER touch the real ~/.config, ~/.local, or ~/.cache.
All Environment access is patched to point at a temp directory for the entire test.
"""

import os
import re
import tempfile
from pathlib import Path
from unittest.mock import patch

import nyxuri.system.env as core


REPO_ROOT = Path(__file__).resolve().parent.parent
SHELL_DIR = REPO_ROOT / "shell"
TESTS_SHELL_DIR = REPO_ROOT / "tests" / "shell"
LANGUAGES_JS = SHELL_DIR / "commons" / "i18n" / "Languages.js"


def shell_language_entries():
    text = LANGUAGES_JS.read_text(encoding="utf-8")
    source_match = re.search(r'SOURCE_LANGUAGE\s*=\s*"([^"]+)"', text)
    entries = re.findall(r'\{\s*code:\s*"([^"]+)"\s*,\s*label:\s*"([^"]*)"\s*\}', text)
    if not source_match or not entries:
        raise AssertionError("cannot parse shell language list from Languages.js")
    return {
        "source": source_match.group(1),
        "languages": [{"code": code, "label": label} for code, label in entries],
    }


def shell_language_codes():
    return [entry["code"] for entry in shell_language_entries()["languages"]]


def shell_source_language():
    return shell_language_entries()["source"]


def shell_translation_languages():
    source = shell_source_language()
    return [code for code in shell_language_codes() if code != source]

REFERENCE_DIRS = ("references", "shell/references")


def is_reference_path(path) -> bool:
    parts = Path(path).parts
    for index, part in enumerate(parts):
        if part == "references":
            if index == 0 or (index == 1 and parts[0] == "shell"):
                return True
    return False


class TempEnv:
    """Context manager that fully isolates the Nyxuri Environment to a temp HOME.

    Resets the public environment and module caches, then patches os.environ["HOME"]
    so that every module calling get_env() sees the temp environment.
    """

    def __init__(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.home = Path(self._tmp.name)
        self._old_env = {}
        self._patcher = None
        self._theme_run_patcher = None

    def __enter__(self):
        home = self.home
        # Create directory skeleton
        (home / ".config").mkdir(parents=True, exist_ok=True)
        (home / ".local" / "bin").mkdir(parents=True, exist_ok=True)
        (home / ".local" / "state" / "nyxuri").mkdir(parents=True, exist_ok=True)
        (home / ".local" / "share" / "nyxuri" / "plugins").mkdir(parents=True, exist_ok=True)
        (home / ".cache").mkdir(parents=True, exist_ok=True)
        (home / "Pictures").mkdir(parents=True, exist_ok=True)

        # Save and override environment variables
        for key in ("HOME", "XDG_STATE_HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME", "WAYLAND_DISPLAY", "NYXURI_TEST_MODE"):
            self._old_env[key] = os.environ.get(key)
        os.environ.pop("WAYLAND_DISPLAY", None)
        os.environ["HOME"] = str(home)
        os.environ["XDG_STATE_HOME"] = str(home / ".local" / "state")
        os.environ["XDG_CONFIG_HOME"] = str(home / ".config")
        os.environ["XDG_DATA_HOME"] = str(home / ".local" / "share")
        os.environ["XDG_CACHE_HOME"] = str(home / ".cache")
        os.environ["NYXURI_TEST_MODE"] = "1"

        # Default sandbox protections: intercept external host-mutating runners
        import subprocess
        self._theme_run_patcher = patch(
            "nyxuri.host.theme.timed_run",
            return_value=subprocess.CompletedProcess([], 0, "", "")
        )
        self._theme_run_patcher.start()

        core.reset_environment()
        _reset_module_caches()

        # Build the Environment with temp HOME, then force repo mode
        env = core.get_env()
        env.run_mode = "repo"
        env.mode_label = "Local Path"
        env.repo_dir = REPO_ROOT
        env.plugins_src = env.repo_dir / "plugins"
        env.shell_units_src = env.repo_dir / "shell" / "plugins"
        core.set_environment(env)
        self.env = env

        return self

    def __exit__(self, *exc):
        if self._theme_run_patcher:
            self._theme_run_patcher.stop()
        # Restore environment variables
        for key, val in self._old_env.items():
            if val is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = val
        core.reset_environment()
        _reset_module_caches()
        self._tmp.cleanup()
        return False


def _reset_module_caches() -> None:
    import sys

    from nyxuri.deploy import deploy, manifest
    from nyxuri.system import compositors

    manifest.clear_manifest_cache()
    deploy.clear_config_items_cache()
    compositors.COMPOSITORS.reset()
    engine = sys.modules.get("nyxuri.deploy.engine")
    if engine is not None:
        engine.reset_event_sink()
