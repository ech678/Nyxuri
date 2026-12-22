
import os
import sys

from nyxuri.system.i18n import msg
from nyxuri.tui.app import CANCEL, NyxuriApp
from nyxuri.tui.record import Record


def run() -> int:
    from nyxuri.system.env import PENDING_UPGRADE_ENV
    from nyxuri.system.i18n import get_lang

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
