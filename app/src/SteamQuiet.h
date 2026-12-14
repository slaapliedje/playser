// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QObject>
#include <QtQml/qqmlregistration.h>

class QNetworkAccessManager;

// Steam's Do Not Disturb (no friend or chat notifications) while `quiet` is
// true: turned on if it was off, and off again afterwards. A film shouldn't
// be interrupted by "a friend is now playing".
//
// Steam has no command for it; its interface does (the friends setting
// bDoNotDisturbMode, as the profile menu's switch sets it). That is reached
// through the debug port of Steam's interface (127.0.0.1:8080), open while
// ~/.steam/steam/.cef-enable-remote-debugging exists, as Decky Loader keeps
// it. Without the port it does nothing.
//
// That Playser turned it on is kept in its settings, so that after a crash
// the next start turns it off again.
class SteamQuiet : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool quiet READ quiet WRITE setQuiet NOTIFY quietChanged)

public:
    explicit SteamQuiet(QObject *parent = nullptr);
    ~SteamQuiet() override;

    bool quiet() const { return m_quiet; }
    void setQuiet(bool quiet);

signals:
    void quietChanged();

private:
    // runs `expression` in Steam's interface; `done` gets its result
    // (a string), or nothing if Steam couldn't be reached
    void evaluate(const QString &expression, std::function<void(const QString &)> done);
    void turnOn();
    void turnOff();
    // turns it off and waits (up to 1.5 s) for Steam: when quitting
    void restoreNow();

    QNetworkAccessManager *m_network;
    bool m_quiet = false;
    quint64 m_generation = 0; // a later change wins over a reply in flight
};
