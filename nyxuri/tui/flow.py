"""Glue between inline runs: decide in the activity area, act, write the record.

The main menu reaches every CLI verb (VERBS maps each one to its entry).
Engine work always runs between two inline runs, with the Textual backend
installed on the ask seam so any question the engine raises is answered in
the activity area, never by a line-mode prompt.
"""

import io
import os
import sys
from contextlib import redirect_stdout
from typing import Callable, Dict, List, Optional

from nyxuri.system import ask
from nyxuri.system.i18n import msg
from nyxuri.system.steps import describe_steps
from nyxuri.tui.app import CANCEL, Choose, Confirm, TextPrompt
from nyxuri.tui.backend import TuiBackend
from nyxuri.tui.record import Record
from nyxuri.tui.workshop import Workshop


class Cancelled(Exception):
    """Ctrl+C in an activity area: unwind to the top and leave with 130."""


class Session:
    def __init__(self, record: Optional[Record] = None):
        self.record = record or Record()
        self.backend = TuiBackend(self.record)

    def ask(self, app):
        answer = app.run_inline()
        if answer == CANCEL:
            raise Cancelled
        return answer

    def choose(self, title: str, labels: List[str], focus: int = 0) -> Optional[int]:
        return self.ask(Choose(title, [(label, None) for label in labels], focus))

    def confirm(self, body: List[str], choices: List[str], default: int = 0) -> Optional[int]:
        return self.ask(Confirm(body, choices, default))

    def text(self, prompt: str, value: str = "") -> Optional[str]:
        answer = self.ask(TextPrompt(prompt, value))
        return answer.strip() if isinstance(answer, str) else None

    def act(self, fn: Callable, *args, **kwargs):
        """Run engine code in the record, with every engine question answered here."""
        ask.set_backend(self.backend)
        try:
            with self.record.passthrough():
                try:
                    result = fn(*args, **kwargs)
                except SystemExit as exc:
                    result = exc.code in (0, None)
        finally:
            ask.set_backend(None)
        if self.backend.cancelled:
            self.backend.cancelled = False
            raise Cancelled
        return result

    def outcome(self, ok) -> None:
        good = ok is None or ok is True or ok == 0
        self.record.result("ok" if good else "fail", msg("tui_done") if good else msg("tui_failed"))

    def report(self, steps) -> None:
        for kind, line in describe_steps(steps):
            self.record.result(kind, line)


# --- Plugins -------------------------------------------------------------------

def _switch_on(s: Session, uid: str) -> None:
    from nyxuri.deploy import catalog, engine
    from nyxuri.state import store
    from nyxuri.system.pkg import plugin_package_installer

    s.record.step(msg("tui_step_on", uid))
    enabled = {u for u, r in store.all_plugins().items() if r.get("state") == "enabled"}
    incoming = [u for u in engine.plan_on(uid) if u not in enabled]
    missing = [p for u in incoming for p in engine.missing_packages(catalog.load_plugin(u))]
    if missing:
        body = [msg("tui_on_packages", " ".join(missing))]
        if len(incoming) > 1:
            body.insert(0, msg("tui_on_closure", " → ".join(incoming)))
        if s.confirm(body, [msg("tui_choice_install"), msg("tui_choice_cancel")]) != 0:
            s.record.result(None, msg("tui_skipped"))
            return
    s.report(s.act(engine.plugin_on, uid, install_packages=plugin_package_installer))


def _switch_off(s: Session, uid: str) -> None:
    from nyxuri.deploy import engine

    s.record.step(msg("tui_step_off", uid))
    dependents = [u for u in engine.plan_off(uid) if u != uid]
    body = [msg("tui_off_body")]
    if dependents:
        body.append(msg("tui_off_cascade", ", ".join(dependents)))
    if s.confirm(body, [msg("tui_choice_cancel"), msg("tui_choice_off")], default=0) != 1:
        s.record.result(None, msg("tui_skipped"))
        return
    s.report(s.act(engine.plugin_off, uid, cascade=bool(dependents)))


def _plugin_doctor(s: Session, uid: str) -> None:
    from nyxuri import cli

    s.record.step(msg("tui_step_doctor", uid))
    s.act(cli._show_plugin_detail, uid)


