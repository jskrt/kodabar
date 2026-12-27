// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// Screen brightness, for the dropdown the brightness keys show: read from and set through
// PowerDevil (org.kde.ScreenBrightness), without Plasma's own on-screen popup.
#pragma once

#include <QObject>
#include <QString>

class Brightness : public QObject
{
    Q_OBJECT
    // the built-in screen (or the first that can dim)
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(qreal level READ level NOTIFY changed)   // 0..1

public:
    explicit Brightness(QObject *parent = nullptr);

    bool available() const { return !m_display.isEmpty() && m_max > 0; }
    qreal level() const { return m_max > 0 ? qreal(m_value) / m_max : 0; }

    // never all the way to black
    Q_INVOKABLE void set(qreal level);

Q_SIGNALS:
    void changed();
    // changed by something else (the brightness keys, another app): show it
    void changedElsewhere();

private Q_SLOTS:
    void pickDisplay();
    void onBrightnessChanged(const QString &display, int value, const QString &sourceClient, const QString &context);
    void onBrightnessRangeChanged(const QString &display, int max, int value);

private:
    QString m_display;   // PowerDevil's D-Bus name for the screen, e.g. "display0"
    int m_value = 0;
    int m_max = 0;
};
