// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The clipboard dropdown: what you've copied lately (Klipper's history). Click an item to copy it
// again; × removes one; Clear empties the history.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: panel

    property var history                 // Klipper's history model (kept alive in Main)
    signal picked()                      // an item was copied again: close
    signal settingsRequested()

    spacing: 6
    width: 320
    implicitWidth: 320

    component Label: Text {
        color: Kirigami.Theme.textColor
        font.family: Kirigami.Theme.defaultFont.family
        font.pointSize: Kirigami.Theme.defaultFont.pointSize
        renderType: Text.NativeRendering
    }
    component Separator: Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.bottomMargin: 2
        height: 1
        color: Kirigami.Theme.textColor
        opacity: 0.10
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Label { Layout.fillWidth: true; text: "Clipboard"; font.weight: Font.DemiBold }
        Label {
            visible: panel.history && panel.history.count > 0
            text: "Clear"
            opacity: clearMouse.containsMouse ? 1 : 0.6
            MouseArea { id: clearMouse; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: panel.history.clearHistory() }
        }
    }

    ListView {
        id: list
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, 9 * 34)
        interactive: contentHeight > height
        clip: true
        model: panel.history
        delegate: Item {
            id: entry
            required property int index
            required property var model
            readonly property int kind: model.type          // 2 text, 4 image, 8 links
            readonly property bool current: index === 0      // what's on the clipboard now
            readonly property bool hot: rowMouse.containsMouse || removeMouse.containsMouse
            readonly property color ink: hot ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
            width: ListView.view.width
            height: kind === 4 ? 56 : 34

            Rectangle {
                anchors.fill: parent
                radius: 5
                color: Kirigami.Theme.highlightColor
                opacity: entry.hot ? 0.9 : 0
            }
            Text {   // the current one
                visible: entry.current
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                text: "✓"
                color: entry.ink
                font.pointSize: Kirigami.Theme.defaultFont.pointSize
            }
            RowLayout {
                x: 26
                width: parent.width - 26 - 30
                height: parent.height
                spacing: 8
                Image {
                    visible: entry.kind === 4
                    Layout.preferredHeight: 44
                    Layout.preferredWidth: Math.min(120, 44 * (entry.model.imageSize.width / Math.max(1, entry.model.imageSize.height)))
                    source: entry.kind === 4 ? entry.model.decoration : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
                Kirigami.Icon {
                    visible: entry.kind === 8
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    source: "link-symbolic"
                    fallback: "emblem-symbolic-link"
                    isMask: true
                    color: entry.ink
                }
                Label {
                    Layout.fillWidth: true
                    // one line: the text with its runs of white space folded
                    text: entry.kind === 4 ? entry.model.imageSize.width + " × " + entry.model.imageSize.height
                        : String(entry.model.display).slice(0, 300).replace(/\s+/g, " ").trim()
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: entry.ink
                    opacity: entry.kind === 4 ? 0.7 : 1
                }
            }
            MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: { panel.history.moveToTop(entry.model.uuid); panel.picked() }
            }
            Item {   // remove
                visible: entry.hot
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                width: 24; height: 24
                Rectangle { anchors.fill: parent; radius: 12; color: Kirigami.Theme.highlightedTextColor; opacity: removeMouse.containsMouse ? 0.2 : 0 }
                Kirigami.Icon { anchors.centerIn: parent; width: 14; height: 14; source: "edit-delete-remove-symbolic"; fallback: "window-close-symbolic"; isMask: true; color: entry.ink }
                MouseArea { id: removeMouse; anchors.fill: parent; hoverEnabled: true; onClicked: panel.history.remove(entry.model.uuid) }
            }
        }
    }
    Label {
        visible: !panel.history || panel.history.count === 0
        Layout.leftMargin: 8
        text: "Nothing copied yet"
        opacity: 0.6
    }

    Separator {}
    DropdownRow { text: "Clipboard Settings…"; onClicked: panel.settingsRequested() }
}
