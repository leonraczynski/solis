import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

RowLayout {
    id: page
    required property var backend
    required property string requestedRunId
    property string selectedId: ""
    property bool onlyErrors: false
    readonly property var runs: onlyErrors ? backend.history.filter(run => run.status === "failed" || run.status === "warning") : backend.history
    readonly property var selected: runs.find(run => run.id === selectedId) || (runs.length ? runs[0] : null)
    spacing: 15

    onRequestedRunIdChanged: {
        if (requestedRunId) {
            onlyErrors = false;
            selectedId = requestedRunId;
            const index = runs.findIndex(run => run.id === selectedId);
            if (index >= 0)
                entries.positionViewAtIndex(index, ListView.Contain);
        }
    }

    Panel {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumWidth: 325
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Label {
                    Layout.fillWidth: true
                    text: qsTranslate("Solis", "Ostatnie uruchomienia")
                    color: Theme.text
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }
                ActionButton {
                    text: qsTranslate("Solis", "Wszystkie")
                    implicitHeight: 32
                    tone: "glassPill"
                    checked: !page.onlyErrors
                    onClicked: page.onlyErrors = false
                }
                ActionButton {
                    text: qsTranslate("Solis", "Z problemami")
                    implicitHeight: 32
                    tone: "glassPill"
                    checked: page.onlyErrors
                    onClicked: page.onlyErrors = true
                }
            }
            ListView {
                id: entries
                objectName: "historyList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 7
                model: page.runs
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: AbstractButton {
                    id: runRow
                    required property var modelData
                    readonly property bool selected: page.selected && page.selected.id === modelData.id
                    width: ListView.view.width - (ListView.view.ScrollBar.vertical.visible ? 12 : 0)
                    height: 60
                    hoverEnabled: true
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    focusPolicy: Qt.StrongFocus
                    Accessible.name: modelData.name + " · " + modelData.statusLabel
                    onClicked: page.selectedId = modelData.id
                    background: Rectangle {
                        radius: 11
                        color: runRow.selected ? "#535f3826" : runRow.hovered ? Theme.glassHover : Theme.glassRaised
                        border.width: runRow.visualFocus ? 2 : 0
                        border.color: Theme.accent
                    }
                    contentItem: RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 11
                        Icon {
                            Layout.preferredWidth: 26
                            symbol: runRow.modelData.status === "success" ? "done" : "history"
                            ink: Theme.statusColor(runRow.modelData.status)
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Label {
                                Layout.fillWidth: true
                                text: runRow.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: Theme.text
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                            }
                            Label { text: runRow.modelData.started; color: Theme.muted; font.pixelSize: 11 }
                        }
                        StatusBadge { status: runRow.modelData.status; text: runRow.modelData.statusLabel }
                    }
                }
                Label {
                    anchors.centerIn: parent
                    width: parent.width - 24
                    visible: page.runs.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: page.onlyErrors ? qsTranslate("Solis", "Brak błędów i ostrzeżeń w historii") : qsTranslate("Solis", "Brak zapisanych uruchomień")
                    color: Theme.muted
                    font.pixelSize: 14
                }
            }
        }
    }

    Panel {
        Layout.preferredWidth: page.width >= 1000 ? 376 : 316
        Layout.fillHeight: true
        visible: page.selected !== null

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 10
            Label { text: qsTranslate("Solis", "Szczegóły uruchomienia"); color: Theme.muted; font.pixelSize: 12 }
            Label {
                Layout.fillWidth: true
                text: page.selected ? page.selected.name : ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.text
                font.pixelSize: 22
                font.weight: Font.DemiBold
            }
            StatusBadge {
                status: page.selected ? page.selected.status : "idle"
                text: page.selected ? page.selected.statusLabel : ""
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }
            Repeater {
                model: page.selected ? [
                    {label: qsTranslate("Solis", "Rozpoczęcie"), value: page.selected.started},
                    {label: qsTranslate("Solis", "Zakończenie"), value: page.selected.finished},
                    {label: qsTranslate("Solis", "Skopiowane"), value: page.selected.copied + " · " + page.selected.bytesLabel},
                    {label: qsTranslate("Solis", "Bez zmian"), value: page.selected.unchanged},
                    {label: qsTranslate("Solis", "Pominięte"), value: page.selected.skipped},
                    {label: qsTranslate("Solis", "Błędy"), value: page.selected.errors}
                ] : []
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Label { Layout.fillWidth: true; text: modelData.label; color: Theme.muted; font.pixelSize: 12 }
                    Label { text: modelData.value; color: Theme.text; font.pixelSize: 12 }
                }
            }
            Label {
                visible: !!(page.selected && page.selected.details)
                text: qsTranslate("Solis", "Komunikat")
                color: Theme.muted
                Layout.topMargin: 5
            }
            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !!(page.selected && page.selected.details)
                contentWidth: availableWidth
                clip: true
                TextArea {
                    text: page.selected ? page.selected.details : ""
                    color: Theme.text
                    readOnly: true
                    selectByMouse: true
                    wrapMode: Text.Wrap
                    font.pixelSize: 12
                    padding: 14
                    Accessible.name: qsTranslate("Solis", "Komunikat uruchomienia")
                    background: Rectangle { radius: 20; color: Theme.field }
                }
            }
            Item { Layout.fillHeight: true; visible: !(page.selected && page.selected.details) }
        }
    }
}
