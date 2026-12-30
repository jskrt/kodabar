// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// kodabar: the top bar, one pane of glass across the screen.
//
//   left:  your photo (the system menu: you, the system, the session), the active app's name (its own small menu: hide, quit),
//          then the app's menus (File, Edit, …) as it publishes them over D-Bus
//   right: status items (each kodabar's own: clipboard, weather, Bluetooth, Wi-Fi, brightness,
//          volume, battery, notifications) and the clock
//
// The window covers the whole screen but only the glass is drawn, blurred and clickable; menus
// open inside it. While a menu is open the rest of the window catches clicks, so clicking
// anywhere else closes it (like any menu).
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ksvg as KSvg
import org.kde.taskmanager as TaskManager
import org.kde.plasma.private.sessions as Sessions
import org.kde.plasma.private.kicker as Kicker
import org.kde.plasma.private.volume as PA
import org.kde.plasma.networkmanagement as PlasmaNM
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.clipboard as Klipper
import org.kde.notificationmanager as NotificationManager
import org.kde.plasma.private.mpris as Mpris

Window {
    id: win
    color: "transparent"
    title: "kodabar"

    readonly property int barH: Bar.height
    // floating: the bar is a long rounded pill, `barGap` from the top and sides (else a strip along
    // the top); menus and dropdowns hang from its bottom edge, `barBottom`
    readonly property int barGap: { Bar.revision; return Bar.gap }
    readonly property int barBottom: barGap + barH
    readonly property int barRadius: barGap > 0 ? 11 : 0
    // one bar per screen: this one's screen, and whether it's the primary screen's (that one takes
    // the shortcuts, the volume / brightness keys' slider, and the devices popup)
    property string screenName: ""
    property bool primary: true
    // the same glass as the dock (searchdock): its color, its opacity setting, its faint edge
    readonly property color glassColor: Qt.alpha(Bar.glassBase, Bar.glassOpacity)

    // ---- the active window ------------------------------------------------------------------
    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByScreen: false
        filterByVirtualDesktop: false
        filterByActivity: false
        onActiveTaskChanged: win.updateActive()
        onDataChanged: win.updateActive()
    }
    property var activeIndex: null

    // ---- full screen: the bar steps aside, and comes back from the top edge ----------------------
    // (while the active window is full screen, the bar sits above it, slid out of sight, with a
    // thin strip along the top edge that brings it back; it leaves again when the pointer does)
    property bool fullScreen: false
    property bool revealed: false
    // Auto-hide (General/autoHide, on by default), like the dock: always out of sight until the
    // pointer touches the top edge, floating over the windows (no space kept for it)
    readonly property bool autoHide: setting("General/autoHide", true)
    readonly property bool barHidden: (fullScreen || autoHide) && !revealed && !(menuOpen && !frameMenuOpen) && !(autoHide && Bar.holdShown)
    // a menu opened from a window's title bar (kodaframe), and where that title bar's menu names are
    readonly property bool frameMenuOpen: openKey.startsWith("frame:")
    property var frameMenus: []
    property var frameTarget: ["", ""]
    // the app's menus on the bar too (they're in the windows' title bars with kodaframe)
    readonly property bool menusInBar: setting("General/menusInBar", false)
    onFullScreenChanged: {
        revealed = false
        Bar.setAboveFullScreen(win, fullScreen)
        Qt.callLater(updateRegions)
    }
    onBarHiddenChanged: Qt.callLater(updateRegions)
    onMenuOpenChanged: {
        if (!menuOpen && (fullScreen || autoHide)) barHideTimer.restart()
        if (!menuOpen && keyboardMenus) { keyboardMenus = false; Bar.setKeyboard(win, false) }   // (menus from the keyboard: give it back)
    }
    Timer { id: revealTest; interval: 3000; onTriggered: barHideTimer.restart() }
    // (logging in / unlocking: shown for a moment, then it hides as usual)
    Connections {
        target: Bar
        function onPeekRequested(milliseconds) {
            if (!win.autoHide) return
            win.revealed = true
            peekTimer.interval = milliseconds
            peekTimer.restart()
        }
    }
    Connections {
        target: Bar
        function onWindowMenuRequested(service, path, menus, index) {
            const m = menus[index]
            if (!m) return
            const sx = win.screen ? win.screen.virtualX : 0, sy = win.screen ? win.screen.virtualY : 0
            if (m.x < sx || m.x >= sx + win.width || m.y < sy || m.y >= sy + win.height) return   // another screen's bar
            if (win.openKey === "frame:" + m.id) { win.closeMenus(); return }   // its name clicked again
            win.frameTarget = [service, path]
            win.frameMenus = menus.map(r => ({ id: r.id, x: r.x - sx, y: r.y - sy, w: r.w, h: r.h }))
            win.openFrameMenu(index)
        }
    }
    function openFrameMenu(index) {
        const m = frameMenus[index]
        if (!m || openKey === "frame:" + m.id) return
        closeMenus()
        // (that window's menus, whichever app the bar was showing)
        AppMenu.setTarget(frameTarget[0], frameTarget[1])
        pendingTarget = null
        openKey = "frame:" + m.id
        menuSource = AppMenu
        levels = [{ items: AppMenu.children(m.id), x: m.x, y: m.y + m.h + 2, dbusId: m.id, showIcons: false, highlighted: -1 }]
        AppMenu.opened(m.id)
    }
    // 0: just starting, 1: landed; on the "bouncy" spring, as the dock (Koda motion: MOTION.md)
    KodaSpring { id: arrivalSpring; preset: "bouncy"; response: 0.6; dampingRatio: 0.92; to: 1; initial: Bar.waitingToArrive ? 0 : 1 }
    readonly property real arrival: arrivalSpring.value
    readonly property real arrivalScale: 1 + 0.8 * (1 - arrival)
    function arrive() {
        arrivalSpring.snap(0)
        arrivalSpring.go()
    }
    onArrivalChanged: updateRegions()
    Connections {
        target: Bar
        // (arriving with the dock, in step: together in, the same 3 s up, then hidden after the
        // dock's delay; after that each comes and goes on its own)
        function onArriveRequested() {
            win.arrive()
            if (!win.autoHide) return
            win.revealed = true
            peekTimer.interval = 3000
            peekTimer.restart()
        }
    }
    Timer { id: peekTimer; onTriggered: barHideTimer.restart() }   // (after the same delay as the dock)
    Timer {
        id: barHideTimer
        interval: Math.max(100, Bar.hideDelay)     // (the dock's)
        onTriggered: if (!barHover.hovered && !win.menuOpen) win.revealed = false
    }
    property string appName: ""
    property string appId: ""
    property var pendingTarget: null        // the menu target, held back while a menu is open

    function role(i, r) { return tasks.data(i, r) }
    function updateActive() {
        const i = tasks.activeTask
        if (!i || !i.valid) {
            // keep the last app while a menu or popup of ours is open (a popup can take the
            // focus); otherwise the desktop has no menus. (Decided a moment later: KWin reports
            // "nothing active" a little before Qt reports one of our popups active.)
            noActiveTimer.restart()
            return
        }
        noActiveTimer.stop()
        activeIndex = i
        // full screen on this bar's screen (a full-screen window elsewhere leaves this bar alone)
        const sg = role(i, TaskManager.AbstractTasksModel.ScreenGeometry)
        fullScreen = role(i, TaskManager.AbstractTasksModel.IsFullScreen) === true
                     && (!sg || (sg.x === win.screen.virtualX && sg.y === win.screen.virtualY))
        appName = role(i, TaskManager.AbstractTasksModel.AppName) || role(i, Qt.DisplayRole) || ""
        appId = role(i, TaskManager.AbstractTasksModel.AppId) || ""
        setTarget(role(i, TaskManager.AbstractTasksModel.ApplicationMenuServiceName) || "",
                  role(i, TaskManager.AbstractTasksModel.ApplicationMenuObjectPath) || "")
    }
    Timer {
        id: noActiveTimer
        interval: 150
        onTriggered: {
            const i = tasks.activeTask
            if ((i && i.valid) || win.levels.length || Qt.application.state === Qt.ApplicationActive) return
            win.appName = ""; win.appId = ""; win.activeIndex = null; win.fullScreen = false
            win.setTarget("", "")
        }
    }
    function setTarget(service, path) {
        if (levels.length) { pendingTarget = [service, path]; return }
        AppMenu.setTarget(service, path)
    }

    Sessions.SessionManagement { id: session }

    // ---- settings (~/.config/kodabarrc) -------------------------------------------------------
    function setting(key, fallback) { Bar.revision; return Bar.setting(key, fallback) }
    function item(key) { return setting("Items/" + key, true) }
    function openSettings() {
        closeMenus()
        Bar.openSettingsWindow()   // (its own process: an ordinary app window)
    }
    PlasmaNM.ConnectionIcon { id: networkIcon }
    // the clipboard history (Klipper runs in kodabar while this exists: keep it for the whole run)
    Klipper.HistoryModel { id: clipboardHistory }

    // ---- media players (MPRIS) ----------------------------------------------------------------
    Mpris.Mpris2Model {
        id: mpris
        property int count: 0
        function recount() { count = rowCount() }
        onRowsInserted: recount()
        onRowsRemoved: recount()
        onModelReset: recount()
        Component.onCompleted: recount()
    }
    readonly property var mediaPlayer: mpris.currentPlayer

    // ---- notifications ------------------------------------------------------------------------
    // The popups are Plasma's: its notifications widget runs here, loaded but never shown.
    property Item notificationsWidget: null
    NotificationManager.Notifications {
        id: notificationHistory
        showNotifications: true
        showJobs: false
        showExpired: true
        showDismissed: true
        sortMode: NotificationManager.Notifications.SortByDate
        groupMode: NotificationManager.Notifications.GroupDisabled
    }
    NotificationManager.Settings { id: notificationSettings }
    Klipper.KlipperInterface { id: klipperInterface }   // (for its settings dialog)

    // ---- the weather: Open-Meteo (open-meteo.com: free, no account; gets only the coordinates) --
    // The place and its coordinates are in ~/.config/kodabarrc [Weather]. Without coordinates yet,
    // they're looked up once through Plasma's weather service (the place Plasma's widget used).
    QtObject {
        id: weather
        readonly property var station: { Bar.revision; return Bar.weatherStation() }
        readonly property string place: station.place ? station.place.split(",")[0] : ""
        readonly property real lat: Number(win.setting("Weather/latitude", "nan"))
        readonly property real lon: Number(win.setting("Weather/longitude", "nan"))
        readonly property bool located: !isNaN(lat) && !isNaN(lon)
        readonly property bool imperial: Qt.locale().measurementSystem === Locale.ImperialUSSystem
        property var forecast: null
        readonly property bool ready: forecast !== null && forecast.current !== undefined
        readonly property var cur: ready ? forecast.current : ({})

        // WMO weather codes -> description and icon (day / night)
        function describe(code, isDay) {
            const n = isDay ? "" : "-night"
            if (code === 0) return ["Clear", isDay ? "weather-clear" : "weather-clear-night"]
            if (code === 1) return ["Mostly clear", "weather-few-clouds" + n]
            if (code === 2) return ["Partly cloudy", "weather-clouds" + n]
            if (code === 3) return ["Overcast", "weather-overcast"]
            if (code === 45 || code === 48) return ["Fog", "weather-fog"]
            if (code >= 51 && code <= 55) return ["Drizzle", "weather-showers-scattered" + (isDay ? "" : "-night")]
            if (code === 56 || code === 57 || code === 66 || code === 67) return ["Freezing rain", "weather-freezing-rain"]
            if (code === 61 || code === 63) return ["Rain", "weather-showers"]
            if (code === 65) return ["Heavy rain", "weather-showers"]
            if (code >= 71 && code <= 75) return ["Snow", "weather-snow"]
            if (code === 77) return ["Snow grains", "weather-snow-scattered"]
            if (code >= 80 && code <= 82) return ["Showers", isDay ? "weather-showers-scattered" : "weather-showers-scattered-night"]
            if (code === 85 || code === 86) return ["Snow showers", "weather-snow-scattered"]
            if (code >= 95) return ["Thunderstorm", "weather-storm"]
            return ["", "weather-none-available"]
        }
        function deg(v) { return Math.round(v) + "°" }
        function compass(d) { return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][Math.round(((d % 360) + 360) % 360 / 45) % 8] }
        // a day of the forecast (Unix time of its midnight, there) as a date here, for its weekday
        function day(t) {
            const off = forecast ? forecast.utc_offset_seconds : 0
            return new Date((t + off) * 1000 + new Date().getTimezoneOffset() * 60000)
        }

        readonly property string temperature: ready ? deg(cur.temperature_2m) + (imperial ? "F" : "C") : ""
        readonly property string short: ready ? deg(cur.temperature_2m) : ""
        readonly property string summary: ready ? describe(cur.weather_code, cur.is_day === 1)[0] : ""
        readonly property string icon: ready ? describe(cur.weather_code, cur.is_day === 1)[1] : "weather-none-available"
        readonly property string humidity: ready ? "Humidity " + Math.round(cur.relative_humidity_2m) + "%" : ""
        readonly property string wind: ready ? "Wind " + Math.round(cur.wind_speed_10m) + (imperial ? " mph " : " km/h ") + compass(cur.wind_direction_10m) : ""
        // days: { day, icon, summary, high, low, precip }
        readonly property var days: {
            if (!ready) return []
            const d = forecast.daily, out = []
            for (let i = 0; i < d.time.length; ++i) {
                const w = describe(d.weather_code[i], true)
                out.push({ day: i === 0 ? "Today" : Qt.formatDate(day(d.time[i]), "ddd"), icon: w[1], summary: w[0],
                           high: deg(d.temperature_2m_max[i]), low: deg(d.temperature_2m_min[i]),
                           highValue: d.temperature_2m_max[i], lowValue: d.temperature_2m_min[i],
                           precip: d.precipitation_probability_max[i] || 0 })
            }
            return out
        }
        // the next 24 hours, from this one: { time, icon, temp, precip }
        readonly property var hours: {
            if (!ready) return []
            const h = forecast.hourly, out = []
            const now = new Date(); now.setMinutes(0, 0, 0)
            const use24h = win.setting("Clock/use24h", false)
            for (let i = 0; i < h.time.length && out.length < 24; ++i) {
                const t = new Date(h.time[i] * 1000)   // (Unix time: shown in this computer's time)
                if (t < now) continue
                out.push({ time: out.length === 0 ? "Now" : Qt.formatTime(t, use24h ? "HH:mm" : "h AP"),
                           icon: describe(h.weather_code[i], h.is_day[i] === 1)[1],
                           temp: deg(h.temperature_2m[i]), precip: h.precipitation_probability[i] || 0 })
            }
            return out
        }
        readonly property string todayRange: days.length ? "H " + days[0].high + "  L " + days[0].low : ""
        readonly property string credit: "Weather data by Open-Meteo"
        readonly property string creditUrl: "https://open-meteo.com/"

        function fetch() {
            if (!located) return
            const url = "https://api.open-meteo.com/v1/forecast?latitude=" + lat.toFixed(4) + "&longitude=" + lon.toFixed(4)
                + "&current=temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m,wind_direction_10m,is_day"
                + "&hourly=temperature_2m,precipitation_probability,weather_code,is_day"
                + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
                + "&forecast_days=10&timezone=auto&timeformat=unixtime"
                + (imperial ? "&temperature_unit=fahrenheit&wind_speed_unit=mph" : "")
            const xhr = new XMLHttpRequest()
            xhr.onreadystatechange = () => {
                if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200) return
                try { weather.forecast = JSON.parse(xhr.responseText) } catch (e) {}
            }
            xhr.open("GET", url)
            xhr.send()
        }
        onLocatedChanged: fetch()
        onLatChanged: Qt.callLater(fetch)   // a new place (settings)
        onLonChanged: Qt.callLater(fetch)
    }
    Timer {
        interval: 30 * 60 * 1000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: weather.fetch()
    }
    // no coordinates yet: ask Plasma's weather service for the place's, once
    P5Support.DataSource {
        engine: "weather"
        connectedSources: !weather.located && weather.station.source ? [weather.station.source] : []
        onNewData: (source, data) => {
            if (data.Latitude === undefined || data.Longitude === undefined) return
            Bar.setSetting("Weather/latitude", String(data.Latitude))
            Bar.setSetting("Weather/longitude", String(data.Longitude))
        }
    }   // the bar's network icon (Wi-Fi strength, wired, …)
    // our popup closed: the app that was active is active again (or not)
    Connections { target: Qt.application; function onStateChanged() { win.updateActive() } }

    // ---- volume, for the dropdown the volume keys show --------------------------------------
    QtObject {
        id: volume
        readonly property var sink: PA.PreferredDevice.sink
        readonly property real normal: 65536   // PulseAudio's 100%
        readonly property real level: sink ? sink.volume / normal : 0
        readonly property bool muted: sink ? sink.muted : true
        readonly property string icon: !sink || muted || Math.round(level * 100) === 0 ? "audio-volume-muted-symbolic"
                                     : level < 0.34 ? "audio-volume-low-symbolic"
                                     : level < 0.67 ? "audio-volume-medium-symbolic" : "audio-volume-high-symbolic"
        property double ownChange: 0          // when our slider last changed it
        // all the way down = muted (the level stays, for unmuting); there's no 0%
        function set(v) {
            if (!sink) return
            ownChange = Date.now()
            if (Math.round(v * 100) === 0) { sink.muted = true; return }
            sink.volume = Math.round(v * normal)
            if (sink.muted) sink.muted = false
        }
        function toggleMute() { if (sink) { ownChange = Date.now(); sink.muted = !sink.muted } }
    }
    PA.SinkModel { id: sinks }   // (starts PulseAudio monitoring for PreferredDevice)
    // apps using the microphone (for the Input tab, and a mic next to the speaker on the bar while
    // any app records; virtual streams like level meters don't count)
    PA.SourceOutputModel { id: recorders }
    Instantiator {
        id: recorderWatch
        model: recorders
        delegate: QtObject { required property var model; readonly property bool real: !model.VirtualStream }
        property bool inUse: false
        function update() { let any = false; for (let k = 0; k < count; ++k) if (objectAt(k) && objectAt(k).real) any = true; inUse = any }
        onObjectAdded: Qt.callLater(update)
        onObjectRemoved: Qt.callLater(update)
    }
    Connections {
        target: volume.sink
        function onVolumeChanged() { if (Date.now() - volume.ownChange > 600) osd.show("volume") }
        function onMutedChanged() { if (Date.now() - volume.ownChange > 600) osd.show("volume") }
    }
    Kicker.RecentUsageModel { id: recentApps; shownItems: Kicker.RecentUsageModel.OnlyApps; ordering: Kicker.RecentUsageModel.Recent }
    Kicker.RecentUsageModel { id: recentDocs; shownItems: Kicker.RecentUsageModel.OnlyDocs; ordering: Kicker.RecentUsageModel.Recent }

    // ---- menus --------------------------------------------------------------------------------
    // The open menus, outermost first: { items, x, y, dbusId (the app menu's id, or -1), showIcons }
    property var levels: []
    property string openKey: ""             // which bar button owns the open menu
    property int highlightedTop: -1
    readonly property bool menuOpen: levels.length > 0 || dropdownKeys.indexOf(openKey) >= 0
    readonly property var dropdownKeys: ["clock", "volume", "bluetooth", "wifi", "battery", "brightness", "weather", "clipboard", "notifications", "devices", "kdeconnect"]   // the bar's own dropdowns (not item menus)

    // ---- the menus from the keyboard (Ctrl+F2) ------------------------------------------------
    // Left/Right: the bar's menus; Up/Down: entries; Right/Left: into / out of submenus;
    // Enter: choose; Escape: back. The bar has the keyboard only while these menus are open.
    property bool keyboardMenus: false
    function topButtons() {
        const list = [systemButton]
        if (appButton.visible) list.push(appButton)
        for (let k = 0; k < topRepeater.count; ++k) if (topRepeater.itemAt(k)) list.push(topRepeater.itemAt(k))
        return list
    }
    function selectable(item) { return item && !item.separator && item.enabled !== false && !item.header }
    function firstSelectable(items, from, step) {
        const n = items.length
        for (let k = 1; k <= n; ++k) {
            const i = ((from + step * k) % n + n) % n
            if (selectable(items[i])) return i
        }
        return -1
    }
    function setKey(level, key) {
        const next = levels.slice()
        next[level] = Object.assign({}, next[level], { key: key })
        levels = next
    }
    function openTop(button) {
        button.switchTo()
        if (levels.length) setKey(0, firstSelectable(levels[0].items, -1, 1))
    }
    function openKeyboardMenus() {
        const tops = topButtons()
        keyboardMenus = true
        Bar.setKeyboard(win, true)
        openTop(tops.length > 2 ? tops[2] : tops[0])   // the app's first menu (or the system menu)
        keyHandler.forceActiveFocus()
    }
    function moveTop(step) {
        const tops = topButtons()
        const at = tops.findIndex(b => b.open)
        openTop(tops[((at < 0 ? 0 : at) + step + tops.length) % tops.length])
        keyHandler.forceActiveFocus()
    }
    function menuKey(e) {
        if (!levels.length) return
        const deepest = levels.length - 1
        const l = levels[deepest]
        const key = l.key !== undefined ? l.key : -1
        const item = key >= 0 ? l.items[key] : null
        const intoSubmenu = () => {
            hoverEntry(deepest, key, menuRepeater.itemAt(deepest).entryY(key), menuRepeater.itemAt(deepest))
            if (levels.length > deepest + 1) setKey(deepest + 1, firstSelectable(levels[deepest + 1].items, -1, 1))
        }
        switch (e.key) {
        case Qt.Key_Down: setKey(deepest, firstSelectable(l.items, key, 1)); break
        case Qt.Key_Up: setKey(deepest, firstSelectable(l.items, key < 0 ? 0 : key, -1)); break
        case Qt.Key_Right:
            if (item && item.submenu) intoSubmenu()
            else moveTop(1)
            break
        case Qt.Key_Left:
            if (deepest > 0) { levels = levels.slice(0, deepest); setKey(deepest - 1, levels[deepest - 1].highlighted >= 0 ? levels[deepest - 1].highlighted : levels[deepest - 1].key) }
            else moveTop(-1)
            break
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            if (!item) break
            if (item.submenu) intoSubmenu()
            else trigger(deepest, key)
            break
        case Qt.Key_Escape:
            if (deepest > 0) levels = levels.slice(0, deepest)
            else closeMenus()
            break
        default: return
        }
        e.accepted = true
    }

    // the bar's own menu (right click on an empty part of it)
    function toggleBarMenu(x) {
        if (openKey === "bar") { closeMenus(); return }
        barMenuAnchor.x = x
        openMenu("bar", barMenuAnchor, [
            { label: "Bar Settings…", icon: "configure-symbolic", act: () => win.openSettings() },
        ], -1, true)
    }
    // where the open menus' entries come from: the app's menus (AppMenu) or a tray icon's (TrayMenu)
    property var menuSource: AppMenu
    function openMenu(key, button, items, dbusId, showIcons, source) {
        closeMenus()
        if (!items || !items.length) return
        const p = button.mapToItem(null, 0, 0)
        openKey = key
        menuSource = source || AppMenu
        levels = [{ items: items, x: p.x, y: barBottom, dbusId: dbusId, showIcons: !!showIcons, highlighted: -1 }]
        if (dbusId >= 0) menuSource.opened(dbusId)
    }
    // a dropdown of ours (the calendar, …): under its button, right-aligned with it, on screen
    function openDropdown(key, button, dropdown) {
        closeMenus()
        const b = button.mapToItem(null, 0, 0)
        dropdown.panelX = Math.max(6, Math.min(b.x + button.width - dropdown.panel.width, win.width - dropdown.panel.width - 6))
        openKey = key
        Qt.callLater(updateRegions)
    }
    function toggleDropdown(key, button, dropdown) {
        if (openKey === key) { closeMenus(); return }
        openDropdown(key, button, dropdown)
    }
    function toggleMenu(key, button, itemsFn, dbusId, showIcons) {
        if (openKey === key) { closeMenus(); return }
        openMenu(key, button, itemsFn(), dbusId, showIcons)
    }
    function closeMenus() {
        for (const l of levels) if (l.dbusId >= 0) menuSource.closed(l.dbusId)
        levels = []
        openKey = ""
        Qt.callLater(updateRegions)
        if (pendingTarget) { AppMenu.setTarget(pendingTarget[0], pendingTarget[1]); pendingTarget = null }
        updateActive()
    }
    // The pointer is on entry `index` of menu `level`: open its submenu, or close deeper ones
    function hoverEntry(level, index, entryY, menuItem) {
        const l = levels[level]
        const item = l.items[index]
        if (l.highlighted === index && levels.length > level + 1) return          // its submenu is already open
        if (!item.submenu && l.highlighted === -1 && levels.length === level + 1) return   // nothing to change
        let next = levels.slice(0, level + 1)
        for (const deeper of levels.slice(level + 1)) if (deeper.dbusId >= 0) menuSource.closed(deeper.dbusId)
        next[level] = Object.assign({}, l, { highlighted: item.submenu ? index : -1 })
        if (item.submenu && item.enabled !== false) {
            let children = []
            let dbusId = -1
            if (item.children) children = item.children()
            else if (item.id !== undefined) { dbusId = item.id; children = menuSource.children(item.id); menuSource.opened(item.id) }
            if (children.length) {
                next.push({ items: children, x: menuItem.x + menuItem.width - 4, y: menuItem.y + entryY - 5,
                            dbusId: dbusId, showIcons: !!item.childIcons, highlighted: -1 })
            }
        }
        levels = next
    }
    function trigger(level, index) {
        const item = levels[level].items[index]
        const source = menuSource
        closeMenus()
        if (item.act) item.act()
        else if (item.id !== undefined) source.activate(item.id)
    }
    // the app changed an open menu: show its new entries
    Connections {
        target: win.menuSource
        function onMenuChanged(id) {
            const at = win.levels.findIndex(l => l.dbusId === id)
            if (at < 0) return
            const next = win.levels.slice(0, at + 1)
            next[at] = Object.assign({}, next[at], { items: win.menuSource.children(id), highlighted: -1 })
            win.levels = next
        }
    }
    Connections {
        target: AppMenu
        function onTopLevelChanged() {
            if (win.openKey.startsWith("app:") && !AppMenu.topLevel.some(t => "app:" + t.id === win.openKey)) win.closeMenus()
        }
    }
    Connections {
        target: Bar
        function onMenuRequested(name) {
            if (!win.primary) return   // (one bar answers: the primary screen's)
            const n = name.toLowerCase()
            if (n === "system") win.toggleMenu("system", systemButton, win.systemItems, -1, true)
            else if (n === "app" && appButton.visible) win.toggleMenu("appname", appButton, win.appItems, -1, false)
            else if (n === "clock") win.toggleDropdown("clock", clockButton, calendarDropdown)
            else if (n.startsWith("clock:")) { if (win.openKey !== "clock") win.openDropdown("clock", clockButton, calendarDropdown); calendar.view = n.slice(6) }   // clock:month, clock:upcoming
            else if (n === "volume") win.toggleDropdown("volume", volumeButton, volumeDropdown)
            else if (n.startsWith("volume:")) { if (win.openKey !== "volume") win.openDropdown("volume", volumeButton, volumeDropdown); volumePanel.tab = n.slice(7) }   // volume:output, volume:input
            else if (n === "settings") win.openSettings()
            else if (n === "bar") win.toggleBarMenu(win.width / 2)
            else if (n === "keyboard") win.openKeyboardMenus()
            else if (n.startsWith("key:")) win.menuKey({ key: Qt["Key_" + name.slice(4)], accepted: false })   // key:Down, key:Right, … (for scripts and tests)
            else if (n === "reveal") { win.revealed = true; Qt.callLater(win.updateRegions); revealTest.restart() }   // as if the top edge was touched (for a few seconds)
            else if (n === "tray" && trayRepeater.count > 0) trayRepeater.itemAt(0).secondary(Qt.RightButton)   // the first tray icon's menu
            else if (n === "notifications") win.toggleDropdown("notifications", bellButton, notificationsDropdown)
            else if (n === "kdeconnect" && phonesButton.visible) win.toggleDropdown("kdeconnect", phonesButton, phonesDropdown)
            else if (n === "devices") win.toggleDropdown("devices", devicesButton, devicesDropdown)
            else if (n === "clipboard") win.toggleDropdown("clipboard", clipboardButton, clipboardDropdown)
            else if (n === "weather") win.toggleDropdown("weather", weatherButton, weatherDropdown)
            else if (n.startsWith("weather:")) { if (win.openKey !== "weather") win.openDropdown("weather", weatherButton, weatherDropdown); weatherPanel.view = n.slice(8) }   // weather:hourly, :7, :10
            else if (n === "brightness") win.toggleDropdown("brightness", brightnessButton, brightnessDropdown)
            else if (n === "battery") win.toggleDropdown("battery", batteryButton, batteryDropdown)
            else if (n === "wifi") win.toggleDropdown("wifi", wifiButton, wifiDropdown)
            else if (n === "bluetooth") win.toggleDropdown("bluetooth", bluetoothButton, bluetoothDropdown)
            else if (n === "user") win.toggleMenu("system", systemButton, win.systemItems, -1, true)
            else {
                for (let k = 0; k < topRepeater.count; ++k) {
                    const b = topRepeater.itemAt(k)
                    if (b && b.modelData.label.toLowerCase() === n) { b.activated(); return }
                }
            }
        }
    }

    // ---- what's in each menu ------------------------------------------------------------------
    // The menu under your photo: you, the system, then the session (like a Mac's Apple menu)
    function systemItems() {
        return [
            { label: Bar.userName, icon: Bar.userFace || "user-identity", header: true, round: Bar.userFace !== "" },
            { separator: true },
            { label: "About This Computer", icon: "help-about-symbolic", act: () => Bar.run("kinfocenter") },
            { separator: true },
            { label: "System Settings…", icon: "configure-symbolic", act: () => Bar.run("systemsettings") },
            { label: "App Store…", icon: "system-software-install-symbolic", act: () => Bar.run("plasma-discover") },
            { label: "User Settings…", icon: "system-users-symbolic", act: () => Bar.run("systemsettings", ["kcm_users"]) },
            { label: "Bar Settings…", icon: "preferences-desktop-panel-symbolic", act: () => win.openSettings() },
            { separator: true },
            { label: "Recent Items", icon: "document-open-recent-symbolic", submenu: true, childIcons: true, children: recentItems },
            { separator: true },
            { label: "Force Quit…", icon: "process-stop-symbolic", act: () => Bar.call("org.kde.KWin", "/KWin", "org.kde.KWin", "killWindow") },
            { separator: true },
            { label: "Sleep", icon: "system-suspend-symbolic", act: () => session.suspend() },
            { label: "Restart…", icon: "system-reboot-symbolic", act: () => session.requestReboot() },
            { label: "Shut Down…", icon: "system-shutdown-symbolic", act: () => session.requestShutdown() },
            { separator: true },
            { label: "Lock Screen", icon: "system-lock-screen-symbolic", act: () => session.lock() },
            { label: "Switch User…", icon: "system-switch-user-symbolic", enabled: session.canSwitchUser, act: () => session.switchUser() },
            { label: "Log Out…", icon: "system-log-out-symbolic", act: () => session.requestLogout() },
        ]
    }
    function recentItems() {
        const out = []
        const add = (model, title) => {
            const n = Math.min(model.count, 6)
            if (!n) return
            if (out.length) out.push({ separator: true })
            out.push({ label: title, enabled: false })
            for (let r = 0; r < n; ++r) {
                const row = r
                out.push({ label: model.data(model.index(row, 0), Qt.DisplayRole) || "",
                           icon: model.data(model.index(row, 0), Qt.DecorationRole) || "",
                           act: () => model.trigger(row, "", null) })
            }
        }
        add(recentApps, "Applications")
        add(recentDocs, "Documents")
        return out.length ? out : [{ label: "Nothing recent", enabled: false }]
    }
    function appItems() {
        const i = activeIndex
        const name = appName
        const id = appId
        return [
            { label: "Hide " + name, act: () => { if (i && i.valid) tasks.requestToggleMinimized(i) } },
            { label: "Hide Others", act: () => win.forEachWindow((w, aid) => aid !== id && !tasks.data(w, TaskManager.AbstractTasksModel.IsMinimized), w => tasks.requestToggleMinimized(w)) },
            { label: "Show All", act: () => win.forEachWindow(w => tasks.data(w, TaskManager.AbstractTasksModel.IsMinimized), w => tasks.requestToggleMinimized(w)) },
            { separator: true },
            { label: "Quit " + name, act: () => win.forEachWindow((w, aid) => aid === id, w => tasks.requestClose(w)) },
        ]
    }
    function forEachWindow(test, action) {
        const hits = []
        for (let r = 0; r < tasks.count; ++r) {
            const w = tasks.makeModelIndex(r)
            if (!tasks.data(w, TaskManager.AbstractTasksModel.IsWindow)) continue
            if (test(w, tasks.data(w, TaskManager.AbstractTasksModel.AppId) || "")) hits.push(tasks.makePersistentModelIndex(r))
        }
        for (const w of hits) action(w)
    }
    // ---- regions: blur and clicks for the glass, and everything while a menu is open ----------
    function updateRegions() {
        // (the bar's blur follows it as it slides in or out: set at its final place at once, it
        // showed as a shade ahead of the glass)
        if (barHidden && !menuOpen && barGlass.y + barGlass.height <= 0) {
            Bar.setRegions(win, [], [Qt.rect(0, 0, win.width, 1)])
            return
        }
        // KWin blurs the whole blur region as one: when it grows (a menu opens) the bar's blur
        // comes out darker. A pixel in the far corner keeps the region's extent the same always.
        const s = arrivalScale, bw = win.width - 2 * barGap
        const shapes = [{ x: barGap - bw * (s - 1) / 2, y: Math.round(barGlass.y - barH * (s - 1) / 2), width: bw * s, height: barH * s, radius: barRadius * s, clipTop: 0 },
                        { x: win.width - 1, y: win.height - 1, width: 1, height: 1, radius: 0, noInput: true }]
        for (let k = 0; k < menuRepeater.count; ++k) {
            const m = menuRepeater.itemAt(k)
            if (m) shapes.push({ x: m.x, y: m.y, width: m.width, height: m.height, radius: 11 })
        }
        // the dropdown's blur follows it as it slides (only the part below the bar)
        if (osd.visible && osd.y + osd.height > 1)
            shapes.push({ x: osd.x, y: win.barBottom + osd.y, width: osd.width, height: osd.height, radius: 11, clipTop: win.barBottom })
        for (const d of [calendarDropdown, volumeDropdown, bluetoothDropdown, wifiDropdown, batteryDropdown, brightnessDropdown, weatherDropdown, clipboardDropdown, notificationsDropdown, devicesDropdown, phonesDropdown]) {
            const sh = d.shape(win.barBottom)
            if (sh) shapes.push(sh)
        }
        Bar.setRegions(win, shapes, menuOpen ? [Qt.rect(0, 0, win.width, win.height)] : [])
    }
    // one delegate per open menu, kept in place while the menus change (no rebuilding on hover)
    ListModel { id: levelModel }
    onLevelsChanged: {
        while (levelModel.count < levels.length) levelModel.append({})
        while (levelModel.count > levels.length) levelModel.remove(levelModel.count - 1)
        Qt.callLater(updateRegions)
    }
    onWidthChanged: Qt.callLater(updateRegions)
    onHeightChanged: Qt.callLater(updateRegions)
    Component.onCompleted: {
        if (setting("Calendar/holidays", true)) Bar.ensureHolidayRegion()
        updateActive()
        Qt.callLater(updateRegions)
        notificationsWidget = Widgets.item("org.kde.plasma.notifications")
    }

    Item {
        id: root
        anchors.fill: parent

        Item {   // takes the keys while the menus are open from the keyboard
            id: keyHandler
            focus: win.keyboardMenus
            Keys.onPressed: e => win.menuKey(e)
        }
        Kirigami.Theme.colorSet: Kirigami.Theme.Window
        Kirigami.Theme.inherit: false

        // click anywhere outside the menus: close them
        MouseArea {
            anchors.fill: parent
            enabled: win.menuOpen
            onPressed: win.closeMenus()
        }

        Rectangle {
            id: barGlass
            x: win.barGap
            width: parent.width - 2 * win.barGap
            height: win.barH
            // (slides in and out on a spring, as the dock does; not while flying in: that's the
            // only movement then)
            KodaSpring { id: barSlide; enabled: !arrivalSpring.moving; to: win.barHidden ? -win.barH - win.barGap : win.barGap }
            y: barSlide.value
            onYChanged: win.updateRegions()
            radius: win.barRadius
            // (logging in / unlocking: flies in from your side of the screen, big and see-through,
            // and lands; drawn inside this screen's window, so it stays on this screen)
            opacity: Math.min(1, win.arrival / 0.3)
            transform: Scale {
                origin.x: barGlass.width / 2
                origin.y: barGlass.height / 2
                xScale: win.arrivalScale
                yScale: win.arrivalScale
            }
            color: win.glassColor
            HoverHandler {
                id: barHover
                onHoveredChanged: if (!hovered && (win.fullScreen || win.autoHide)) barHideTimer.restart()
            }
            Rectangle {   // a hairline along the bottom edge (a strip), or around it (floating)
                visible: win.barGap === 0
                anchors.bottom: parent.bottom
                width: parent.width; height: 1
                color: Kirigami.Theme.textColor
                opacity: 0.06
            }
            Rectangle {
                visible: win.barGap > 0
                anchors.fill: parent
                radius: parent.radius
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.08)
            }
            // right click on an empty part of the bar: its own little menu
            Item { id: barMenuAnchor; width: 1; height: parent.height }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onPressed: m => win.toggleBarMenu(m.x)
            }

            Row {
                id: left
                x: 8
                height: parent.height
                spacing: 0

                // a full-screen window has no frame: its buttons are here (as on a Mac, where they
                // come down with the menu bar). Green takes it out of full screen.
                Row {
                    id: windowButtons
                    visible: win.fullScreen
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    leftPadding: 6
                    rightPadding: 10
                    HoverHandler { id: windowButtonsHover }
                    Repeater {
                        model: [
                            { colour: "#ff5f57", action: "Window Close", glyph: "close" },
                            { colour: "#febc2e", action: "Window Minimize", glyph: "minimise" },
                            { colour: "#28c840", action: "Window Fullscreen", glyph: "exit" },
                        ]
                        Rectangle {
                            required property var modelData
                            width: 13; height: 13; radius: 6.5
                            color: tap.pressed ? Qt.darker(modelData.colour, 1.25) : modelData.colour
                            Canvas {
                                anchors.fill: parent
                                visible: windowButtonsHover.hovered
                                property string glyph: parent.modelData.glyph
                                onVisibleChanged: requestPaint()
                                onPaint: {
                                    const c = getContext("2d"), m = width / 2, s = width * 0.24
                                    c.reset()
                                    c.strokeStyle = c.fillStyle = "rgba(0,0,0,0.6)"
                                    c.lineWidth = 1.3; c.lineCap = "round"
                                    c.beginPath()
                                    if (glyph === "close") { c.moveTo(m - s, m - s); c.lineTo(m + s, m + s); c.moveTo(m - s, m + s); c.lineTo(m + s, m - s); c.stroke() }
                                    else if (glyph === "minimise") { c.moveTo(m - s * 1.1, m); c.lineTo(m + s * 1.1, m); c.stroke() }
                                    else {   // two triangles pointing in: back from full screen
                                        c.moveTo(m - s * 0.15, m - s * 0.15); c.lineTo(m - s * 0.15, m - s); c.lineTo(m - s, m - s * 0.15); c.closePath()
                                        c.moveTo(m + s * 0.15, m + s * 0.15); c.lineTo(m + s * 0.15, m + s); c.lineTo(m + s, m + s * 0.15); c.closePath()
                                        c.fill()
                                    }
                                }
                            }
                            TapHandler { id: tap; onTapped: Bar.windowAction(parent.modelData.action) }
                        }
                    }
                }

                BarButton {
                    id: systemButton
                    // your photo (or a person icon, if you haven't set one)
                    iconSource: Bar.userFace || "user-identity-symbolic"
                    roundIcon: Bar.userFace !== ""
                    iconMask: Bar.userFace === ""
                    open: win.openKey === "system"
                    menuActive: win.menuOpen
                    onActivated: win.toggleMenu("system", systemButton, win.systemItems, -1, true)
                    onSwitchTo: win.openMenu("system", systemButton, win.systemItems(), -1, true)
                }
                BarButton {
                    id: appButton
                    visible: win.appName !== ""
                    text: win.appName
                    bold: true
                    open: win.openKey === "appname"
                    menuActive: win.menuOpen
                    onActivated: win.toggleMenu("appname", appButton, win.appItems, -1, false)
                    onSwitchTo: win.openMenu("appname", appButton, win.appItems(), -1, false)
                }
                Repeater {
                    id: topRepeater
                    model: win.menusInBar || win.fullScreen ? AppMenu.topLevel : []   // (full screen: no title bar to have them)
                    BarButton {
                        id: topButton
                        required property var modelData
                        text: modelData.label
                        opacity: modelData.enabled ? 1 : 0.5
                        open: win.openKey === "app:" + modelData.id
                        menuActive: win.menuOpen
                        function items() { return AppMenu.children(modelData.id) }
                        onActivated: win.toggleMenu("app:" + modelData.id, topButton, items, modelData.id, false)
                        onSwitchTo: win.openMenu("app:" + modelData.id, topButton, items(), modelData.id, false)
                    }
                }
            }

            Row {
                id: right
                anchors.right: parent.right
                anchors.rightMargin: 8
                height: parent.height
                spacing: 2

                // apps' tray icons (only those that ask to be shown, and that you haven't turned off)
                Repeater {
                    id: trayRepeater
                    model: Tray.items.filter(i => i.status !== "Passive" && win.setting("Tray/show_" + i.id, true))
                    BarButton {
                        id: trayButton
                        required property var modelData
                        iconSource: modelData.icon
                        iconMask: String(modelData.icon).endsWith("-symbolic")
                        open: win.openKey === "tray:" + modelData.key
                        menuActive: win.menuOpen
                        readonly property point here: mapToItem(null, width / 2, height)
                        function openTrayMenu() {
                            TrayMenu.setTarget(modelData.service, modelData.menu)
                            win.openMenu("tray:" + modelData.key, trayButton, TrayMenu.children(0), 0, true, TrayMenu)
                        }
                        onActivated: {
                            if (modelData.itemIsMenu && modelData.menu) { openTrayMenu(); return }
                            win.closeMenus()
                            Tray.activate(modelData.key, Math.round(here.x), Math.round(here.y))
                        }
                        onSecondary: b => {
                            if (b === Qt.MiddleButton) Tray.secondaryActivate(modelData.key, Math.round(here.x), Math.round(here.y))
                            else if (modelData.menu) { if (win.openKey === "tray:" + modelData.key) win.closeMenus(); else openTrayMenu() }
                            else Tray.contextMenu(modelData.key, Math.round(here.x), Math.round(here.y))
                        }
                        onWheel: (delta, vertical) => Tray.scroll(modelData.key, delta, vertical)
                        onSwitchTo: if (modelData.menu) openTrayMenu()
                    }
                }
                BarButton {
                    id: phonesButton
                    visible: win.item("kdeconnect") && phonesLoader.item !== null && phonesLoader.item.count > 0
                    icons: ["smartphone-symbolic"]
                    open: win.openKey === "kdeconnect"
                    menuActive: win.menuOpen
                    onActivated: win.toggleDropdown("kdeconnect", phonesButton, phonesDropdown)
                    onSwitchTo: win.openDropdown("kdeconnect", phonesButton, phonesDropdown)
                }
                BarButton {
                    id: devicesButton
                    visible: win.item("devices") && Devices.devices.length > 0
                    icons: ["drive-removable-media-symbolic"]
                    open: win.openKey === "devices"
                    menuActive: win.menuOpen
                    onActivated: win.toggleDropdown("devices", devicesButton, devicesDropdown)
                    onSwitchTo: win.openDropdown("devices", devicesButton, devicesDropdown)
                }
                BarButton {
                    id: clipboardButton
                    visible: win.item("clipboard")
                    icons: ["klipper-symbolic"]
                    open: win.openKey === "clipboard"
                    menuActive: win.menuOpen
                    onActivated: win.toggleDropdown("clipboard", clipboardButton, clipboardDropdown)
                    onSwitchTo: win.openDropdown("clipboard", clipboardButton, clipboardDropdown)
                }
                BarButton {
                    id: weatherButton
                    visible: win.item("weather") && (weather.ready)
                    icons: [weather.icon + "-symbolic"]
                    text: win.setting("Weather/showTemperature", true) ? weather.short : ""
                    open: win.openKey === "weather"
                    menuActive: win.menuOpen
                    onActivated: win.toggleDropdown("weather", weatherButton, weatherDropdown)
                    onSwitchTo: win.openDropdown("weather", weatherButton, weatherDropdown)
                }
                BarButton {
                    id: bluetoothButton
                    visible: win.item("bluetooth") && (Bluetooth.available)
                    icons: [!Bluetooth.on ? "network-bluetooth-inactive-symbolic"
                            : Bluetooth.connectedCount > 0 ? "network-bluetooth-activated-symbolic" : "network-bluetooth-symbolic"]
                    open: win.openKey === "bluetooth"
                    menuActive: win.menuOpen
                    onActivated: win.toggleDropdown("bluetooth", bluetoothButton, bluetoothDropdown)
                    onSwitchTo: win.openDropdown("bluetooth", bluetoothButton, bluetoothDropdown)
                }
                BarButton {
                    id: wifiButton
                    visible: win.item("wifi")
                    icons: [networkIcon.connectionIcon || "network-wireless-disconnected-symbolic"]
                    open: win.openKey === "wifi"
                    menuActive: win.menuOpen
                    onActivated: win.toggleDropdown("wifi", wifiButton, wifiDropdown)
                    onSwitchTo: win.openDropdown("wifi", wifiButton, wifiDropdown)
                }
                BarButton {
                    id: brightnessButton
                    visible: win.item("brightness") && (Brightness.available || NightLight.available)
                    icons: [NightLight.tinting ? "redshift-status-on-symbolic" : "display-brightness-symbolic"]
                    open: win.openKey === "brightness"
                    menuActive: win.menuOpen
                    onActivated: win.toggleDropdown("brightness", brightnessButton, brightnessDropdown)
                    onSwitchTo: win.openDropdown("brightness", brightnessButton, brightnessDropdown)
                }
                BarButton {
                    id: volumeButton
                    visible: win.item("volume")
                    icons: [volume.icon].concat(recorderWatch.inUse ? ["microphone-sensitivity-high-symbolic"] : [])
                    open: win.openKey === "volume"
                    menuActive: win.menuOpen
                    onActivated: win.toggleDropdown("volume", volumeButton, volumeDropdown)
                    onSwitchTo: win.openDropdown("volume", volumeButton, volumeDropdown)
                }
                BarButton {
                    id: batteryButton
                    visible: win.item("battery") && (Battery.present)
                    icons: [Battery.icon]
                    open: win.openKey === "battery"
                    menuActive: win.menuOpen
                    onActivated: win.toggleDropdown("battery", batteryButton, batteryDropdown)
                    onSwitchTo: win.openDropdown("battery", batteryButton, batteryDropdown)
                }
                BarButton {
                    id: bellButton
                    visible: win.item("notifications")
                    readonly property bool dnd: notificationSettings.notificationsInhibitedUntil > new Date()
                    icons: [dnd ? "notifications-disabled-symbolic"
                            : notificationHistory.unreadNotificationsCount > 0 ? "notification-active-symbolic" : "notifications-symbolic"]
                    open: win.openKey === "notifications"
                    menuActive: win.menuOpen
                    onActivated: win.toggleDropdown("notifications", bellButton, notificationsDropdown)
                    onSwitchTo: win.openDropdown("notifications", bellButton, notificationsDropdown)
                }
                BarButton {
                    id: clockButton
                    text: (win.setting("Clock/showDate", true) ? Qt.formatDate(clock.now, "ddd MMM d") + "  " : "")
                          + Qt.formatTime(clock.now, win.setting("Clock/use24h", false) ? "HH:mm" : "h:mm AP")
                    open: win.openKey === "clock"
                    menuActive: win.menuOpen
                    onActivated: win.toggleDropdown("clock", clockButton, calendarDropdown)
                    onSwitchTo: win.openDropdown("clock", clockButton, calendarDropdown)
                }
            }
        }

        QtObject {
            id: clock
            property date now: new Date()
        }
        Timer {
            interval: 1000; repeat: true; running: true
            onTriggered: clock.now = new Date()
        }

        // the clock's calendar
        Dropdown {
            id: calendarDropdown
            y: win.barBottom
            open: win.openKey === "clock"
            onOpenChanged: if (open) { calendar.today = clock.now; calendar.reset() }
            onGeometryChanged: Qt.callLater(win.updateRegions)
            pad: 16
            Calendar {
                id: calendar
                use24h: win.setting("Clock/use24h", false)
                plugins: ["pimevents"].concat(win.setting("Calendar/holidays", true) ? ["holidaysevents"] : [])
                                      .concat(win.setting("Calendar/astronomical", false) ? ["astronomicalevents"] : [])
                readonly property string app: Bar.findProgram(["merkuro-calendar", "korganizer", "gnome-calendar"])
                hasApp: app !== ""
                onAppRequested: { win.closeMenus(); Bar.run(app) }
                onSettingsRequested: { win.closeMenus(); Bar.run("systemsettings", ["kcm_clock"]) }
            }
        }

        // the bell's dropdown
        Dropdown {
            id: notificationsDropdown
            y: win.barBottom
            pad: 12
            open: win.openKey === "notifications"
            onOpenChanged: if (!open) notificationHistory.lastRead = new Date()   // seen: no more dot
            onGeometryChanged: Qt.callLater(win.updateRegions)
            NotificationsPanel {
                history: notificationHistory
                settings: notificationSettings
                onSettingsRequested: { win.closeMenus(); Bar.run("systemsettings", ["kcm_notifications"]) }
            }
        }

        // KDE Connect (only if it's installed: the file is loaded, not compiled in as a type)
        Dropdown {
            id: phonesDropdown
            y: win.barBottom
            pad: 12
            open: win.openKey === "kdeconnect"
            onGeometryChanged: Qt.callLater(win.updateRegions)
            Loader {
                id: phonesLoader
                active: win.item("kdeconnect")
                source: "qrc:/qt/qml/KodaBar/KdeConnect.qml"
                Connections {
                    target: phonesLoader.item
                    function onDone() { win.closeMenus() }
                    function onSettingsRequested() {
                        win.closeMenus()
                        const app = Bar.findProgram(["kdeconnect-settings"])
                        if (app) Bar.run(app); else Bar.run("systemsettings", ["kcm_kdeconnect"])
                    }
                }
            }
        }

        // the devices dropdown (and it opens by itself when something's plugged in)
        Dropdown {
            id: devicesDropdown
            y: win.barBottom
            pad: 12
            open: win.openKey === "devices"
            onOpenChanged: if (!open) devicesPanel.message = ""
            onGeometryChanged: Qt.callLater(win.updateRegions)
            DevicesPanel {
                id: devicesPanel
                onDone: win.closeMenus()
            }
        }
        Connections {
            target: Devices
            function onDeviceAdded(label) {
                if (!win.primary) return
                if (win.item("devices") && win.openKey === "") Qt.callLater(() => win.openDropdown("devices", devicesButton, devicesDropdown))
            }
            function onError(message) { devicesPanel.message = message }
        }

        // the clipboard dropdown
        Dropdown {
            id: clipboardDropdown
            y: win.barBottom
            pad: 12
            open: win.openKey === "clipboard"
            onGeometryChanged: Qt.callLater(win.updateRegions)
            ClipboardPanel {
                history: clipboardHistory
                shown: clipboardDropdown.open
                onKeyboardWanted: on => Bar.setKeyboard(win, on)
                onPicked: win.closeMenus()
                onSettingsRequested: { win.closeMenus(); klipperInterface.configure() }
            }
        }

        // the weather dropdown
        Dropdown {
            id: weatherDropdown
            y: win.barBottom
            pad: 12
            open: win.openKey === "weather"
            onGeometryChanged: Qt.callLater(win.updateRegions)
            WeatherPanel {
                id: weatherPanel
                weather: weather
                shown: weatherDropdown.open
                onOpenRequested: { win.closeMenus(); Qt.openUrlExternally(weather.creditUrl) }
            }
        }

        // the brightness dropdown
        Dropdown {
            id: brightnessDropdown
            y: win.barBottom
            pad: 12
            open: win.openKey === "brightness"
            onGeometryChanged: Qt.callLater(win.updateRegions)
            BrightnessPanel {
                onNightLightSettingsRequested: { win.closeMenus(); Bar.run("systemsettings", ["kcm_nightlight"]) }
                onDisplaySettingsRequested: { win.closeMenus(); Bar.run("systemsettings", ["kcm_kscreen"]) }
            }
        }

        // the battery dropdown
        Dropdown {
            id: batteryDropdown
            y: win.barBottom
            pad: 12
            open: win.openKey === "battery"
            onGeometryChanged: Qt.callLater(win.updateRegions)
            BatteryPanel {
                onSettingsRequested: { win.closeMenus(); Bar.run("systemsettings", ["kcm_powerdevilprofilesconfig"]) }
            }
        }

        // the Wi-Fi dropdown
        Dropdown {
            id: wifiDropdown
            y: win.barBottom
            pad: 12
            open: win.openKey === "wifi"
            onGeometryChanged: Qt.callLater(win.updateRegions)
            WifiPanel {
                shown: wifiDropdown.open
                onKeyboardWanted: on => Bar.setKeyboard(win, on)
                onSettingsRequested: { win.closeMenus(); Bar.run("systemsettings", ["kcm_networkmanagement"]) }
            }
        }

        // the Bluetooth dropdown
        Dropdown {
            id: bluetoothDropdown
            y: win.barBottom
            pad: 12
            open: win.openKey === "bluetooth"
            onGeometryChanged: Qt.callLater(win.updateRegions)
            BluetoothPanel {
                onAddRequested: { win.closeMenus(); Bar.run("bluedevil-wizard") }
                onSettingsRequested: { win.closeMenus(); Bar.run("systemsettings", ["kcm_bluetooth"]) }
            }
        }

        // the volume dropdown
        Dropdown {
            id: volumeDropdown
            y: win.barBottom
            pad: 12
            open: win.openKey === "volume"
            onGeometryChanged: Qt.callLater(win.updateRegions)
            Volume {
                id: volumePanel
                output: volume
                players: mpris
                playerCount: mpris.count
                recorders: recorders
                shown: volumeDropdown.open
                onDone: win.closeMenus()
                onSettingsRequested: { win.closeMenus(); Bar.run("systemsettings", ["kcm_pulseaudio"]) }
            }
        }

        // a window's title bar menu names, while one of them is open: pointing at another opens it
        Repeater {
            model: win.frameMenuOpen ? win.frameMenus : []
            MouseArea {
                required property var modelData
                required property int index
                z: 100
                x: modelData.x; y: modelData.y; width: modelData.w; height: modelData.h
                hoverEnabled: true
                onContainsMouseChanged: if (containsMouse) win.openFrameMenu(index)
                onClicked: win.closeMenus()
            }
        }

        // the top edge, while the bar is hidden over a full-screen window: touch it to bring the bar back
        MouseArea {
            visible: win.barHidden
            width: parent.width
            height: 1
            hoverEnabled: true
            // (only the very edge, and only when the pointer stays there a moment: not when passing
            // by on the way to a window's title bar)
            onContainsMouseChanged: if (containsMouse) edgeDwell.restart(); else edgeDwell.stop()
            Timer {
                id: edgeDwell
                interval: 150
                onTriggered: { win.revealed = true; Qt.callLater(win.updateRegions) }
            }
        }

        // Volume / brightness changed by the keys (or another app): a slider drops out of the
        // status icons and follows along, then tucks away again. (Replaces Plasma's popup.)
        // the dropdown slides out of the bar's bottom edge and back into it (clipped there)
        Item {
            id: osdClip
            y: win.barBottom
            width: parent.width
            height: osd.height + 8
            clip: true
            Item {
                id: osd
                property string mode: ""        // "volume" | "brightness"
                readonly property bool shown: mode !== ""
                // under its icon (see show())
                width: 240
                height: 52
                // (inside the clip below the bar: it tucks up into the bar; on a spring)
                KodaSpring { id: osdDrop; to: osd.shown ? 0 : -osd.height - 1; initial: -osd.height - 1 }
                y: osdDrop.value
                visible: shown || y > -height   // until it has slid all the way into the bar
                clip: false
                onVisibleChanged: Qt.callLater(win.updateRegions)
                onYChanged: Qt.callLater(win.updateRegions)

                function show(m) {
                    if (!win.primary) return
                    if (win.openKey === m) return   // its own dropdown is open and shows it
                    // under its icon
                    const anchor = m === "volume" ? volumeButton : brightnessButton
                    const b = anchor.mapToItem(root, 0, 0)
                    x = Math.max(6, Math.min(b.x + (anchor.width - width) / 2, win.width - width - 6))
                    mode = m
                    hideTimer.restart()
                    Qt.callLater(win.updateRegions)
                }
                Timer { id: hideTimer; interval: 1600; onTriggered: if (osdHover.hovered || osdSlider.dragging) restart(); else osd.mode = "" }
                HoverHandler { id: osdHover }

                KSvg.FrameSvgItem {   // the theme's popup background, like every other popup
                    anchors.fill: parent
                    imagePath: "dialogs/background"
                }
                SliderRow {
                    id: osdSlider
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 16
                    icon: osd.mode === "brightness" ? "display-brightness-symbolic" : volume.icon
                    value: osd.mode === "brightness" ? Brightness.level : (volume.muted ? 0 : volume.level)
                    onMoved: v => { hideTimer.restart(); if (osd.mode === "brightness") Brightness.set(v); else volume.set(v) }
                    onIconClicked: { hideTimer.restart(); if (osd.mode === "volume") volume.toggleMute() }
                }
            }
        }
        Connections {
            target: Brightness
            function onChangedElsewhere() { osd.show("brightness") }
        }

        Repeater {
            id: menuRepeater
            model: levelModel
            GlassMenu {
                id: glassMenu
                required property int index
                readonly property var level: win.levels[index] ?? { items: [], x: 0, y: 0, showIcons: false, highlighted: -1 }
                items: level.items
                showIcons: level.showIcons
                highlighted: level.highlighted
                keyIndex: level.key !== undefined ? level.key : -1
                maxHeight: win.height - win.barBottom - 12
                // stay on screen: shift left at the right edge; a submenu flips to the left side
                x: {
                    let x = level.x
                    if (x + width > win.width - 4) {
                        const parentMenu = index > 0 ? menuRepeater.itemAt(index - 1) : null
                        x = parentMenu ? parentMenu.x - width + 4 : win.width - 4 - width
                    }
                    return Math.max(4, x)
                }
                y: Math.max(win.barBottom, Math.min(level.y, win.height - height - 4))
                onWidthChanged: Qt.callLater(win.updateRegions)
                onHeightChanged: Qt.callLater(win.updateRegions)
                onXChanged: Qt.callLater(win.updateRegions)
                onTriggered: i => win.trigger(index, i)
                onHoveredEntry: (i, entryY) => win.hoverEntry(index, i, entryY, glassMenu)
            }
        }
    }
}
