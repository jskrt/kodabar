// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The clipboard dropdown: what you've copied lately (Klipper's history). Search it, or show just
// the starred ones; click an item to copy it again; ☆ stars one, × removes one; Clear empties the
// history (starred items stay).
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3

ColumnLayout {
    id: panel

    property var history                 // Klipper's history model (kept alive in Main)
    property bool shown: false
    property string query: ""            // search
    signal picked()                      // an item was copied again: close
    signal settingsRequested()
    signal keyboardWanted(bool on)       // typing in the search box needs the keyboard
    onShownChanged: if (!shown) { query = ""; search.text = ""; keyboardWanted(false); if (history) history.starredOnly = false }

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

    // search, and "starred only"
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 4
        PC3.TextField {
            id: search
            Layout.fillWidth: true
            placeholderText: "Search"
            onTextChanged: panel.query = text.toLowerCase()
            onPressed: { panel.keyboardWanted(true); forceActiveFocus() }
            Keys.onEscapePressed: { text = ""; panel.keyboardWanted(false) }
        }
        Item {
            implicitWidth: 30; implicitHeight: 30
            readonly property bool on: panel.history && panel.history.starredOnly
            Rectangle { anchors.fill: parent; radius: 15; color: Kirigami.Theme.textColor; opacity: parent.on ? 0.16 : (starsMouse.containsMouse ? 0.10 : 0) }
            Kirigami.Icon { anchors.centerIn: parent; width: 16; height: 16; source: parent.on ? "starred-symbolic" : "non-starred-symbolic"; isMask: true; color: Kirigami.Theme.textColor }
            MouseArea { id: starsMouse; anchors.fill: parent; hoverEnabled: true; onClicked: panel.history.starredOnly = !panel.history.starredOnly }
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
            readonly property bool hot: rowMouse.containsMouse || removeMouse.containsMouse || starMouse.containsMouse
            readonly property bool matches: panel.query === "" || (kind === 4 ? "image".indexOf(panel.query) >= 0
                                            : String(model.display).toLowerCase().indexOf(panel.query) >= 0)
            visible: matches
            readonly property color ink: hot ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
            width: ListView.view.width
            height: matches ? (kind === 4 ? 56 : 34) : 0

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
                width: parent.width - 26 - 56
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
            Item {   // star (shown on hover, or while starred)
                visible: entry.hot || entry.model.starred === true
                anchors.right: parent.right
                anchors.rightMargin: 30
                anchors.verticalCenter: parent.verticalCenter
                width: 24; height: 24
                Rectangle { anchors.fill: parent; radius: 12; color: Kirigami.Theme.highlightedTextColor; opacity: starMouse.containsMouse ? 0.2 : 0 }
                Kirigami.Icon { anchors.centerIn: parent; width: 14; height: 14
                                source: entry.model.starred ? "starred-symbolic" : "non-starred-symbolic"; isMask: true; color: entry.ink }
                MouseArea { id: starMouse; anchors.fill: parent; hoverEnabled: true; onClicked: entry.model.starred = !entry.model.starred }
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
        text: panel.history && panel.history.starredOnly ? "Nothing starred" : "Nothing copied yet"
        opacity: 0.6
    }

    Separator {}
    DropdownRow { text: "Clipboard Settings…"; onClicked: panel.settingsRequested() }
}
