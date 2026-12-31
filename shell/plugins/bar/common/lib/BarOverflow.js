.pragma library

// D4c SegmentRoles runs (fusion corners): participation comes from the
// live groups of the ACTIVE branch (material vs plain — the inactive
// branch's loaders are off and would report hasContent forever). A
// hidden widget (Media with no track) re-shapes its neighbours' roles
// instead of stranding the "last" radius on an invisible group; a
// not-yet-loaded group counts as participating so the bar does not
// flicker while loaders instantiate. spacer/separator break the run
// (SegmentRoles.breaksRun).
function segmentRoles(entries, repeater, SegmentRoles) {
    const participating = [];
    for (let i = 0; i < entries.length; i += 1) {
        const item = repeater && repeater.count === entries.length ? repeater.itemAt(i) : null;
        participating.push(item === null ? true : item.hasContent);
    }
    return SegmentRoles.resolve(entries, participating);
}

function hiddenIds(left, middle, right) {
    const ids = [];
    const collect = groups => {
        for (let i = 0; i < groups.length; i += 1)
            ids.push(groups[i].widgetName);
    };
    collect(left);
    collect(middle);
    collect(right);
    return ids;
}

function measure(entries, repeater, zone, root, BarLayoutEngine, OverflowLayout) {
    return BarLayoutEngine.overflowMeasure(entries, repeater, zone, root, OverflowLayout);
}

function solve(plan, context, previous, OverflowLayout) {
    return OverflowLayout.resolve(plan, {
        length: context.length,
        start: context.margin,
        end: context.margin,
        spacing: context.spacing,
        triggerSize: context.triggerSize,
        positions: context.positions,
        restoreMargin: 4
    }, previous);
}

// Assign only on real membership changes: a fresh array identity on
// every resolve would fire the hosts' onOverflowGroupsChanged and close
// an open popup whenever any widget resizes (clock text, media title).
function sameGroups(a, b) {
    if (!Array.isArray(a) || a.length !== (b ? b.length : -1))
        return false;
    for (let i = 0; i < a.length; i += 1) {
        if (a[i] !== b[i])
            return false;
    }
    return true;
}

function apply(entries, repeater, hidden, sizes) {
    const hiddenGroups = [];
    const assignments = [];
    for (let i = 0; i < entries.length; i += 1) {
        const isHidden = hidden.indexOf(i) !== -1;
        const group = repeater && repeater.count === entries.length ? repeater.itemAt(i) : null;
        if (!group)
            continue;
        assignments.push({
            group: group,
            hidden: isHidden,
            // Flexible allotment (resolver shrink phase): inflexible widgets
            // ignore it; sizes[i] is the lane consumption, the widget takes
            // it minus the capsule padding.
            allotment: sizes && sizes[i] !== undefined ? sizes[i] - group.padding * 2 : -1
        });
        if (isHidden && group.overflowWidget)
            hiddenGroups.push(group);
    }
    return {
        hiddenGroups: hiddenGroups,
        assignments: assignments
    };
}

function fitSpan(start, middle, end, vertical, margin, spacing, maxSpan) {
    const startSize = vertical ? start.height : start.width;
    const midSize = vertical ? middle.height : middle.width;
    const endSize = vertical ? end.height : end.width;
    const gapCount = (start.hasContent && middle.hasContent ? 1 : 0) + (end.hasContent && middle.hasContent ? 1 : 0) + (start.hasContent && end.hasContent && !middle.hasContent ? 1 : 0);
    const raw = startSize + midSize + endSize + margin * 2 + gapCount * Math.max(4, spacing);
    return Math.min(maxSpan, Math.max(midSize + margin * 2, raw));
}
