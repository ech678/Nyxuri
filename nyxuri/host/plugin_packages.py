from typing import List, Optional

from nyxuri.deploy import catalog
from nyxuri.system.pkg import plugin_package_installer as _install_plugin_packages


def plugin_package_installer(
    plugin_id: str,
    missing: List[str],
    *,
    auto_aur: Optional[bool] = None,
) -> bool:
    return _install_plugin_packages(
        plugin_id,
        missing,
        auto_aur=auto_aur,
        manifest_loader=catalog.load_plugin,
    )
