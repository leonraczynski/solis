pragma Singleton
import QtQuick

QtObject {
    readonly property string typeface: "Inter"
    readonly property color text: "#f8efe8"
    readonly property color muted: "#c3ad9e"
    readonly property color faint: "#9d8576"
    readonly property color background: "#15100d"
    readonly property color panel: "#201813"
    readonly property color field: "#19120f"
    readonly property color stroke: "#47342a"
    readonly property color line: "#3a2b23"
    readonly property color raised: "#34251d"
    readonly property color glassRaised: "#307e6350"
    readonly property color glassHover: "#527e6350"
    readonly property color accent: "#ffad74"
    readonly property color primary: "#b3441b"
    readonly property color primaryHover: "#bf4c22"
    readonly property color primaryText: "#ffffff"
    readonly property color mint: "#83ddb3"
    readonly property color danger: "#ffac9c"
    readonly property color gold: "#f3c082"

    function statusColor(status) {
        switch (status) {
        case "success": return mint;
        case "failed": return danger;
        case "warning": return gold;
        case "running": case "queued": return accent;
        default: return muted;
        }
    }
}
