// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// kodabar: a top bar for KDE Plasma (Wayland) in one pane of glass: the system menu, the active
// app's name and menus (File, Edit, …), the user menu and the clock.
//
//   kodabar                start the bar
//   kodabar --system-menu  open the system menu of the running bar (bind it to a key if you like)
//   kodabar --menu File    open a menu by name (system, app, user, clock, or one of the app's)
//   kodabar --settings     open the settings (as does starting kodabar again)
#include "appmenu.h"
#include "bar.h"
#include "battery.h"
#include "bluetooth.h"
#include "brightness.h"
#include "nightlight.h"
#include "tray.h"
#include "devices.h"
#include "widgets.h"

#include <QCommandLineParser>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QApplication>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQmlApplicationEngine>
#include <QIcon>
#include <PlasmaQuick/PlasmaQuick>
#include <QQmlContext>
#include <QQuickWindow>
#include <QScreen>
#include <QUrl>
#include <QMetaEnum>
#include <QTimer>
#include <QWindow>

namespace
{
// For now (they're being redesigned) Plasma's notification pop-ups don't show: its notifications
// widget runs here (for the history and the bell), and any pop-up it opens is hidden straight away.
// Notifications still arrive and stay in the history.
class HideNotificationPopups : public QObject
{
public:
    using QObject::QObject;
    bool eventFilter(QObject *object, QEvent *event) override
    {
        if (event->type() == QEvent::Show) {
            auto *window = qobject_cast<QWindow *>(object);
            if (window && isNotificationPopup(window)) {
                window->setFlag(Qt::WindowTransparentForInput, true);
                window->setOpacity(0);
                QTimer::singleShot(0, window, &QWindow::hide);
            }
        }
        return false;
    }

private:
    static bool isNotificationPopup(QWindow *window)
    {
        // (Plasma's NotificationPopup, a QML type: its class name starts so)
        if (QByteArray(window->metaObject()->className()).startsWith("NotificationPopup")) {
            return true;
        }
        const QMetaObject *meta = window->metaObject();
        const int at = meta->indexOfProperty("type");
        if (at < 0 || !meta->property(at).isEnumType()) {
            return false;
        }
        const QMetaProperty property = meta->property(at);
        const char *key = property.enumerator().valueToKey(window->property("type").toInt());
        return key && (qstrcmp(key, "Notification") == 0 || qstrcmp(key, "CriticalNotification") == 0);
    }
};
}

static const auto kService = QStringLiteral("io.github.jskrt.kodabar");

