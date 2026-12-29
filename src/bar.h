// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The bridge between the QML bar and the desktop: the layer-shell surface along the top edge
// (it reserves the bar's height, so maximized windows stop below it), blur and click-through
// regions for exactly the visible glass, the user's name and picture, and starting programs.
#pragma once

#include <QColor>
#include <QHash>
#include <QObject>
#include <functional>
#include <QStringList>
#include <QVariantList>

class QQuickWindow;
class QFileSystemWatcher;
class QScreen;
class QTimer;

class Bar : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.jskrt.kodabar")
    Q_PROPERTY(int height READ height CONSTANT)                 // the bar's own height (the window is taller, for menus)
    // Floating (General/floating, on by default): the bar is a long rounded pill `gap` px from the
    // top and sides of the screen, like the dock; off: a strip along the top edge (gap 0)
    Q_PROPERTY(int gap READ gap NOTIFY settingsChanged)
    Q_PROPERTY(QString userName READ userName CONSTANT)          // full name, or the login name
    Q_PROPERTY(QString userFace READ userFace CONSTANT)          // file URL of the user's picture, or ""
    Q_PROPERTY(QString version READ version CONSTANT)
    // How see-through the glass is: the dock's setting (searchdock's GlassOpacity), so the bar,
    // its menus and the dock always look like one piece of glass
    Q_PROPERTY(qreal glassOpacity READ glassOpacity NOTIFY glassOpacityChanged)
    // How long it stays after the pointer leaves, hiding: the dock's (searchdock's HideDelay), so
    // the two behave alike
    Q_PROPERTY(int hideDelay READ hideDelay NOTIFY glassOpacityChanged)
    // the screen is locked or Plasma's splash is up (logging in): an auto-hiding bar stays shown,
    // so it's there as the desktop arrives (and flies in with the dock); peekRequested after
    Q_PROPERTY(bool holdShown READ holdShown NOTIFY holdShownChanged)
    // started as you log in: out of sight until it flies in
    Q_PROPERTY(bool waitingToArrive READ waitingToArrive CONSTANT)
    // The glass's color: the color scheme's window background, as the dock uses (the QML here
    // runs in Plasma's engine, where Kirigami's colors come from the Plasma theme instead)
    Q_PROPERTY(QColor glassBase READ glassBase NOTIFY glassOpacityChanged)
    // Settings (~/.config/kodabarrc): read with setting(), bound through `revision` (bumps on change)
    Q_PROPERTY(int revision READ revision NOTIFY settingsChanged)
    Q_PROPERTY(bool startAtLogin READ startAtLogin WRITE setStartAtLogin NOTIFY settingsChanged)
    // monitors, by output name (for the "Screen" setting; "" = the primary one)
    Q_PROPERTY(QStringList screenNames READ screenNames NOTIFY screensChanged)

