// Shared pure geometry for the bar window (Noctalia v5 orthogonal model).
//
// Bar.qml, ScreenBarLayout.qml and the runtime probe share these functions so
// margins and exclusive-zone reservations cannot drift.

function margins(edge, vertical, marginEdge, marginEndsPx, flareStart, flareEnd) {
    const normal = Math.max(0, Number(marginEdge) || 0);
    const ends = Math.max(0, Number(marginEndsPx) || 0);
    const fs = Math.max(0, Number(flareStart) || 0);
    const fe = Math.max(0, Number(flareEnd) || 0);
    const startMargin = Math.max(0, ends - fs);
    const endMargin = Math.max(0, ends - fe);
    return {
        "top": edge === "top" ? normal : (vertical ? startMargin : 0),
        "bottom": edge === "bottom" ? normal : (vertical ? endMargin : 0),
        "left": edge === "left" ? normal : (vertical ? 0 : startMargin),
        "right": edge === "right" ? normal : (vertical ? 0 : endMargin)
    };
}

// PanelWindow.exclusiveZone is additive to margins[edge] in wlr-layer-shell (Niri),
// so only thickness + marginOppositeEdge belongs here (never marginEdge, which is
// already in margins[edge] and would otherwise be counted twice).
function exclusiveZone(thickness, marginOppositeEdge) {
    return Math.max(0, (Number(thickness) || 0) + (Number(marginOppositeEdge) || 0));
}

// Total band distance from the screen edge (for ScreenBarLayout avoidance & corner tuck).
function screenReservation(thickness, marginEdge, marginOppositeEdge) {
    return exclusiveZone(thickness, marginOppositeEdge) + Math.max(0, Number(marginEdge) || 0);
}
