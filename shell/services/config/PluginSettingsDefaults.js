.pragma library

function deriveDefault(control) {
    if (!control)
        return undefined;
    if (control.type === "switch")
        return false;
    if (control.type === "select")
        return Array.isArray(control.options) && control.options.length ? control.options[0].value : "";
    if (control.type === "slider" || control.type === "spin")
        return typeof control.min === "number" ? control.min : 0;
    if (control.type === "text")
        return "";
    return undefined;
}

function defaultFor(routes, pluginId, key) {
    const list = Array.isArray(routes) ? routes : [];
    for (let i = 0; i < list.length; ++i) {
        const route = list[i];
        if (!route || route.pluginId !== pluginId || !Array.isArray(route.controls))
            continue;
        for (let j = 0; j < route.controls.length; ++j) {
            const control = route.controls[j];
            if (!control || control.key !== key)
                continue;
            if (control.default !== undefined)
                return control.default;
            return deriveDefault(control);
        }
    }
    return undefined;
}
