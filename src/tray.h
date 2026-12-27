// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// Apps' tray icons (the StatusNotifierItem standard: Discord, Spotify, Steam, KDE Connect, …).
// kodabar registers as the tray host (apps check that one exists before showing an icon), keeps
// the items' icon, title and status current, and passes clicks on. Their menus are DBusMenus,
// read like the app menus (a second AppMenu in QML) and shown as kodabar's own menus.
//
// Items reach QML as maps: { key, id, title, status ("Active" | "Passive" | "NeedsAttention"),
//   icon (a theme icon name, or an image:// URL for a picture), tooltip, menu (object path, or ""),
//   service, itemIsMenu }
#pragma once

#include <QHash>
#include <QImage>
#include <QObject>
#include <QQuickImageProvider>
#include <QVariantList>

class QTimer;
class QDBusServiceWatcher;

class Tray : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)

public:
    explicit Tray(QObject *parent = nullptr);

    QVariantList items() const { return m_list; }
    QImage image(const QString &key) const { return m_images.value(key); }

    // a left click (or the app's own popup); x, y: where (global, for apps that place a window there)
    Q_INVOKABLE void activate(const QString &key, int x, int y);
    // a middle click
    Q_INVOKABLE void secondaryActivate(const QString &key, int x, int y);
    // the app draws its own menu (no DBusMenu): ask it to
    Q_INVOKABLE void contextMenu(const QString &key, int x, int y);
    Q_INVOKABLE void scroll(const QString &key, int delta, bool vertical);

Q_SIGNALS:
    void itemsChanged();

private Q_SLOTS:
    void onItemRegistered(const QString &item);
    void onItemUnregistered(const QString &item);
    void onItemChanged();
    void onServiceGone(const QString &service);

private:
    struct Item {
        QString service;
        QString path;
        QVariantMap data;
    };
    void registerHost();
    void addItem(const QString &item);
    void refreshItem(const QString &key);
    void rebuildList();
    void call(const QString &key, const QString &method, const QVariantList &args);

    QHash<QString, Item> m_items;      // by "service/path"
    QStringList m_order;               // keys, in the order they came
    QHash<QString, QImage> m_images;   // pictures (IconPixmap), by key
    QVariantList m_list;
    QTimer *m_rebuild = nullptr;
    QDBusServiceWatcher *m_services = nullptr;   // the items' apps (to drop their items when they quit)
    int m_revision = 0;
};

// image://tray/<key>/<revision>: an item's picture
class TrayImageProvider : public QQuickImageProvider
{
public:
    explicit TrayImageProvider(Tray *tray)
        : QQuickImageProvider(QQuickImageProvider::Image)
        , m_tray(tray)
    {
    }
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
    Tray *m_tray;
};
