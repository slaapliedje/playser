// SPDX-License-Identifier: GPL-3.0-or-later
#include "SteamQuiet.h"

#include <QCoreApplication>
#include <QEventLoop>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QSettings>
#include <QTimer>
#include <QWebSocket>

namespace {

const char *kTurnedOnKey = "steam/doNotDisturbByPlayser";

// the friends store, as Steam's interface keeps it; "none" when this Steam
// hasn't one (a newer Steam may move it)
const char *kStore = "const f = window.friendStore && window.friendStore.m_FriendsUIFriendStore;"
                     "if (!f || !f.SetUserDoNotDisturb || !f.GetUserDoNotDisturb) return 'none';";

QSettings settings()
{
    return QSettings(QStringLiteral("playser"), QStringLiteral("playser"));
}

}

SteamQuiet::SteamQuiet(QObject *parent)
    : QObject(parent)
    , m_network(new QNetworkAccessManager(this))
{
    // left on by a Playser that didn't get to turn it off
    if (settings().value(kTurnedOnKey).toBool())
        turnOff();
    // quitting: before anything else shuts down (stopping a stuck stream
    // can take until Steam kills the app)
    connect(qApp, &QCoreApplication::aboutToQuit, this, &SteamQuiet::restoreNow);
}

SteamQuiet::~SteamQuiet()
{
    restoreNow();
}

void SteamQuiet::restoreNow()
{
    if (!settings().value(kTurnedOnKey).toBool())
        return;
    // quitting mid-film: wait (briefly) for Steam, or the next start does it
    ++m_generation;
    QEventLoop loop;
    bool finished = false;
    evaluate(QStringLiteral("(() => { %1 f.SetUserDoNotDisturb(false); return 'off' })()").arg(kStore),
             [&](const QString &result) {
                 if (result == QLatin1String("off")) {
                     settings().remove(kTurnedOnKey);
                     qInfo("steam: do not disturb off");
                 }
                 finished = true;
                 loop.quit();
             });
    QTimer::singleShot(1500, &loop, &QEventLoop::quit);
    if (!finished)
        loop.exec();
}

void SteamQuiet::setQuiet(bool quiet)
{
    if (quiet == m_quiet)
        return;
    m_quiet = quiet;
    emit quietChanged();
    if (quiet)
        turnOn();
    else
        turnOff();
}

void SteamQuiet::turnOn()
{
    const quint64 generation = ++m_generation;
    // only if it was off: the user's own Do Not Disturb stays theirs
    evaluate(QStringLiteral("(() => { %1 if (f.GetUserDoNotDisturb()) return 'already';"
                            " f.SetUserDoNotDisturb(true); return 'on' })()").arg(kStore),
             [this, generation](const QString &result) {
                 if (result == QLatin1String("on")) {
                     settings().setValue(kTurnedOnKey, true);
                     qInfo("steam: do not disturb on");
                     if (generation != m_generation || !m_quiet)
                         turnOff(); // the film ended meanwhile
                 } else if (!result.isEmpty() && result != QLatin1String("already")) {
                     qInfo("steam: no do not disturb in this Steam (%s)", qPrintable(result));
                 }
             });
}

void SteamQuiet::turnOff()
{
    if (!settings().value(kTurnedOnKey).toBool())
        return;
    const quint64 generation = ++m_generation;
    evaluate(QStringLiteral("(() => { %1 f.SetUserDoNotDisturb(false); return 'off' })()").arg(kStore),
             [this, generation](const QString &result) {
                 if (result != QLatin1String("off"))
                     return; // Steam not reachable: the next start tries again
                 settings().remove(kTurnedOnKey);
                 qInfo("steam: do not disturb off");
                 if (generation != m_generation && m_quiet)
                     turnOn(); // a film started meanwhile
             });
}

void SteamQuiet::evaluate(const QString &expression, std::function<void(const QString &)> done)
{
    QNetworkRequest request(QUrl(QStringLiteral("http://127.0.0.1:8080/json")));
    request.setTransferTimeout(2000);
    QNetworkReply *reply = m_network->get(request);
    connect(reply, &QNetworkReply::finished, this, [this, reply, expression, done] {
        reply->deleteLater();
        QUrl socketUrl;
        if (reply->error() == QNetworkReply::NoError)
            for (const QJsonValue &target : QJsonDocument::fromJson(reply->readAll()).array())
                if (target[QStringLiteral("title")].toString() == QLatin1String("SharedJSContext"))
                    socketUrl = QUrl(target[QStringLiteral("webSocketDebuggerUrl")].toString());
        if (!socketUrl.isValid()) {
            done({}); // no Steam, or its debug port is closed
            return;
        }
        auto *socket = new QWebSocket(QString(), QWebSocketProtocol::VersionLatest, this);
        auto finish = std::make_shared<bool>(false);
        auto end = [socket, done, finish](const QString &result) {
            if (*finish)
                return;
            *finish = true;
            socket->close();
            socket->deleteLater();
            done(result);
        };
        connect(socket, &QWebSocket::connected, socket, [socket, expression] {
            const QJsonObject call {
                { "id", 1 },
                { "method", "Runtime.evaluate" },
                { "params", QJsonObject { { "expression", expression }, { "returnByValue", true } } },
            };
            socket->sendTextMessage(QString::fromUtf8(QJsonDocument(call).toJson(QJsonDocument::Compact)));
        });
        connect(socket, &QWebSocket::textMessageReceived, socket, [end](const QString &message) {
            const QJsonObject answer = QJsonDocument::fromJson(message.toUtf8()).object();
            if (answer[QStringLiteral("id")].toInt() != 1)
                return;
            const QJsonObject result = answer[QStringLiteral("result")][QStringLiteral("result")].toObject();
            end(result[QStringLiteral("value")].toString(QStringLiteral("error")));
        });
        connect(socket, &QWebSocket::errorOccurred, socket, [end] { end({}); });
        QTimer::singleShot(3000, socket, [end] { end({}); });
        socket->open(socketUrl);
    });
}
