// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
#include "bar.h"

#include <KConfigGroup>
#include <KGlobalAccel>
#include <KSharedConfig>
#include <KUser>
#include <KWindowEffects>
#include <LayerShellQt/Window>

#include <QAction>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QStandardPaths>
#include <QGuiApplication>
#include <QLocale>
#include <QPalette>
#include <QProcess>
#include <QJsonDocument>
#include <QQuickWindow>
#include <QRegion>
#include <QScreen>
#include <QTimer>
#include <QUrl>
#include <cmath>
#include <functional>
#include <qpa/qplatformnativeinterface.h>
#include <wayland-client.h>

namespace
{
// A rounded rectangle as a region, built from 1px rows near the corners (regions are made of
// rectangles); used for both the blur and the clickable area.
QRegion roundedRegion(const QRect &r, int radius)
{
    if (r.isEmpty()) {
        return {};
    }
    radius = qMin(radius, qMin(r.width(), r.height()) / 2);
    QRegion region(r.adjusted(0, radius, 0, -radius));
    for (int i = 0; i < radius; ++i) {
        const double dy = radius - i - 0.5;
        const int inset = radius - int(std::round(std::sqrt(double(radius) * radius - dy * dy)));
        region += QRect(r.left() + inset, r.top() + i, r.width() - 2 * inset, 1);
        region += QRect(r.left() + inset, r.bottom() - i, r.width() - 2 * inset, 1);
    }
    return region;
}

// Which parts of the window take clicks (Wayland input region); the rest clicks through.
// (QWindow::setMask can't be used: on Wayland it also stops the window from being drawn there.)
void setInputRegion(QWindow *window, const QRegion &region)
{
    auto *native = QGuiApplication::platformNativeInterface();
    auto *surface = static_cast<wl_surface *>(native->nativeResourceForWindow("surface", window));
    auto *compositor = static_cast<wl_compositor *>(native->nativeResourceForIntegration("compositor"));
    if (!surface || !compositor) {
        return;
    }
    wl_region *wlRegion = wl_compositor_create_region(compositor);
    for (const QRect &r : region) {
        wl_region_add(wlRegion, r.x(), r.y(), r.width(), r.height());
    }
    wl_surface_set_input_region(surface, wlRegion);
    wl_region_destroy(wlRegion);
    window->requestUpdate();   // the region applies with the next frame
}
}

Bar::Bar(QObject *parent, bool isBar)
    : QObject(parent)
    , m_isBar(isBar)
{
    watchSettings();
    if (m_isBar) {
        watchLockAndSplash();
    }
    if (!isBar) {
        return;   // the settings window's process: just the settings
    }

    // Alt+F1 opens the system menu (as it did on Plasma's panel; changeable in System Settings → Shortcuts)
    auto *menuAction = new QAction(QStringLiteral("Open the system menu"), this);
    menuAction->setObjectName(QStringLiteral("system-menu"));
    connect(menuAction, &QAction::triggered, this, &Bar::OpenSystemMenu);
    KGlobalAccel::self()->setDefaultShortcut(menuAction, {QKeySequence(Qt::ALT | Qt::Key_F1)});
    KGlobalAccel::self()->setShortcut(menuAction, {QKeySequence(Qt::ALT | Qt::Key_F1)});

    // Ctrl+F2 (as on a Mac) opens the app's menus for the keyboard: arrows to move, Enter to choose
    auto *keysAction = new QAction(QStringLiteral("Open the app menus with the keyboard"), this);
    keysAction->setObjectName(QStringLiteral("app-menus"));
    connect(keysAction, &QAction::triggered, this, [this] { Q_EMIT menuRequested(QStringLiteral("keyboard")); });
    KGlobalAccel::self()->setDefaultShortcut(keysAction, {QKeySequence(Qt::CTRL | Qt::Key_F2)});
    KGlobalAccel::self()->setShortcut(keysAction, {QKeySequence(Qt::CTRL | Qt::Key_F2)});

    // follow the dock's glass setting live
    readGlassOpacity();
    const QString path = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/searchdockrc");
    auto *watcher = new QFileSystemWatcher(this);
    if (QFile::exists(path)) {
        watcher->addPath(path);
    }
    watcher->addPath(QFileInfo(path).absolutePath());   // (also notices the file being created or replaced)
    auto reload = [this, watcher, path] {
        if (QFile::exists(path) && !watcher->files().contains(path)) {
            watcher->addPath(path);
        }
        readGlassOpacity();
    };
    connect(watcher, &QFileSystemWatcher::fileChanged, this, reload);
    connect(watcher, &QFileSystemWatcher::directoryChanged, this, reload);
}

