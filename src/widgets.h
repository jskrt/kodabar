// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// Plasma widgets inside kodabar: a small Plasma "corona" (the thing that owns widgets, like
// plasmashell's), with one horizontal containment along the top edge. kodabar asks it for a
// widget by its plugin id (the system tray, a clock, …) and puts the widget's item on the bar;
// the widget's popups open below it, as they would on a Plasma panel.
//
// Widgets and their settings are kept in ~/.config/kodabar-appletsrc.
#pragma once

#include <Plasma/Corona>

class QQuickItem;

class Widgets : public Plasma::Corona
{
    Q_OBJECT

public:
    explicit Widgets(QObject *parent = nullptr);

    QRect screenGeometry(uint id) const override;
    QRegion availableScreenRegion(uint id) const override;
    QRect availableScreenRect(uint id) const override;

    // The bar item of a widget (loaded the first time it's asked for), or null
    Q_INVOKABLE QQuickItem *item(const QString &plugin);
    // The plugin id of a loaded widget whose id ends with `suffix` (".digitalclock"), or ""
    Q_INVOKABLE QString find(const QString &suffix) const;
    // A widget's name and icon, by its plugin id: { name, icon }
    Q_INVOKABLE QVariantMap info(const QString &plugin) const;
    // Opens a widget's own settings
    Q_INVOKABLE void configure(const QString &plugin);

private:
    Plasma::Applet *applet(const QString &plugin, bool create);
    Plasma::Containment *m_containment = nullptr;
};