int main(int argc, char *argv[])
{
    QCommandLineParser parser;
    parser.setApplicationDescription(QStringLiteral("A top bar with the system menu, app menus, user menu and clock in one pane of glass"));
    const QCommandLineOption helpOption = parser.addHelpOption();
    const QCommandLineOption versionOption = parser.addVersionOption();
    const QCommandLineOption menuOption(QStringLiteral("system-menu"), QStringLiteral("Open the system menu."));
    const QCommandLineOption settingsOption(QStringLiteral("settings"), QStringLiteral("Open the settings."));
    parser.addOption(settingsOption);
    QCommandLineOption settingsWindowOption(QStringLiteral("settings-window"), QStringLiteral("(Internal) Be the settings window."));
    settingsWindowOption.setFlags(QCommandLineOption::HiddenFromHelp);
    parser.addOption(settingsWindowOption);
    parser.addOption(menuOption);
    const QCommandLineOption openOption(QStringLiteral("menu"), QStringLiteral("Open a menu of the running bar: system, app, user, clock, or an app menu's name (File, Edit, …)."), QStringLiteral("name"));
    parser.addOption(openOption);

    // --help and --version work without a display
    {
        QCoreApplication cli(argc, argv);
        cli.setApplicationName(QStringLiteral("kodabar"));
        cli.setApplicationVersion(QStringLiteral(KODABAR_VERSION));
        if (parser.parse(cli.arguments()) && (parser.isSet(helpOption) || parser.isSet(versionOption) || parser.isSet(QStringLiteral("help-all")))) {
            parser.process(cli);   // prints and exits
        }
    }

    // The settings window: its own small process, an ordinary app window (with the desktop's
    // style and colors, which the bar's process doesn't have: it runs Plasma's engine)
    for (int i = 1; i < argc; ++i) {
        if (qstrcmp(argv[i], "--settings-window") == 0) {
            QApplication app(argc, argv);
            app.setApplicationName(QStringLiteral("kodabar"));
            app.setApplicationVersion(QStringLiteral(KODABAR_VERSION));
            app.setOrganizationDomain(QStringLiteral("jskrt.github.io"));
            QGuiApplication::setDesktopFileName(kService);
            app.setWindowIcon(QIcon::fromTheme(kService));
            auto bus = QDBusConnection::sessionBus();
            const QString service = kService + QStringLiteral(".Settings");
            if (bus.interface()->isServiceRegistered(service)) {
                return 0;   // already open
            }
            Bar settings(nullptr, false);
            bus.registerObject(QStringLiteral("/KodaBar"), &settings, QDBusConnection::ExportScriptableSlots);
            bus.registerService(service);
            QQmlApplicationEngine engine;
            engine.rootContext()->setContextProperty(QStringLiteral("Bar"), &settings);
            engine.load(QUrl(QStringLiteral("qrc:/qt/qml/KodaBar/Settings.qml")));
            if (engine.rootObjects().isEmpty()) {
                return 1;
            }
            return app.exec();
        }
    }

    // Plasma widgets expect what plasmashell sets up: a shared GL context, windows with alpha,
    // and a widgets application (for their context menus)
    QCoreApplication::setAttribute(Qt::AA_ShareOpenGLContexts);
    QQuickWindow::setDefaultAlphaBuffer(true);
    QApplication app(argc, argv);
    app.installEventFilter(new HideNotificationPopups(&app));
    app.setApplicationName(QStringLiteral("kodabar"));
    app.setApplicationVersion(QStringLiteral(KODABAR_VERSION));
    app.setOrganizationDomain(QStringLiteral("jskrt.github.io"));
    // Matches data/io.github.jskrt.kodabar.desktop, which asks KWin for the window list
    QGuiApplication::setDesktopFileName(kService);
    app.setQuitOnLastWindowClosed(false);
    parser.process(app);

    // One bar: if it's already running, hand the request over
    auto bus = QDBusConnection::sessionBus();
    if (bus.interface()->isServiceRegistered(kService)) {
        if (parser.isSet(menuOption) || parser.isSet(openOption)) {
            auto msg = QDBusMessage::createMethodCall(kService, QStringLiteral("/KodaBar"), kService, QStringLiteral("OpenMenu"));
            msg << (parser.isSet(openOption) ? parser.value(openOption) : QStringLiteral("system"));
            bus.call(msg);
        } else {
            // a plain second launch (e.g. from the app grid): open the settings
            bus.call(QDBusMessage::createMethodCall(kService, QStringLiteral("/KodaBar"), kService, QStringLiteral("OpenSettings")));
        }
        return 0;
    }

    if (QGuiApplication::platformName() != QLatin1String("wayland")) {
        qCritical("kodabar needs a Wayland session (it uses the layer-shell protocol); this one is \"%s\".",
                  qPrintable(QGuiApplication::platformName()));
        return 2;
    }

    Bar bar;
    AppMenu appMenu;
    Brightness brightness;
    Bluetooth bluetooth;
    Battery battery;
    NightLight nightLight;
    Tray tray;
    Devices devices;
    AppMenu trayMenu;   // the menus of tray icons (DBusMenu, like the app menus)
    bus.registerObject(QStringLiteral("/KodaBar"), &bar, QDBusConnection::ExportScriptableSlots);
    bus.registerService(kService);
    // We're a global menu bar: KDE's appmenu module turns on the menu registrar (apps then hand
    // their menus over instead of showing them in their windows) while this name is taken.
    bus.registerService(QStringLiteral("org.kde.kappmenuview"));

    // The bar's QML runs in Plasma's shared engine, so the widgets' items can live in its window
    auto engine = PlasmaQuick::globalEngine();
    Widgets widgets;
    engine->rootContext()->setContextProperty(QStringLiteral("Bar"), &bar);
    engine->rootContext()->setContextProperty(QStringLiteral("AppMenu"), &appMenu);
    engine->rootContext()->setContextProperty(QStringLiteral("Brightness"), &brightness);
    engine->rootContext()->setContextProperty(QStringLiteral("Bluetooth"), &bluetooth);
    engine->rootContext()->setContextProperty(QStringLiteral("Battery"), &battery);
    engine->rootContext()->setContextProperty(QStringLiteral("NightLight"), &nightLight);
    engine->rootContext()->setContextProperty(QStringLiteral("Tray"), &tray);
    engine->rootContext()->setContextProperty(QStringLiteral("Devices"), &devices);
    engine->rootContext()->setContextProperty(QStringLiteral("TrayMenu"), &trayMenu);
    engine->addImageProvider(QStringLiteral("tray"), new TrayImageProvider(&tray));
    engine->rootContext()->setContextProperty(QStringLiteral("Widgets"), &widgets);
    // one bar per screen it shows on (Bar makes and removes them as screens come and go)
    auto *component = new QQmlComponent(engine.get(), QUrl(QStringLiteral("qrc:/qt/qml/KodaBar/Main.qml")), &app);
    if (component->isError()) {
        qCritical().noquote() << component->errorString();
        return 1;
    }
    bar.setWindowFactory([component](QScreen *screen) -> QQuickWindow * {
        auto *window = qobject_cast<QQuickWindow *>(component->createWithInitialProperties({{QStringLiteral("screenName"), screen->name()}}));
        if (!window) {
            qCritical().noquote() << component->errorString();
        }
        return window;
    });
    if (parser.isSet(menuOption)) {
        QMetaObject::invokeMethod(&bar, &Bar::OpenSystemMenu, Qt::QueuedConnection);
    }
    if (parser.isSet(settingsOption)) {
        QMetaObject::invokeMethod(&bar, &Bar::OpenSettings, Qt::QueuedConnection);
    }
    return app.exec();
}
