// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The bell's dropdown: Do Not Disturb, and your recent notifications (× to dismiss one,
// Clear All for the rest). The popups themselves are Plasma's (its notifications widget runs
// in kodabar, unseen).
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.notificationmanager as NotificationManager

ColumnLayout {
    id: panel

    property var history                 // Main's notifications model (also gives the bell its dot)
    property var settings                // NotificationManager.Settings
    signal settingsRequested()

    readonly property bool dnd: settings && settings.notificationsInhibitedUntil && settings.notificationsInhibitedUntil > new Date()
    function setDnd(on) {
        if (on) {
            const until = new Date()
            until.setFullYear(until.getFullYear() + 1)   // until turned off
            settings.notificationsInhibitedUntil = until
        } else {
            settings.notificationsInhibitedUntil = new Date(NaN)
            settings.revokeApplicationInhibitions()
        }
        settings.save()
    }
    function ago(date) {
        const s = Math.max(0, (Date.now() - date.getTime()) / 1000)
        if (s < 60) return "now"
        if (s < 3600) return Math.floor(s / 60) + " min"
        if (s < 86400) return Math.floor(s / 3600) + " h"
        return Qt.formatDate(date, "MMM d")
    }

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
        Layout.rightMargin: 4
        Label { text: "Do Not Disturb"; font.weight: Font.DemiBold }
        Item { Layout.fillWidth: true }
        PC3.Switch {
            checked: panel.dnd
            onToggled: panel.setDnd(checked)
        }
    }

    Separator {}
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Label { Layout.fillWidth: true; text: "Recent"; opacity: 0.6; font.pointSize: Kirigami.Theme.smallFont.pointSize }
        Label {
            visible: panel.history.count > 0
            text: "Clear All"
            opacity: clearMouse.containsMouse ? 1 : 0.6
            MouseArea { id: clearMouse; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true
                        onClicked: panel.history.clear(NotificationManager.Notifications.ClearExpired) }
        }
    }
    ListView {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, 6 * 52)
        interactive: contentHeight > height
        clip: true
        model: panel.history
        delegate: Item {
            id: note
            required property int index
            required property var model
            width: ListView.view.width
            height: 52
            readonly property bool hot: noteMouse.containsMouse || closeMouse.containsMouse
            Rectangle { anchors.fill: parent; radius: 5; color: Kirigami.Theme.textColor; opacity: note.hot ? 0.08 : 0 }
            RowLayout {
                x: 8
                width: parent.width - 16
                height: parent.height
                spacing: 10
                Kirigami.Icon {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 8
                    source: note.model.applicationIconName || note.model.iconName || "preferences-desktop-notification-bell"
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            Layout.fillWidth: true
                            text: note.model.summary || note.model.applicationName || ""
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Label {
                            text: note.model.created ? panel.ago(note.model.created) : ""
                            opacity: 0.5
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        // the body is rich text: show it as one plain line
                        text: String(note.model.body || "").replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim()
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        opacity: 0.75
                    }
                }
            }
            MouseArea { id: noteMouse; anchors.fill: parent; hoverEnabled: true }
            Item {   // dismiss
                visible: note.hot
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.top: parent.top
                anchors.topMargin: 4
                width: 22; height: 22
                Rectangle { anchors.fill: parent; radius: 11; color: Kirigami.Theme.textColor; opacity: closeMouse.containsMouse ? 0.15 : 0 }
                Kirigami.Icon { anchors.centerIn: parent; width: 12; height: 12; source: "window-close-symbolic"; isMask: true; color: Kirigami.Theme.textColor }
                MouseArea { id: closeMouse; anchors.fill: parent; hoverEnabled: true
                            onClicked: panel.history.close(panel.history.index(note.index, 0)) }
            }
        }
    }
    Label {
        visible: panel.history.count === 0
        Layout.leftMargin: 8
        text: "No notifications"
        opacity: 0.6
    }

    Separator {}
    DropdownRow { text: "Notification Settings…"; onClicked: panel.settingsRequested() }
}
