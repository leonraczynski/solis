import QtQuick
import QtQuick.Controls
import "MaterialIcons.js" as MaterialIcons

Button {
    id: control
    property string symbol: ""
    icon.source: MaterialIcons.sourceFor(symbol)

    readonly property Image iconImage: {
        const items = contentItem ? contentItem.children : [];
        for (const child of items) {
            const image = child as Image;
            if (image)
                return image;
        }
        return null;
    }

    // SVG jest już wygładzone przy wczytaniu. Wyłącz wtórne filtrowanie tekstury.
    Binding {
        target: control.iconImage
        property: "smooth"
        value: false
        when: control.iconImage !== null
    }
}
