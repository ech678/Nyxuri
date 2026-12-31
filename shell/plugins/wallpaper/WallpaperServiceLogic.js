.pragma library

function shaderFillMode(modeName) {
    switch (modeName) {
    case "Stretch":
        return 0;
    case "Fit":
    case "PreserveAspectFit":
        return 1;
    case "Fill":
    case "PreserveAspectCrop":
    case "panorama":
        return 2;
    case "Tile":
        return 3;
    case "TileVertically":
        return 4;
    case "TileHorizontally":
        return 5;
    case "Pad":
        return 6;
    default:
        return 2;
    }
}

function parentFolder(path) {
    if (!path || path.indexOf("/") === -1)
        return "";
    return path.substring(0, path.lastIndexOf("/"));
}

function qtFillMode(modeName, imageEnum) {
    switch (modeName) {
    case "Stretch":
        return imageEnum.Stretch;
    case "Fit":
    case "PreserveAspectFit":
        return imageEnum.PreserveAspectFit;
    case "Fill":
    case "PreserveAspectCrop":
    case "panorama":
        return imageEnum.PreserveAspectCrop;
    case "Tile":
        return imageEnum.Tile;
    case "TileVertically":
        return imageEnum.TileVertically;
    case "TileHorizontally":
        return imageEnum.TileHorizontally;
    case "Pad":
        return imageEnum.Pad;
    default:
        return imageEnum.PreserveAspectCrop;
    }
}
