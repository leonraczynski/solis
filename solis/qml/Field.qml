import QtQuick
import QtQuick.Controls

TextField {
    id: control
    implicitHeight: 40
    padding: 10
    leftPadding: 15
    rightPadding: 15
    color: Theme.text
    placeholderTextColor: Theme.faint
    selectionColor: Theme.primary
    selectedTextColor: Theme.primaryText
    font.family: Theme.typeface
    font.pixelSize: 14
    selectByMouse: true
    background: Rectangle {
        radius: height / 2
        color: control.activeFocus ? Theme.glassHover : "#a319120f"
    }
}