public:
    // `isBar`: false in the settings window's own process (no shortcut, no window to place)
    explicit Bar(QObject *parent = nullptr, bool isBar = true);

    // Makes a bar window for a screen (the QML); kodabar keeps one per screen it shows on
    void setWindowFactory(std::function<QQuickWindow *(QScreen *)> factory);

    int height() const { return 30; }
    int gap() const { return setting(QStringLiteral("General/floating"), true).toBool() ? 6 : 0; }
    // what's kept clear at the top of the screen for the bar: the gap, the bar and, floating,
    // the gap again below it (so maximized windows stop just under it)
    int reserved() const
    {
        // (auto-hide: none, it floats over the windows)
        return setting(QStringLiteral("General/autoHide"), true).toBool() ? 0 : height() + 2 * gap();
    }
    QString userName() const;
    QString userFace() const;
    QString version() const;
    qreal glassOpacity() const { return m_glassOpacity; }
    int hideDelay() const { return m_hideDelay; }
    bool holdShown() const { return m_locked || m_splash; }
    bool waitingToArrive() const { return m_waitingToArrive; }
    QColor glassBase() const;
    int revision() const { return m_revision; }
    bool startAtLogin() const;
    void setStartAtLogin(bool on);
    QStringList screenNames() const;
    // A bar on each screen it should be on (General/screen: "" = all, "primary", or an output
    // name, falling back to the primary when that one isn't connected), made or removed to match
    Q_INVOKABLE void syncWindows();

    // A setting, "Group/key" (e.g. "Items/weather", "Clock/showDate"), or `fallback`
    Q_INVOKABLE QVariant setting(const QString &key, const QVariant &fallback) const;
    Q_INVOKABLE void setSetting(const QString &key, const QVariant &value);
    // Apps with an icon in the tray right now (StatusNotifierItem): [{ id, title, icon }]
    Q_INVOKABLE QVariantList trayApps() const;
    // Opens the settings window (its own process, so it looks like any other app)
    Q_INVOKABLE void openSettingsWindow() const;
    // Holidays in the calendar need a region (Plasma's holiday plugin setting): set one from the
    // locale (en_US -> "us_en-us") if none is chosen yet
    Q_INVOKABLE void ensureHolidayRegion() const;

    // Glass: each shape { x, y, width, height, radius, clipTop (optional: only below this y), noInput (optional: blurred only) } is blurred and clickable; `clickRects` are
    // clickable too. Everything else in the window is see-through and clicks go to what's below.
    Q_INVOKABLE void setRegions(QQuickWindow *window, const QVariantList &shapes, const QVariantList &clickRects);
    // Above full-screen windows (while one is active: the bar hides and comes back from the top
    // edge), or with the other panels (normally)
    Q_INVOKABLE void setAboveFullScreen(QQuickWindow *window, bool on);
    // Keyboard focus for the bar's window: only while typing (a Wi-Fi password)
    Q_INVOKABLE void setKeyboard(QQuickWindow *window, bool on);
    // The weather to show (~/.config/kodabarrc [Weather]; first run: taken from Plasma's weather
    // widget): { source: "provider|weather|place|id", place: "Seattle, United States, US" }, or {}
    Q_INVOKABLE QVariantMap weatherStation() const;
    // The first of these programs that's installed, or ""
    Q_INVOKABLE QString findProgram(const QStringList &programs) const;
    // Starts a program, detached
    Q_INVOKABLE void run(const QString &program, const QStringList &args = {}) const;
    // one of KWin's window actions on the active window ("Window Close", "Window Fullscreen", …)
    Q_INVOKABLE void windowAction(const QString &name) const;
    // Calls a D-Bus method on the session bus (no arguments, answer ignored)
    Q_INVOKABLE void call(const QString &service, const QString &path, const QString &interface, const QString &method) const;

public Q_SLOTS:
    // D-Bus (io.github.jskrt.kodabar, /KodaBar): a second launch asks the running bar
    Q_SCRIPTABLE void OpenSystemMenu() { Q_EMIT menuRequested(QStringLiteral("system")); }
    // Opens a menu by name: "system", "app" (the app name's menu), "user", "clock", or one of the
    // app's menus by its label ("File", "Edit", …)
    Q_SCRIPTABLE void OpenMenu(const QString &name) { Q_EMIT menuRequested(name); }
    // the bar flies in as at logging in (shown for a moment first, so it can be seen)
    Q_SCRIPTABLE void Arrive() { Q_EMIT peekRequested(3000); Q_EMIT arriveRequested(); }
    // A window frame (kodaframe) shows the app's menus in its title bar: open menu `index` of
    // `menus` (JSON [{id, x, y, w, h}], where each menu's name is, in screen coordinates) under it;
    // the pointer sliding onto another of those names opens that one instead
    Q_SCRIPTABLE void OpenWindowMenu(const QString &service, const QString &path, const QString &menus, int index);
    Q_SCRIPTABLE void OpenSettings();

private Q_SLOTS:
    void onScreenLockChanged(bool locked);

Q_SIGNALS:
    void menuRequested(const QString &name);
    void windowMenuRequested(const QString &service, const QString &path, const QVariantList &menus, int index);
    void glassOpacityChanged();
    void settingsChanged();
    void holdShownChanged();
    void peekRequested(int milliseconds);
    void arriveRequested();   // logged in / unlocked: the bar flies in
    void screensChanged();
    void settingsRequested();

private:
    void readGlassOpacity();
    int m_hideDelay = 500;
    bool m_locked = false;
    bool m_splash = false;
    bool m_waitingToArrive = false;
    void watchLockAndSplash();
    qreal m_glassOpacity = 0.7;
    void setupWindow(QQuickWindow *window, QScreen *screen);
    QList<QScreen *> wantedScreens() const;
    std::function<QQuickWindow *(QScreen *)> m_factory;
    QHash<QScreen *, QQuickWindow *> m_windows;
    QTimer *m_sync = nullptr;
    bool m_isBar = true;
    QByteArray m_lastSettings;
    void watchSettings();

    int m_revision = 0;
};