def workshop(s: Session) -> None:
    focus = None
    while True:
        answer = s.ask(Workshop(focus))
        if answer is None:
            return
        verb, focus = answer
        {"on": _switch_on, "off": _switch_off, "doctor": _plugin_doctor}[verb](s, focus)


def _third_party() -> List[str]:
    from nyxuri.deploy import catalog
    from nyxuri.deploy import sources

    out = []
    for uid in catalog.plugin_ids():
        try:
            sources.require_third_party(uid)
        except (KeyError, ValueError):
            continue
        out.append(uid)
    return out


def _pick_third_party(s: Session, title: str) -> Optional[str]:
    ids = _third_party()
    if not ids:
        s.record.step(title)
        s.record.result(None, msg("tui_no_third_party"))
        return None
    index = s.choose(title, ids)
    return None if index is None else ids[index]


def add_plugin(s: Session) -> None:
    from nyxuri import cli

    source = s.text(msg("tui_add_prompt"))
    if not source:
        return
    s.record.step(msg("tui_step_add", source))
    enable = s.confirm([msg("tui_add_enable")], [msg("tui_choice_yes"), msg("tui_choice_no")]) == 0
    s.outcome(s.act(cli._cmd_add, [source, *(["--enable"] if enable else [])]))


def remove_plugin(s: Session) -> None:
    from nyxuri import cli

    uid = _pick_third_party(s, msg("tui_remove_title"))
    if uid:
        s.record.step(msg("tui_step_remove", uid))
        s.outcome(s.act(cli._cmd_remove, [uid]))


def update_plugin(s: Session) -> None:
    from nyxuri import cli

    uid = _pick_third_party(s, msg("tui_update_plugin_title"))
    if uid:
        s.record.step(msg("tui_step_update_plugin", uid))
        s.outcome(s.act(cli._cmd_update_plugin, [uid]))


# --- Forms (use) -----------------------------------------------------------------

def _form_names(app: str, editable_only: bool = False) -> List[str]:
    from nyxuri.deploy.forms import collect_forms

    return [n for n, src, _ in collect_forms(app) if not editable_only or src == "user"]


def forms(s: Session) -> None:
    from nyxuri.deploy import forms as f
    from nyxuri.deploy.deploy import discover_config_items

    apps = discover_config_items()
    index = s.choose(msg("tui_forms_title"), apps)
    if index is None:
        return
    app = apps[index]
    while True:
        entries = f.collect_forms(app)
        rows = [f"{'◉' if active else '◯'} {name}  {msg('preset_src_' + src)}" for name, src, active in entries]
        actions = [("apply", n) for n, _, _ in entries]
        slots = f.list_slots(app)
        if slots:
            rows.append(msg("tui_forms_slots"))
            actions.append(("slots", ""))
        rows += [msg("tui_forms_save"), msg("tui_forms_edit"), msg("tui_forms_delete")]
        actions += [("save", ""), ("edit", ""), ("delete", "")]
        index = s.choose(msg("tui_forms_of", app), rows)
        if index is None:
            return
        verb, name = actions[index]
        if verb == "apply":
            s.record.step(msg("tui_step_use", app, name))
            s.outcome(s.act(f.apply_form, app, name))
        elif verb == "slots":
            _slot(s, app, slots)
        elif verb == "save":
            name = s.text(msg("tui_forms_save_prompt"))
            if name:
                s.record.step(msg("tui_step_save", app, name))
                s.outcome(s.act(f.save_form, app, name))
        else:
            names = _form_names(app, editable_only=True)
            if not names:
                s.record.step(msg("tui_forms_of", app))
                s.record.result(None, msg("tui_forms_no_user"))
                continue
            pick = s.choose(msg("tui_forms_pick"), names)
            if pick is None:
                continue
            name = names[pick]
            if verb == "edit":
                s.record.step(msg("tui_step_edit", app, name))
                s.outcome(s.act(f.edit_form, app, name))
                continue
            if s.confirm([msg("tui_forms_delete_body", app, name)],
                         [msg("tui_choice_cancel"), msg("tui_choice_delete")]) == 1:
                s.record.step(msg("tui_step_delete", app, name))
                s.outcome(s.act(f.delete_form, app, name))


