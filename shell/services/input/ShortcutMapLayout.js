.pragma library

const DEFAULTS = {
    minColumnWidth: 420,
    columnSpacing: 40,
    entryHeight: 48,
    entrySpacing: 10,
    headerHeight: 56,
    sectionGap: 36,
    bottomReserve: 20,
    panelHorizontalPadding: 32,
    keyBudgetRatio: 0.58,
    keySpacing: 16
};

function resolveOptions(options) {
    return Object.assign({}, DEFAULTS, options || {});
}

function panelWidth(screenWidth) {
    const screen = Math.max(0, Number(screenWidth) || 0);
    return Math.max(0, Math.min(1600, screen * 0.94, screen - 32));
}

function listViewportWidth(screenWidth, options) {
    const opts = resolveOptions(options);
    return Math.max(0, panelWidth(screenWidth) - opts.panelHorizontalPadding * 2);
}

function layoutForViewportWidth(viewportWidth, options) {
    const opts = resolveOptions(options);
    const width = Math.max(0, Number(viewportWidth) || 0);
    const spacing = opts.columnSpacing;
    let columns = Math.floor((width + spacing) / (opts.minColumnWidth + spacing));
    columns = Math.max(1, columns);
    let columnWidth = columns > 1 ? Math.floor((width - spacing * (columns - 1)) / columns) : Math.floor(width);
    if (columnWidth < 1) {
        columns = 1;
        columnWidth = Math.max(1, Math.floor(width));
    }
    const pageStep = columns * (columnWidth + spacing);
    return {
        columnsPerPage: columns,
        columnWidth: columnWidth,
        columnSpacing: spacing,
        pageStep: pageStep,
        usedWidth: columns * columnWidth + (columns - 1) * spacing
    };
}

function packColumns(sections, availableHeight, options) {
    const opts = resolveOptions(options);
    const stride = opts.entryHeight + opts.entrySpacing;
    const available = Math.max(120, Number(availableHeight) || 0);
    const columns = [];
    let blocks = [];
    let used = 0;
    for (const section of sections || []) {
        let offset = 0;
        while (offset < section.entries.length) {
            const gap = blocks.length ? opts.sectionGap : 0;
            const headerHeight = offset === 0 ? opts.headerHeight : 0;
            const count = Math.floor((available - used - gap - headerHeight) / stride);
            if (count < 1) {
                columns.push(blocks);
                blocks = [];
                used = 0;
                continue;
            }
            const entries = section.entries.slice(offset, offset + count);
            const blockHeight = headerHeight + entries.length * stride;
            blocks.push({
                title: section.title,
                headerHeight: headerHeight,
                entries: entries,
                y: used + gap,
                height: blockHeight
            });
            used += gap + blockHeight;
            offset += entries.length;
        }
    }
    if (blocks.length)
        columns.push(blocks);
    return columns;
}

function keyColumnPlan(columnWidth, keyRowWidth, options) {
    const opts = resolveOptions(options);
    const width = Math.max(0, Number(columnWidth) || 0);
    const natural = Math.max(0, Number(keyRowWidth) || 0);
    const budget = Math.max(0, Math.floor(width * opts.keyBudgetRatio));
    const keyWidth = Math.min(natural, budget);
    const scale = natural > 0 && keyWidth < natural ? keyWidth / natural : 1;
    const nameWidth = Math.max(0, width - keyWidth - opts.keySpacing);
    return {
        keyWidth: keyWidth,
        keyBudget: budget,
        nameWidth: nameWidth,
        scale: scale
    };
}

function pageContentX(currentX, direction, contentWidth, viewportWidth, pageStep) {
    const maxX = Math.max(0, (Number(contentWidth) || 0) - (Number(viewportWidth) || 0));
    const step = (Number(direction) || 0) >= 0 ? pageStep : -pageStep;
    return Math.max(0, Math.min(maxX, (Number(currentX) || 0) + step));
}
