import QtQuick
import QtQuick.Controls

Label {
    id: badge
    property string status: "idle"
    leftPadding: 9
    rightPadding: 9
    topPadding: 4
    bottomPadding: 4
    color: Theme.statusColor(status)
    textFormat: Text.PlainText
    font.family: Theme.typeface
    font.pixelSize: 11
    font.weight: Font.DemiBold
    background: Rectangle {
        radius: height / 2
        color: Qt.rgba(badge.color.r, badge.color.g, badge.color.b, 0.10)
    }
}
