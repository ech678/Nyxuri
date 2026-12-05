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


def main() -> int:
    from nyxuri.tui.flow import run
    return run()