def _slot(s: Session, app: str, slots: Dict[str, dict]) -> None:
    from nyxuri.deploy import forms as f

    axes = list(slots)
    index = s.choose(msg("tui_forms_slots"), [f"{a}  {f.get_active_slot(app, a)}" for a in axes])
    if index is None:
        return
    axis = axes[index]
    variants = slots[axis].get("variants", [])
    current = f.get_active_slot(app, axis)
    pick = s.choose(axis, [f"{'◉' if v == current else '◯'} {v}" for v in variants])
    if pick is not None:
        s.record.step(msg("tui_step_slot", app, axis, variants[pick]))
        s.outcome(s.act(f.use_form, app, axis, variants[pick]))


# --- Setup ----------------------------------------------------------------------

def install(s: Session) -> None:
    from nyxuri.ui.workflows import install_configs_workflow

    index = s.choose(msg("tui_install_title"), [msg("tui_install_full"), msg("tui_install_config")])
    if index is not None:
        mode = ("full", "config")[index]
        s.record.step(msg("tui_install_title"))
        s.outcome(s.act(install_configs_workflow, mode))


def self_update(s: Session) -> None:
    from nyxuri.system.env import PENDING_UPGRADE_ENV, check_path_occlusion, get_env
    from nyxuri.system.net import safe_git_pull

    env = get_env()
    s.record.step(msg("tui_step_self_update"))
    s.act(check_path_occlusion)
    pulled = s.act(safe_git_pull, env.repo_dir)
    if pulled is not True:
        s.outcome(pulled is None)
        return
    _resnap_head(env)
    s.record.result("ok", msg("tui_self_update_restart"))
    # The deploy offer must run on the freshly pulled engine, not on the
    # modules this process loaded before the pull.
    code = ("import sys; sys.path.insert(0, sys.argv[1]); "
            "from nyxuri.tui.__main__ import _main; sys.exit(_main())")
    os.execve(sys.executable, [sys.executable, "-c", code, str(env.repo_dir)],
              {**os.environ, PENDING_UPGRADE_ENV: ""})


def _resnap_head(env) -> None:
    import subprocess

    head = subprocess.run(["git", "rev-parse", "HEAD"], cwd=env.repo_dir,
                          capture_output=True, text=True, check=False)
    if head.returncode == 0 and head.stdout.strip():
        from nyxuri.state.store import update_state
        update_state(last_update_head=head.stdout.strip())


def pending_upgrade(s: Session, flag: str) -> None:
    from nyxuri.ui.workflows import check_new_deps_post_update, offer_overwrite_upgrade

    s.record.step(msg("tui_step_after_update"))
    s.outcome(s.act(offer_overwrite_upgrade, flag))
    s.act(check_new_deps_post_update)


def deps(s: Session) -> None:
    from nyxuri.system.pkg import run_dep_menu_loop

    s.record.step(msg("tui_step_deps"))
    s.outcome(s.act(run_dep_menu_loop))


def packages(s: Session) -> None:
    labels = [msg("tui_pkg_search"), msg("tui_pkg_installed"), msg("tui_pkg_upgrade")]
    while True:
        index = s.choose(msg("tui_pkg_title"), labels)
        if index is None:
            return
        if index == 0:
            _pkg_search(s)
        elif index == 1:
            _pkg_installed(s)
        else:
            _pkg_upgrade(s)


def _captured(fn, *args) -> List[str]:
    out = io.StringIO()
    with redirect_stdout(out):
        fn(*args)
    return out.getvalue().splitlines()


def _pkg_search(s: Session) -> None:
    from nyxuri.system import pkg

    query = s.text(msg("tui_pkg_search_prompt"))
    if not query:
        return
    hits = []
    for source in ("repo", "aur"):
        for line in _captured(pkg.search, f"{source} {query}"):
            tag, _, name = line.partition(" ")
            if name:
                hits.append((source, name))
    if not hits:
        s.record.step(msg("tui_pkg_search_step", query))
        s.record.result(None, msg("tui_pkg_none"))
        return
    pick = s.choose(msg("tui_pkg_search_step", query), [f"{n}  {src}" for src, n in hits])
    if pick is None:
        return
    source, name = hits[pick]
    action = s.choose(name, [msg("tui_pkg_info"), msg("tui_pkg_install")])
    if action == 0:
        s.record.step(msg("tui_pkg_info_step", name))
        s.act(pkg.main, ["info", name])
    elif action == 1:
        s.record.step(msg("tui_pkg_install_step", name))
        manager = pkg.preferred_manager()
        if source == "aur" and manager == "pacman":
            s.record.result("fail", msg("tui_pkg_no_aur"))
            return
        s.outcome(s.act(pkg.install, [name], source=source, manager=manager))


