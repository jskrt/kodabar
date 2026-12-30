// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// A label and/or icon on the bar that opens a menu: pressed opens it (like a menu bar), and
// while any menu is open, moving onto another button switches to its menu.
import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: button

    property string text: ""
    property var icons: []             // more symbolic icons in a row, before the text (status icons)
    property var iconSource: ""
    property bool iconMask: true       // tint a symbolic icon with the text color
    property bool roundIcon: false     // a picture (the user's face): clip to a circle
    property bool bold: false
    property bool open: false          // its menu is showing
    property bool menuActive: false    // some menu is showing (hovering then switches menus)
    readonly property bool hovered: mouse.containsMouse

    signal activated()                 // open / close my menu (left click)
    signal secondary(int button)       // a right or middle click
    signal wheel(int delta, bool vertical)
    signal switchTo()                  // a menu is open elsewhere and the pointer came here

    implicitWidth: row.implicitWidth + 2 * Kirigami.Units.mediumSpacing + 2
    implicitHeight: parent ? parent.height : 30

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 3
        anchors.bottomMargin: 3
        radius: 6
        color: Kirigami.Theme.textColor
        // (Koda motion: hover on the quick spring)
        KodaSpring { id: hoverGlow; preset: "quick"; to: button.open ? 0.16 : (mouse.containsMouse && !button.menuActive ? 0.08 : 0) }
        opacity: hoverGlow.value
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Kirigami.Units.smallSpacing + 2

        Repeater {
            model: button.icons
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(button.height * 0.53); height: width
                source: modelData
                isMask: true
                color: Kirigami.Theme.textColor
            }
        }

        Item {
            visible: button.iconSource !== "" && button.iconSource !== undefined && button.iconSource !== null
            width: visible ? Math.round(button.height * 0.6) : 0
            height: width
            anchors.verticalCenter: parent.verticalCenter
            Kirigami.Icon {
                anchors.fill: parent
                visible: !button.roundIcon
                source: button.iconSource
                isMask: button.iconMask
                color: Kirigami.Theme.textColor
            }
            Image {      // a picture (the user's face), shown clipped to a circle below
                id: faceSrc
                anchors.fill: parent
                visible: false
                source: button.roundIcon ? button.iconSource : ""
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectCrop
            }
            Kirigami.ShadowedTexture {
                anchors.fill: parent
                visible: button.roundIcon
                radius: width / 2
                source: faceSrc
            }
        }
        Text {
            visible: button.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: button.text
            color: Kirigami.Theme.textColor
            font.family: Kirigami.Theme.defaultFont.family
            font.pointSize: Kirigami.Theme.defaultFont.pointSize
            font.weight: button.bold ? Font.Bold : Font.Normal
            renderType: Text.NativeRendering
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: m => { if (m.button === Qt.LeftButton) button.activated(); else button.secondary(m.button) }
        onWheel: w => button.wheel(w.angleDelta.y || w.angleDelta.x, w.angleDelta.y !== 0)
        onContainsMouseChanged: if (containsMouse && button.menuActive && !button.open) button.switchTo()
    }
}
