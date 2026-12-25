#include "LiveProbe.h"

#include <QByteArray>
#include <QDir>
#include <QFile>
#include <QList>

namespace {

QByteArray content(const QString& path) {
	QFile file(path);
	return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

//? First number of the line that starts with this key
double numberAfter(const QByteArray& text, const QByteArray& key) {
	const QList<QByteArray> lines = text.split('\n');
	for (const QByteArray& line : lines) {
		if (line.startsWith(key))
			return line.mid(key.size()).simplified().split(' ').first().toDouble();
	}
	return 0;
}

}

double LiveProbe::memTotal() const {
	return numberAfter(content(QStringLiteral("/proc/meminfo")), "MemTotal:") * 1024;
}

QVariantMap LiveProbe::processes() const {
	//? First, so a process that starts during the listing is in the count of
	//? forks since then
	const double forks = numberAfter(content(QStringLiteral("/proc/stat")), "processes ");
	QVariantMap pids;
	const QStringList entries = QDir(QStringLiteral("/proc")).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
	for (const QString& entry : entries) {
		bool isPid = false;
		entry.toULongLong(&isPid);
		if (isPid)
			pids.insert(entry, true);
	}
	return {{QStringLiteral("pids"), pids}, {QStringLiteral("forks"), forks}};
}

QVariantMap LiveProbe::netCounters(const QString& iface) const {
	const QString folder = QStringLiteral("/sys/class/net/%1/statistics/").arg(iface);
	const QByteArray down = content(folder + QStringLiteral("rx_bytes")).trimmed();
	const QByteArray up = content(folder + QStringLiteral("tx_bytes")).trimmed();
	if (down.isEmpty() || up.isEmpty())
		return {};
	return {{QStringLiteral("down"), down.toDouble()}, {QStringLiteral("up"), up.toDouble()}};
}