def _pkg_installed(s: Session) -> None:
    from nyxuri.system import pkg

    query = s.text(msg("tui_pkg_filter_prompt"))
    if query is None:
        return
    names = _captured(pkg.main, ["installed", *query.split()])
    if not names:
        s.record.step(msg("tui_pkg_installed"))
        s.record.result(None, msg("tui_pkg_none"))
        return
    pick = s.choose(msg("tui_pkg_installed"), names)
    if pick is None:
        return
    name = names[pick]
    action = s.choose(name, [msg("tui_pkg_info"), msg("tui_pkg_remove")])
    if action == 0:
        s.record.step(msg("tui_pkg_info_step", name))
        s.act(pkg.main, ["info", name])
    elif action == 1:
        if s.confirm([msg("tui_pkg_remove_body", name)],
                     [msg("tui_choice_cancel"), msg("tui_pkg_remove")]) != 1:
            return
        s.record.step(msg("tui_pkg_remove_step", name))
        s.outcome(s.act(_pkg_run, "remove", [name]))


def _pkg_upgrade(s: Session) -> None:
    if s.confirm([msg("tui_pkg_upgrade_body")], [msg("tui_pkg_upgrade"), msg("tui_choice_cancel")]) != 0:
        return
    s.record.step(msg("tui_pkg_upgrade"))
    s.outcome(s.act(_pkg_run, "upgrade", []))


def _pkg_run(action: str, names: List[str]) -> int:
    from nyxuri.system import pkg

    try:
        argv = pkg.command(action, names, automatic=True)
    except ValueError as exc:
        print(str(exc))
        return 1
    return pkg.run(argv).returncode


# --- Look -----------------------------------------------------------------------

def theme(s: Session) -> None:
    from nyxuri.system import theme as t

    subs = ["toggle", "dark", "light", "sync", "status"]
    labels = [msg("tui_theme_toggle"), msg("tui_theme_dark"), msg("tui_theme_light"),
              msg("tui_theme_sync"), msg("tui_theme_status")]
    index = s.choose(msg("tui_theme_title"), labels)
    if index is None:
        return
    s.record.step(msg("tui_theme_title"))
    sub = subs[index]
    s.outcome(s.act(t.status) if sub == "status" else s.act(t.sync, sub))


def shell(s: Session) -> None:
    from nyxuri import cli

    labels = [msg("tui_shell_status"), msg("tui_shell_noctalia"), msg("tui_shell_nyxuri"),
              msg("tui_shell_bin"), msg("tui_shell_restart")]
    index = s.choose(msg("tui_shell_title"), labels)
    if index is None:
        return
    if index == 3:
        path = s.text(msg("tui_shell_bin_prompt"))
        if not path:
            return
        args = ["set", "nyxuri-shell", path]
    else:
        args = [["status"], ["set", "noctalia"], ["set", "nyxuri-shell"], None, ["restart"]][index]
    s.record.step(labels[index])
    s.outcome(s.act(cli._cmd_shell, args))


# --- Upkeep ---------------------------------------------------------------------

def clean(s: Session) -> None:
    from nyxuri.system import clean as c

    index = s.choose(msg("tui_clean_title"), [msg("tui_clean_run"), msg("tui_clean_dry")])
    if index is None:
        return
    c.DRY, c.ONLY_KEYS, c.WARN_COUNT, c.ACT_WARNED = False, None, 0, False
    s.record.step(msg("tui_clean_title"))
    s.outcome(s.act(c.main, ["-n"] if index == 1 else []))