QColor Bar::glassBase() const
{
    return QGuiApplication::palette().color(QPalette::Active, QPalette::Window);
}

void Bar::readGlassOpacity()
{
    KSharedConfig::Ptr config = KSharedConfig::openConfig(QStringLiteral("searchdockrc"), KConfig::SimpleConfig);
    config->reparseConfiguration();
    const qreal opacity = qBound(0.3, KConfigGroup(config, QStringLiteral("General")).readEntry("GlassOpacity", 0.7), 1.0);
    const int delay = qBound(0, KConfigGroup(config, QStringLiteral("General")).readEntry("HideDelay", 500), 3000);
    if (!qFuzzyCompare(opacity, m_glassOpacity) || delay != m_hideDelay) {
        m_glassOpacity = opacity;
        m_hideDelay = delay;
        Q_EMIT glassOpacityChanged();
    }
}

QList<QScreen *> Bar::wantedScreens() const
{
    const QString choice = setting(QStringLiteral("General/screen"), QString()).toString();
    if (choice.isEmpty()) {
        return QGuiApplication::screens();   // all of them
    }
    if (choice != QLatin1String("primary")) {
        for (QScreen *s : QGuiApplication::screens()) {
            if (s->name() == choice) {
                return {s};
            }
        }
    }
    return {QGuiApplication::primaryScreen()};
}

QStringList Bar::screenNames() const
{
    QStringList names;
    for (QScreen *s : QGuiApplication::screens()) {
        names << s->name();
    }
    return names;
}

void Bar::setWindowFactory(std::function<QQuickWindow *(QScreen *)> factory)
{
    m_factory = std::move(factory);
    m_sync = new QTimer(this);
    m_sync->setSingleShot(true);
    m_sync->setInterval(300);   // (monitors come and go in bursts)
    connect(m_sync, &QTimer::timeout, this, &Bar::syncWindows);
    auto later = [this] {
        Q_EMIT screensChanged();
        m_sync->start();
    };
    connect(qGuiApp, &QGuiApplication::screenAdded, this, later);
    connect(qGuiApp, &QGuiApplication::screenRemoved, this, later);
    connect(qGuiApp, &QGuiApplication::primaryScreenChanged, this, later);
    syncWindows();
}

void Bar::syncWindows()
{
    if (!m_factory) {
        return;
    }
    const QList<QScreen *> wanted = wantedScreens();
    // gone, or not wanted any more
    for (auto it = m_windows.begin(); it != m_windows.end();) {
        if (!wanted.contains(it.key()) || !QGuiApplication::screens().contains(it.key())) {
            it.value()->hide();
            it.value()->deleteLater();
            it = m_windows.erase(it);
        } else {
            ++it;
        }
    }
    // new
    for (QScreen *screen : wanted) {
        if (m_windows.contains(screen)) {
            continue;
        }
        QQuickWindow *window = m_factory(screen);
        if (!window) {
            continue;
        }
        setupWindow(window, screen);   // before it's shown: layer-shell roles can't change afterwards
        window->show();
        m_windows.insert(screen, window);
    }
    // the one on the primary screen takes the shortcuts and the volume / brightness keys
    QScreen *primary = QGuiApplication::primaryScreen();
    bool anyPrimary = false;
    for (auto it = m_windows.cbegin(); it != m_windows.cend(); ++it) {
        anyPrimary = anyPrimary || it.key() == primary;
    }
    bool first = true;
    for (auto it = m_windows.cbegin(); it != m_windows.cend(); ++it) {
        const bool isPrimary = anyPrimary ? it.key() == primary : first;
        it.value()->setProperty("primary", isPrimary);
        first = false;
    }
}

