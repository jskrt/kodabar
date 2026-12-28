// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// One menu (or submenu) of glass: as wide as its longest entry, with shortcuts on the right,
// check marks on the left, and an arrow for entries that open a submenu.
//
// Entries are maps: { label, icon, enabled, separator, shortcut, toggle, checked, submenu }
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.ksvg as KSvg

Item {
    id: menu

    property var items: []
    property bool showIcons: false
    property int highlighted: -1        // the entry whose submenu is open
    property int keyIndex: -1           // the entry the keyboard is on
    // where entry `i` is, from the menu's top (for opening its submenu from the keyboard)
    function entryY(i) { const it = entriesRepeater.itemAt(i); return it ? it.y + pad : pad }
    property real maxHeight: 600

    signal triggered(int index)                     // a plain entry was clicked
    signal hoveredEntry(int index, real entryY)     // the pointer is on an entry (y in the menu)

    readonly property int pad: 5
    readonly property int rowH: 24
    readonly property bool anyToggle: items.some(i => i.toggle === "checkmark" || i.toggle === "radio")
    readonly property bool anySubmenu: items.some(i => i.submenu)

    // as wide as the widest entry (measured again whenever the entries change, once they're laid
    // out: entries kept from before don't report their width again, which left shortcuts drawn
    // over the names)
    property real widest: 0
    width: Math.max(170, widest + 2 * pad)
    height: Math.min(maxHeight, column.implicitHeight + 2 * pad)
    function measure() {
        let w = 0
        for (let k = 0; k < entriesRepeater.count; ++k) {
            const r = entriesRepeater.itemAt(k)
            if (r && r.implicitWidth > w) w = r.implicitWidth
        }
        widest = w
    }
    onItemsChanged: Qt.callLater(measure)

    // the Plasma theme's popup background: the same corners, edge and glass as the tray's popups
    KSvg.FrameSvgItem {
        anchors.fill: parent
        imagePath: "dialogs/background"
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: menu.pad
        contentHeight: column.implicitHeight
        interactive: contentHeight > height
        clip: interactive
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: column
            width: parent.width

            Repeater {
                id: entriesRepeater
                model: menu.items
                delegate: Item {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool sep: modelData.separator === true
                    readonly property bool header: modelData.header === true     // a title row (you, at the top)
                    readonly property bool enabled_: modelData.enabled !== false && !sep && !header
                    width: column.width
                    height: sep ? 9 : menu.rowH
                    implicitWidth: sep ? 0 : (leftCol + label.implicitWidth + (shortcut.text ? 28 + shortcut.implicitWidth : 0) + (menu.anySubmenu ? 22 : 0) + 20)
                    readonly property real leftCol: (menu.anyToggle ? 18 : 6) + (menu.showIcons ? 24 : 0)
                    onImplicitWidthChanged: if (implicitWidth > menu.widest) menu.widest = implicitWidth
                    Component.onCompleted: if (implicitWidth > menu.widest) menu.widest = implicitWidth

                    Rectangle {      // separator
                        visible: entry.sep
                        anchors.verticalCenter: parent.verticalCenter
                        x: 8; width: parent.width - 16; height: 1
                        color: Kirigami.Theme.textColor
                        opacity: 0.15
                    }
                    Rectangle {      // hover / open-submenu highlight
                        visible: !entry.sep
                        anchors.fill: parent
                        radius: 5
                        color: Kirigami.Theme.highlightColor
                        opacity: entry.enabled_ && (mouse.containsMouse || menu.highlighted === entry.index || menu.keyIndex === entry.index) ? 0.9 : 0
                    }
                    readonly property color textColor: entry.enabled_ && (mouse.containsMouse || menu.highlighted === entry.index || menu.keyIndex === entry.index)
                                                       ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor

                    Text {           // check mark / radio dot
                        visible: !entry.sep && entry.modelData.checked === true
                        x: 5
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.toggle === "radio" ? "●" : "✓"
                        color: entry.textColor
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize * (entry.modelData.toggle === "radio" ? 0.7 : 1)
                    }
                    Kirigami.ShadowedTexture {   // a picture, round (your photo)
                        visible: !entry.sep && menu.showIcons && entry.modelData.round === true
                        x: (menu.anyToggle ? 18 : 6) - 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20; height: 20
                        radius: 10
                        source: Image {
                            source: entry.modelData.round === true ? entry.modelData.icon : ""
                            sourceSize: Qt.size(40, 40)
                            fillMode: Image.PreserveAspectCrop
                            visible: false
                        }
                    }
                    Kirigami.Icon {
                        visible: !entry.sep && menu.showIcons && entry.modelData.round !== true
                        x: (menu.anyToggle ? 18 : 6)
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16; height: 16
                        source: entry.modelData.icon || ""
                        color: entry.textColor
                        opacity: entry.enabled_ ? 1 : 0.4
                    }
                    Text {
                        id: label
                        visible: !entry.sep
                        x: entry.leftCol + 4
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.label || ""
                        color: entry.textColor
                        opacity: entry.enabled_ || entry.header ? 1 : 0.4
                        font.family: Kirigami.Theme.defaultFont.family
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize
                        font.weight: entry.header ? Font.DemiBold : Font.Normal
                        renderType: Text.NativeRendering
                    }
                    Text {
                        id: shortcut
                        visible: !entry.sep && text !== ""
                        anchors.right: parent.right
                        anchors.rightMargin: menu.anySubmenu ? 24 : 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.shortcut || ""
                        color: entry.textColor
                        opacity: entry.enabled_ ? 0.55 : 0.25
                        font.family: Kirigami.Theme.defaultFont.family
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize
                        renderType: Text.NativeRendering
                    }
                    Kirigami.Icon {  // submenu arrow
                        visible: !entry.sep && entry.modelData.submenu === true
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 12; height: 12
                        source: "pan-end-symbolic"
                        isMask: true
                        color: entry.textColor
                        opacity: entry.enabled_ ? 0.8 : 0.3
                    }

                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !entry.sep
                        onContainsMouseChanged: if (containsMouse) menu.hoveredEntry(entry.index, entry.y + menu.pad)
                        onClicked: {
                            if (!entry.enabled_) return
                            if (entry.modelData.submenu) menu.hoveredEntry(entry.index, entry.y + menu.pad)
                            else menu.triggered(entry.index)
                        }
                    }
                }
            }
        }
    }
}
