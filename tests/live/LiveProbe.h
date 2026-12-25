//? What the kernel says, read apart from the collectors, for the live test
#pragma once

#include <QObject>
#include <QString>
#include <QVariantMap>

class LiveProbe : public QObject {
	Q_OBJECT

public:
	using QObject::QObject;

	//* MemTotal of /proc/meminfo in bytes, 0 when it cannot be read
	Q_INVOKABLE double memTotal() const;

	//* {pids: {"<pid>": true}, forks}: the processes there are now, and how
	//* many have been started since boot
	Q_INVOKABLE QVariantMap processes() const;

	//* {down, up} of an interface as counted by the kernel, empty when unknown
	Q_INVOKABLE QVariantMap netCounters(const QString& iface) const;
};