void Bar::setupWindow(QQuickWindow *window, QScreen *screen)
{
    window->setScreen(screen);
    // The surface covers the screen (menus open inside it); only the bar's strip is reserved,
    // and only the glass takes clicks.
    window->resize(screen->size());

    auto *layer = LayerShellQt::Window::get(window);
    // "dock": KWin then treats it as a panel (no rounded corners or other window effects on it)
    layer->setScope(QStringLiteral("dock"));
    layer->setLayer(LayerShellQt::Window::LayerTop);
    layer->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorLeft
                                                    | LayerShellQt::Window::AnchorRight));
    layer->setExclusiveZone(reserved());
    layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
    // this output, always (not wherever the compositor would put a new surface)
    layer->setWantsToBeOnActiveScreen(false);
    layer->setScreen(screen);
    window->setColor(Qt::transparent);
    connect(screen, &QScreen::geometryChanged, window, [window, screen] { window->resize(screen->size()); });
}

// For screenshots: KODABAR_DEMO_NAME / KODABAR_DEMO_FACE stand in for your name and photo
QString Bar::userName() const
{
    if (qEnvironmentVariableIsSet("KODABAR_DEMO_NAME")) {
        return qEnvironmentVariable("KODABAR_DEMO_NAME");
    }
    const KUser user;
    const QString full = user.property(KUser::FullName).toString();
    return full.isEmpty() ? user.loginName() : full;
}

QString Bar::userFace() const
{
    if (qEnvironmentVariableIsSet("KODABAR_DEMO_FACE")) {
        const QString face = qEnvironmentVariable("KODABAR_DEMO_FACE");
        return face.isEmpty() ? QString() : QUrl::fromLocalFile(face).toString();
    }
    const QString path = KUser().faceIconPath();
    return path.isEmpty() || !QFile::exists(path) ? QString() : QUrl::fromLocalFile(path).toString();
}

QString Bar::version() const
{
    return QCoreApplication::applicationVersion();
}

void Bar::setRegions(QQuickWindow *window, const QVariantList &shapes, const QVariantList &clickRects)
{
    if (!window) {
        return;
    }
    QRegion glass;
    QRegion clickableGlass;
    for (const QVariant &v : shapes) {
        const QVariantMap s = v.toMap();
        const QRect r = QRectF(s.value(QStringLiteral("x")).toReal(), s.value(QStringLiteral("y")).toReal(), s.value(QStringLiteral("width")).toReal(),
                               s.value(QStringLiteral("height")).toReal())
                            .toAlignedRect();
        QRegion shape = roundedRegion(r, qRound(s.value(QStringLiteral("radius")).toReal()));
        if (s.contains(QStringLiteral("clipTop"))) {   // only the part below this line (a shape sliding out of the bar)
            const int top = qRound(s.value(QStringLiteral("clipTop")).toReal());
            shape &= QRect(r.left(), top, r.width(), qMax(0, r.bottom() + 1 - top));
        }
        glass += shape;
        if (!s.value(QStringLiteral("noInput")).toBool()) {
            clickableGlass += shape;
        }
    }
    KWindowEffects::enableBlurBehind(window, !glass.isEmpty(), glass);
    QRegion clickable = clickableGlass;
    for (const QVariant &v : clickRects) {
        const QRect r = v.toRectF().toAlignedRect();
        if (!r.isEmpty()) {
            clickable += r;
        }
    }
    setInputRegion(window, clickable);
}

void Bar::setAboveFullScreen(QQuickWindow *window, bool on)
{
    if (window) {
        LayerShellQt::Window::get(window)->setLayer(on ? LayerShellQt::Window::LayerOverlay : LayerShellQt::Window::LayerTop);
    }
}

void Bar::setKeyboard(QQuickWindow *window, bool on)
{
    if (!window) {
        return;
    }
    LayerShellQt::Window::get(window)->setKeyboardInteractivity(on ? LayerShellQt::Window::KeyboardInteractivityOnDemand
                                                                   : LayerShellQt::Window::KeyboardInteractivityNone);
    if (on) {
        window->requestActivate();
    }
}

