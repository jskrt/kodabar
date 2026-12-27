// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// A slider row: an icon button (mute), Plasma's slider (drag, click or scroll), and an optional
// arrow that opens more.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3

RowLayout {
    id: sr
    property string icon
    readonly property bool dragging: slider.pressed
    property real value: 0
    property bool expandable: false
    property bool expandedNow: false
    signal moved(real v)
    signal iconClicked()
    signal expandClicked()
    Layout.fillWidth: true
    spacing: 8
    opacity: enabled ? 1 : 0.5

    Rectangle {
        Layout.preferredWidth: 32; Layout.preferredHeight: 32
        radius: 16
        color: Qt.alpha(Kirigami.Theme.textColor, iconMouse.containsMouse ? 0.14 : 0)
        Kirigami.Icon { anchors.centerIn: parent; width: 18; height: 18; source: sr.icon; isMask: true; color: Kirigami.Theme.textColor }
        MouseArea { id: iconMouse; anchors.fill: parent; hoverEnabled: true; onClicked: sr.iconClicked() }
    }
    // Plasma's own slider, so it looks like the ones in the tray's popups (and follows the theme)
    PC3.Slider {
        id: slider
        Layout.fillWidth: true
        from: 0
        to: 1
        stepSize: 0.01
        wheelEnabled: true
        onMoved: sr.moved(value)
        // follow the real level, except while being dragged
        Binding on value { value: sr.value; when: !slider.pressed; restoreMode: Binding.RestoreNone }
    }
    Rectangle {
        visible: sr.expandable
        Layout.preferredWidth: 32; Layout.preferredHeight: 32
        radius: 16
        color: sr.expandedNow ? Qt.alpha(Kirigami.Theme.textColor, 0.18) : Qt.alpha(Kirigami.Theme.textColor, expMouse.containsMouse ? 0.14 : 0)
        Kirigami.Icon {
            anchors.centerIn: parent; width: 16; height: 16
            source: "pan-end-symbolic"; isMask: true; color: Kirigami.Theme.textColor
            rotation: sr.expandedNow ? 90 : 0
            Behavior on rotation { NumberAnimation { duration: 120 } }
        }
        MouseArea { id: expMouse; anchors.fill: parent; hoverEnabled: true; onClicked: sr.expandClicked() }
    }
}
