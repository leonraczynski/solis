import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes

Panel {
    id: page
    objectName: "settingsPage"
    required property var backend

    onVisibleChanged: if (visible) backend.refreshAutostart()

    component LanguageFlag: Item {
        id: flag
        required property string code
        implicitWidth: 21
        implicitHeight: 14
        Accessible.ignored: true

        Rectangle {
            anchors.fill: parent
            color: flag.code === "pl" ? "#ffffff" : "#163567"
        }
        Rectangle {
            visible: flag.code === "pl"
            anchors.bottom: parent.bottom
            width: parent.width
            height: parent.height / 2
            color: "#dc143c"
        }
        Shape {
            visible: flag.code === "en"
            width: 30
            height: 20
            scale: flag.width / width
            transformOrigin: Item.TopLeft
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: "#ffffff"
                strokeWidth: -1
                PathSvg { path: "M0 0H3L30 18V20H27L0 2Z M30 0H27L0 18V20H3L30 2Z M0 7H12V0H18V7H30V13H18V20H12V13H0Z" }
            }
            ShapePath {
                fillColor: "#cf142b"
                strokeWidth: -1
                PathSvg { path: "M0 0L11 7H9L0 1Z M30 0L19 7H21L30 1Z M0 20L11 13H9L0 19Z M30 20L19 13H21L30 19Z M0 8.6H13.6V0H16.4V8.6H30V11.4H16.4V20H13.6V11.4H0Z" }
            }
        }
    }

    ColumnLayout {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 22
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            ColumnLayout {
                spacing: 4

                Label {
                    id: autostartLabel
                    text: qsTranslate("Solis", "Uruchamiaj z systemem Windows")
                    color: Theme.text
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Label {
                    visible: !page.backend.autostartAvailable
                    text: qsTranslate("Solis", "Opcja dostępna po instalacji Solis.")
                    color: Theme.muted
                }
            }

            Item { Layout.fillWidth: true }

            Switch {
                id: autostart
                objectName: "autostartSwitch"
                Accessible.name: autostartLabel.text
                padding: 0
                enabled: page.backend.autostartAvailable && !page.backend.stopping
                checked: page.backend.autostartEnabled
                onToggled: page.backend.setAutostart(checked)
                opacity: enabled ? 1 : 0.5
                HoverHandler { enabled: autostart.enabled; cursorShape: Qt.PointingHandCursor }

                indicator: Rectangle {
                    implicitWidth: 50
                    implicitHeight: 28
                    x: autostart.width - width
                    y: (autostart.height - height) / 2
                    radius: height / 2
                    color: autostart.checked ? Theme.primary : autostart.hovered ? Theme.glassHover : Theme.glassRaised
                    border.width: autostart.visualFocus ? 1 : 0
                    border.color: Theme.text

                    Rectangle {
                        width: 20
                        height: width
                        radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        x: autostart.checked ? parent.width - width - 4 : 4
                        color: autostart.checked ? Theme.primaryText : Theme.muted
                        Behavior on x { NumberAnimation { duration: 120 } }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            Label {
                id: languageLabel
                Layout.fillWidth: true
                text: qsTranslate("Solis", "Język aplikacji")
                color: Theme.text
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }

            ComboBox {
                id: languagePicker
                objectName: "languagePicker"
                Layout.preferredWidth: 168
                implicitHeight: 39
                leftPadding: 13
                rightPadding: 36
                model: [{ name: "Polski", code: "pl" }, { name: "English", code: "en" }]
                textRole: "name"
                valueRole: "code"
                currentIndex: page.backend.language === "pl" ? 0 : 1
                Accessible.name: languageLabel.text
                onActivated: function(index) { page.backend.setLanguage(languagePicker.valueAt(index)); }
                HoverHandler { cursorShape: Qt.PointingHandCursor }

                contentItem: RowLayout {
                    spacing: 9
                    LanguageFlag { code: languagePicker.currentValue || "en" }
                    Label {
                        Layout.fillWidth: true
                        text: languagePicker.displayText
                        color: Theme.text
                    }
                }
                indicator: Icon {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    symbol: "expand_more"
                    ink: Theme.text
                }
                background: Rectangle {
                    radius: height / 2
                    color: languagePicker.hovered ? Theme.glassHover : Theme.raised
                    border.width: languagePicker.visualFocus ? 1 : 0
                    border.color: Theme.text
                }

                delegate: ItemDelegate {
                    id: languageOption
                    required property int index
                    objectName: "languageOption" + index
                    width: languagePicker.width - 8
                    implicitHeight: 34
                    highlighted: languagePicker.highlightedIndex === index
                    leftPadding: 10
                    Accessible.name: languagePicker.textAt(index)
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    contentItem: RowLayout {
                        spacing: 9
                        LanguageFlag { code: languagePicker.valueAt(languageOption.index) }
                        Label {
                            Layout.fillWidth: true
                            text: languagePicker.textAt(languageOption.index)
                            color: Theme.text
                        }
                    }
                    background: Rectangle {
                        radius: height / 2
                        color: languageOption.highlighted ? Theme.glassHover : "transparent"
                    }
                }
                popup: Popup {
                    objectName: "languagePopup"
                    y: languagePicker.height + 4
                    width: languagePicker.width
                    padding: 4
                    implicitHeight: contentItem.implicitHeight + 2 * padding
                    contentItem: ListView {
                        implicitHeight: contentHeight
                        model: languagePicker.delegateModel
                        currentIndex: languagePicker.highlightedIndex
                        interactive: false
                        clip: true
                    }
                    background: Panel { floatingSurface: true; radius: 14 }
                }
            }
        }
    }
}
