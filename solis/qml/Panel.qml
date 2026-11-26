import QtQuick

Rectangle {
    id: surface
    property bool floatingSurface: false
    property color glassTop: floatingSurface ? "#f64b3528" : "#327c5036"
    property color glassMiddle: floatingSurface ? "#fa2d2019" : "#571c1512"
    property color glassBottom: floatingSurface ? "#fb261b16" : "#87312a24"
    radius: 19
    gradient: Gradient {
        GradientStop { position: 0; color: surface.glassTop }
        GradientStop { position: 0.58; color: surface.glassMiddle }
        GradientStop { position: 1; color: surface.glassBottom }
    }
}
