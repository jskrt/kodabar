// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// A clickable row in a dropdown, styled like the bar's menus: highlight on hover, an optional
// check mark on the left (the current choice) and a dim note on the right.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: row

    property string text
    property string trailing: ""
    property bool checkable: false      // reserve room for a check mark
    property bool checked: false
    signal clicked()

    Layout.fillWidth: true
    implicitWidth: label.implicitWidth + (checkable ? 26 : 8) + (trailing ? note.implicitWidth + 24 : 8)
    implicitHeight: 28

    Rectangle {
        anchors.fill: parent
        radius: 5
        color: Kirigami.Theme.highlightColor
        opacity: mouse.containsMouse ? 0.9 : 0
    }
    readonly property color ink: mouse.containsMouse ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor

    Text {
        visible: row.checked
        x: 8
        anchors.verticalCenter: parent.verticalCenter
        text: "✓"
        color: row.ink
        font.pointSize: Kirigami.Theme.defaultFont.pointSize
    }
    Text {
        id: label
        x: row.checkable ? 26 : 8
        width: parent.width - x - (row.trailing ? note.implicitWidth + 16 : 8)
        anchors.verticalCenter: parent.verticalCenter
        text: row.text
        elide: Text.ElideRight
        color: row.ink
        font.family: Kirigami.Theme.defaultFont.family
        font.pointSize: Kirigami.Theme.defaultFont.pointSize
        renderType: Text.NativeRendering
    }
    Text {
        id: note
        visible: row.trailing !== ""
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: row.trailing
        color: row.ink
        opacity: 0.6
        font.family: Kirigami.Theme.defaultFont.family
        font.pointSize: Kirigami.Theme.defaultFont.pointSize
        renderType: Text.NativeRendering
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; onClicked: row.clicked() }
}
