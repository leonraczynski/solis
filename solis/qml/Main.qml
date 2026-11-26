import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: window
    objectName: "mainWindow"
    required property var backend
    required property string appName
    required property string appVersion
    required property url brandUrl
    width: 1060
    height: 690
    minimumWidth: 925
    minimumHeight: 635
    visible: false
    title: appName
    color: Theme.background
    font.family: Theme.typeface
    palette.windowText: Theme.text
    palette.text: Theme.text
    palette.window: Theme.panel
    palette.base: Theme.field
    palette.button: Theme.raised
    palette.buttonText: Theme.text
    palette.highlight: Theme.primary
    palette.highlightedText: Theme.primaryText

    property int pageIndex: 0
    property string filterText: ""
    property string selectedRunId: ""
    component NavigationButton: IconButton {
        id: navigation
        readonly property color foreground: checked ? Theme.background : Theme.primaryText
        implicitHeight: 36
        leftPadding: 12
        rightPadding: 12
        topPadding: 0
        bottomPadding: 0
        spacing: 7
        font.pixelSize: 12
        font.weight: Font.DemiBold
        icon.width: 18
        icon.height: 18
        icon.color: foreground
        palette.buttonText: foreground
        palette.brightText: foreground
        hoverEnabled: true
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        focusPolicy: Qt.StrongFocus
        Accessible.name: text

        background: ButtonSurface {
            button: navigation
            border.width: navigation.visualFocus ? 2 : 0
            border.color: navigation.foreground
            color: navigation.checked ? Theme.primaryText : (navigation.hovered ? "#38dfb194" : "transparent")
        }

    }

    readonly property var pages: [
        {label: qsTranslate("Solis", "Przegląd"), symbol: "home"},
        {label: qsTranslate("Solis", "Zadania"), symbol: "dashboard"},
        {label: qsTranslate("Solis", "Historia"), symbol: "history"},
        {label: qsTranslate("Solis", "Ustawienia"), symbol: "settings"}
    ]
    readonly property int settingsIndex: pages.length - 1

    function navigate(index) {
        pageIndex = index;
        if (index === 2)
            selectedRunId = "";
    }

    function addJob() {
        editor.openFor(null);
    }

    onClosing: function(event) {
        if (backend.stopping)
            return;
        event.accepted = false;
        if (backend.trayAvailable)
            hide();
        else
            backend.shutdown();
    }

    Shortcut { sequence: "Ctrl+N"; enabled: !editor.opened; onActivated: window.addJob() }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: !editor.opened
        onActivated: {
            if (window.pageIndex === window.settingsIndex)
                window.navigate(1);
            search.forceActiveFocus();
        }
    }

    background: Rectangle {
        gradient: Gradient {
            GradientStop { position: 0; color: "#241914" }
            GradientStop { position: 1; color: "#100c0a" }
        }
        Canvas {
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            // Rozproszone światło tła prześwituje przez panele, także w renderowaniu programowym.
            function glow(context, x, y, radius, tint) {
                const light = context.createRadialGradient(x, y, 0, x, y, radius);
                light.addColorStop(0, tint);
                light.addColorStop(1, "transparent");
                context.fillStyle = light;
                context.fillRect(0, 0, width, height);
            }

            onPaint: {
                const context = getContext("2d");
                context.clearRect(0, 0, width, height);
                glow(context, width * 0.77, height * 0.12, width * 0.52, "#596e3a25");
                glow(context, width * 0.31, height * 0.62, width * 0.35, "#32663722");
                glow(context, width * 0.92, height * 0.94, width * 0.40, "#45543b2d");
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        Item {
            objectName: "topNavigation"
            Layout.fillWidth: true
            implicitHeight: Math.max(brand.implicitHeight, navigationPanel.height)

            RowLayout {
                id: brand
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Image {
                    objectName: "brandLogo"
                    source: window.brandUrl
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: 96
                    sourceSize.height: 96
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                }
                Label {
                    id: brandTitle
                    objectName: "brandTitle"
                    Layout.fillHeight: true
                    text: window.appName
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.text
                    font.pixelSize: 22
                    font.bold: true

                    // Wyśrodkuj obrys liter bez odstępu przewidzianego w czcionce na wydłużenia dolne.
                    transform: Translate {
                        y: brandTitle.height / 2 - brandTitle.baselineOffset
                           - (brandTitleMetrics.tightBoundingRect.y + brandTitleMetrics.tightBoundingRect.height / 2)
                    }
                    TextMetrics {
                        id: brandTitleMetrics
                        text: brandTitle.text
                        font: brandTitle.font
                    }
                }
            }

            Panel {
                id: navigationPanel
                objectName: "navigationTabs"
                anchors.centerIn: parent
                width: tabs.implicitWidth + 8
                height: 44
                radius: height / 2
                glassTop: "#56745643"
                glassMiddle: "#53402d23"
                glassBottom: "#6544352b"
                RowLayout {
                    id: tabs
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 3

                    Repeater {
                        model: window.pages
                        delegate: NavigationButton {
                            required property var modelData
                            required property int index
                            objectName: "nav" + index
                            text: modelData.label
                            symbol: modelData.symbol
                            checked: window.pageIndex === index
                            onClicked: window.navigate(index)
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Label {
                text: window.pages[window.pageIndex].label
                color: Theme.text
                font.pixelSize: 31
                font.weight: Font.DemiBold
            }
            Item { Layout.fillWidth: true }
            Field {
                id: search
                objectName: "searchJobs"
                visible: window.pageIndex !== window.settingsIndex
                Layout.preferredWidth: window.width >= 1100 ? 244 : 206
                leftPadding: 38
                placeholderText: qsTranslate("Solis", "Szukaj zadania…")
                text: window.filterText
                Accessible.name: qsTranslate("Solis", "Szukaj zadania")
                onTextEdited: {
                    window.filterText = text;
                    window.pageIndex = 1;
                }
                onAccepted: window.pageIndex = 1
                Icon { x: 15; anchors.verticalCenter: parent.verticalCenter; symbol: "search"; size: 18 }
            }
            ActionButton {
                objectName: "addJob"
                visible: window.pageIndex !== window.settingsIndex
                text: qsTranslate("Solis", "Nowe zadanie")
                symbol: "add"
                spacing: 6
                tone: "glassPill"
                enabled: !window.backend.stopping
                onClicked: window.addJob()
            }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: window.pageIndex

            Loader {
                active: window.pageIndex === 0
                sourceComponent: Dashboard {
                    backend: window.backend
                    onShowJobs: window.navigate(1)
                    onShowHistory: window.navigate(2)
                    onShowRun: function(runId) {
                        window.selectedRunId = runId;
                        window.pageIndex = 2;
                    }
                }
            }
            JobsPage {
                backend: window.backend
                query: window.filterText
                onAddRequested: window.addJob()
                onEditRequested: function(job) { editor.openFor(job); }
            }
            HistoryPage { backend: window.backend; requestedRunId: window.selectedRunId }
            SettingsPage { backend: window.backend }
        }

        RowLayout {
            objectName: "backupProgress"
            Layout.fillWidth: true
            visible: window.backend.runningJob.length > 0
            spacing: 8
            Rectangle {
                Layout.preferredWidth: 7
                Layout.preferredHeight: 7
                radius: 4
                color: Theme.accent
            }
            Label {
                Layout.fillWidth: true
                color: Theme.muted
                font.pixelSize: 11
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: window.backend.runningJob + " · " + window.backend.liveProgress
            }
        }
    }

    Label {
        objectName: "versionLabel"
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 16
        anchors.bottomMargin: 2
        text: "ver. " + window.appVersion
        color: Theme.muted
        font.pixelSize: 10
    }

    JobEditor { id: editor; backend: window.backend }

    Panel {
        id: alertPanel
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: 28
        visible: window.backend.message.length > 0
        width: Math.min(480, parent.width - 60)
        height: toast.implicitHeight + 24
        floatingSurface: true
        RowLayout {
            id: toast
            anchors.fill: parent
            anchors.margins: 12
            Label {
                Layout.fillWidth: true
                color: Theme.text
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                text: window.backend.message
            }
            ActionButton {
                symbol: "close"
                tone: "ghost"
                hint: qsTranslate("Solis", "Zamknij komunikat")
                onClicked: window.backend.clearMessage()
            }
        }
        Connections {
            target: window.backend
            function onMessageChanged() { if (alertPanel.visible) toastTimer.restart(); }
        }
        Timer { id: toastTimer; interval: 8000; onTriggered: window.backend.clearMessage() }
    }
}
