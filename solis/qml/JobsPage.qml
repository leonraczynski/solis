import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

RowLayout {
    id: page
    required property var backend
    property string query: ""
    property string selectedId: ""
    property int statusFilter: 0
    signal addRequested()
    signal editRequested(var job)
    readonly property var jobs: backend.jobs.filter(job => {
        const text = query.trim().toLocaleLowerCase();
        const matches = !text || (job.name + "\n" + job.source + "\n" + job.destination).toLocaleLowerCase().includes(text);
        return matches && (statusFilter === 0 || (statusFilter === 1 ? !job.paused : job.paused));
    })
    readonly property var selected: jobs.find(job => job.id === selectedId) || (jobs.length ? jobs[0] : null)
    spacing: 15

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
                    text: qsTranslate("Solis", "Lista zadań")
                    color: Theme.text
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }
                Repeater {
                    model: [qsTranslate("Solis", "Wszystkie"), qsTranslate("Solis", "Aktywne"), qsTranslate("Solis", "Wstrzymane")]
                    delegate: ActionButton {
                        required property string modelData
                        required property int index
                        text: modelData
                        implicitHeight: 32
                        tone: "glassPill"
                        checked: index === page.statusFilter
                        onClicked: page.statusFilter = index
                    }
                }
            }

            ListView {
                objectName: "jobList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 7
                model: page.jobs
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: AbstractButton {
                    id: jobRow
                    required property var modelData
                    objectName: "jobRow" + modelData.id
                    readonly property bool selected: page.selected && page.selected.id === modelData.id
                    width: ListView.view.width - (ListView.view.ScrollBar.vertical.visible ? 12 : 0)
                    height: 67
                    hoverEnabled: true
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    focusPolicy: Qt.StrongFocus
                    Accessible.name: modelData.name + " · " + modelData.statusLabel
                    onClicked: page.selectedId = modelData.id
                    onDoubleClicked: if (!modelData.busy) page.editRequested(modelData)
                    background: Rectangle {
                        radius: 11
                        color: jobRow.selected ? "#535f3826" : jobRow.hovered ? Theme.glassHover : Theme.glassRaised
                        border.width: jobRow.visualFocus ? 2 : 0
                        border.color: Theme.accent
                    }
                    contentItem: RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 11
                        Rectangle {
                            Layout.preferredWidth: 37
                            Layout.preferredHeight: 37
                            color: jobRow.selected ? "#694027" : Theme.panel
                            radius: 9
                            Icon { anchors.centerIn: parent; symbol: "folder"; ink: Theme.accent }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Label {
                                Layout.fillWidth: true
                                text: jobRow.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: Theme.text
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                            Label {
                                Layout.fillWidth: true
                                text: jobRow.modelData.paused ? qsTranslate("Solis", "Harmonogram wstrzymany") : qsTranslate("Solis", "Interwał · %1").arg(jobRow.modelData.intervalLabel)
                                color: Theme.muted
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }
                        StatusBadge { status: jobRow.modelData.status; text: jobRow.modelData.statusLabel }
                    }
                }
                ColumnLayout {
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 24, 320)
                    visible: page.jobs.length === 0
                    spacing: 10
                    Icon {
                        objectName: "emptyJobsIcon"
                        symbol: "dashboard"
                        ink: Theme.accent
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                    }
                    Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        color: Theme.text
                        font.pixelSize: 15
                        text: page.backend.jobs.length ? qsTranslate("Solis", "Brak zadań pasujących do filtra") : qsTranslate("Solis", "Brak zadań kopii")
                    }
                    ActionButton {
                        objectName: "addFirstJob"
                        visible: page.backend.jobs.length === 0
                        Layout.alignment: Qt.AlignHCenter
                        text: qsTranslate("Solis", "Dodaj pierwsze zadanie")
                        tone: "primary"
                        symbol: "add"
                        onClicked: page.addRequested()
                    }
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
            spacing: 12
            Label { text: qsTranslate("Solis", "Szczegóły zadania"); color: Theme.muted; font.pixelSize: 12 }
            Label {
                Layout.fillWidth: true
                objectName: "selectedJobName"
                text: page.selected ? page.selected.name : ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.text
                font.pixelSize: 22
                font.weight: Font.DemiBold
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }
            Repeater {
                model: [
                    {label: qsTranslate("Solis", "Katalog źródłowy"), path: page.selected ? page.selected.source : ""},
                    {label: qsTranslate("Solis", "Katalog docelowy"), path: page.selected ? page.selected.destination : ""}
                ]
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 5
                    Label { text: modelData.label; color: Theme.muted; font.pixelSize: 12 }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Field {
                            Layout.fillWidth: true
                            text: modelData.path
                            readOnly: true
                            cursorPosition: 0
                            font.pixelSize: 12
                            Accessible.name: modelData.label
                        }
                        ActionButton {
                            symbol: "folder_open"
                            hint: qsTranslate("Solis", "Otwórz w Eksploratorze")
                            onClicked: page.backend.openFolder(modelData.path)
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Label { text: qsTranslate("Solis", "Następna kopia"); color: Theme.muted; font.pixelSize: 12; Layout.fillWidth: true }
                Label {
                    text: page.selected ? (page.selected.paused ? qsTranslate("Solis", "Wstrzymana") : page.selected.nextRun) : ""
                    color: Theme.text
                    font.pixelSize: 12
                }
            }
            ActionButton {
                objectName: "runJob"
                Layout.fillWidth: true
                Layout.topMargin: 4
                text: qsTranslate("Solis", "Uruchom teraz")
                symbol: "play_arrow"
                tone: "primary"
                enabled: page.selected !== null && !page.selected.busy && page.backend.ready
                onClicked: page.backend.requestRun(page.selected.id)
            }
            ActionButton {
                objectName: "pauseJob"
                Layout.fillWidth: true
                text: page.selected && page.selected.paused ? qsTranslate("Solis", "Wznów harmonogram") : qsTranslate("Solis", "Wstrzymaj harmonogram")
                symbol: page.selected && page.selected.paused ? "play_arrow" : "pause"
                enabled: page.selected !== null && !page.backend.stopping
                onClicked: page.backend.setPaused(page.selected.id, !page.selected.paused)
            }
            Item { Layout.fillHeight: true }
            RowLayout {
                Layout.fillWidth: true
                ActionButton {
                    objectName: "editJob"
                    text: qsTranslate("Solis", "Edytuj")
                    symbol: "edit"
                    enabled: page.selected !== null && !page.selected.busy && !page.backend.stopping
                    onClicked: page.editRequested(page.selected)
                }
                Item { Layout.fillWidth: true }
                ActionButton {
                    objectName: "removeJob"
                    text: qsTranslate("Solis", "Usuń")
                    tone: "danger"
                    symbol: "delete"
                    enabled: page.selected !== null && !page.selected.busy && !page.backend.stopping
                    onClicked: {
                        confirm.jobId = page.selected.id;
                        confirm.jobName = page.selected.name;
                        confirm.open();
                    }
                }
            }
        }
    }

    Dialog {
        id: confirm
        objectName: "deleteDialog"
        property string jobId
        property string jobName
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: 415
        modal: true
        padding: 21
        closePolicy: Popup.CloseOnEscape
        background: Panel { floatingSurface: true }
        contentItem: ColumnLayout {
            spacing: 13
            Label { text: qsTranslate("Solis", "Usunąć zadanie?"); color: Theme.text; font.pixelSize: 22; font.weight: Font.DemiBold }
            Label {
                Layout.fillWidth: true
                text: confirm.jobName
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.accent
                font.weight: Font.DemiBold
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: qsTranslate("Solis", "Pliki kopii i historia pozostaną dostępne.")
                color: Theme.muted
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                ActionButton { text: qsTranslate("Solis", "Anuluj"); onClicked: confirm.reject() }
                ActionButton {
                    objectName: "confirmRemoveJob"
                    text: qsTranslate("Solis", "Usuń zadanie")
                    tone: "danger"
                    onClicked: if (page.backend.removeJob(confirm.jobId)) confirm.accept()
                }
            }
        }
    }
}
