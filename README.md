# kodabar

A top bar for KDE Plasma on Wayland, in one pane of glass, in the spirit of a Mac's menu bar.

On the left: your photo, which opens the system menu, then the active app's name and its own menus
(File, Edit, …). On the right: compact status items whose dropdowns slide out of the bar and back
into it, all in the same blurred glass as the menus.

![The bar](docs/bar.png)

<p>
  <img src="docs/menu.png" width="32%" alt="The system menu, under your photo">
  <img src="docs/appmenu.png" width="32%" alt="The active app's menus on the bar">
  <img src="docs/weather.png" width="32%" alt="Weather: now and hourly">
</p>
<p>
  <img src="docs/calendar.png" width="32%" alt="The calendar">
  <img src="docs/battery.png" width="32%" alt="Battery and power mode">
  <img src="docs/settings.png" width="32%" alt="Settings">
</p>

The bar floats: a long rounded pill a little away from the edges of the screen, and hides like
the dock, coming back when the pointer touches the top edge (both in Bar Settings → Appearance). With more than one screen, every
screen gets a bar (or choose one in the settings).

kodabar is a sibling of [searchdock](https://github.com/jskrt/searchdock): the two share their
glass, and kodabar follows searchdock's glass setting so the bar and the dock always match.

## What's on the bar

- **Your photo**: the system menu: About This Computer, System Settings, App Store, Recent Items,
  Force Quit, Sleep / Restart / Shut Down, Lock Screen, Switch User, Log Out. Alt+F1 opens it.
- **The active app** and its menus, from KDE's global menu. Moving across the bar with a menu open
  switches menus, like a Mac; Ctrl+F2 opens them from the keyboard (arrow keys, Enter, Esc).
- **Apps' tray icons** (Discord, Spotify, Steam, …): left click activates, right click opens the
  app's menu, as one of kodabar's own.
- **Disks & Devices**: USB drives and SD cards: open them, or remove them safely. Appears while one
  is plugged in.
- **KDE Connect**: your phone in reach, with its battery; ring it, send it files or the clipboard,
  browse its files. Appears while a paired phone is connected (needs KDE Connect).
- **Clipboard**: what you've copied lately, with search and stars.
- **Weather**: now, hourly, and for 7 or 10 days (from [Open-Meteo](https://open-meteo.com/)).
- **Bluetooth**: on/off and your paired devices, with their battery.
- **Wi-Fi**: on/off and nearby networks; a new secured network asks for its password in place
  (with a button to show what you've typed).
- **Brightness**: the screen, the keyboard backlight, and Night Light.
- **Sound**, in two tabs:
  - Output: the overall volume and device, then each app with its own volume and, for players,
    its own media controls.
  - Input: the microphone's level and device, then which apps are using it. A microphone shows
    next to the speaker while any app is recording.
- **Battery**: level and time left, power mode, and Keep Awake.
- **Notifications**: Do Not Disturb and your recent notifications.
- **The clock**: a calendar with your events (from KDE's calendars, so Google Calendar and others
  once added in KOrganizer or System Settings → Online Accounts), holidays, and an Upcoming view.

While a window is full screen, the bar steps aside; touch the top edge of the screen to bring it
back, like a Mac. The volume and brightness keys show a slider that drops out from under their
icon. Right click an
empty part of the bar for **Bar Settings**: choose which items show, the clock's format, the
weather's place, which screen the bar is on, and starting at login.

## Install

### Fedora (COPR)

```sh
sudo dnf copr enable jaskees/kodabar
sudo dnf install kodabar
```

Then start **kodabar** from the app launcher (starting it again opens its settings) and turn on
*Start at login* in its settings. kodabar takes the place of a Plasma top panel: remove that
panel (right click it → Show Panel Configuration → More → Remove Panel) so you don't have two.

### Build it yourself

You need KDE Plasma 6 on Wayland and these development packages (Fedora names):

```sh
sudo dnf install cmake gcc-c++ extra-cmake-modules qt6-qtbase-devel qt6-qtbase-private-devel \
    qt6-qtdeclarative-devel kf6-kwindowsystem-devel kf6-kcoreaddons-devel kf6-kconfig-devel \
    kf6-kpackage-devel kf6-kglobalaccel-devel libplasma-devel layer-shell-qt-devel wayland-devel
```

```sh
cmake -B build -DCMAKE_INSTALL_PREFIX=~/.local
cmake --build build
cmake --install build
```

## Command line

```
kodabar                 start the bar (if it's running: open its settings)
kodabar --settings      open the settings
kodabar --system-menu   open the system menu
kodabar --menu NAME     open a menu or dropdown: system, app, clock, volume, wifi, bluetooth,
                        battery, brightness, weather, clipboard, notifications, devices, bar,
                        or one of the active app's menus by its name (File, Edit, …)
```

## Privacy

The weather comes from Open-Meteo: kodabar sends it the coordinates of the place you choose (and,
while you search for a place in the settings, what you type). Nothing else leaves your computer.

## How it works

kodabar is a Qt 6 / QML program drawing a layer-shell surface along the top of the screen. The
status items talk to the same services Plasma uses (NetworkManager, BlueZ, UPower, PowerDevil,
PulseAudio/PipeWire, UDisks, Akonadi, Klipper, MPRIS, StatusNotifierItem, DBusMenu), several through
Plasma's own QML modules. Plasma's notifications widget runs inside kodabar, unseen, to draw the
notification popups.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
