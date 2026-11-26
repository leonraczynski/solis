import QtQuick
import QtQuick.Window
import "PixelGrid.js" as PixelGrid

Rectangle {
    id: surface
    required property Item button
    readonly property real ratio: Screen.devicePixelRatio || 1
    readonly property point origin: PixelGrid.sceneOrigin(button)

    x: PixelGrid.align(0, origin.x, ratio)
    y: PixelGrid.align(0, origin.y, ratio)
    width: PixelGrid.align(button.width, origin.x, ratio) - x
    height: PixelGrid.align(button.height, origin.y, ratio) - y
    radius: height / 2
}