QVariantMap Bar::weatherStation() const
{
    KConfigGroup weather(KSharedConfig::openConfig(QStringLiteral("kodabarrc")), QStringLiteral("Weather"));
    if (!weather.hasKey("placeInfo")) {
        // first run: the station Plasma's weather widget uses (in the tray kodabar hosts, or on a Plasma panel)
        for (const QString &file : {QStringLiteral("kodabar-appletsrc"), QStringLiteral("plasma-org.kde.plasma.desktop-appletsrc")}) {
            KSharedConfig::Ptr config = KSharedConfig::openConfig(file, KConfig::SimpleConfig);
            std::function<bool(const KConfigGroup &)> find = [&](const KConfigGroup &group) {
                if (group.readEntry("plugin") == QLatin1String("org.kde.plasma.weather")) {
                    const KConfigGroup station = group.group(QStringLiteral("Configuration")).group(QStringLiteral("WeatherStation"));
                    if (station.hasKey("placeInfo")) {
                        station.copyTo(&weather);
                        weather.syncNow();
                        return true;
                    }
                }
                for (const QString &child : group.groupList()) {
                    if (find(group.group(child))) {
                        return true;
                    }
                }
                return false;
            };
            if (find(KConfigGroup(config, QStringLiteral("Containments")))) {
                break;
            }
        }
    }
    const QString provider = weather.readEntry("provider");
    const QString placeInfo = weather.readEntry("placeInfo");
    if (provider.isEmpty() || placeInfo.isEmpty()) {
        // a place chosen in kodabar's settings (no Plasma weather station behind it)
        const QString name = weather.readEntry("placeDisplayName");
        return name.isEmpty() ? QVariantMap() : QVariantMap{{QStringLiteral("place"), name}};
    }
    return {{QStringLiteral("source"), provider + QStringLiteral("|weather|") + placeInfo},
            {QStringLiteral("place"), weather.readEntry("placeDisplayName", placeInfo.section(QLatin1Char('|'), 0, 0))}};
}

QVariant Bar::setting(const QString &key, const QVariant &fallback) const
{
    const KConfigGroup group(KSharedConfig::openConfig(QStringLiteral("kodabarrc")), key.section(QLatin1Char('/'), 0, 0));
    const QString name = key.section(QLatin1Char('/'), 1);
    if (!group.hasKey(name)) {
        return fallback;
    }
    // stored as text: give back the fallback's type
    if (fallback.typeId() == QMetaType::Bool) {
        return group.readEntry(name, fallback.toBool());
    }
    if (fallback.typeId() == QMetaType::Int) {
        return group.readEntry(name, fallback.toInt());
    }
    return group.readEntry(name, fallback.toString());
}

void Bar::setSetting(const QString &key, const QVariant &value)
{
    KConfigGroup group(KSharedConfig::openConfig(QStringLiteral("kodabarrc")), key.section(QLatin1Char('/'), 0, 0));
    group.writeEntry(key.section(QLatin1Char('/'), 1), value);
    group.syncNow();
    ++m_revision;
    Q_EMIT settingsChanged();
}

namespace
{
QString autostartPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/autostart/io.github.jskrt.kodabar.desktop");
}
}

void Bar::ensureHolidayRegion() const
{
    KConfigGroup general(KSharedConfig::openConfig(QStringLiteral("plasma_calendar_holiday_regions")), QStringLiteral("General"));
    if (!general.readEntry("selectedRegions", QStringList()).isEmpty()) {
        return;
    }
    const QString name = QLocale().name();   // "en_US"
    const QString language = name.section(QLatin1Char('_'), 0, 0).toLower();
    const QString country = name.section(QLatin1Char('_'), 1, 1).toLower();
    if (country.isEmpty()) {
        return;
    }
    general.writeEntry("selectedRegions", QStringList{country + QLatin1Char('_') + language + QLatin1Char('-') + country});
    general.syncNow();
}

