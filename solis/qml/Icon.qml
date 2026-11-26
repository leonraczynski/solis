import QtQuick
import QtQuick.Shapes
import QtQuick.Window
import "PixelGrid.js" as PixelGrid
import "MaterialIcons.js" as MaterialIcons

Item {
    id: icon
    required property string symbol
    property color ink: Theme.muted
    property int size: 18
    implicitWidth: size
    implicitHeight: size
    Accessible.ignored: true
    readonly property real ratio: Screen.devicePixelRatio || 1
    readonly property point origin: PixelGrid.sceneOrigin(icon)

    Shape {
        width: 24
        height: 24
        scale: Math.min(icon.width, icon.height) / width
        transformOrigin: Item.TopLeft
        x: PixelGrid.align((icon.width - width * scale) / 2, icon.origin.x, icon.ratio)
        y: PixelGrid.align((icon.height - height * scale) / 2, icon.origin.y, icon.ratio)
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillRule: ShapePath.WindingFill
            fillColor: icon.ink
            strokeWidth: -1
            PathSvg { path: MaterialIcons.paths[icon.symbol] || "" }
        }
    }
}
