.pragma library

function buildNavModel(routes, activeIndex) {
    const rows = [];
    const list = Array.isArray(routes) ? routes : [];
    let previousGroup = null;
    for (let index = 0; index < list.length; ++index) {
        const route = list[index] || {};
        const groupStart = route.group !== previousGroup;
        rows.push({
            route: route,
            routeIndex: index,
            groupStart: groupStart
        });
        previousGroup = route.group;
    }
    for (let position = 0; position < rows.length; ++position) {
        const previous = rows[position - 1];
        const next = rows[position + 1];
        const activeAbove = previous !== undefined && previous.routeIndex === activeIndex;
        const activeBelow = next !== undefined && next.routeIndex === activeIndex;
        rows[position].first = position === 0 || rows[position].groupStart === true || activeAbove;
        rows[position].last = position === rows.length - 1 || (next !== undefined && next.groupStart === true) || activeBelow;
    }
    return rows;
}
