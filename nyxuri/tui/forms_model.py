"""Form Studio discovery, caching, and right-pane row builders."""

from typing import Any, Dict, List, Optional, Set, Tuple

from textual.content import Content

from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display

def _discover_form_apps() -> List[str]:
    from nyxuri.deploy import catalog
    from nyxuri.deploy.deploy import discover_config_items
    from nyxuri.deploy.forms import _is_deployable_app

    def _form_capable(uid: str) -> bool:
        try:
            m = catalog.load_plugin(uid)
            return not m.target and not m.merge and not m.is_runtime and not m.is_hook_only
        except (OSError, ValueError, KeyError, TypeError):
            return True

    official = [uid for uid in discover_config_items() if _form_capable(uid)]
    seen = set(official)
    extra = [
        uid for uid in catalog.plugin_ids()
        if uid not in seen and _is_deployable_app(uid) and _form_capable(uid)
    ]
    return official + sorted(extra)


def _active_forms_map() -> Dict[str, str]:
    from nyxuri.state import store

    out: Dict[str, str] = {}
    for uid, rec in store.all_plugins().items():
        form = rec.get("form")
        if isinstance(form, str) and form:
            out[uid] = form
    return out


class FormsCacheMixin:
    """Caching and row-building mixin for FormsPane."""

    def _get_forms(self, app: str) -> List[Tuple[str, str, bool]]:
        if app not in self._forms_cache:
            from nyxuri.deploy.forms import collect_forms

            try:
                self._forms_cache[app] = collect_forms(app)
            except (OSError, ValueError, KeyError, TypeError):
                self._forms_cache[app] = [("default", "official", True)]
        return self._forms_cache[app]

    def _get_slots(self, app: str) -> dict:
        if app not in self._slots_cache:
            from nyxuri.deploy.forms import list_slots

            try:
                self._slots_cache[app] = list_slots(app)
            except (OSError, ValueError, KeyError, TypeError):
                self._slots_cache[app] = {}
        return self._slots_cache[app]

    def _get_active_slot(self, app: str, slot: str, info: dict) -> str:
        key = (app, slot)
        if key not in self._slot_active_cache:
            from nyxuri.deploy.forms import get_active_slot

            try:
                self._slot_active_cache[key] = get_active_slot(app, slot)
            except (OSError, ValueError, KeyError, TypeError):
                self._slot_active_cache[key] = info.get("default", "default")
        return self._slot_active_cache[key]

    def _get_form_info(self, app: str, name: str) -> Any:
        key = (app, name)
        if key not in self._meta_cache:
            from nyxuri.deploy.forms import get_form_info

            try:
                self._meta_cache[key] = get_form_info(app, name)
            except (OSError, ValueError, KeyError, TypeError):
                self._meta_cache[key] = None
        return self._meta_cache[key]

    def _build_right(self, app: Optional[str]) -> Tuple[List[Content], List[int], List[int]]:
        self._right_entries = []
        self._right_headers = []
        self._right_spacers = []
        if not app:
            return [], [], []

        total_w = self._right_content_width()
        forms_list = self._get_forms(app)
        slots = self._get_slots(app)
        rows: List[Content] = []

        self._right_headers.append(len(rows))
        self._right_entries.append({"kind": "header"})
        rows.append(Content.styled(msg("tui_forms_forms_label"), "$nyx-dim"))

        for name, source, is_active in forms_list:
            self._right_entries.append({
                "kind": "form",
                "app": app,
                "name": name,
                "source": source,
                "active": is_active,
            })
            mark = ("◉ ", "$success") if is_active else ("◯ ", "$nyx-dim")
            if source == "user":
                tag = msg("preset_src_user")
                tag_w = display_width(tag)
                name_str = truncate_display(name, max(8, total_w - 2 - tag_w - 2))
                gap = max(2, total_w - 2 - display_width(name_str) - tag_w)
                rows.append(Content.assemble(mark, name_str, " " * gap, (tag, "$accent")))
            else:
                name_str = truncate_display(name, max(8, total_w - 2))
                rows.append(Content.assemble(mark, name_str))

        if slots:
            self._right_spacers.append(len(rows))
            self._right_entries.append({"kind": "spacer"})
            rows.append(Content(""))
            self._right_headers.append(len(rows))
            self._right_entries.append({"kind": "header"})
            rows.append(Content.styled(msg("tui_forms_slots_label"), "$nyx-dim"))
            for slot_name, info in slots.items():
                curr = self._get_active_slot(app, slot_name, info)
                expanded = (app, slot_name) in self._expanded_slots
                self._right_entries.append({
                    "kind": "slot",
                    "app": app,
                    "slot": slot_name,
                    "info": info,
                    "active": curr,
                })
                arrow = ("▾ ", "$accent") if expanded else ("▸ ", "$nyx-dim")
                val_txt = truncate_display(curr, max(6, total_w - 14))
                val_w = display_width(val_txt)
                slot_str = truncate_display(slot_name, max(8, total_w - 2 - val_w - 2))
                gap = max(2, total_w - 2 - display_width(slot_str) - val_w)
                val_style = "$nyx-dim" if expanded else "$accent"
                rows.append(Content.assemble(arrow, slot_str, " " * gap, (val_txt, val_style)))
                if expanded:
                    for var in info.get("variants", []):
                        is_var_active = var == curr
                        self._right_entries.append({
                            "kind": "variant",
                            "app": app,
                            "slot": slot_name,
                            "name": var,
                            "info": info,
                            "active": is_var_active,
                        })
                        vmark = ("  ◉ ", "$success") if is_var_active else ("  ◯ ", "$nyx-dim")
                        rows.append(Content.assemble(vmark, truncate_display(var, max(8, total_w - 4))))
        elif len(forms_list) == 1:
            self._right_spacers.append(len(rows))
            self._right_entries.append({"kind": "spacer"})
            rows.append(Content(""))
            self._right_headers.append(len(rows))
            self._right_entries.append({"kind": "note"})
            rows.append(Content.styled(msg("tui_forms_only_default"), "$nyx-dim"))
        return rows, self._right_headers, self._right_spacers
