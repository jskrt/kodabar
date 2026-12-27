// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The sound dropdown, in two tabs:
//   Output: the overall volume and the output device, then each app: its volume, and its media
//           controls when it's a player (several apps playing = several rows with controls)
//   Input:  the microphone's level and the input device, then which apps are using it
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.volume as PA
import org.kde.plasma.private.mpris as Mpris

ColumnLayout {
    id: vol

    // the output side is shared with the volume keys' dropdown (Main's `volume`), so changes made
    // here don't also pop that one up
    property var output
    property var players                 // Main's Mpris2Model, for what's playing
    property int playerCount: 0
    property var recorders               // Main's SourceOutputModel (apps using the microphone)
    property bool shown: false
    property string tab: "output"        // "output" | "input"
    signal settingsRequested()
    signal done()
    onShownChanged: if (shown) tab = "output"

    readonly property var source: PA.PreferredDevice.source
    readonly property real normal: 65536   // PulseAudio's 100%
    readonly property real micLevel: source ? source.volume / normal : 0
    readonly property bool micMuted: source ? source.muted : true
    readonly property bool playing: players && players.currentPlayer !== null && players.currentPlayer.track !== ""

    function percent(level, muted) { return muted || Math.round(level * 100) === 0 ? "Muted" : Math.round(level * 100) + "%" }
    function levelIcon(level, muted, mic) {
        const base = mic ? "microphone-sensitivity-" : "audio-volume-"
        return base + (muted || Math.round(level * 100) === 0 ? "muted" : level < 0.34 ? "low" : level < 0.67 ? "medium" : "high") + "-symbolic"
    }

    PA.SinkInputModel { id: streams }
    PA.SourceModel { id: sources }

    spacing: 6
    width: 300
    implicitWidth: 300

    component Label: Text {
        color: Kirigami.Theme.textColor
        font.family: Kirigami.Theme.defaultFont.family
        font.pointSize: Kirigami.Theme.defaultFont.pointSize
        renderType: Text.NativeRendering
    }
    component Small: Label {
        opacity: 0.6
        font.pointSize: Kirigami.Theme.smallFont.pointSize
    }
    component Heading: RowLayout {
        property alias text: title.text
        property string value: ""
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Label { id: title; Layout.fillWidth: true; font.weight: Font.DemiBold }
        Label { text: parent.value; opacity: 0.6 }
    }
    component Separator: Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.bottomMargin: 2
        height: 1
        color: Kirigami.Theme.textColor
        opacity: 0.10
    }

    // The apps using a side (playing, or recording), ONE row per app: an app's streams (a browser
    // makes one per tab) are grouped, and its slider and mute act on all of them. Each row: icon,
    // name, what it's playing (the media player's track when it's that app), level and slider.
    // A titled section of app levels, on a lightly shaded card
    component AppSection: ColumnLayout {
        id: section
        property alias model: apps.model
        property alias mic: apps.mic
        property alias showLevels: apps.showLevels
        property alias players: apps.players
        property string title
        property string empty
        Layout.fillWidth: true
        spacing: 4
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Label { text: section.title; font.weight: Font.DemiBold }
        }
        Item {
            Layout.fillWidth: true
            implicitHeight: apps.count > 0 ? apps.implicitHeight + 12 : emptyLabel.implicitHeight + 12
            Rectangle {
                anchors.fill: parent
                radius: 8
                color: Kirigami.Theme.textColor
                opacity: 0.05
            }
            AppList {
                id: apps
                visible: count > 0
                x: 0
                y: 6
                width: parent.width
            }
            Small {
                id: emptyLabel
                visible: apps.count === 0
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                text: section.empty
            }
        }
    }

    component AppList: ColumnLayout {
        id: list
        property var model                       // a stream model (SinkInputModel / SourceOutputModel)
        property var players: null               // media players (Mpris2Model): their controls go on their app's row
        property bool mic: false
        property bool showLevels: true           // a level and slider per app (else just who's using it)
        readonly property int count: groups.length
        property var groups: []                  // [{ key, members: [stream entries], player }]
        Layout.fillWidth: true
        spacing: 8

        // one entry per stream (real ones only: not loopbacks or level meters)
        Instantiator {
            id: entries
            model: list.model
            delegate: QtObject {
                required property var model
                readonly property bool real: !model.VirtualStream && model.HasVolume !== false
                readonly property var stream: model.PulseObject
                readonly property real volume: model.Volume / vol.normal
                readonly property bool muted: model.Muted
                readonly property string name: model.Name || ""
                readonly property string icon: model.IconName || ""
                readonly property string app: model.Client && model.Client.name ? model.Client.name
                                             : (model.Properties && model.Properties["application.name"]) || model.Name || ""
                readonly property string binary: model.Properties ? String(model.Properties["application.process.binary"] || "") : ""
                readonly property string pid: model.Properties ? String(model.Properties["application.process.id"] || "") : ""
            }
            onObjectAdded: Qt.callLater(list.regroup)
            onObjectRemoved: Qt.callLater(list.regroup)
        }
        // one entry per media player (not the "whichever is playing" row)
        Instantiator {
            id: playerEntries
            model: list.players
            delegate: QtObject {
                required property var model
                readonly property bool real: !model.isMultiplexer
                readonly property var player: model.container
                readonly property string identity: model.identity || ""
                readonly property string desktopEntry: model.desktopEntry || ""
                readonly property string pid: String(model.kdePid || (model.container ? model.container.instancePid : "") || "")
            }
            onObjectAdded: Qt.callLater(list.regroup)
            onObjectRemoved: Qt.callLater(list.regroup)
        }
        // does this player belong to the app with these streams? (same process, or same name)
        function belongs(p, app, members) {
            const id = p.identity.toLowerCase(), de = p.desktopEntry.toLowerCase(), a = app.toLowerCase()
            for (const m of members) {
                const bin = m.binary.toLowerCase()
                if (p.pid && m.pid && p.pid === m.pid) return true
                if (de && bin && (de === bin || de.endsWith("." + bin))) return true
                if (bin && id.indexOf(bin) >= 0) return true
            }
            return (a && id.indexOf(a) >= 0) || (de && (de === a || de.endsWith("." + a)))
        }
        function regroup() {
            const byApp = {}, order = []
            for (let k = 0; k < entries.count; ++k) {
                const e = entries.objectAt(k)
                if (!e || !e.real) continue
                if (!byApp[e.app]) { byApp[e.app] = []; order.push(e.app) }
                byApp[e.app].push(e)
            }
            const out = order.map(a => ({ key: a, members: byApp[a], player: null }))
            if (!list.mic) {
                for (let k = 0; k < playerEntries.count; ++k) {
                    const p = playerEntries.objectAt(k)
                    if (!p || !p.real || !p.player) continue
                    const g = out.find(g => !g.player && list.belongs(p, g.key, g.members))
                    if (g) g.player = p.player
                    else out.push({ key: p.identity, members: [], player: p.player })   // e.g. paused: no sound right now
                }
            }
            groups = out
        }

        Repeater {
            model: list.groups
            ColumnLayout {
                id: row
                required property var modelData
                readonly property var members: modelData.members
                readonly property var player: modelData.player
                readonly property bool hasSound: members.length > 0
                readonly property string appName: modelData.key
                readonly property real level: hasSound ? Math.max.apply(null, members.map(m => m.volume)) : 0
                readonly property bool muted: hasSound && members.every(m => m.muted)
                readonly property string icon: members.map(m => m.icon).find(i => i)
                                               || (player && player.iconName) || "applications-multimedia"
                readonly property bool playing: player !== null && player.playbackStatus === Mpris.PlaybackStatus.Playing
                // what it's playing: its player's track (and artist), else a stream's own name when
                // it says more than "Player" / "Playback"
                readonly property string detail: {
                    if (player && player.track) return player.track + (player.artist ? " — " + player.artist : "")
                    const generic = /^(player|playback|audio ?stream|output|recording|record|input)$/i
                    const named = members.map(m => m.name).filter(n => n && n !== appName && !generic.test(n))
                    return named.length === 1 ? named[0] : ""
                }
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 6
                    spacing: 8
                    Kirigami.Icon {
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        source: row.icon
                        fallback: "applications-multimedia"
                    }
                    // the app's name and what it's playing (click: bring the player forward)
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: names.implicitHeight
                        ColumnLayout {
                            id: names
                            width: parent.width
                            spacing: 0
                            Label { Layout.fillWidth: true; text: row.appName; elide: Text.ElideRight }
                            Small {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: row.detail
                                elide: Text.ElideRight
                                opacity: 0.55
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: row.player !== null && row.player.canRaise
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: { row.player.Raise(); vol.done() }
                        }
                    }
                    // its media controls, when it's a media player
                    Row {
                        visible: row.player !== null
                        spacing: 0
                        MiniButton {
                            icon: "media-skip-backward-symbolic"
                            enabled: row.player !== null && row.player.canGoPrevious
                            onClicked: row.player.Previous()
                        }
                        MiniButton {
                            icon: row.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                            enabled: row.player !== null && (row.playing ? row.player.canPause : row.player.canPlay)
                            onClicked: row.player.PlayPause()
                        }
                        MiniButton {
                            icon: "media-skip-forward-symbolic"
                            enabled: row.player !== null && row.player.canGoNext
                            onClicked: row.player.Next()
                        }
                    }
                    Small { visible: list.showLevels && row.hasSound && row.player === null; text: vol.percent(row.level, row.muted) }
                }
                SliderRow {
                    visible: list.showLevels && row.hasSound
                    Layout.leftMargin: 2
                    Layout.rightMargin: 8
                    icon: vol.levelIcon(row.level, row.muted, list.mic)
                    value: row.muted ? 0 : Math.min(1, row.level)
                    onIconClicked: { const m = !row.muted; for (const e of row.members) e.stream.muted = m }
                    // all the way down = muted (no 0%)
                    onMoved: v => {
                        const mute = Math.round(v * 100) === 0
                        for (const e of row.members) {
                            if (mute) { e.stream.muted = true; continue }
                            e.stream.volume = Math.round(v * vol.normal)
                            if (e.stream.muted) e.stream.muted = false
                        }
                    }
                }
            }
        }
    }

    // a small round button (media controls on an app's row)
    component MiniButton: Item {
        id: mb
        property string icon
        signal clicked()
        implicitWidth: 28; implicitHeight: 28
        opacity: enabled ? 1 : 0.3
        Rectangle { anchors.fill: parent; radius: 14; color: Kirigami.Theme.textColor; opacity: mbMouse.containsMouse ? 0.14 : 0 }
        Kirigami.Icon { anchors.centerIn: parent; width: 16; height: 16; source: mb.icon; isMask: true; color: Kirigami.Theme.textColor }
        MouseArea { id: mbMouse; anchors.fill: parent; hoverEnabled: true; enabled: mb.enabled; onClicked: mb.clicked() }
    }

    // ---- the tabs ----
    Row {
        Layout.alignment: Qt.AlignHCenter
        spacing: 2
        Repeater {
            model: [["output", "Output"], ["input", "Input"]]
            Item {
                required property var modelData
                readonly property bool current: vol.tab === modelData[0]
                width: tabLabel.implicitWidth + 28
                height: 26
                Rectangle { anchors.fill: parent; radius: 13; color: Kirigami.Theme.textColor
                            opacity: parent.current ? 0.16 : (tabMouse.containsMouse ? 0.08 : 0) }
                Label { id: tabLabel; anchors.centerIn: parent; text: parent.modelData[1]; opacity: parent.current ? 1 : 0.7 }
                MouseArea { id: tabMouse; anchors.fill: parent; hoverEnabled: true; onClicked: vol.tab = parent.modelData[0] }
            }
        }
    }

    // ================= Output =================
    ColumnLayout {
        visible: vol.tab === "output"
        Layout.fillWidth: true
        spacing: 6

        // the overall volume, and the device it goes to
        Heading { text: "Overall"; value: vol.percent(vol.output.level, vol.output.muted) }
        SliderRow {
            Layout.leftMargin: 2
            Layout.rightMargin: 8
            enabled: vol.output.sink !== null
            icon: vol.output.icon
            value: vol.output.muted ? 0 : vol.output.level
            onIconClicked: vol.output.toggleMute()
            onMoved: v => vol.output.set(v)
        }
        Small { Layout.leftMargin: 8; Layout.topMargin: 2; text: "Device" }
        Repeater {
            model: PA.SinkModel {}
            DropdownRow {
                required property var model
                text: model.Description
                checkable: true
                checked: model.Default
                onClicked: model.PulseObject.default = true
            }
        }

        Separator {}

        // each app's volume
        AppSection {
            title: "Apps"
            empty: "No apps are playing sound"
            model: streams
            players: vol.players
        }
    }

    // ================= Input =================
    ColumnLayout {
        visible: vol.tab === "input"
        Layout.fillWidth: true
        spacing: 6

        // the microphone's level, and which microphone
        Heading { text: "Microphone Level"; value: vol.source ? vol.percent(vol.micLevel, vol.micMuted) : "" }
        SliderRow {
            Layout.leftMargin: 2
            Layout.rightMargin: 8
            enabled: vol.source !== null
            icon: vol.levelIcon(vol.micLevel, vol.micMuted, true)
            value: vol.micMuted ? 0 : vol.micLevel
            // off (muted or at 0%): on at 100%; otherwise: mute
            onIconClicked: {
                if (!vol.source) return
                if (vol.micMuted || Math.round(vol.micLevel * 100) === 0) {
                    vol.source.volume = vol.normal
                    vol.source.muted = false
                } else {
                    vol.source.muted = true
                }
            }
            // all the way down = muted (the level stays, for unmuting); there's no 0%
            onMoved: v => {
                if (!vol.source) return
                if (Math.round(v * 100) === 0) { vol.source.muted = true; return }
                vol.source.volume = Math.round(v * vol.normal)
                if (vol.source.muted) vol.source.muted = false
            }
        }
        Small { Layout.leftMargin: 8; Layout.topMargin: 2; text: "Device" }
        Repeater {
            model: sources
            DropdownRow {
                required property var model
                text: model.Description
                checkable: true
                checked: model.Default
                onClicked: model.PulseObject.default = true
            }
        }

        Separator {}

        // which apps are using it
        AppSection {
            title: "Apps"
            empty: "No apps are using the microphone"
            model: vol.recorders
            mic: true
            showLevels: false
        }
    }

    Separator {}
    DropdownRow { text: "Sound Settings…"; onClicked: vol.settingsRequested() }
}
