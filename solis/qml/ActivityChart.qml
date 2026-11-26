import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Window

Item {
    id: chart
    required property var points
    required property string localeName
    readonly property real highest: points.reduce((largest, point) => Math.max(largest, point.bytes), 0)
    readonly property real ceiling: highest > 0 ? Math.pow(2, Math.ceil(Math.log2(highest))) : 1
    property int marked: -1
    readonly property var inspected: marked >= 0 && marked < points.length ? points[marked] : null
    activeFocusOnTab: highest > 0
    Accessible.name: qsTranslate("Solis", "Wykres ilości skopiowanych danych")
    Accessible.description: qsTranslate("Solis", "Użyj strzałek, aby odczytać dzień i ilość skopiowanych danych.")
    Accessible.role: Accessible.Chart

    function formatAmount(bytes) {
        const units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"];
        let unit = 0;
        while (bytes >= 1024 && unit < units.length - 1) {
            bytes /= 1024;
            ++unit;
        }
        return bytes.toLocaleString(Qt.locale(chart.localeName), "f", unit === 0 || Number.isInteger(bytes) ? 0 : 1) + " " + units[unit];
    }

    function xAt(position) {
        return 3 + (plot.width - 6) * position / Math.max(1, points.length - 1);
    }

    function yAt(bytes) {
        return plot.height - 4 - (plot.height - 18) * bytes / ceiling;
    }

    function seriesPath() {
        if (!highest)
            return "";
        let path = "M " + xAt(0) + " " + yAt(points[0].bytes);
        for (let index = 1; index < points.length; ++index)
            path += " L " + xAt(index) + " " + yAt(points[index].bytes);
        return path;
    }

    onPointsChanged: marked = -1
    Keys.onLeftPressed: marked = Math.max(0, marked - 1)
    Keys.onRightPressed: marked = Math.min(points.length - 1, marked + 1)
    Keys.onEscapePressed: marked = -1

    RowLayout {
        anchors.fill: parent
        spacing: 12
        ColumnLayout {
            spacing: 9
            Layout.fillWidth: true
            Layout.fillHeight: true
            Item {
                id: plot
                Layout.fillWidth: true
                Layout.fillHeight: true
                readonly property real pixelRatio: Screen.devicePixelRatio || 1
                readonly property string series: chart.seriesPath()

                // Linie o szerokości jednego fizycznego piksela zaczynają się na granicy piksela sceny.
                function alignPixel(position, origin) {
                    return Math.round((origin + position) * pixelRatio) / pixelRatio - origin;
                }

                Repeater {
                    model: 4
                    delegate: Rectangle {
                        required property int index
                        objectName: "activityGridLine" + index
                        y: plot.alignPixel(chart.yAt(chart.ceiling * index / 3), plot.mapToItem(null, 0, 0).y)
                        width: plot.width
                        height: 1 / plot.pixelRatio
                        color: Theme.line
                    }
                }
                Shape {
                    anchors.fill: parent
                    visible: chart.highest > 0
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeWidth: -1
                        fillGradient: LinearGradient {
                            x1: 0; y1: 0
                            x2: 0; y2: plot.height
                            GradientStop { position: 0; color: "#b15a2d" }
                            GradientStop { position: 0.64; color: "#66351f" }
                            GradientStop { position: 1; color: "#252019" }
                        }
                        PathSvg {
                            path: plot.series ? plot.series
                                + " L " + chart.xAt(chart.points.length - 1) + " " + (plot.height - 4)
                                + " L " + chart.xAt(0) + " " + (plot.height - 4) + " Z" : ""
                        }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Theme.accent
                        strokeWidth: 2
                        joinStyle: ShapePath.RoundJoin
                        PathSvg { path: plot.series }
                    }
                }
                Item {
                    anchors.fill: parent
                    visible: chart.inspected !== null
                    readonly property real markerX: chart.xAt(chart.marked)
                    Rectangle {
                        x: plot.alignPixel(parent.markerX, plot.mapToItem(null, 0, 0).x)
                        y: 6
                        width: 1 / plot.pixelRatio
                        height: Math.max(0, parent.height - 9)
                        color: "#85634e"
                    }
                    Rectangle {
                        x: parent.markerX - width / 2
                        y: (chart.inspected ? chart.yAt(chart.inspected.bytes) : 0) - height / 2
                        width: 8
                        height: width
                        radius: width / 2
                        color: Theme.text
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: chart.highest > 0
                    hoverEnabled: true
                    onPositionChanged: function(mouse) {
                        const nearest = Math.round((chart.points.length - 1) * (mouse.x - 3) / Math.max(1, width - 6));
                        chart.marked = Math.max(0, Math.min(chart.points.length - 1, nearest));
                    }
                    onClicked: chart.forceActiveFocus()
                    onExited: if (!chart.activeFocus) chart.marked = -1
                }
                Label {
                    anchors.centerIn: parent
                    visible: chart.highest === 0
                    text: qsTranslate("Solis", "Brak skopiowanych danych w tym okresie")
                    color: Theme.muted
                    font.pixelSize: 13
                }
                Panel {
                    visible: chart.inspected !== null
                    width: detail.implicitWidth + 20
                    height: 32
                    x: Math.max(0, Math.min(parent.width - width, chart.xAt(chart.marked) - width / 2))
                    y: 0
                    floatingSurface: true
                    Label {
                        id: detail
                        anchors.centerIn: parent
                        text: chart.inspected ? chart.inspected.label + "  ·  " + chart.inspected.size : ""
                        color: Theme.text
                        font.pixelSize: 12
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Repeater {
                    model: chart.points.length > 0 ? 5 : 0
                    delegate: Label {
                        required property int index
                        Layout.fillWidth: true
                        horizontalAlignment: index === 0 ? Text.AlignLeft : index === 4 ? Text.AlignRight : Text.AlignHCenter
                        text: chart.points[Math.round((chart.points.length - 1) * index / 4)].label
                        color: Theme.muted
                        font.pixelSize: 11
                    }
                }
            }
        }
        ColumnLayout {
            Layout.alignment: Qt.AlignTop
            Layout.fillHeight: true
            Layout.bottomMargin: 25
            Repeater {
                model: 4
                delegate: Label {
                    required property int index
                    Layout.fillHeight: true
                    verticalAlignment: index === 0 ? Text.AlignTop : index === 3 ? Text.AlignBottom : Text.AlignVCenter
                    text: chart.highest ? chart.formatAmount(chart.ceiling * (3 - index) / 3) : (index === 3 ? "0 B" : "")
                    color: Theme.muted
                    font.pixelSize: 10
                }
            }
        }
    }
}
