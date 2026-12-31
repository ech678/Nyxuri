"""Direct TUI entry: `python3 -m nyxuri.tui`; bare `nyxuri` hands off in-process."""

import os
import sys


def _main() -> int:
    from nyxuri.system.env import acquire_lock, ensure_nyxuri_symlink, get_env, init_logger
    from nyxuri.system.i18n import msg

    if os.geteuid() == 0:
        print(msg("err_root_denied"), file=sys.stderr)
        return 1
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        print(msg("tui_needs_tty"), file=sys.stderr)
        return 2
    acquire_lock()
    init_logger()
    get_env()
    try:
        from nyxuri.deploy.atomic import recover_interrupted_swaps

        recover_interrupted_swaps()
    except (OSError, ValueError):
        pass
    from nyxuri.host import shell as bridge
    bridge.wire()
    ensure_nyxuri_symlink()
    from nyxuri.tui import ensure_textual, main

    try:
        ensure_textual()
    except ImportError as exc:
        print(msg("tui_textual_missing", exc), file=sys.stderr)
        return 1
    return main()


if __name__ == "__main__":
    sys.exit(_main())
