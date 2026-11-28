"""Plugin workshop: centered list + cached detail line, async state audit."""

from typing import Dict, List, Optional, Tuple

from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Vertical
from textual.content import Content
from textual.screen import Screen
from textual.widgets import OptionList, Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import pad_display, truncate_display
from nyxuri.tui.app import CANCEL, PointerList, Wordmark

ID_WIDTH = 24
FORM_WIDTH = 12


def snapshot(with_audit: bool = True) -> Tuple[List[str], Dict[str, dict], Dict[str, str]]:
    from nyxuri.deploy import catalog, engine
    from nyxuri.state import store

    recs = store.all_plugins()
    ids = sorted(set(catalog.plugin_ids()) | set(recs))
    if not with_audit:
        return ids, recs, {}
    try:
        audit = engine.audit_plugins()
    except Exception:
        audit = {}
    return ids, recs, audit


def row(uid: str, rec: dict, audit: str) -> Content:
    on = rec.get("state") == "enabled"
    parts: list = ["◉ " if on else ("◯ ", "$nyx-dim")]
    parts.append(pad_display(truncate_display(uid, ID_WIDTH - 1), ID_WIDTH))
    form_text = pad_display(truncate_display(rec.get("form") or "—", FORM_WIDTH - 1), FORM_WIDTH)
    parts.append(form_text if on else (form_text, "$nyx-dim"))
    if audit:
        if audit == "Synced":
            parts.append(("synced", "$nyx-dim"))
        elif audit == "Ghost":
            parts.append(("ghost", ""))
            parts.append((" ✗", "$error"))
        else:
            parts.append((audit.lower(), ""))
            parts.append((" !", "$warning"))
    return Content.assemble(*parts)


def detail(uid: str, known_ids: Optional[set] = None) -> str:
    from nyxuri.deploy import catalog

    bits = [uid]
    ids = known_ids if known_ids is not None else set(catalog.plugin_ids())
    if uid in ids:
        try:
            m = catalog.load_plugin(uid)
        except Exception:
            return uid
        pkgs = (*m.packages_repo, *m.packages_aur, *m.packages_flatpak)
        if m.label and m.label != uid:
            bits.append(m.label)
        if m.requires_root or m.system_paths:
            bits.append(msg("tui_detail_privilege"))
        if pkgs:
            bits.append(msg("tui_detail_packages", ", ".join(pkgs)))
        if m.dependencies:
            bits.append(msg("tui_detail_depends", ", ".join(m.dependencies)))
    return " · ".join(bits)


def build_detail_cache(ids: List[str]) -> Dict[str, str]:
    from nyxuri.deploy import catalog

    known = set(catalog.plugin_ids())
    return {uid: detail(uid, known) for uid in ids}


class WorkshopScreen(Screen):
    """Centered plugin workshop; returns ("on"|"off"|"doctor", uid), None or CANCEL."""

    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
        Binding("escape,q", "back", show=False),
        Binding("j", "cursor('down')", show=False),
        Binding("k", "cursor('up')", show=False),
        Binding("o", "switch('on')", show=False),
        Binding("f", "switch('off')", show=False),
        Binding("u", "switch('use')", show=False),
        Binding("d", "switch('doctor')", show=False),
        Binding("r", "refresh_audit", show=False),
    ]

    def __init__(self, focus: Optional[str] = None, cache: Optional[dict] = None):
        super().__init__()
        self.cache = cache if cache is not None else {}
        self.ids, self.recs, _ = snapshot(with_audit=False)
        self.audit: Dict[str, str] = dict(self.cache.get("audit") or {})
        self.details: Dict[str, str] = dict(self.cache.get("details") or {})
        self._has_audit = "audit" in self.cache
        self.start = self.ids.index(focus) if focus in self.ids else 0

    def compose(self) -> ComposeResult:
        rows = [row(u, self.recs.get(u) or {}, self.audit.get(u, "")) for u in self.ids]
        summary = self._summary_text()
        with Vertical(id="column"):
            yield Wordmark()
            yield Static(summary, id="workshop-summary", classes="lead", markup=False)
            with Vertical(id="box"):
                yield PointerList(rows)
            yield Static("", id="detail", classes="detail", markup=False)
            yield Static(msg("tui_workshop_hint"), classes="hint", markup=False)

    def _summary_text(self) -> str:
        if not self._has_audit:
            return msg("tui_workshop_auditing", len(self.ids))
        drifted = sum(1 for u in self.ids if self.audit.get(u) not in (None, "", "Synced"))
        return msg("tui_workshop_summary", len(self.ids), drifted)

    def on_mount(self) -> None:
        options = self.query_one(PointerList)
        options.highlighted = self.start
        if self.start <= 2:
            options.scroll_home(animate=False)
        options.focus()
        if self.ids:
            uid = self.ids[self.start]
            self.query_one("#detail", Static).update(self._get_detail(uid))
        if not self._has_audit or not self.details:
            self.run_worker(self._load_async, thread=True, exit_on_error=False)

    def _get_detail(self, uid: str) -> str:
        cached = self.details.get(uid)
        if cached is None:
            cached = detail(uid)
            self.details[uid] = cached
        return cached

    def _load_async(self) -> None:
        from nyxuri.deploy import engine

        if not self.details:
            details = build_detail_cache(self.ids)
        else:
            details = self.details
        try:
            audit = engine.audit_plugins() if not self._has_audit else self.audit
        except Exception:
            audit = {}
        try:
            self.app.call_from_thread(self._apply_loaded, audit, details)
        except RuntimeError:
            pass

    def _apply_loaded(self, audit: Dict[str, str], details: Dict[str, str]) -> None:
        if not self.is_attached:
            return
        self.audit = audit
        self.details = details
        self._has_audit = True
        self.cache["audit"] = dict(audit)
        self.cache["details"] = dict(details)
        options = self.query_one(PointerList)
        for i, uid in enumerate(self.ids):
            options.set_row(i, row(uid, self.recs.get(uid) or {}, self.audit.get(uid, "")))
        self.query_one("#workshop-summary", Static).update(self._summary_text())
        idx = options.highlighted
        if idx is not None and idx < len(self.ids):
            self.query_one("#detail", Static).update(self._get_detail(self.ids[idx]))

    def action_refresh_audit(self) -> None:
        self._has_audit = False
        self.cache.pop("audit", None)
        self.query_one("#workshop-summary", Static).update(self._summary_text())
        self.run_worker(self._load_async, thread=True, exit_on_error=False)

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if 0 <= event.option_index < len(self.ids):
            self.query_one("#detail", Static).update(self._get_detail(self.ids[event.option_index]))

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        uid = self.ids[event.option_index]
        on = (self.recs.get(uid) or {}).get("state") == "enabled"
        self.dismiss(("off" if on else "on", uid))

    def action_switch(self, verb: str) -> None:
        index = self.query_one(PointerList).highlighted
        if index is not None and self.ids:
            self.dismiss((verb, self.ids[index]))

    def action_cursor(self, direction: str) -> None:
        getattr(self.query_one(PointerList), f"action_cursor_{direction}")()

    def action_back(self) -> None:
        self.dismiss(None)

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)
