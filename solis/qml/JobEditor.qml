import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: editor
    objectName: "jobEditor"
    required property var backend
    property string jobId: ""
    property string errorText: ""
    property var excludedNames: []
    property var dismissedNames: []
    property string savedSource: ""
    property string exclusionError: ""
    property int suggestionRevision: 0
    property bool suggestionsPending: false
    property bool suggestionsIncomplete: false
    property var detectedNames: []
    readonly property var activeExclusions: detectedNames.filter(name =>
        !dismissedNames.includes(name.toLowerCase())
        && !excludedNames.some(excluded => excluded.toLowerCase() === name.toLowerCase())).concat(excludedNames)
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(parent.width - 48, 560)
    height: Math.min(implicitHeight, parent.height - 24)
    modal: true
    padding: 23
    closePolicy: Popup.CloseOnEscape
    background: Panel { floatingSurface: true }
    Overlay.modal: Rectangle { color: "#b918181a" }

    component SourceOption: MenuItem {
        id: sourceOption
        implicitHeight: 34
        leftPadding: 12
        rightPadding: 12
        font.pixelSize: 13
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: height / 2
            color: sourceOption.highlighted ? Theme.glassHover : "transparent"
        }
    }

    function openFor(job) {
        jobId = job ? job.id : "";
        jobName.text = job ? job.name : "";
        savedSource = job ? job.source : "";
        sourcePath.text = savedSource;
        dismissedNames = [];
        destinationPath.text = job ? job.destination : "";
        intervalField.currentIndex = job ? job.interval : 2;
        excludedNames = job ? Array.from(job.excludedNames) : [];
        exclusionField.clear();
        exclusionError = "";
        errorText = "";
        open();
    }

    function commit() {
        if (suggestionsPending || (exclusionField.text.trim() && !addExclusion()))
            return;
        errorText = backend.saveJob(jobId, jobName.text, sourcePath.text, destinationPath.text,
                                    intervalField.currentIndex, activeExclusions);
        if (!errorText)
            accept();
    }

    function addExclusion() {
        const result = backend.addExclusion(activeExclusions, exclusionField.text);
        exclusionError = result.error || "";
        if (exclusionError)
            return false;
        excludedNames = excludedNames.concat(result.names[result.names.length - 1]);
        exclusionField.clear();
        exclusionField.forceActiveFocus();
        return true;
    }

    function removeExclusion(chipIndex) {
        const name = activeExclusions[chipIndex];
        dismissedNames = dismissedNames.concat(name.toLowerCase());
        excludedNames = excludedNames.filter(excluded => excluded !== name);
        exclusionError = "";
        exclusionField.forceActiveFocus();
    }

    function choose(field) {
        const chosen = backend.chooseFolder(field.text);
        if (chosen)
            field.text = chosen;
    }

    function refreshSuggestions() {
        suggestionTimer.stop();
        suggestionTimeout.stop();
        backend.cancelExclusionSuggestions();
        ++suggestionRevision;
        detectedNames = [];
        suggestionsIncomplete = false;
        const source = sourcePath.text.trim();
        suggestionsPending = opened && source.length > 0 && source.toLowerCase() !== savedSource.toLowerCase();
        if (suggestionsPending) {
            suggestionTimer.restart();
            suggestionTimeout.restart();
        }
    }

    onOpened: {
        jobName.forceActiveFocus();
        refreshSuggestions();
    }
    onClosed: refreshSuggestions()

    Timer {
        id: suggestionTimer
        interval: 350
        onTriggered: editor.backend.suggestExclusions(sourcePath.text.trim(), editor.suggestionRevision)
    }

    Timer {
        id: suggestionTimeout
        interval: 3000
        onTriggered: {
            ++editor.suggestionRevision;
            editor.backend.cancelExclusionSuggestions();
            editor.suggestionsPending = false;
            editor.suggestionsIncomplete = true;
        }
    }

    Connections {
        target: editor.backend
        function onExclusionSuggestionsReady(revision, names, incomplete) {
            if (revision !== editor.suggestionRevision)
                return;
            suggestionTimeout.stop();
            editor.detectedNames = Array.from(names);
            editor.suggestionsIncomplete = incomplete;
            editor.suggestionsPending = false;
        }
    }

    contentItem: ColumnLayout {
        spacing: 9
        ScrollView {
            id: formScroll
            objectName: "editorFormScroll"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: form.implicitHeight
            Layout.minimumHeight: 0
            rightPadding: 8
            contentWidth: availableWidth
            contentHeight: form.implicitHeight
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            clip: true

            ColumnLayout {
                id: form
                width: formScroll.availableWidth
                spacing: 9
                Label {
                    text: editor.jobId ? qsTranslate("Solis", "Edytuj zadanie") : qsTranslate("Solis", "Nowe zadanie")
                    color: Theme.text
                    font.pixelSize: 26
                    font.weight: Font.DemiBold
                    Layout.bottomMargin: 6
                }
                Label { text: qsTranslate("Solis", "Nazwa"); color: Theme.muted }
                Field {
                    id: jobName
                    objectName: "editorName"
                    Layout.fillWidth: true
                    placeholderText: qsTranslate("Solis", "Domyślnie nazwa źródła")
                    Accessible.name: qsTranslate("Solis", "Nazwa zadania")
                    onAccepted: editor.commit()
                }
                Label { text: qsTranslate("Solis", "Plik lub katalog źródłowy"); color: Theme.muted }
                RowLayout {
                    Layout.fillWidth: true
                    Field {
                        id: sourcePath
                        objectName: "editorSource"
                        Layout.fillWidth: true
                        placeholderText: qsTranslate("Solis", "Wpisz ścieżkę źródłową")
                        Accessible.name: qsTranslate("Solis", "Plik lub katalog źródłowy")
                        onTextChanged: editor.refreshSuggestions()
                        onAccepted: editor.commit()
                    }
                    ActionButton {
                        id: sourcePickerButton
                        objectName: "chooseSource"
                        text: qsTranslate("Solis", "Wybierz…")
                        symbol: "folder_open"
                        Accessible.name: qsTranslate("Solis", "Wybierz plik lub katalog źródłowy")
                        onClicked: sourcePicker.open()

                        Menu {
                            id: sourcePicker
                            x: sourcePickerButton.width - width
                            y: sourcePickerButton.height + 4
                            padding: 4
                            background: Panel {
                                implicitWidth: 168
                                floatingSurface: true
                                radius: 14
                            }

                            SourceOption {
                                objectName: "chooseSourceFolder"
                                text: qsTranslate("Solis", "Wybierz katalog…")
                                onTriggered: editor.choose(sourcePath)
                            }
                            SourceOption {
                                objectName: "chooseSourceFile"
                                text: qsTranslate("Solis", "Wybierz plik…")
                                onTriggered: {
                                    const chosen = editor.backend.chooseFile(sourcePath.text);
                                    if (chosen)
                                        sourcePath.text = chosen;
                                }
                            }
                        }
                    }
                }
                Label { text: qsTranslate("Solis", "Katalog docelowy"); color: Theme.muted }
                RowLayout {
                    Layout.fillWidth: true
                    Field {
                        id: destinationPath
                        objectName: "editorDestination"
                        Layout.fillWidth: true
                        placeholderText: qsTranslate("Solis", "Wpisz lub wybierz katalog")
                        Accessible.name: qsTranslate("Solis", "Katalog docelowy")
                        onAccepted: editor.commit()
                    }
                    ActionButton {
                        objectName: "chooseDestination"
                        text: qsTranslate("Solis", "Wybierz…")
                        symbol: "folder_open"
                        onClicked: editor.choose(destinationPath)
                    }
                }
                Label {
                    Layout.fillWidth: true
                    visible: !editor.jobId
                    text: qsTranslate("Solis", "Katalog źródłowy zachowa nazwę. Jeśli cel ma już tę nazwę, Solis skopiuje zawartość bezpośrednio do niego.")
                    color: Theme.muted
                    wrapMode: Text.WordWrap
                }
                Label { text: qsTranslate("Solis", "Interwał kopii"); color: Theme.muted }
                ComboBox {
                    id: intervalField
                    HoverHandler { enabled: intervalField.enabled; cursorShape: Qt.PointingHandCursor }
                    objectName: "editorInterval"
                    Layout.fillWidth: true
                    implicitHeight: 39
                    leftPadding: 15
                    model: editor.backend.intervalLabels
                    Accessible.name: qsTranslate("Solis", "Interwał kopii")
                    rightPadding: 36
                    indicator: Icon {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        symbol: "expand_more"
                        ink: Theme.text
                    }
                    background: Rectangle {
                        radius: height / 2
                        color: intervalField.visualFocus ? Theme.glassHover : "#a319120f"
                    }
                }
                Label { text: qsTranslate("Solis", "Pomiń pliki i katalogi"); color: Theme.muted }
                RowLayout {
                    Layout.fillWidth: true
                    Field {
                        id: exclusionField
                        objectName: "editorExclusion"
                        Layout.fillWidth: true
                        placeholderText: qsTranslate("Solis", "Np. node_modules lub .env")
                        Accessible.name: qsTranslate("Solis", "Nazwa pliku lub katalogu do pominięcia")
                        onTextEdited: editor.exclusionError = ""
                        onAccepted: if (text.trim()) editor.addExclusion()
                    }
                    ActionButton {
                        objectName: "addExclusion"
                        text: qsTranslate("Solis", "Dodaj")
                        symbol: "add"
                        enabled: exclusionField.text.trim().length > 0
                        onClicked: editor.addExclusion()
                    }
                }
                Label {
                    objectName: "exclusionError"
                    visible: editor.exclusionError.length > 0
                    Layout.fillWidth: true
                    text: editor.exclusionError
                    wrapMode: Text.WordWrap
                    color: Theme.danger
                }
                Flow {
                    id: chipFlow
                    visible: editor.activeExclusions.length > 0
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: editor.activeExclusions
                        delegate: ActionButton {
                            id: exclusionChip
                            required property int index
                            required property string modelData
                            objectName: "exclusionChip" + index
                            text: modelData.replace(/&/g, "&&")
                            tone: "glassPill"
                            implicitHeight: 32
                            width: Math.min(implicitWidth, chipFlow.width)
                            hint: qsTranslate("Solis", "Usuń z wykluczeń %1").arg(modelData)
                            Accessible.name: hint
                            onClicked: editor.removeExclusion(index)
                            symbol: "close"
                            icon.width: 14
                            icon.height: 14
                            LayoutMirroring.enabled: true
                        }
                    }
                }
                Label {
                    visible: editor.suggestionsPending || editor.suggestionsIncomplete
                    Layout.fillWidth: true
                    text: editor.suggestionsPending ? qsTranslate("Solis", "Sprawdzanie nazw katalogów…") : qsTranslate("Solis", "Sprawdzono część katalogów.")
                    wrapMode: Text.WordWrap
                    color: Theme.muted
                }
                Label {
                    objectName: "editorError"
                    visible: editor.errorText.length > 0
                    Layout.fillWidth: true
                    text: editor.errorText
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.danger
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 1
            Layout.rightMargin: 8
            Item { Layout.fillWidth: true }
            ActionButton { text: qsTranslate("Solis", "Anuluj"); onClicked: editor.reject() }
            ActionButton {
                objectName: "saveJob"
                text: qsTranslate("Solis", "Zapisz zadanie")
                tone: "primary"
                enabled: !editor.suggestionsPending
                onClicked: editor.commit()
            }
        }
    }
}
