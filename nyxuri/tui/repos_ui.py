"""Repository & catalog UI helpers plus the rounded RepoFormScreen modal."""

from __future__ import annotations

from datetime import datetime
from typing import Any, Dict, List, Optional, Tuple

from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import ModalScreen
from textual.widgets import Input, Static

from nyxuri.system.i18n import get_lang, msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.screens import CANCEL, make_hint


def format_timestamp(iso: str) -> str:
    """Format an ISO timestamp as local YYYY-MM-DD HH:MM; fall back to raw."""
    raw = str(iso or "").strip()
    if not raw:
        return ""
    try:
        dt = datetime.fromisoformat(raw.replace("Z", "+00:00"))
        if dt.tzinfo is not None:
            dt = dt.astimezone()
        return dt.strftime("%Y-%m-%d %H:%M")
    except ValueError:
        return raw


def short_commit(sha: str) -> str:
    s = str(sha or "").strip()
    return s[:7] if len(s) > 7 else s


def localized_desc(value: Any) -> str:
    """Resolve a catalog description (str or {zh, en, ...} dict)."""
    if not value:
        return ""
    if isinstance(value, str):
        return value.strip()
    if isinstance(value, dict):
        lang = (get_lang() or "en").lower()
        if lang.startswith("zh") and value.get("zh"):
            return str(value["zh"]).strip()
        if value.get("en"):
            return str(value["en"]).strip()
        for val in value.values():
            if isinstance(val, str) and val.strip():
                return val.strip()
    return ""


def install_key(url: str, subpath: str = "") -> str:
    """Canonical url#subpath key matching Shell PluginManagerService."""
    u = str(url or "").strip().rstrip("/")
    sub = str(subpath or "").strip().strip("/")
    return f"{u}#{sub}" if sub else u


def is_entry_installed(entry: Dict[str, Any], installed_sources: Dict[str, Dict[str, Any]]) -> bool:
    """True when catalog entry matches an installed plugin id or canonical url#subpath."""
    if entry.get("installed"):
        return True
    target_key = install_key(entry.get("url", ""), entry.get("subpath", ""))
    if not target_key:
        return False
    for src in installed_sources.values():
        if install_key(src.get("url", ""), src.get("subpath", "")) == target_key:
            return True
    return False


def format_origin_text(src: Dict[str, Any]) -> str:
    """Compact single-line origin label for a third-party plugin inspector."""
    if not src:
        return ""
    parts: List[str] = []
    if src.get("repo_slug"):
        parts.append(str(src["repo_slug"]))
    elif src.get("local_only"):
        parts.append(msg("tui_repo_local_only"))
    elif src.get("is_git"):
        parts.append("git")
    if src.get("subpath"):
        parts.append(f"#{src['subpath']}")
    commit = short_commit(src.get("commit", ""))
    if commit:
        parts.append(commit)
    if src.get("dirty"):
        parts.append(msg("tui_repo_dirty"))
    return "  ".join(parts)


def load_installed_sources() -> Dict[str, Dict[str, Any]]:
    from nyxuri.deploy import sources

    try:
        return sources.describe_sources()
    except (OSError, ValueError, KeyError, TypeError, RuntimeError):
        return {}


def load_repos_snapshot() -> Tuple[List[Dict[str, Any]], bool]:
    from nyxuri.deploy import repos

    try:
        return repos.list_repos(include_disabled=True), repos.official_repo_available()
    except (OSError, ValueError, KeyError, TypeError, RuntimeError):
        return [], False


def load_browse_snapshot(query: str = "") -> Dict[str, Any]:
    """Strictly offline catalog read — never triggers remote git fetch."""
    from nyxuri.deploy import repos

    try:
        return repos.browse_catalog(refresh=False, include_disabled=False, query=query)
    except (OSError, ValueError, KeyError, TypeError, RuntimeError) as exc:
        return {
            "entries": [],
            "repos": [],
            "errors": [{"slug": "", "error": str(exc)}],
            "official_available": False,
        }


