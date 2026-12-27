// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// Plasma widgets inside kodabar: a small Plasma "corona" (the thing that owns widgets, like
// plasmashell's), with one containment along the top edge. Everything on the bar is kodabar's
// own; the one Plasma widget run here is the notifications widget, never shown, because it is
// what draws the notification popups (kodabar's bell replaces its icon).
//
// The widget and its settings are kept in ~/.config/kodabar-appletsrc.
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

private:
    Plasma::Applet *applet(const QString &plugin, bool create);
    Plasma::Containment *m_containment = nullptr;
};
