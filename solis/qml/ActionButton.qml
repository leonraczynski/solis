import QtQuick
import QtQuick.Controls

IconButton {
    id: control
    property string tone: "secondary"
    property string hint: ""
    readonly property bool pill: tone === "glassPill"
    readonly property bool highlightedTone: tone === "primary" || (checked && !pill)
    readonly property color foreground: highlightedTone ? Theme.primaryText : (tone === "danger" ? Theme.danger : Theme.text)

    implicitHeight: 40
    leftPadding: text.length ? 13 : 11
    rightPadding: leftPadding
    topPadding: 7
    bottomPadding: 7
    spacing: 8
    icon.width: 20
    icon.height: 20
    icon.color: foreground
    palette.buttonText: foreground
    palette.brightText: foreground
    font.family: Theme.typeface
    font.pixelSize: 13
    font.weight: Font.DemiBold
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: text || hint
    opacity: enabled ? 1 : 0.5
    HoverHandler { enabled: control.enabled; cursorShape: Qt.PointingHandCursor }

    background: ButtonSurface {
        button: control
        gradient: control.pill ? capsuleGradient : control.highlightedTone ? primaryGradient : null
        color: control.hovered ? "#607e6350" : (control.tone === "ghost" ? "transparent" : "#407e6350")
        border.color: "#fff3df"
        border.width: control.visualFocus ? 2 : 0
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    Gradient {
        id: primaryGradient
        GradientStop { position: 0; color: control.hovered ? "#ee8549" : "#e57a42" }
        GradientStop { position: 0.27; color: control.hovered ? "#c54f23" : "#c14c20" }
        GradientStop { position: 0.78; color: control.hovered ? Theme.primaryHover : "#b94a20" }
        GradientStop { position: 1; color: control.hovered ? "#d05c2e" : "#c95528" }
    }

    Gradient {
        id: capsuleGradient
        GradientStop { position: 0; color: control.checked ? "#80bf9b7c" : control.hovered ? "#60ab8b73" : "#3aab8b73" }
        GradientStop { position: 1; color: control.checked ? "#6a5d4334" : "#343a2a22" }
    }

    ToolTip.visible: hint.length > 0 && hovered
    ToolTip.text: hint
    ToolTip.delay: 450
}