def browse_row_content(
    entry: Dict[str, Any],
    total_w: int,
    *,
    installed: bool = False,
) -> Content:
    """Single-line pure-spine row for the Browse catalog view."""
    compatible = entry.get("compatible", True)
    if not compatible:
        mark = ("!", "$warning")
    elif installed:
        mark = ("◉", "$success")
    else:
        mark = ("◯", "$nyx-dim")

    name = str(entry.get("name") or entry.get("id") or "")
    right_parts: List[Any] = []
    right_w = 0
    if not compatible:
        tag = msg("tui_browse_incompatible")
        right_parts.append((tag, "$warning"))
        right_w = display_width(tag)
    elif entry.get("external"):
        tag = msg("tui_browse_external")
        right_parts.append((tag, "$nyx-dim"))
        right_w = display_width(tag)
    elif entry.get("repo_slug"):
        slug = truncate_display(str(entry["repo_slug"]), 14)
        right_parts.append((slug, "$accent" if entry.get("official") else "$nyx-dim"))
        right_w = display_width(slug)

    if right_parts:
        name_budget = max(8, total_w - 2 - right_w - 2)
        name_str = truncate_display(name, name_budget)
        gap = max(2, total_w - 2 - display_width(name_str) - right_w)
        return Content.assemble(mark, " ", name_str, " " * gap, *right_parts)
    return Content.assemble(mark, " ", truncate_display(name, max(8, total_w - 2)))


def repo_row_content(repo: Dict[str, Any], total_w: int) -> Content:
    """Single-line pure-spine row for the Repositories view."""
    enabled = bool(repo.get("enabled", False))
    mark = ("◉", "$success") if enabled else ("◯", "$nyx-dim")
    slug = str(repo.get("slug") or "")
    label = str(repo.get("name") or slug) if repo.get("official") else slug

    right_parts: List[Any] = []
    right_w = 0
    if repo.get("official"):
        badge = msg("tui_repo_official")
        right_parts.append((badge, "$accent" if enabled else "$nyx-dim"))
        right_w += display_width(badge)
    count = int(repo.get("plugin_count") or 0)
    if count > 0:
        if right_parts:
            right_parts.append("  ")
            right_w += 2
        c_txt = str(count)
        right_parts.append((c_txt, "$nyx-dim"))
        right_w += display_width(c_txt)

    if right_parts:
        name_budget = max(8, total_w - 2 - right_w - 2)
        name_str = truncate_display(label, name_budget)
        gap = max(2, total_w - 2 - display_width(name_str) - right_w)
        return Content.assemble(mark, " ", name_str, " " * gap, *right_parts)
    return Content.assemble(mark, " ", truncate_display(label, max(8, total_w - 2)))


class _ToggleField(Static, can_focus=True):
    """Focusable inline toggle field supporting Space/Enter."""

    def __init__(self, content: Content, on_toggle: Any, **kwargs: Any) -> None:
        super().__init__(content, **kwargs)
        self._on_toggle = on_toggle

    def on_key(self, event: Any) -> None:
        if event.key in ("space", "enter"):
            self._on_toggle()
            event.stop()


