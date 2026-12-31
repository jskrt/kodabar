Name:           kodabar
Version:        0.5
Release:        1%{?dist}
Summary:        A top bar for KDE Plasma in one pane of glass

License:        GPL-3.0-or-later
URL:            https://github.com/jskrt/kodabar
Source0:        %{url}/archive/v%{version}/%{name}-%{version}.tar.gz

BuildRequires:  cmake
BuildRequires:  gcc-c++
BuildRequires:  extra-cmake-modules
BuildRequires:  cmake(Qt6Core)
BuildRequires:  cmake(Qt6Gui)
BuildRequires:  cmake(Qt6DBus)
BuildRequires:  cmake(Qt6Qml)
BuildRequires:  cmake(Qt6Quick)
BuildRequires:  cmake(Qt6Widgets)
BuildRequires:  qt6-qtbase-private-devel
BuildRequires:  cmake(KF6WindowSystem)
BuildRequires:  cmake(KF6CoreAddons)
BuildRequires:  cmake(KF6Config)
BuildRequires:  cmake(KF6Package)
BuildRequires:  cmake(KF6GlobalAccel)
BuildRequires:  cmake(Plasma)
BuildRequires:  cmake(PlasmaQuick)
BuildRequires:  cmake(LayerShellQt)
BuildRequires:  pkgconfig(wayland-client)
BuildRequires:  desktop-file-utils
BuildRequires:  libappstream-glib

# The QML modules the bar imports (loaded at run time)
Requires:       qt6qml(org.kde.kirigami)
Requires:       qt6qml(org.kde.kirigamiaddons.formcard)
Requires:       qt6qml(org.kde.ksvg)
Requires:       qt6qml(org.kde.notificationmanager)
Requires:       qt6qml(org.kde.plasma.components)
Requires:       qt6qml(org.kde.plasma.networkmanagement)
Requires:       qt6qml(org.kde.plasma.plasma5support)
Requires:       qt6qml(org.kde.plasma.private.batterymonitor)
Requires:       qt6qml(org.kde.plasma.private.brightnesscontrolplugin)
Requires:       qt6qml(org.kde.plasma.private.clipboard)
Requires:       qt6qml(org.kde.plasma.private.kicker)
Requires:       qt6qml(org.kde.plasma.private.mpris)
Requires:       qt6qml(org.kde.plasma.private.sessions)
Requires:       qt6qml(org.kde.plasma.private.volume)
Requires:       qt6qml(org.kde.plasma.workspace.calendar)
Requires:       qt6qml(org.kde.taskmanager)
Requires:       layer-shell-qt
# the notification popups (Plasma's notifications widget, run unseen) and the calendar plugins
Requires:       plasma-workspace
# your calendars' events in the calendar (KDE's calendar store); pairing Bluetooth devices
Recommends:     kdepim-addons
Recommends:     bluedevil
# phones on the bar (KDE Connect), if you use it
Suggests:       kdeconnectd
# uses Qt private API (the Wayland surface), so it must match the Qt it was built against
Requires:       qt6-qtbase%{?_isa} = %{_qt6_version}

%description
kodabar is a top bar for KDE Plasma on Wayland, in the spirit of a Mac's menu
bar: your photo opens the system menu, then come the active app's name and its
own menus (File, Edit, ...). On the right, compact status items have menus
that slide out of the bar: sound with per-app volume and media controls, Wi-Fi,
Bluetooth, battery and power modes, brightness and Night Light, weather
(hourly, 7 and 10 days), a calendar with your events, clipboard history,
removable drives, notifications and apps' tray icons. All in the same blurred
glass, with a settings window to choose what's on the bar.

%prep
%autosetup

%build
%cmake_kf6
%cmake_build

%install
%cmake_install

%check
desktop-file-validate %{buildroot}%{_kf6_datadir}/applications/io.github.jskrt.kodabar.desktop
appstream-util validate-relax --nonet %{buildroot}%{_kf6_metainfodir}/io.github.jskrt.kodabar.metainfo.xml

%files
%license LICENSE
%doc README.md
%{_kf6_bindir}/kodabar
%{_kf6_datadir}/applications/io.github.jskrt.kodabar.desktop
%{_kf6_datadir}/icons/hicolor/scalable/apps/io.github.jskrt.kodabar.svg
%{_kf6_metainfodir}/io.github.jskrt.kodabar.metainfo.xml

%changelog
* Wed Dec 30 2026 Jaskeerat Sethi <9060866+jskrt@users.noreply.github.com> - 0.5-1
- Moves on springs (Koda motion): sliding in and out, dropdowns, hover; flies in with the dock,
  in step, on each screen (drawn in its own window, so it stays on its screen)
- The app's menus are in the windows' title bars with kodaframe (OpenWindowMenu); over a
  full-screen window the bar shows its close / minimise / back-from-full-screen buttons and menus
- The top edge brings the bar back only when the pointer rests there a moment
- Started at login: out of sight until it flies in; Plasma's notification pop-ups are hidden
  for now (notifications still arrive and stay in the history)

* Mon Dec 28 2026 Jaskeerat Sethi <9060866+jskrt@users.noreply.github.com> - 0.4-1
- Hides like the dock: out of sight until the pointer touches the top edge, floating over
  the windows (on by default; Bar Settings, Appearance); stays as long as the dock does
- Shown while the screen is locked or you're logging in, and a moment after
- App menus never wait on the app (no more hiccups); menus sized for their shortcuts

* Sun Dec 27 2026 Jaskeerat Sethi <9060866+jskrt@users.noreply.github.com> - 0.3-1
- A floating bar: a long rounded pill a little away from the screen's edges, like the dock
  (on by default; Bar Settings, Appearance, Floating)

* Sun Dec 27 2026 Jaskeerat Sethi <9060866+jskrt@users.noreply.github.com> - 0.2-1
- A bar on every screen (or on the one you choose)
- App menus from the keyboard: Ctrl+F2
- KDE Connect: your phone on the bar (battery, ring, send files or the clipboard, browse)
- Wi-Fi: show the password you're typing

* Sun Dec 27 2026 Jaskeerat Sethi <9060866+jskrt@users.noreply.github.com> - 0.1-1
- First release
