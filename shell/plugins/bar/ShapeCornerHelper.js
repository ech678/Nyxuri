.pragma library

// Fork & Trim: noctalia-legacy-v4 Modules/MainScreen/Backgrounds/ShapeCornerHelper.qml
// SPDX-License-Identifier: MIT
//
// Pure 4-state corner math used by BarFrameOverlay to draw screen frames and
// inner/outer corner arcs without instantiating a singleton QML object.

function getMultX(cornerState) {
    return cornerState === 1 ? -1 : 1;
}

function getMultY(cornerState) {
    return cornerState === 2 ? -1 : 1;
}

function isCounterClockwise(multX, multY) {
    return (multX < 0) !== (multY < 0);
}

function getFlattenedRadius(dimension, requestedRadius) {
    if (dimension < requestedRadius * 2)
        return dimension / 2;
    return requestedRadius;
}

function shouldFlatten(width, height, radius) {
    return width < radius * 2 || height < radius * 2;
}
