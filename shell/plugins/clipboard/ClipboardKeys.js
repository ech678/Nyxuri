.pragma library

function resolveKeyAction(event, keys, state) {
    const ctrl = event.ctrl === true;
    const shift = event.shift === true;
    const alt = event.alt === true;
    const key = event.key;
    const count = Number(state.count || 0);
    const currentIndex = Number(state.currentIndex);

    if (alt && key >= keys.Key_1 && key <= keys.Key_9) {
        const targetIdx = key - keys.Key_1;
        if (targetIdx < count) {
            return {
                action: "activate",
                select: true,
                index: targetIdx,
                keepOpen: shift,
                plainText: false,
                autoPaste: !shift,
                accepted: true
            };
        }
        return {
            action: "",
            accepted: true
        };
    }

    if (key === keys.Menu) {
        if (currentIndex >= 0 && currentIndex < count)
            return {action: "contextMenu", index: currentIndex, accepted: true};
        return {action: "", accepted: true};
    }

    if (key === keys.Escape) {
        if (state.menuOpened)
            return {action: "closeMenu", accepted: true};
        if (state.quickPreviewOpen)
            return {action: "closePreview", accepted: true};
        if (state.showClearConfirm)
            return {action: "cancelClear", accepted: true};
        if (state.searchText !== "")
            return {action: "clearSearch", accepted: true};
        if (state.activeCategory !== "all")
            return {action: "resetCategory", accepted: true};
        return {action: "requestClose", accepted: true};
    }

    if (key === keys.Backtab || (shift && key === keys.Tab)) {
        if (state.notesMode)
            return {action: "", accepted: true};
        return {action: "cycleCategory", delta: -1, accepted: true};
    }

    if (key === keys.Tab) {
        if (state.notesMode)
            return {action: "", accepted: true};
        return {action: "cycleCategory", delta: 1, accepted: true};
    }

    if (key === keys.Down || (ctrl && (key === keys.J || key === keys.N)))
        return {action: "moveVertical", delta: 1, accepted: true};

    if (key === keys.Up || (ctrl && (key === keys.K || key === keys.P))) {
        if (ctrl && key === keys.P)
            return {action: "pinAt", index: currentIndex, accepted: true};
        return {action: "moveVertical", delta: -1, accepted: true};
    }

    if (state.notesMode && (key === keys.Left || key === keys.Right) && (ctrl || alt || state.searchText === ""))
        return {action: "moveHorizontal", delta: key === keys.Right ? 1 : -1, accepted: true};

    if (state.notesMode && key === keys.Space && (ctrl || state.searchText === "")) {
        if (state.selectedEntryId !== "")
            return {action: "toggleQuickPreview", accepted: true};
        return {action: "", accepted: true};
    }

    if (key === keys.Return || key === keys.Enter) {
        return {
            action: "activate",
            select: false,
            index: currentIndex,
            keepOpen: shift,
            plainText: false,
            autoPaste: !shift,
            accepted: true
        };
    }

    if (ctrl && shift && key === keys.V) {
        return {
            action: "activate",
            select: false,
            index: currentIndex,
            keepOpen: false,
            plainText: true,
            autoPaste: true,
            accepted: true
        };
    }

    if (ctrl && shift && key === keys.C) {
        return {
            action: "activate",
            select: false,
            index: currentIndex,
            keepOpen: false,
            plainText: true,
            autoPaste: false,
            accepted: true
        };
    }

    if (ctrl && key === keys.Z)
        return {action: "undoDelete", accepted: true};

    if (ctrl && key === keys.Backslash)
        return {action: "cycleLayout", accepted: true};

    if (key === keys.Delete && shift) {
        if (state.showClearConfirm)
            return {action: "clearAll", accepted: true};
        if (count > 0)
            return {action: "askClear", accepted: true};
        return {action: "", accepted: true};
    }

    if (key === keys.Delete || (ctrl && key === keys.D))
        return {action: "deleteAt", index: currentIndex, accepted: true};

    return {action: "", accepted: false};
}