def snapshots(s: Session) -> None:
    from nyxuri.state import backup_configs, delete_backup, list_backups, rollback_configs

    labels = [msg("snapshot_sub_create"), msg("snapshot_sub_list"), msg("snapshot_sub_rollback"),
              msg("tui_snapshot_rollback_keep"), msg("snapshot_sub_delete")]
    while True:
        index = s.choose(msg("tui_snapshot_title"), labels)
        if index is None:
            return
        if index == 0:
            note = s.text(msg("tui_snapshot_note"))
            if note is None:
                continue
            s.record.step(labels[0])
            s.outcome(bool(s.act(backup_configs, note=note, interactive=True)))
            continue
        s.record.step(labels[index])
        if index == 1:
            s.act(list_backups)
        elif index in (2, 3):
            s.outcome(s.act(rollback_configs, "", keep_custom=index == 3))
        else:
            s.outcome(s.act(delete_backup, ""))


def uninstall(s: Session) -> None:
    from nyxuri.state import uninstall_nyxuri

    index = s.choose(msg("tui_uninstall_title"), [msg("tui_uninstall_pick"), msg("tui_uninstall_purge")])
    if index is None:
        return
    s.record.step(msg("tui_uninstall_title"))
    s.outcome(s.act(uninstall_nyxuri, "" if index == 0 else "all"))


# --- Checks ---------------------------------------------------------------------

def doctor(s: Session) -> None:
    from nyxuri import cli

    s.record.step(msg("tui_step_doctor_all"))
    s.act(cli._cmd_doctor, [])


def bug(s: Session) -> None:
    from nyxuri.system.doctor import generate_bug_report

    s.record.step(msg("tui_step_bug"))
    s.outcome(s.act(generate_bug_report) is not None)


def language(s: Session) -> None:
    from nyxuri.system.i18n import get_lang, set_lang

    langs = ["zh", "en"]
    index = s.choose("语言 / Language", ["简体中文", "English"], langs.index(get_lang()))
    if index is not None:
        set_lang(langs[index])


# --- Main menu ------------------------------------------------------------------

MENU = (
    ("tui_group_plugins", (
        ("tui_workshop_title", workshop),
        ("tui_menu_forms", forms),
        ("tui_menu_add", add_plugin),
        ("tui_menu_update_plugin", update_plugin),
        ("tui_menu_remove", remove_plugin),
    )),
    ("tui_group_setup", (
        ("tui_menu_install", install),
        ("tui_menu_self_update", self_update),
        ("tui_menu_deps", deps),
        ("tui_menu_pkg", packages),
    )),
    ("tui_group_look", (
        ("tui_menu_theme", theme),
        ("tui_menu_shell", shell),
    )),
    ("tui_group_upkeep", (
        ("tui_menu_clean", clean),
        ("tui_menu_snapshot", snapshots),
        ("tui_menu_uninstall", uninstall),
    )),
    ("tui_group_checks", (
        ("tui_menu_doctor", doctor),
        ("tui_menu_bug", bug),
        ("tui_menu_language", language),
    )),
)

# Every CLI verb → the menu entry that serves it (tui-design-system §6).
VERBS = {
    "list": workshop, "on": workshop, "off": workshop,
    "use": forms, "add": add_plugin, "remove": remove_plugin,
    "update": self_update, "install": install, "deps": deps, "pkg": packages,
    "theme": theme, "shell": shell,
    "clean": clean, "snapshot": snapshots, "rollback": snapshots, "uninstall": uninstall,
    "doctor": doctor, "bug": bug,
}
NOT_IN_TUI = {"help", "test", "enable", "disable"}


def menu_items():
    items, actions = [], []
    for group, entries in MENU:
        for i, (key, action) in enumerate(entries):
            items.append((msg(key), msg(group) if i == 0 else None))
            actions.append(action)
    return items, actions


def main_menu(s: Session) -> None:
    focus = 0
    while True:
        items, actions = menu_items()
        index = s.ask(Choose("", items, focus, hint_key="tui_menu_hint", wordmark=True))
        if index is None:
            return
        focus = index
        actions[index](s)


def run() -> int:
    from nyxuri.system.env import PENDING_UPGRADE_ENV

    s = Session()
    try:
        flag = os.environ.pop(PENDING_UPGRADE_ENV, None)
        if flag is not None:
            pending_upgrade(s, flag)
        main_menu(s)
    except (Cancelled, KeyboardInterrupt):
        s.record.result(None, msg("tui_cancelled"))
        return 130
    return 0