class RepoFormScreen(ModalScreen):
    """Single-layer rounded dialog for adding or editing a plugin repository."""

    def __init__(
        self,
        *,
        mode: str = "add",
        repo: Optional[Dict[str, Any]] = None,
    ) -> None:
        super().__init__()
        self.mode = mode
        self.repo = dict(repo or {})
        self._enabled = bool(self.repo.get("enabled", True)) if mode == "add" else bool(self.repo.get("enabled", False))
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape", "back", show=False),
            Binding("ctrl+s", "submit_form", show=False),
        ])

    def _title(self) -> str:
        if self.mode == "edit":
            return msg("tui_edit_repo_title", self.repo.get("slug", ""))
        return msg("tui_add_repo_title")

    def _render_toggle(self) -> Content:
        mark = ("◉", "$success") if self._enabled else ("◯", "$nyx-dim")
        label = msg("tui_ws_act_on" if self._enabled else "tui_ws_act_off")
        return Content.assemble(mark, " ", (label, "$foreground" if self._enabled else "$nyx-dim"))

    def compose(self) -> ComposeResult:
        slug_val = str(self.repo.get("slug") or "")
        url_val = str(self.repo.get("url") or "")
        name_val = str(self.repo.get("name") or "")
        ref_val = str(self.repo.get("ref") or "")
        with Vertical(id="modal-column", classes="is-dialog"):
            box = Vertical(id="box", classes="is-compact")
            box.border_title = self._title()
            with box:
                with Horizontal(classes="repo-field-row"):
                    yield Static(msg("tui_repo_slug"), classes="repo-field-label", markup=False)
                    yield Input(
                        slug_val,
                        placeholder="my-plugins",
                        disabled=self.mode == "edit",
                        compact=True,
                        id="repo-slug",
                    )
                with Horizontal(classes="repo-field-row"):
                    yield Static(msg("tui_repo_url"), classes="repo-field-label", markup=False)
                    yield Input(
                        url_val,
                        placeholder="https://github.com/… or /path",
                        compact=True,
                        id="repo-url",
                    )
                with Horizontal(classes="repo-field-row"):
                    yield Static(msg("tui_repo_name"), classes="repo-field-label", markup=False)
                    yield Input(
                        name_val,
                        placeholder=slug_val or "optional",
                        compact=True,
                        id="repo-name",
                    )
                with Horizontal(classes="repo-field-row"):
                    yield Static(msg("tui_repo_ref"), classes="repo-field-label", markup=False)
                    yield Input(
                        ref_val,
                        placeholder="main",
                        compact=True,
                        id="repo-ref",
                    )
                if self.mode == "add":
                    with Horizontal(classes="repo-toggle-row", id="repo-toggle-row"):
                        yield Static(msg("tui_repo_enabled"), classes="repo-field-label", markup=False)
                        yield _ToggleField(self._render_toggle(), self._flip_enabled, id="repo-enabled-toggle")
                yield Static("", id="repo-form-error", classes="error-line", markup=False)
            hint_key = "tui_repo_edit_hint" if self.mode == "edit" else "tui_repo_form_hint"
            yield make_hint(msg(hint_key))

    def _flip_enabled(self) -> None:
        self._enabled = not self._enabled
        self.query_one("#repo-enabled-toggle", Static).update(self._render_toggle())

    def on_mount(self) -> None:
        target = "#repo-url" if self.mode == "edit" else "#repo-slug"
        self.query_one(target, Input).focus()

    def on_click(self, event: Any) -> None:
        wid = getattr(event.widget, "id", "") or ""
        parent_id = getattr(getattr(event.widget, "parent", None), "id", "") or ""
        if self.mode == "add" and (wid in ("repo-enabled-toggle", "repo-toggle-row") or parent_id == "repo-toggle-row"):
            self._flip_enabled()

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id in ("repo-slug", "repo-url", "repo-name", "repo-ref"):
            self.query_one("#box").remove_class("has-error")

    def on_input_submitted(self, event: Input.Submitted) -> None:
        self.action_submit_form()

    def on_key(self, event: Any) -> None:
        if event.key == "down":
            self.focus_next()
            event.stop()
        elif event.key == "up":
            self.focus_previous()
            event.stop()
        elif event.key == "ctrl+e" and self.mode == "add":
            self._flip_enabled()
            event.stop()

    def _show_error(self, text: str) -> None:
        self.query_one("#repo-form-error", Static).update(text)
        self.query_one("#box").add_class("has-error")

    def action_submit_form(self) -> None:
        from nyxuri.deploy import repos

        slug = self.query_one("#repo-slug", Input).value.strip()
        url = self.query_one("#repo-url", Input).value.strip()
        name = self.query_one("#repo-name", Input).value.strip()
        ref = self.query_one("#repo-ref", Input).value.strip()

        if self.mode == "add" and not repos.is_valid_slug(slug):
            self._show_error(msg("tui_repo_invalid_slug"))
            self.query_one("#repo-slug", Input).focus()
            return
        if not url and slug != repos.OFFICIAL_SLUG:
            self._show_error(msg("tui_repo_url_required"))
            self.query_one("#repo-url", Input).focus()
            return
        self.dismiss({
            "slug": slug,
            "url": url,
            "name": name,
            "ref": ref,
            "enabled": self._enabled,
        })

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)

    def action_back(self) -> None:
        self.dismiss(None)
