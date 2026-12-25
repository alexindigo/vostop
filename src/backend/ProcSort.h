/*
 * vostop - sort rules of the process lists: which readings can be sorted,
 * one comparator for flat and grouped lists, and how the choice is stored.
 */
#pragma once

#include <QString>
#include <QStringList>

#include <optional>

QT_BEGIN_NAMESPACE
class QModelIndex;
QT_END_NAMESPACE

namespace ProcSort {

enum class Key { Name, Pid, Cpu, Memory, Read, Write, User, Threads, State, Ppid, Gpu };

struct Order {
	Key key = Key::Cpu;
	bool descending = true;

	bool operator==(const Order&) const = default;
};

//? The collector's own pair of settings for an order
struct LegacyOrder {
	QString sorting;
	bool reversed = false;

	bool operator==(const LegacyOrder&) const = default;
};

//* Stable names, used by settings, layout files and table columns
QString keyName(Key key);
std::optional<Key> keyFromName(const QString& name);
QStringList keyNames();

//* Per-process GPU use of a source row. Top has no named role for it, only the
//* display value of a column that comes and goes; -1 without a reading
double gpuReading(const QModelIndex& source);

//* Bytes per second, -1 when they cannot be read for this process
double readRate(const QModelIndex& source);
double writeRate(const QModelIndex& source);

//* Order of two source rows as QSortFilterProxyModel asks for it, which swaps
//* the sides when sorting descending. Missing readings come last either way,
//* equal ones go by process id
bool lessThan(const QModelIndex& left, const QModelIndex& right, const Order& order);

//* The order to show: GPU use can only be sorted while it is being read
Order effectiveOrder(const Order& wanted, bool gpuAvailable);

//* The stored order. Without one of our own, that of the collector settings
Order restoredOrder(const QString& name, bool descending, const LegacyOrder& legacy);

//* Empty for orders the collector has no name for
std::optional<LegacyOrder> legacyOrder(const Order& order);

}
