import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Window

ScrollView {
    id: dashboard
    objectName: "dashboard"
    required property var backend
    signal showJobs()
    signal showHistory()
    signal showRun(string runId)
    property int days: 7
    readonly property bool compact: height < 570
    readonly property int panelSpacing: 15
    readonly property int summaryHeight: compact ? 205 : 232
    readonly property int recentHeight: compact ? 264 : height >= 630 ? 301 : 286
    readonly property var points: backend.activity.slice(-days)
    readonly property var recent: backend.history.slice(0, 4)
    readonly property var outcomes: [
        {label: qsTranslate("Solis", "Zakończone"), status: "success"}, {label: qsTranslate("Solis", "Ostrzeżenia"), status: "warning"},
        {label: qsTranslate("Solis", "Błędy"), status: "failed"}, {label: qsTranslate("Solis", "Przerwane"), status: "cancelled"}
    ]
    readonly property var counts: points.reduce((total, point) => {
        for (const outcome of outcomes)
            total[outcome.status] += point[outcome.status];
        return total;
    }, {success: 0, warning: 0, failed: 0, cancelled: 0})
    readonly property int outcomeTotal: counts.success + counts.warning + counts.failed + counts.cancelled
    readonly property real bytes: points.reduce((total, point) => total + point.bytes, 0)
    contentWidth: availableWidth
    clip: true
    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

    RowLayout {
        objectName: "dashboardPanels"
        width: dashboard.availableWidth - (dashboard.ScrollBar.vertical.visible ? 12 : 0)
        height: Math.max(dashboard.availableHeight, implicitHeight)
        spacing: dashboard.panelSpacing

        ColumnLayout {
            objectName: "dashboardSummaryColumn"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: dashboard.panelSpacing

            Panel {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 230
                glassTop: "#447a4d32"
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: dashboard.compact ? 17 : 22
                    spacing: 11
                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            spacing: 3
                            Label {
                                text: qsTranslate("Solis", "Aktywność kopii")
                                color: Theme.text
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                            }
                            Label { text: qsTranslate("Solis", "Dane z ukończonych kopii"); color: Theme.muted; font.pixelSize: 12 }
                        }
                        Item { Layout.fillWidth: true }
                        Repeater {
                            model: [7, 30]
                            delegate: ActionButton {
                                required property int modelData
                                objectName: "period" + modelData
                                text: qsTranslate("Solis", "%1 dni").arg(modelData)
                                implicitHeight: 33
                                checked: dashboard.days === modelData
                                tone: "glassPill"
                                onClicked: dashboard.days = modelData
                            }
                        }
                    }
                    Label {
                        text: plot.formatAmount(dashboard.bytes)
                        color: Theme.text
                        font.pixelSize: 38
                        font.weight: Font.DemiBold
                    }
                    ActivityChart {
                            localeName: dashboard.backend.language === "pl" ? "pl_PL" : "en_GB"
                        id: plot
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        points: dashboard.points
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: dashboard.panelSpacing
                Panel {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 220
                    Layout.preferredHeight: dashboard.summaryHeight
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 17
                        spacing: 8
                        Label { text: qsTranslate("Solis", "Dzisiaj"); color: Theme.text; font.pixelSize: 17; font.weight: Font.DemiBold }
                        Repeater {
                            model: [
                                {label: qsTranslate("Solis", "Ukończone kopie"), value: dashboard.backend.summary.runs || 0, symbol: "done"},
                                {label: qsTranslate("Solis", "Skopiowane pliki"), value: dashboard.backend.summary.files || 0, symbol: "file_copy"},
                                {label: qsTranslate("Solis", "Skopiowane dane"), value: dashboard.backend.summary.size || "0 B", symbol: "file_download"}
                            ]
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 9
                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 8
                                    color: Theme.raised
                                    Icon { anchors.centerIn: parent; symbol: modelData.symbol; ink: Theme.accent }
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: modelData.label
                                    color: Theme.muted
                                    font.pixelSize: 12
                                    wrapMode: Text.WordWrap
                                }
                                Label {
                                    text: modelData.value
                                    color: Theme.text
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                }
                            }
                        }
                    }
                }
                Panel {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 238
                    Layout.preferredHeight: dashboard.summaryHeight
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 17
                        spacing: 9
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5
                            Label {
                                Layout.fillWidth: true
                                text: qsTranslate("Solis", "Wyniki kopii")
                                color: Theme.text
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                            }
                            Label { text: qsTranslate("Solis", "%1 dni").arg(dashboard.days); color: Theme.muted; font.pixelSize: 11 }
                        }
                        Repeater {
                            model: dashboard.outcomes
                            delegate: ColumnLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    Label { text: modelData.label; Layout.fillWidth: true; color: Theme.muted; font.pixelSize: 12 }
                                    Label { text: dashboard.counts[modelData.status]; color: Theme.text; font.pixelSize: 12 }
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 4
                                    radius: 2
                                    color: Theme.line
                                    Rectangle {
                                        height: parent.height
                                        radius: 2
                                        width: parent.width * dashboard.counts[modelData.status] / Math.max(dashboard.outcomeTotal, 1)
                                        color: Theme.statusColor(modelData.status)
                                        Behavior on width { NumberAnimation { duration: 190 } }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        ColumnLayout {
            objectName: "dashboardRecentColumn"
            Layout.preferredWidth: dashboard.width >= 1080 ? 343 : 278
            Layout.fillHeight: true
            spacing: dashboard.panelSpacing

            Panel {
                id: schedule
                readonly property bool photoMaskAvailable: GraphicsInfo.api !== GraphicsInfo.Software
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 184
                glassTop: "#935c311c"
                clip: true
                Image {
                    id: schedulePhoto
                    objectName: "schedulePhoto"
                    anchors.fill: parent
                    // Tryb programowy wyświetla zdjęcie bez efektu shaderowego wewnątrz zaokrągleń karty.
                    anchors.margins: schedule.photoMaskAvailable ? 1 : Math.ceil(schedule.radius * (1 - Math.SQRT1_2))
                    source: "images/backup-storage.jpg"
                    fillMode: Image.PreserveAspectCrop
                    clip: true
                    asynchronous: true
                    opacity: 0.82
                    layer.enabled: schedule.photoMaskAvailable
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: roundedPhotoMask
                    }
                }
                Rectangle {
                    id: roundedPhotoMask
                    anchors.fill: schedulePhoto
                    radius: schedule.radius - 1
                    layer.enabled: schedule.photoMaskAvailable
                    visible: false
                }
                Rectangle {
                    anchors.fill: parent
                    radius: schedule.radius
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#2f1c13" }
                        GradientStop { position: 0.50; color: "#12322118" }
                        GradientStop { position: 1; color: "#f025160f" }
                    }
                }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 7
                    Label { text: qsTranslate("Solis", "Harmonogram"); color: Theme.text; font.pixelSize: 17; font.weight: Font.DemiBold }
                    StatusBadge {
                        status: dashboard.backend.ready ? "success" : "warning"
                        text: dashboard.backend.runningJob ? qsTranslate("Solis", "Kopia w toku") : dashboard.backend.ready ? qsTranslate("Solis", "Aktywny") : qsTranslate("Solis", "Zatrzymany")
                    }
                    Item { Layout.fillHeight: true }
                    Label {
                        Layout.fillWidth: true
                        text: dashboard.backend.runningJob ? dashboard.backend.runningJob : qsTranslate("Solis", "Następna kopia")
                        textFormat: Text.PlainText
                        color: Theme.text
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.fillWidth: true
                        text: dashboard.backend.runningJob ? dashboard.backend.liveProgress : (dashboard.backend.summary.next || "—")
                        color: "#ecd2bf"
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        Label {
                            Layout.fillWidth: true
                            text: qsTranslate("Solis", "%1 aktywne · %2 wstrzymane")
                                .arg(dashboard.backend.summary.active || 0).arg(dashboard.backend.summary.paused || 0)
                            color: "#e7c4aa"
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                        }
                        ActionButton {
                            text: qsTranslate("Solis", "Zadania")
                            objectName: "scheduleJobsButton"
                            symbol: "dashboard"
                            spacing: 6
                            implicitHeight: 36
                            tone: "primary"
                            onClicked: dashboard.showJobs()
                        }
                    }
                }
            }

            Panel {
                Layout.fillWidth: true
                Layout.preferredHeight: dashboard.recentHeight
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 7
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            Layout.fillWidth: true
                            text: qsTranslate("Solis", "Ostatnie uruchomienia")
                            color: Theme.text
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }
                        ActionButton {
                            text: qsTranslate("Solis", "Historia")
                            implicitHeight: 33
                            tone: "ghost"
                            onClicked: dashboard.showHistory()
                        }
                    }
                    Label {
                        visible: dashboard.recent.length === 0
                        Layout.fillWidth: true
                        text: qsTranslate("Solis", "Wyniki pojawią się po wykonaniu pierwszej kopii.")
                        color: Theme.muted
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                    }
                    Repeater {
                        model: dashboard.recent
                        delegate: AbstractButton {
                            id: recentRow
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: dashboard.compact ? 43 : 47
                            hoverEnabled: true
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            focusPolicy: Qt.StrongFocus
                            Accessible.name: modelData.name + " · " + modelData.statusLabel
                            onClicked: dashboard.showRun(modelData.id)
                            background: Rectangle {
                                radius: 10
                                color: recentRow.hovered ? Theme.glassHover : Theme.glassRaised
                                border.width: recentRow.visualFocus ? 2 : 0
                                border.color: Theme.accent
                            }
                            contentItem: RowLayout {
                                spacing: 8
                                Icon {
                                    symbol: recentRow.modelData.status === "success" ? "done" : "history"
                                    ink: Theme.statusColor(recentRow.modelData.status)
                                    Layout.leftMargin: 8
                                    Layout.preferredWidth: 22
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Label {
                                        Layout.fillWidth: true
                                        text: recentRow.modelData.name
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        color: Theme.text
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                    Label { text: recentRow.modelData.started; color: Theme.muted; font.pixelSize: 10 }
                                }
                                Label {
                                    Layout.rightMargin: 8
                                    text: recentRow.modelData.status === "failed" ? qsTranslate("Solis", "Błąd") : recentRow.modelData.bytesLabel
                                    color: Theme.statusColor(recentRow.modelData.status)
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }
        }
    }
}