bool Bar::startAtLogin() const
{
    return QFile::exists(autostartPath());
}

void Bar::setStartAtLogin(bool on)
{
    if (on == startAtLogin()) {
        return;
    }
    if (on) {
        QDir().mkpath(QFileInfo(autostartPath()).absolutePath());
        QFile f(autostartPath());
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            f.write(QStringLiteral("[Desktop Entry]\nType=Application\nName=kodabar\nComment=Top bar\nExec=%1\nIcon=start-here-kde\n"
                                   "X-KDE-Wayland-Interfaces=org_kde_plasma_window_management,org_kde_plasma_shell\n")
                        .arg(QCoreApplication::applicationFilePath())
                        .toUtf8());
        }
    } else {
        QFile::remove(autostartPath());
    }
    ++m_revision;
    Q_EMIT settingsChanged();
}

QVariantList Bar::trayApps() const
{
    auto bus = QDBusConnection::sessionBus();
    const QDBusReply<QDBusVariant> reply = bus.call(
        [] {
            auto m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.StatusNotifierWatcher"), QStringLiteral("/StatusNotifierWatcher"),
                                                    QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
            m << QStringLiteral("org.kde.StatusNotifierWatcher") << QStringLiteral("RegisteredStatusNotifierItems");
            return m;
        }(),
        QDBus::Block, 500);
    QVariantList apps;
    if (!reply.isValid()) {
        return apps;
    }
    for (const QString &item : reply.value().variant().toStringList()) {
        // "service/path" (or just "service", at the default path)
        const int slash = item.indexOf(QLatin1Char('/'));
        const QString service = slash < 0 ? item : item.left(slash);
        const QString path = slash < 0 ? QStringLiteral("/StatusNotifierItem") : item.mid(slash);
        auto m = QDBusMessage::createMethodCall(service, path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
        m << QStringLiteral("org.kde.StatusNotifierItem");
        const QDBusReply<QVariantMap> props = bus.call(m, QDBus::Block, 300);
        if (!props.isValid()) {
            continue;
        }
        const QVariantMap p = props.value();
        const QString id = p.value(QStringLiteral("Id")).toString();
        if (id.isEmpty()) {
            continue;
        }
        const QString title = p.value(QStringLiteral("Title")).toString();
        apps << QVariantMap{{QStringLiteral("id"), id},
                            {QStringLiteral("title"), title.isEmpty() ? id : title},
                            {QStringLiteral("icon"), p.value(QStringLiteral("IconName")).toString()}};
    }
    return apps;
}

void Bar::openSettingsWindow() const
{
    auto bus = QDBusConnection::sessionBus();
    const QString service = QStringLiteral("io.github.jskrt.kodabar.Settings");
    if (bus.interface()->isServiceRegistered(service)) {
        // already open: bring it forward
        bus.asyncCall(QDBusMessage::createMethodCall(service, QStringLiteral("/KodaBar"), QStringLiteral("io.github.jskrt.kodabar"), QStringLiteral("OpenSettings")));
        return;
    }
    QProcess::startDetached(QCoreApplication::applicationFilePath(), {QStringLiteral("--settings-window")});
}

void Bar::OpenSettings()
{
    if (m_isBar) {
        openSettingsWindow();
    } else {
        Q_EMIT settingsRequested();   // (the settings window raises itself)
    }
}

// kodabarrc changed (by the settings window, which is another process, or by hand): apply it
void Bar::watchSettings()
{
    const QString path = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/kodabarrc");
    auto *watcher = new QFileSystemWatcher(this);
    watcher->addPath(QFileInfo(path).absolutePath());
    if (QFile::exists(path)) {
        watcher->addPath(path);
    }
    auto *debounce = new QTimer(this);
    debounce->setSingleShot(true);
    debounce->setInterval(100);
    connect(debounce, &QTimer::timeout, this, [this, watcher, path] {
        if (QFile::exists(path) && !watcher->files().contains(path)) {
            watcher->addPath(path);
        }
        const QByteArray now = [&] { QFile f(path); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray(); }();
        if (now == m_lastSettings) {
            return;
        }
        m_lastSettings = now;
        KSharedConfig::openConfig(QStringLiteral("kodabarrc"))->reparseConfiguration();
        ++m_revision;
        Q_EMIT settingsChanged();
        syncWindows();   // (which screens may have changed)
        for (QQuickWindow *window : std::as_const(m_windows)) {   // (floating may have changed)
            if (auto *layer = LayerShellQt::Window::get(window)) {
                layer->setExclusiveZone(reserved());
            }
        }
    });
    connect(watcher, &QFileSystemWatcher::fileChanged, debounce, qOverload<>(&QTimer::start));
    connect(watcher, &QFileSystemWatcher::directoryChanged, debounce, qOverload<>(&QTimer::start));
    QFile f(path);
    m_lastSettings = f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

QString Bar::findProgram(const QStringList &programs) const
{
    for (const QString &p : programs) {
        if (!QStandardPaths::findExecutable(p).isEmpty()) {
            return p;
        }
    }
    return {};
}

void Bar::run(const QString &program, const QStringList &args) const
{
    QProcess::startDetached(program, args);
}

void Bar::call(const QString &service, const QString &path, const QString &interface, const QString &method) const
{
    QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(service, path, interface, method));
}

// Logging in (Plasma's splash) and the lock screen: an auto-hiding bar stays shown meanwhile and
// for a moment after, so it's there as the desktop arrives (as the dock does)
void Bar::watchLockAndSplash()
{
    auto bus = QDBusConnection::sessionBus();
    const QString splash = QStringLiteral("org.kde.KSplash");
    auto *watcher = new QDBusServiceWatcher(splash, bus, QDBusServiceWatcher::WatchForRegistration | QDBusServiceWatcher::WatchForUnregistration, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, [this] {
        m_splash = true;
        Q_EMIT holdShownChanged();
    });
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        m_splash = false;
        Q_EMIT holdShownChanged();
        Q_EMIT peekRequested(2500);
        if (!m_locked) {
            Q_EMIT arriveRequested();
        }
    });
    m_splash = bus.interface()->isServiceRegistered(splash);
    bus.connect(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/ScreenSaver"), QStringLiteral("org.freedesktop.ScreenSaver"),
                QStringLiteral("ActiveChanged"), this, SLOT(onScreenLockChanged(bool)));
    const QDBusReply<bool> active = bus.call(QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/ScreenSaver"),
                                                                            QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("GetActive")));
    m_locked = active.isValid() && active.value();
    // Started as you log in (by the session's autostart): fly in once the desktop is there, and
    // stay out of sight until then
    QFile cgroup(QStringLiteral("/proc/self/cgroup"));
    const bool autostarted = cgroup.open(QIODevice::ReadOnly) && cgroup.readAll().contains("autostart");
    // (locked, at boot with the seamless login: it flies in at the unlock)
    m_waitingToArrive = m_locked || m_splash || autostarted;
    if (autostarted && !m_splash && !m_locked) {
        QTimer::singleShot(400, this, [this] {
            Q_EMIT peekRequested(3000);
            Q_EMIT arriveRequested();
        });
    }
}

void Bar::onScreenLockChanged(bool locked)
{
    m_locked = locked;
    Q_EMIT holdShownChanged();
    if (!locked) {
        Q_EMIT peekRequested(3000);   // unlocked: there as the desktop arrives, then hides as usual
        if (!m_splash) {
            Q_EMIT arriveRequested();   // (still starting up: when the splash closes)
        }
    }
}

void Bar::OpenWindowMenu(const QString &service, const QString &path, const QString &menus, int index)
{
    Q_EMIT windowMenuRequested(service, path, QJsonDocument::fromJson(menus.toUtf8()).toVariant().toList(), index);
}

void Bar::windowAction(const QString &name) const
{
    auto call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.kglobalaccel"), QStringLiteral("/component/kwin"),
                                               QStringLiteral("org.kde.kglobalaccel.Component"), QStringLiteral("invokeShortcut"));
    call << name;
    QDBusConnection::sessionBus().asyncCall(call);
}
