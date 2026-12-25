/*
 * vostop - sort rules of the process lists (implementation).
 */
#include "ProcSort.h"

#include <topqml/ProcessModel.h>

#include <QAbstractItemModel>

#include <array>
#include <utility>

namespace {

using ProcSort::Key;

const std::array<std::pair<Key, const char*>, 11> kKeyNames = {{
	{Key::Name, "name"}, {Key::Pid, "pid"}, {Key::Cpu, "cpu"}, {Key::Memory, "memory"},
	{Key::Read, "read"}, {Key::Write, "write"}, {Key::User, "user"}, {Key::Threads, "threads"},
	{Key::State, "state"}, {Key::Ppid, "ppid"}, {Key::Gpu, "gpu"},
}};

//? What the collector calls them; the first name of a key is the one written
const std::array<std::pair<Key, const char*>, 9> kLegacyNames = {{
	{Key::Cpu, "cpu lazy"}, {Key::Cpu, "cpu direct"}, {Key::Memory, "memory"}, {Key::Name, "name"},
	{Key::Name, "program"}, {Key::Name, "command"}, {Key::User, "user"}, {Key::Threads, "threads"},
	{Key::Pid, "pid"},
}};

bool isText(Key key) {
	return key == Key::Name || key == Key::User || key == Key::State;
}

QString textOf(const QModelIndex& source, Key key) {
	switch (key) {
	case Key::Name: return source.data(ProcessModel::NameRole).toString();
	case Key::User: return source.data(ProcessModel::UserRole).toString();
	default: return source.data(ProcessModel::StateRole).toString();
	}
}

double numberOf(const QModelIndex& source, Key key) {
	switch (key) {
	case Key::Cpu: return source.data(ProcessModel::CpuPctRole).toDouble();
	case Key::Memory: return source.data(ProcessModel::MemBytesRole).toDouble();
	case Key::Read: return ProcSort::readRate(source);
	case Key::Write: return ProcSort::writeRate(source);
	case Key::Threads: return source.data(ProcessModel::ThreadsRole).toDouble();
	case Key::Ppid: return source.data(ProcessModel::PpidRole).toDouble();
	case Key::Gpu: return ProcSort::gpuReading(source);
	default: return source.data(ProcessModel::PidRole).toDouble();
	}
}

//? The processor column of the collector is "not reversed" when descending,
//? every other one is reversed
bool reversedFor(Key key, bool descending) {
	return key == Key::Cpu ? !descending : descending;
}

double knownRate(const QModelIndex& source, int role) {
	return source.data(ProcessModel::IoKnownRole).toBool() ? source.data(role).toDouble() : -1.0;
}

}

namespace ProcSort {

QString keyName(Key key) {
	for (const auto& [known, name] : kKeyNames) {
		if (known == key)
			return QString::fromLatin1(name);
	}
	return {};
}

std::optional<Key> keyFromName(const QString& name) {
	for (const auto& [key, known] : kKeyNames) {
		if (name == QLatin1String(known))
			return key;
	}
	return std::nullopt;
}

QStringList keyNames() {
	QStringList names;
	for (const auto& entry : kKeyNames)
		names.append(QString::fromLatin1(entry.second));
	return names;
}

double gpuReading(const QModelIndex& source) {
	if (!source.isValid() || source.model()->columnCount() <= ProcessModel::GpuCol)
		return -1.0;
	const QVariant value = source.siblingAtColumn(ProcessModel::GpuCol).data(Qt::DisplayRole);
	return value.isValid() ? value.toDouble() : -1.0;
}

double readRate(const QModelIndex& source) {
	return knownRate(source, ProcessModel::IoReadRateRole);
}

double writeRate(const QModelIndex& source) {
	return knownRate(source, ProcessModel::IoWriteRateRole);
}

bool lessThan(const QModelIndex& left, const QModelIndex& right, const Order& order) {
	if (isText(order.key)) {
		const int compared = textOf(left, order.key).compare(textOf(right, order.key), Qt::CaseInsensitive);
		if (compared != 0)
			return compared < 0;
	} else {
		const double a = numberOf(left, order.key);
		const double b = numberOf(right, order.key);
		const bool aMissing = a < 0;
		const bool bMissing = b < 0;
		if (aMissing != bMissing)
			return order.descending ? aMissing : bMissing;
		if (!aMissing && a != b)
			return a < b;
	}
	const auto a = left.data(ProcessModel::PidRole).toULongLong();
	const auto b = right.data(ProcessModel::PidRole).toULongLong();
	return order.descending ? a > b : a < b;
}

Order effectiveOrder(const Order& wanted, bool gpuAvailable) {
	return wanted.key == Key::Gpu && !gpuAvailable ? Order{} : wanted;
}

Order restoredOrder(const QString& name, bool descending, const LegacyOrder& legacy) {
	if (const auto key = keyFromName(name))
		return {*key, descending};
	for (const auto& [key, known] : kLegacyNames) {
		if (legacy.sorting == QLatin1String(known))
			return {key, reversedFor(key, true) == legacy.reversed};
	}
	return {};
}

std::optional<LegacyOrder> legacyOrder(const Order& order) {
	for (const auto& [key, name] : kLegacyNames) {
		if (key == order.key)
			return LegacyOrder{QString::fromLatin1(name), reversedFor(key, order.descending)};
	}
	return std::nullopt;
}

}
