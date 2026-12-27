// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
#include "tray.h"

#include <QCoreApplication>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QFile>
#include <QIcon>
#include <QTimer>
#include <QUrl>
#include <QtEndian>

namespace
{
const auto kWatcher = QStringLiteral("org.kde.StatusNotifierWatcher");
const auto kWatcherPath = QStringLiteral("/StatusNotifierWatcher");
const auto kItemIface = QStringLiteral("org.kde.StatusNotifierItem");
const auto kProps = QStringLiteral("org.freedesktop.DBus.Properties");

// IconPixmap: a(iiay), each image ARGB32 in network byte order; take the largest
QImage readPixmap(const QVariant &value)
{
    if (!value.canConvert<QDBusArgument>()) {
        return {};
    }
    const QDBusArgument arg = value.value<QDBusArgument>();
    QImage best;
    arg.beginArray();
    while (!arg.atEnd()) {
        int w = 0, h = 0;
        QByteArray bytes;
        arg.beginStructure();
        arg >> w >> h >> bytes;
        arg.endStructure();
        if (w <= 0 || h <= 0 || bytes.size() < w * h * 4 || w * h <= best.width() * best.height()) {
            continue;
        }
        QImage img(w, h, QImage::Format_ARGB32);
        const quint32 *src = reinterpret_cast<const quint32 *>(bytes.constData());
        for (int i = 0; i < w * h; ++i) {
            reinterpret_cast<quint32 *>(img.bits())[i] = qFromBigEndian(src[i]);
        }
        best = img;
    }
    arg.endArray();
    return best;
}

// ToolTip: (s a(iiay) s s) = icon name, pixmaps, title, text
QString readToolTip(const QVariant &value)
{
    if (!value.canConvert<QDBusArgument>()) {
        return {};
    }
    const QDBusArgument arg = value.value<QDBusArgument>();
    QString icon, title, text;
    arg.beginStructure();
    arg >> icon;
    arg.beginArray();
    while (!arg.atEnd()) {
        arg.beginStructure();
        int w, h;
        QByteArray b;
        arg >> w >> h >> b;
        arg.endStructure();
    }
    arg.endArray();
    arg >> title >> text;
    arg.endStructure();
    return text.isEmpty() ? title : title + QStringLiteral(" — ") + text;
}
}

Tray::Tray(QObject *parent)
    : QObject(parent)
    , m_rebuild(new QTimer(this))
{
    m_rebuild->setSingleShot(true);
    m_rebuild->setInterval(50);
    connect(m_rebuild, &QTimer::timeout, this, &Tray::rebuildList);

    auto bus = QDBusConnection::sessionBus();
    bus.connect(kWatcher, kWatcherPath, kWatcher, QStringLiteral("StatusNotifierItemRegistered"), this, SLOT(onItemRegistered(QString)));
    bus.connect(kWatcher, kWatcherPath, kWatcher, QStringLiteral("StatusNotifierItemUnregistered"), this, SLOT(onItemUnregistered(QString)));
    // an app quitting without unregistering: drop its items
    m_services = new QDBusServiceWatcher(this);
    m_services->setConnection(bus);
    m_services->setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(m_services, &QDBusServiceWatcher::serviceUnregistered, this, &Tray::onServiceGone);
    registerHost();
}

void Tray::registerHost()
{
    auto bus = QDBusConnection::sessionBus();
    const QString host = QStringLiteral("org.kde.StatusNotifierHost-%1").arg(QCoreApplication::applicationPid());
    bus.registerService(host);
    auto msg = QDBusMessage::createMethodCall(kWatcher, kWatcherPath, kWatcher, QStringLiteral("RegisterStatusNotifierHost"));
    msg << host;
    bus.call(msg, QDBus::Block, 1000);

    // the items already there
    auto get = QDBusMessage::createMethodCall(kWatcher, kWatcherPath, kProps, QStringLiteral("Get"));
    get << kWatcher << QStringLiteral("RegisteredStatusNotifierItems");
    const QDBusReply<QDBusVariant> reply = bus.call(get, QDBus::Block, 1000);
    if (reply.isValid()) {
        for (const QString &item : reply.value().variant().toStringList()) {
            addItem(item);
        }
    }
}

void Tray::onItemRegistered(const QString &item)
{
    addItem(item);
}

void Tray::onItemUnregistered(const QString &item)
{
    // "service/path", or just "service" for the default path
    const QString key = item.contains(QLatin1Char('/')) ? item : item + QStringLiteral("/StatusNotifierItem");
    if (m_items.remove(key)) {
        m_order.removeAll(key);
        m_images.remove(key);
        m_rebuild->start();
    }
}

void Tray::onServiceGone(const QString &service)
{
    const QStringList keys = m_order;
    for (const QString &key : keys) {
        if (m_items.value(key).service == service) {
            onItemUnregistered(key);
        }
    }
    m_services->removeWatchedService(service);
}

void Tray::addItem(const QString &item)
{
    const int slash = item.indexOf(QLatin1Char('/'));
    Item it;
    it.service = slash < 0 ? item : item.left(slash);
    it.path = slash < 0 ? QStringLiteral("/StatusNotifierItem") : item.mid(slash);
    const QString key = it.service + it.path;
    if (m_items.contains(key)) {
        return;
    }
    m_items.insert(key, it);
    m_order << key;
    m_services->addWatchedService(it.service);
    // follow its changes
    auto bus = QDBusConnection::sessionBus();
    for (const char *signal : {"NewIcon", "NewAttentionIcon", "NewOverlayIcon", "NewTitle", "NewToolTip", "NewStatus", "NewMenu"}) {
        bus.connect(it.service, it.path, kItemIface, QString::fromLatin1(signal), this, SLOT(onItemChanged()));
    }
    refreshItem(key);
}

