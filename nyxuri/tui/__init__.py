"""Nyxuri TUI: record + activity area, one short inline Textual run per decision.

Textual lives only under nyxuri/tui/; the engine stays standard library.
Contract: llms-wiki/tui-design-system.md.
"""


def ensure_textual() -> None:
    """Make `import textual` work, raising ImportError when it is missing.

    The launcher runs `python3 -I -S`: -S skips site initialization, so
    pacman's python-textual is invisible on sys.path even when installed.
    Bootstrap the purelib path first (stdlib sysconfig works without the
    site module); the second import raises the real ImportError for callers
    that want to render guidance from it.
    """
    try:
        import textual  # noqa: F401
        return
    except ImportError:
        pass
    import sys
    import sysconfig

    purelib = sysconfig.get_paths().get("purelib")
    if purelib and purelib not in sys.path:
        import os

        if os.path.isdir(purelib):
            sys.path.append(purelib)
    import textual  # noqa: F401


def run() -> int:
    import os
    import sys

    from nyxuri.system.env import PENDING_UPGRADE_ENV
    from nyxuri.system.i18n import get_lang, msg
    from nyxuri.tui.app import CANCEL, NyxuriApp
    from nyxuri.tui.record import Record

    app = NyxuriApp()
    result = app.run_persistent()
    if isinstance(result, tuple) and len(result) == 2 and result[0] == "reexec":
        repo_dir = result[1]
        code = (
            "import sys; sys.path.insert(0, sys.argv[1]); "
            "from nyxuri.tui.__main__ import _main; sys.exit(_main())"
        )
        os.execve(
            sys.executable,
            [sys.executable, "-c", code, repo_dir],
            {**os.environ, PENDING_UPGRADE_ENV: "", "NYXURI_LANG": get_lang()},
        )
    if result == CANCEL:
        Record().result(None, msg("tui_cancelled"))
        return 130
    return 0


def main() -> int:
    return run()


def launch_preview(scene: str = "", scenario: str = "quickshell-fallback") -> tuple[int, list[str]]:
    """Bootstrap textual and launch zero-side-effect preview mode."""
    ensure_textual()
    from nyxuri.tui.preview import list_scenes, run_preview

    return run_preview(scene, scenario=scenario), list_scenes()
