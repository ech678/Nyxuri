"""Bilingual i18n Engine: message lookup and text switching."""

import os
import tomllib
from pathlib import Path
from typing import Any, Dict

from nyxuri.system.constants import CLI_CMD, Colors, PROJECT_NAME, STORAGE_NAME


def _locale_source() -> str:
    return (
        os.environ.get("NYXURI_LANG")
        or os.environ.get("LC_ALL")
        or os.environ.get("LC_MESSAGES")
        or os.environ.get("LANG", "")
    )


def _lang_from_locale(source: str) -> str:
    return "zh" if "zh" in source.lower() else "en"


from dataclasses import dataclass, field


@dataclass
class _I18nState:
    locale_source: str = field(default_factory=_locale_source)
    current_lang: str = ""
    msg_cache: Dict[str, str] = field(default_factory=dict)

    def __post_init__(self) -> None:
        self.current_lang = _lang_from_locale(self.locale_source)


_STATE = _I18nState()


def get_lang() -> str:
    """Get currently selected language mode ('zh' or 'en')."""
    return _STATE.current_lang


def set_lang(lang: str) -> None:
    """Set language mode ('zh' or 'en')."""
    _STATE.current_lang = "zh" if lang.startswith("zh") else "en"
    _STATE.msg_cache.clear()


def reset_language() -> None:
    _STATE.locale_source = _locale_source()
    _STATE.current_lang = _lang_from_locale(_STATE.locale_source)
    _STATE.msg_cache.clear()


def text(zh: str, en: str) -> str:
    """Pick a one-off bilingual string by active language."""
    return zh if get_lang() == "zh" else en


def _load_translations() -> Dict[str, Dict[str, str]]:
    trans_file = Path(__file__).resolve().parent.parent / "translations.toml"
    with trans_file.open("rb") as source:
        translations = tomllib.load(source)
    constants = {
        "PROJECT_NAME": PROJECT_NAME,
        "CLI_CMD": CLI_CMD,
        "STORAGE_NAME": STORAGE_NAME,
    }
    constants.update({
        f"Colors.{name}": value
        for name, value in vars(Colors).items()
        if name.isupper() and isinstance(value, str)
    })
    for entry in translations.values():
        for lang, template in entry.items():
            for name, value in constants.items():
                template = template.replace("{" + name + "}", value)
            entry[lang] = template
    return translations


TRANSLATIONS = _load_translations()


def msg(key: str, *args: Any) -> str:
    if not args:
        cached = _STATE.msg_cache.get(key)
        if cached is not None:
            return cached
    lang = get_lang()
    entry = TRANSLATIONS.get(key)
    if not entry:
        result = key if not args else f"{key} ({', '.join(str(a) for a in args)})"
        if not args:
            _STATE.msg_cache[key] = result
        return result
    template = entry.get(lang) or entry.get("en") or key
    if args:
        try:
            return template.format(*args)
        except (IndexError, KeyError, ValueError, TypeError):
            return template
    _STATE.msg_cache[key] = template
    return template