void Tray::onItemChanged()
{
    // (the slot isn't told which item sent it: re-read them all; there are few)
    for (const QString &key : m_order) {
        refreshItem(key);
    }
}

void Tray::refreshItem(const QString &key)
{
    if (!m_items.contains(key)) {
        return;
    }
    const Item it = m_items.value(key);
    auto msg = QDBusMessage::createMethodCall(it.service, it.path, kProps, QStringLiteral("GetAll"));
    msg << kItemIface;
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 2000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, key] {
        watcher->deleteLater();
        const QDBusPendingReply<QVariantMap> reply = *watcher;
        if (reply.isError() || !m_items.contains(key)) {
            return;
        }
        const QVariantMap p = reply.value();
        const QString status = p.value(QStringLiteral("Status"), QStringLiteral("Active")).toString();
        const bool attention = status == QLatin1String("NeedsAttention");
        QString iconName = p.value(attention ? QStringLiteral("AttentionIconName") : QStringLiteral("IconName")).toString();
        if (iconName.isEmpty()) {
            iconName = p.value(QStringLiteral("IconName")).toString();
        }
        const QString themePath = p.value(QStringLiteral("IconThemePath")).toString();
        QString icon;
        if (!iconName.isEmpty() && iconName.startsWith(QLatin1Char('/'))) {
            icon = QUrl::fromLocalFile(iconName).toString();   // a file
        } else if (!iconName.isEmpty() && !themePath.isEmpty()) {
            // an icon in the app's own folder: a file there, else the theme
            for (const QString &ext : {QStringLiteral(".svg"), QStringLiteral(".png")}) {
                const QString file = themePath + QLatin1Char('/') + iconName + ext;
                if (QFile::exists(file)) {
                    icon = QUrl::fromLocalFile(file).toString();
                    break;
                }
            }
            if (icon.isEmpty()) {
                icon = iconName;
            }
        } else if (!iconName.isEmpty() && QIcon::hasThemeIcon(iconName)) {
            icon = iconName;
        }
        if (icon.isEmpty()) {
            // a picture
            QImage img = readPixmap(p.value(attention ? QStringLiteral("AttentionIconPixmap") : QStringLiteral("IconPixmap")));
            if (img.isNull()) {
                img = readPixmap(p.value(QStringLiteral("IconPixmap")));
            }
            if (!img.isNull()) {
                m_images.insert(key, img);
                icon = QStringLiteral("image://tray/%1/%2").arg(QString::fromLatin1(QUrl::toPercentEncoding(key)), QString::number(++m_revision));
            } else {
                icon = iconName.isEmpty() ? QStringLiteral("application-x-executable") : iconName;
            }
        }
        const QString id = p.value(QStringLiteral("Id")).toString();
        const QString title = p.value(QStringLiteral("Title")).toString();
        Item &it = m_items[key];
        it.data = QVariantMap{
            {QStringLiteral("key"), key},
            {QStringLiteral("id"), id},
            {QStringLiteral("title"), title.isEmpty() ? id : title},
            {QStringLiteral("status"), status},
            {QStringLiteral("icon"), icon},
            {QStringLiteral("tooltip"), readToolTip(p.value(QStringLiteral("ToolTip")))},
            {QStringLiteral("menu"), p.value(QStringLiteral("Menu")).value<QDBusObjectPath>().path()},
            {QStringLiteral("service"), it.service},
            {QStringLiteral("itemIsMenu"), p.value(QStringLiteral("ItemIsMenu")).toBool()},
        };
        m_rebuild->start();
    });
}

void Tray::rebuildList()
{
    QVariantList list;
    for (const QString &key : std::as_const(m_order)) {
        const QVariantMap data = m_items.value(key).data;
        if (!data.isEmpty()) {
            list << data;
        }
    }
    if (list != m_list) {
        m_list = list;
        Q_EMIT itemsChanged();
    }
}

void Tray::call(const QString &key, const QString &method, const QVariantList &args)
{
    if (!m_items.contains(key)) {
        return;
    }
    const Item it = m_items.value(key);
    auto msg = QDBusMessage::createMethodCall(it.service, it.path, kItemIface, method);
    msg.setArguments(args);
    QDBusConnection::sessionBus().asyncCall(msg);
}

void Tray::activate(const QString &key, int x, int y)
{
    call(key, QStringLiteral("Activate"), {x, y});
}

void Tray::secondaryActivate(const QString &key, int x, int y)
{
    call(key, QStringLiteral("SecondaryActivate"), {x, y});
}

void Tray::contextMenu(const QString &key, int x, int y)
{
    call(key, QStringLiteral("ContextMenu"), {x, y});
}

void Tray::scroll(const QString &key, int delta, bool vertical)
{
    call(key, QStringLiteral("Scroll"), {delta, vertical ? QStringLiteral("vertical") : QStringLiteral("horizontal")});
}

QImage TrayImageProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
    // "<percent-encoded key>/<revision>"
    const QString key = QUrl::fromPercentEncoding(id.section(QLatin1Char('/'), 0, 0).toLatin1());
    QImage img = m_tray->image(key);
    if (size) {
        *size = img.size();
    }
    if (!img.isNull() && requestedSize.isValid()) {
        img = img.scaled(requestedSize, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }
    return img;
}
