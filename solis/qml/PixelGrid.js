.pragma library

// Układy przycisków i ikon przesuwają elementy bez zmiany ich skali.
function sceneOrigin(item) {
    let x = 0;
    let y = 0;
    for (let current = item; current; current = current.parent) {
        x += current.x;
        y += current.y;
    }
    return Qt.point(x, y);
}

function align(position, origin, ratio) {
    return Math.round((origin + position) * ratio) / ratio - origin;
}
