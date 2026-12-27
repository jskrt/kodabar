// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The devices dropdown: USB drives, SD cards and the like. Open one (it's mounted first if
// needed), or remove it safely.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: panel

    property string message: ""          // the last problem (e.g. "the device is busy")
    signal done()

    spacing: 6
    width: 300
    implicitWidth: 300

    component Label: Text {
        color: Kirigami.Theme.textColor
        font.family: Kirigami.Theme.defaultFont.family
        font.pointSize: Kirigami.Theme.defaultFont.pointSize
        renderType: Text.NativeRendering
    }
    component MiniButton: Item {
        id: mb
        property string icon
        property string tip
        signal clicked()
        implicitWidth: 30; implicitHeight: 30
        Rectangle { anchors.fill: parent; radius: 15; color: Kirigami.Theme.textColor; opacity: mbMouse.containsMouse ? 0.14 : 0 }
        Kirigami.Icon { anchors.centerIn: parent; width: 16; height: 16; source: mb.icon; isMask: true; color: Kirigami.Theme.textColor }
        MouseArea { id: mbMouse; anchors.fill: parent; hoverEnabled: true; onClicked: mb.clicked() }
    }

    Label {
        Layout.leftMargin: 8
        text: "Devices"
        font.weight: Font.DemiBold
    }
    Repeater {
        model: Devices.devices
        RowLayout {
            id: dev
            required property var modelData
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 4
            spacing: 10
            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 15
                color: Qt.alpha(Kirigami.Theme.textColor, 0.10)
                Kirigami.Icon { anchors.centerIn: parent; width: 16; height: 16; source: dev.modelData.icon; isMask: true; color: Kirigami.Theme.textColor }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Label { Layout.fillWidth: true; text: dev.modelData.label; elide: Text.ElideRight }
                Label {
                    Layout.fillWidth: true
                    text: dev.modelData.size + " · " + (dev.modelData.encrypted ? "Locked" : dev.modelData.mounted ? "Mounted" : "Not mounted")
                    opacity: 0.6
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    elide: Text.ElideRight
                }
            }
            MiniButton { icon: "document-open-folder-symbolic"; onClicked: { Devices.open(dev.modelData.path); panel.done() } }
            MiniButton { icon: "media-eject-symbolic"; onClicked: Devices.safelyRemove(dev.modelData.path) }
        }
    }
    Label {
        visible: Devices.devices.length === 0
        Layout.leftMargin: 8
        text: "No devices"
        opacity: 0.6
    }
    Label {
        visible: panel.message !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        text: panel.message
        wrapMode: Text.Wrap
        color: Kirigami.Theme.negativeTextColor
        font.pointSize: Kirigami.Theme.smallFont.pointSize
    }
}
