"""Direct TUI entry: `python3 -m nyxuri.tui`; bare `nyxuri` hands off in-process."""

import os
import sys


def _main() -> int:
    from nyxuri.system.env import acquire_lock, ensure_nyxuri_symlink, get_env, init_logger
    from nyxuri.system.i18n import msg

    if len(sys.argv) >= 2 and sys.argv[1] == "--preview":
        from nyxuri.tui import ensure_textual

        try:
            ensure_textual()
        except ImportError as exc:
            print(msg("tui_textual_missing", exc), file=sys.stderr)
            return 1
        from nyxuri.tui.preview import run_preview

        scene = sys.argv[2] if len(sys.argv) >= 3 else ""
        return run_preview(scene)
    if os.geteuid() == 0:
        print(msg("err_root_denied"), file=sys.stderr)
        return 1
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        print(msg("tui_needs_tty"), file=sys.stderr)
        return 2
    acquire_lock()
    init_logger()
    get_env()
    from nyxuri.host.workflows import recover_startup_swaps

    for line in recover_startup_swaps():
        print(line, file=sys.stderr)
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
