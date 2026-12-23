.pragma library

function clamp(value, minValue, maxValue) {
    return Math.max(minValue, Math.min(maxValue, value));
}

function defaultCurve() {
    return [0.43, 1.19, 1.0, 0.4, 1, 1];
}

function normalizeCurve(source) {
    const defaults = defaultCurve();
    const next = [];
    for (let i = 0; i < 6; i += 1) {
        const value = source && source.length > i ? Number(source[i]) : defaults[i];
        next.push(isFinite(value) ? value : defaults[i]);
    }
    next[4] = 1;
    next[5] = 1;
    return next;
}

function dimensionValue(t, p1, p2) {
    const u = 1 - t;
    return 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t;
}

function dimensionWithinUnit(p1, p2) {
    if (!isFinite(p1) || !isFinite(p2))
        return false;

    const epsilon = 0.0001;
    const values = [0, 1];
    const a = 3 * p1 - 3 * p2 + 1;
    const b = -4 * p1 + 2 * p2;
    const c = p1;

    function addRoot(t) {
        if (isFinite(t) && t > epsilon && t < 1 - epsilon)
            values.push(dimensionValue(t, p1, p2));
    }

    if (Math.abs(a) < 0.000001) {
        if (Math.abs(b) >= 0.000001)
            addRoot(-c / b);
    } else {
        const discriminant = b * b - 4 * a * c;
        if (discriminant >= -epsilon) {
            const root = Math.sqrt(Math.max(0, discriminant));
            addRoot((-b + root) / (2 * a));
            addRoot((-b - root) / (2 * a));
        }
    }

    for (let i = 0; i < values.length; i += 1) {
        if (values[i] < -epsilon || values[i] > 1 + epsilon)
            return false;
    }
    return true;
}

function dimensionMonotonicIncreasing(p1, p2) {
    if (!isFinite(p1) || !isFinite(p2))
        return false;

    const epsilon = 0.0001;
    const a = 3 * p1 - 3 * p2 + 1;
    const b = -4 * p1 + 2 * p2;
    const c = p1;
    const values = [c, a + b + c];

    if (Math.abs(a) >= 0.000001) {
        const t = -b / (2 * a);
        if (t > epsilon && t < 1 - epsilon)
            values.push(a * t * t + b * t + c);
    }

    for (let i = 0; i < values.length; i += 1) {
        if (values[i] < -epsilon)
            return false;
    }
    return true;
}

function dimensionAllowed(p1, p2, requireFunction) {
    return dimensionWithinUnit(p1, p2) && (!requireFunction || dimensionMonotonicIncreasing(p1, p2));
}

function curveWithinUnit(curve) {
    const next = normalizeCurve(curve);
    return dimensionAllowed(next[0], next[2], true) && dimensionAllowed(next[1], next[3], false);
}

function constrainedDimension(current, target, fixed, movingFirst, requireFunction) {
    if (!isFinite(target))
        return current;

    function isValid(value) {
        return movingFirst ? dimensionAllowed(value, fixed, requireFunction) : dimensionAllowed(fixed, value, requireFunction);
    }

    if (isValid(target))
        return target;

    if (!isValid(current))
        return current;

    let valid = current;
    let invalid = target;
    for (let i = 0; i < 24; i += 1) {
        const middle = (valid + invalid) / 2;
        if (isValid(middle))
            valid = middle;
        else
            invalid = middle;
    }
    return valid;
}

function constrainControlPoint(curve, index, x, y) {
    const next = normalizeCurve(curve);
    if (index === 0) {
        next[0] = constrainedDimension(next[0], x, next[2], true, true);
        next[1] = constrainedDimension(next[1], y, next[3], true, false);
    } else {
        next[2] = constrainedDimension(next[2], x, next[0], false, true);
        next[3] = constrainedDimension(next[3], y, next[1], false, false);
    }
    return next;
}

function safeCurve(source) {
    const next = normalizeCurve(source);
    return curveWithinUnit(next) ? next : defaultCurve();
}

function formatNumber(value) {
    const rounded = Math.round(value * 1000) / 1000;
    return rounded.toFixed(3).replace(/\.?0+$/, "");
}

function curveText(curve, workingCurve) {
    const c = normalizeCurve(curve || workingCurve);
    return formatNumber(c[0]) + ", " + formatNumber(c[1]) + ", " + formatNumber(c[2]) + ", " + formatNumber(c[3]);
}

function parseCurveText(text) {
    const parts = String(text || "").trim().split(",");
    if (parts.length !== 4)
        return null;

    const next = [];
    for (let i = 0; i < 4; i += 1) {
        const value = Number(parts[i].trim());
        if (!isFinite(value))
            return null;
        next.push(value);
    }
    const curve = [next[0], next[1], next[2], next[3], 1, 1];
    return curveWithinUnit(curve) ? curve : null;
}

function cubicCoord(t, a, b) {
    const u = 1 - t;
    return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t;
}

function pointForCurve(t, first, second) {
    return [cubicCoord(t, first[0], second[0]), cubicCoord(t, first[1], second[1])];
}
