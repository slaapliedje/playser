// SPDX-License-Identifier: GPL-3.0-or-later
#include "VitureGlasses.h"

#include <QByteArray>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSettings>
#include <QtEndian>

#include <fcntl.h>
#include <unistd.h>

namespace {

constexpr quint16 kVendor = 0x35ca;
const QString kLeftIn3D = QStringLiteral("glasses/in3DByPlayser");

quint16 crc16(const char *data, int size)
{
    quint16 crc = 0xffff;
    for (int i = 0; i < size; ++i) {
        crc ^= quint16(uchar(data[i])) << 8;
        for (int bit = 0; bit < 8; ++bit)
            crc = crc & 0x8000 ? quint16((crc << 1) ^ 0x1021) : quint16(crc << 1);
    }
    return crc;
}

QByteArray command(quint16 id, const QByteArray &data)
{
    static quint16 counter = 0;
    QByteArray p(18 + data.size() + 1, '\0');
    p[0] = char(0xff);
    p[1] = char(0xfe);
    qToLittleEndian<quint16>(quint16(p.size() - 6), p.data() + 4);
    qToLittleEndian<quint16>(id, p.data() + 14);
    qToLittleEndian<quint16>(++counter, p.data() + 16);
    p.replace(18, data.size(), data);
    p[p.size() - 1] = 0x03;
    qToBigEndian<quint16>(crc16(p.constData() + 4, p.size() - 4), p.data() + 2);
    return p;
}

// the glasses' control interface: hidraw nodes of VITURE's vendor ID on
// USB interface 1, classic models only
QStringList controlNodes()
{
    QStringList nodes;
    const QDir hidraw("/sys/class/hidraw");
    for (const QString &name : hidraw.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString device = QFileInfo(hidraw.filePath(name + "/device")).canonicalFilePath();
        QFile uevent(device + "/uevent");
        if (!uevent.open(QIODevice::ReadOnly))
            continue;
        quint16 vendor = 0, product = 0;
        for (const QByteArray &line : uevent.readAll().split('\n'))
            if (line.startsWith("HID_ID=")) { // HID_ID=0003:000035CA:0000101D
                const QList<QByteArray> id = line.mid(7).split(':');
                if (id.size() == 3) {
                    vendor = id[1].toUShort(nullptr, 16);
                    product = id[2].toUShort(nullptr, 16);
                }
            }
        // the USB interface is the parent's name: "7-1:1.1"
        if (vendor == kVendor && product < 0x1200 && QFileInfo(device).dir().dirName().endsWith(".1"))
            nodes << "/dev/" + name;
    }
    return nodes;
}

}

bool VitureGlasses::setSideBySide(bool on)
{
    bool sent = false;
    for (const QString &node : controlNodes()) {
        const int fd = ::open(QFile::encodeName(node).constData(), O_WRONLY | O_NONBLOCK | O_CLOEXEC);
        if (fd < 0) {
            qWarning("glasses: can't open %s", qPrintable(node));
            continue;
        }
        // report ID 0, then the 64-byte report
        QByteArray report(1, '\0');
        report += command(0x08, QByteArray(1, on ? '2' : '1')).leftJustified(64, '\0');
        if (::write(fd, report.constData(), report.size()) == report.size()) {
            qInfo("glasses: asked for %s", on ? "3D" : "2D");
            sent = true;
        } else {
            qWarning("glasses: can't write to %s", qPrintable(node));
        }
        ::close(fd);
    }
    // left in 3D by a Playser that was killed: back to 2D when it next
    // starts (restoreAfterCrash)
    if (sent)
        QSettings(QStringLiteral("playser"), QStringLiteral("playser")).setValue(kLeftIn3D, on);
    return sent;
}

void VitureGlasses::restoreAfterCrash()
{
    if (QSettings(QStringLiteral("playser"), QStringLiteral("playser")).value(kLeftIn3D).toBool())
        setSideBySide(false);
}
