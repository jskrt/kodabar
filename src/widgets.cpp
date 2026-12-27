// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
#include "widgets.h"

#include <KConfigGroup>
#include <KPackage/Package>
#include <KPackage/PackageLoader>
#include <KPluginMetaData>
#include <KSharedConfig>
#include <Plasma/Applet>
#include <Plasma/Containment>
#include <PlasmaQuick/AppletQuickItem>

#include <QAction>
#include <QGuiApplication>
#include <QQuickItem>
#include <QScreen>
#include <functional>

namespace
{
const auto kLayout = QStringLiteral("kodabar-appletsrc");

// First run: the containment kodabar's hidden Plasma widgets live in. (Everything on the bar is
// kodabar's own; only the notifications widget runs here, unseen, for the popups.)
void createLayout()
{
    KSharedConfig::Ptr ours = KSharedConfig::openConfig(kLayout);
    KConfigGroup oursContainments(ours, QStringLiteral("Containments"));
    if (!oursContainments.groupList().isEmpty()) {
        return;
    }
    KConfigGroup c = oursContainments.group(QStringLiteral("1"));
    c.writeEntry("plugin", QStringLiteral("empty"));
    c.writeEntry("formfactor", int(Plasma::Types::Horizontal));
    c.writeEntry("location", int(Plasma::Types::TopEdge));
    c.writeEntry("lastScreen", 0);
    c.writeEntry("immutability", 1);
    ours->syncNow();
}
}

// Widgets kodabar always runs, written into the layout before it's loaded (Plasma only gives
// a widget a bar item when it comes from the layout): the notifications widget, which shows the
// notification popups (kodabar has its own bell, so this one is never shown on the bar).
static void ensureWidgets(const QStringList &plugins)
{
    KSharedConfig::Ptr ours = KSharedConfig::openConfig(kLayout);
    KConfigGroup applets = KConfigGroup(ours, QStringLiteral("Containments")).group(QStringLiteral("1")).group(QStringLiteral("Applets"));
    int maxId = 1;
    QStringList present;
    std::function<void(const KConfigGroup &)> scan = [&](const KConfigGroup &g) {
        for (const QString &child : g.groupList()) {
            bool ok = false;
            const int id = child.toInt(&ok);
            if (ok) {
                maxId = qMax(maxId, id);
            }
            const KConfigGroup c = g.group(child);
            if (c.hasKey("plugin")) {
                present << c.readEntry("plugin");
            }
            scan(c);
        }
    };
    scan(KConfigGroup(ours, QStringLiteral("Containments")));
    for (const QString &plugin : plugins) {
        // (only at the top level: one inside the tray doesn't count)
        bool atTop = false;
        for (const QString &child : applets.groupList()) {
            atTop = atTop || applets.group(child).readEntry("plugin") == plugin;
        }
        if (!atTop) {
            applets.group(QString::number(++maxId)).writeEntry("plugin", plugin);
        }
    }
    ours->syncNow();
}

Widgets::Widgets(QObject *parent)
    : Plasma::Corona(parent)
{
    KPackage::Package package = KPackage::PackageLoader::self()->loadPackage(QStringLiteral("Plasma/Shell"));
    package.setPath(QStringLiteral("org.kde.plasma.desktop"));
    setKPackage(package);

    createLayout();
    ensureWidgets({QStringLiteral("org.kde.plasma.notifications")});
    loadLayout(kLayout);
    for (Plasma::Containment *c : containments()) {
        if (!m_containment) {
            m_containment = c;
        }
    }
    if (!m_containment) {
        m_containment = createContainment(QStringLiteral("empty"));
    }
    m_containment->setFormFactor(Plasma::Types::Horizontal);
    m_containment->setLocation(Plasma::Types::TopEdge);
    // popups float a little below the bar with all corners rounded, like kodabar's own menus
    // (as on a floating Plasma panel), rather than sitting flush with square top corners
    m_containment->setContainmentDisplayHints(Plasma::Types::ContainmentPrefersFloatingApplets);
    // no "remove this widget" and similar editing in kodabar
    if (QAction *remove = m_containment->internalAction(QStringLiteral("remove"))) {
        remove->deleteLater();
    }
    setImmutability(Plasma::Types::UserImmutable);
}

QRect Widgets::screenGeometry(uint) const
{
    return QGuiApplication::primaryScreen() ? QGuiApplication::primaryScreen()->geometry() : QRect();
}

QRegion Widgets::availableScreenRegion(uint id) const
{
    return availableScreenRect(id);
}

QRect Widgets::availableScreenRect(uint) const
{
    return QGuiApplication::primaryScreen() ? QGuiApplication::primaryScreen()->availableGeometry() : QRect();
}

Plasma::Applet *Widgets::applet(const QString &plugin, bool create)
{
    if (!m_containment) {
        return nullptr;
    }
    for (Plasma::Applet *a : m_containment->applets()) {
        if (a->pluginMetaData().pluginId() == plugin) {
            return a;
        }
    }
    if (!create) {
        return nullptr;
    }
    Plasma::Applet *a = m_containment->createApplet(plugin);
    requestConfigSync();
    return a;
}

QString Widgets::find(const QString &suffix) const
{
    if (m_containment) {
        for (Plasma::Applet *a : m_containment->applets()) {
            if (a->pluginMetaData().pluginId().endsWith(suffix)) {
                return a->pluginMetaData().pluginId();
            }
        }
    }
    return {};
}

QQuickItem *Widgets::item(const QString &plugin)
{
    Plasma::Applet *a = applet(plugin, true);
    if (!a) {
        return nullptr;
    }
    PlasmaQuick::AppletQuickItem *item = PlasmaQuick::AppletQuickItem::itemForApplet(a);
    if (item) {
        item->setProperty("hideOnWindowDeactivate", true);
    }
    return item;
}

QVariantMap Widgets::info(const QString &plugin) const
{
    const KPluginMetaData md = KPackage::PackageLoader::self()->loadPackage(QStringLiteral("Plasma/Applet"), plugin).metadata();
    KPluginMetaData meta = md.isValid() ? md : KPluginMetaData(QStringLiteral("plasma/applets/") + plugin);
    return {{QStringLiteral("name"), meta.isValid() && !meta.name().isEmpty() ? meta.name() : plugin},
            {QStringLiteral("icon"), meta.isValid() ? meta.iconName() : QString()}};
}

void Widgets::configure(const QString &plugin)
{
    if (Plasma::Applet *a = applet(plugin, false)) {
        if (QAction *configure = a->internalAction(QStringLiteral("configure"))) {
            configure->trigger();
        }
    }
}
