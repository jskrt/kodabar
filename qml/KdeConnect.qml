// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The KDE Connect dropdown: your phones (paired and in reach) with their battery, and what you
// can do with each: ring it, send it files or the clipboard, browse its files. Loaded through a
// Loader: without KDE Connect installed this file doesn't load, and the bar shows no phone icon.
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs as QtDialogs
import org.kde.kirigami as Kirigami
import org.kde.kdeconnect as KDEConnect

ColumnLayout {
    id: panel

    readonly property int count: phones.count     // phones in reach (the bar shows its icon when > 0)
    signal done()
    signal settingsRequested()

    KDEConnect.DevicesModel {
        id: phones
        displayFilter: KDEConnect.DevicesModel.Paired | KDEConnect.DevicesModel.Reachable
    }

    spacing: 6
    width: 300
    implicitWidth: 300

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
    component ActionButton: Item {
        id: ab
        property string icon
        property string text
        signal clicked()
        Layout.fillWidth: true
        implicitHeight: 52
        opacity: enabled ? 1 : 0.35
        Rectangle { anchors.fill: parent; radius: 8; color: Kirigami.Theme.textColor; opacity: abMouse.containsMouse ? 0.12 : 0.06 }
        Column {
            anchors.centerIn: parent
            spacing: 4
            Kirigami.Icon { anchors.horizontalCenter: parent.horizontalCenter; width: 18; height: 18; source: ab.icon; isMask: true; color: Kirigami.Theme.textColor }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: ab.text; font.pointSize: Kirigami.Theme.smallFont.pointSize }
        }
        MouseArea { id: abMouse; anchors.fill: parent; hoverEnabled: true; enabled: ab.enabled; onClicked: ab.clicked() }
    }

    Label {
        Layout.leftMargin: 8
        text: "KDE Connect"
        font.weight: Font.DemiBold
    }

    Repeater {
        model: phones
        ColumnLayout {
            id: phone
            required property var model
            readonly property var device: KDEConnect.DeviceDbusInterfaceFactory.create(model.deviceId)
            Layout.fillWidth: true
            spacing: 6

            // what this phone can do (each plugin, when it's on, on both ends)
            KDEConnect.PluginChecker { id: hasBattery; pluginName: "battery"; device: phone.device }
            KDEConnect.PluginChecker { id: hasRing; pluginName: "findmyphone"; device: phone.device }
            KDEConnect.PluginChecker { id: hasShare; pluginName: "share"; device: phone.device }
            KDEConnect.PluginChecker { id: hasClipboard; pluginName: "clipboard"; device: phone.device }
            KDEConnect.PluginChecker { id: hasFiles; pluginName: "sftp"; device: phone.device }
            readonly property var battery: hasBattery.available ? KDEConnect.DeviceBatteryDbusInterfaceFactory.create(model.deviceId) : null
            readonly property var ring: hasRing.available ? KDEConnect.FindMyPhoneDbusInterfaceFactory.create(model.deviceId) : null
            readonly property var share: hasShare.available ? KDEConnect.ShareDbusInterfaceFactory.create(model.deviceId) : null
            readonly property var clipboard: hasClipboard.available ? KDEConnect.ClipboardDbusInterfaceFactory.create(model.deviceId) : null
            readonly property var files: hasFiles.available ? KDEConnect.SftpDbusInterfaceFactory.create(model.deviceId) : null

            // the phone: icon, name, battery
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                spacing: 10
                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 15
                    color: Kirigami.Theme.highlightColor
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 16; height: 16
                        source: phone.model.iconName ? phone.model.iconName + "-symbolic" : "smartphone-symbolic"
                        fallback: "smartphone-symbolic"
                        isMask: true
                        color: Kirigami.Theme.highlightedTextColor
                    }
                }
                Label { Layout.fillWidth: true; text: phone.model.name; elide: Text.ElideRight }
                Label {
                    visible: phone.battery !== null && phone.battery.charge >= 0
                    text: phone.battery ? phone.battery.charge + "%" + (phone.battery.isCharging ? " ⚡" : "") : ""
                    opacity: 0.6
                }
            }

            // what to do with it
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                spacing: 6
                ActionButton {
                    icon: "irc-voice"
                    text: "Ring"
                    enabled: phone.ring !== null
                    onClicked: phone.ring.ring()
                }
                ActionButton {
                    icon: "document-send-symbolic"
                    text: "Send File"
                    enabled: phone.share !== null
                    onClicked: { fileDialog.open() }
                }
                ActionButton {
                    icon: "edit-paste-symbolic"
                    text: "Clipboard"
                    enabled: phone.clipboard !== null
                    onClicked: phone.clipboard.sendClipboard()
                }
                ActionButton {
                    icon: "folder-open-symbolic"
                    text: "Browse"
                    enabled: phone.files !== null
                    onClicked: { phone.files.startBrowsing(); panel.done() }
                }
            }
            QtDialogs.FileDialog {
                id: fileDialog
                title: "Send to " + phone.model.name
                fileMode: QtDialogs.FileDialog.OpenFiles
                onAccepted: if (phone.share) phone.share.shareUrls(selectedFiles)
            }
        }
    }
    Label {
        visible: phones.count === 0
        Layout.leftMargin: 8
        text: "No phones in reach"
        opacity: 0.6
    }

    Separator {}
    DropdownRow { text: "KDE Connect Settings…"; onClicked: panel.settingsRequested() }
}
