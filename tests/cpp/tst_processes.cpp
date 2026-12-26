//? Process lists, order and shared view state over a model shaped like Top's
//? ProcessModel. No collector runs here.
#include "../PrivateConfig.h"
#include "ProcGrouped.h"
#include "ProcSort.h"
#include "ProcView.h"
#include "Settings.h"

#include <topqml/ProcessModel.h>

#include <QAbstractItemModelTester>
#include <QGuiApplication>
#include <QSettings>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>

#include <algorithm>
#include <initializer_list>
#include <utility>

using ProcSort::Key;
using ProcSort::Order;

namespace {

struct Process {
	quint64 pid;
	QString name;
	int category = 0;
	double cpu = 0;
	quint64 memory = 0;
	QString user = QStringLiteral("user");
	QChar state = QLatin1Char('S');
	bool ioKnown = true;
	double read = 0;
	double write = 0;
	double gpu = -1;
	quint64 threads = 1;
	quint64 ppid = 1;
	quint64 start = 1;
};

//? What Top calls the process with this id and start time
QString identity(quint64 pid, quint64 start = 1) {
	return QStringLiteral("%1:%2").arg(pid).arg(start);
}

//? Same roles, columns and signals as ProcessModel
class ProcessTable : public QAbstractTableModel {
public:
	int rowCount(const QModelIndex& parent = {}) const override { return parent.isValid() ? 0 : static_cast<int>(m_rows.size()); }
	int columnCount(const QModelIndex& parent = {}) const override {
		return parent.isValid() ? 0 : m_gpu ? ProcessModel::ColumnCount : ProcessModel::GpuCol;
	}

	QVariant data(const QModelIndex& index, int role) const override {
		const Process& row = m_rows.at(index.row());
		switch (role) {
		case Qt::DisplayRole:
			if (index.column() == ProcessModel::NameCol)
				return row.name;
			return index.column() == ProcessModel::GpuCol && row.gpu >= 0 ? QVariant(row.gpu) : QVariant();
		case ProcessModel::PidRole: return row.pid;
		case ProcessModel::NameRole: return row.name;
		case ProcessModel::CmdRole: return QString(row.name + QStringLiteral(" --flag"));
		case ProcessModel::CpuPctRole: return row.cpu;
		case ProcessModel::MemBytesRole: return row.memory;
		case ProcessModel::UserRole: return row.user;
		case ProcessModel::ThreadsRole: return row.threads;
		case ProcessModel::StateRole: return row.state;
		case ProcessModel::PpidRole: return row.ppid;
		case ProcessModel::IoReadRateRole: return row.read;
		case ProcessModel::IoWriteRateRole: return row.write;
		case ProcessModel::IoKnownRole: return row.ioKnown;
		case ProcessModel::CategoryRole: return row.category;
		case ProcessModel::GpuPctRole: return row.gpu;
		case ProcessModel::IdentityRole: return identity(row.pid, row.start);
		}
		return {};
	}

	QHash<int, QByteArray> roleNames() const override {
		return {
			{Qt::DisplayRole, "display"}, {ProcessModel::PidRole, "pid"}, {ProcessModel::NameRole, "name"},
			{ProcessModel::CmdRole, "cmd"}, {ProcessModel::CpuPctRole, "cpuPct"}, {ProcessModel::MemBytesRole, "memBytes"},
			{ProcessModel::UserRole, "user"}, {ProcessModel::ThreadsRole, "threads"}, {ProcessModel::StateRole, "state"},
			{ProcessModel::PpidRole, "ppid"}, {ProcessModel::IoReadRateRole, "ioReadRate"},
			{ProcessModel::IoWriteRateRole, "ioWriteRate"}, {ProcessModel::IoKnownRole, "ioKnown"},
			{ProcessModel::CategoryRole, "category"}, {ProcessModel::GpuPctRole, "gpuPct"},
			{ProcessModel::IdentityRole, "identity"},
		};
	}

	QString identityOf(quint64 pid) const {
		const int row = rowOf(pid);
		return row < rowCount() ? identity(pid, m_rows.at(row).start) : QString();
	}

	bool isLive(const QString& process) const {
		return std::any_of(m_rows.begin(), m_rows.end(), [&process](const Process& row) {
			return identity(row.pid, row.start) == process && row.state != QLatin1Char('X') && row.state != QLatin1Char('Z');
		});
	}

	void add(const Process& process) {
		beginInsertRows({}, rowCount(), rowCount());
		m_rows.append(process);
		endInsertRows();
	}

	void remove(quint64 pid) {
		const int row = rowOf(pid);
		beginRemoveRows({}, row, row);
		m_rows.removeAt(row);
		endRemoveRows();
	}

	//? Every index into the old rows is invalid by the time views hear of it
	void replaceAll(const QList<Process>& rows) {
		beginResetModel();
		m_rows = rows;
		endResetModel();
	}

	template <typename Change>
	void change(quint64 pid, Change&& apply) {
		const int row = rowOf(pid);
		apply(m_rows[row]);
		emit dataChanged(index(row, 0), index(row, columnCount() - 1));
	}

	void setGpu(bool available) {
		if (available)
			beginInsertColumns({}, ProcessModel::GpuCol, ProcessModel::GpuCol);
		else
			beginRemoveColumns({}, ProcessModel::GpuCol, ProcessModel::GpuCol);
		m_gpu = available;
		if (available)
			endInsertColumns();
		else
			endRemoveColumns();
	}

private:
	int rowOf(quint64 pid) const {
		const auto found = std::find_if(m_rows.begin(), m_rows.end(), [pid](const Process& row) { return row.pid == pid; });
		return static_cast<int>(found - m_rows.begin());
	}

	QList<Process> m_rows;
	bool m_gpu = false;
};

//? Two apps, two background processes, no system one
void fill(ProcessTable& table) {
	table.add({.pid = 10, .name = QStringLiteral("firefox"), .category = 0, .cpu = 5, .memory = 900});
	table.add({.pid = 11, .name = QStringLiteral("Editor"), .category = 0, .cpu = 9, .memory = 100});
	table.add({.pid = 20, .name = QStringLiteral("pipewire"), .category = 1, .cpu = 1, .memory = 50});
	table.add({.pid = 21, .name = QStringLiteral("make"), .category = 1, .cpu = 20, .memory = 10});
}

//? A valid reading as ProcView gets it, told apart by the thread count
QVariantMap details(quint64 threads) {
	return {{QStringLiteral("detailValid"), true}, {QStringLiteral("detailThreads"), threads}};
}

//? "#0" for the heading of section 0, else the process id
QStringList rows(const GroupedProcModel& list) {
	QStringList result;
	for (int row = 0; row < list.rowCount(); ++row) {
		const QModelIndex index = list.index(row);
		result.append(index.data(GroupedProcModel::IsHeaderRole).toBool()
			? QLatin1Char('#') + index.data(GroupedProcModel::CategoryRole).toString()
			: index.data(GroupedProcModel::PidRole).toString());
	}
	return result;
}

//? The process ids of a model with Top's roles
QStringList pids(const QAbstractItemModel& model) {
	QStringList result;
	for (int row = 0; row < model.rowCount(); ++row)
		result.append(model.index(row, 0).data(ProcessModel::PidRole).toString());
	return result;
}

//? CPU readings the way a view has them: read again only for rows it is told of
struct ShownCpu {
	explicit ShownCpu(const GroupedProcModel& list) : list(list) {
		readAll();
		QObject::connect(&list, &QAbstractItemModel::layoutChanged, &context, [this] { readAll(); });
		QObject::connect(&list, &QAbstractItemModel::dataChanged, &context,
			[this](const QModelIndex& first, const QModelIndex& last) {
				for (int row = first.row(); row <= last.row(); ++row)
					values[row] = read(row);
			});
	}

	double read(int row) const { return list.index(row).data(GroupedProcModel::CpuPctRole).toDouble(); }
	void readAll() {
		values.clear();
		for (int row = 0; row < list.rowCount(); ++row)
			values.append(read(row));
	}

	const GroupedProcModel& list;
	QList<double> values;
	QObject context;
};

//? The types ProcessModel returns for the roles it names
QHash<int, int> topTypes() {
	return {
		{Qt::DisplayRole, QMetaType::QString}, {ProcessModel::PidRole, QMetaType::ULongLong},
		{ProcessModel::NameRole, QMetaType::QString}, {ProcessModel::CmdRole, QMetaType::QString},
		{ProcessModel::CpuPctRole, QMetaType::Double}, {ProcessModel::MemBytesRole, QMetaType::ULongLong},
		{ProcessModel::UserRole, QMetaType::QString}, {ProcessModel::ThreadsRole, QMetaType::ULongLong},
		{ProcessModel::StateRole, QMetaType::QChar}, {ProcessModel::PpidRole, QMetaType::ULongLong},
		{ProcessModel::IoReadRateRole, QMetaType::Double}, {ProcessModel::IoWriteRateRole, QMetaType::Double},
		{ProcessModel::IoKnownRole, QMetaType::Bool}, {ProcessModel::CategoryRole, QMetaType::Int},
		{ProcessModel::GpuPctRole, QMetaType::Double}, {ProcessModel::IdentityRole, QMetaType::QString},
	};
}

//? The type each role named by its model has in a row
QHash<int, int> typesOf(const QModelIndex& row) {
	QHash<int, int> result;
	const QHash<int, QByteArray> names = row.model()->roleNames();
	for (auto role = names.begin(); role != names.end(); ++role)
		result.insert(role.key(), row.data(role.key()).typeId());
	return result;
}

QStringList list(const char* words) {
	return QString::fromLatin1(words).split(QLatin1Char(' '), Qt::SkipEmptyParts);
}

//? A view whose selection behaves like Top's: only a live process can be
//? selected, and the selection ends before its row changes or goes
struct ViewFixture {
	ProcessTable table;
	QString selected;
	int selections = 0;
	ProcView view{&table, {[this] { return selected; }, [this](const QString& process) {
		++selections;
		return choose(process);
	}}};

	bool choose(const QString& process) {
		if (!process.isEmpty() && !table.isLive(process))
			return false;
		if (selected != process) {
			selected = process;
			view.selectionMoved();
		}
		return true;
	}

	void letGo(quint64 pid) {
		if (table.identityOf(pid) == selected)
			choose({});
	}

	void exits(quint64 pid) {
		letGo(pid);
		table.remove(pid);
	}

	//? Paused lists keep an exited process
	void exitsWhilePaused(quint64 pid) {
		letGo(pid);
		table.change(pid, [](Process& row) { row.state = QLatin1Char('X'); });
	}

	//? A new process with the same id between two readings
	void isReplaced(quint64 pid, const QString& name) {
		letGo(pid);
		table.change(pid, [&name](Process& row) {
			++row.start;
			row.name = name;
		});
	}
};

QVariantMap section(const ProcView& view, int category) {
	return view.sections().at(category).toMap();
}

}

class ProcessesTest : public QObject {
	Q_OBJECT

private slots:
	void init();
	void everyKeyRoundTrips();
	void collectorNames_data();
	void collectorNames();
	void ownOrderWinsOverTheCollectors();
	void sorts_data();
	void sorts();
	void gpuComesAndGoes();
	void headingsStay();
	void headingValuesFitTypedProperties();
	void filtersCombine();
	void ticksOnlyTouchWhatChanged();
	void readingsArriveWithTheirOrder();
	void heldReadingsAreAlwaysAnnounced();
	void reorderKeepsPersistentRows();
	void categoryChangeMovesTheProcess();
	void reusedIdIsANewRow();
	void replacedInPlaceIsANewRow();
	void replacedInPlaceMovesAlong();
	void neighborFollowsTheProcess();
	void navigationAfterFilterClear();
	void navigationAfterSectionChange();
	void navigationAfterSort();
	void viewsShareOrderAndFilter();
	void sectionOrderIsItsOwn();
	void collapseIsStored();
	void restoresStoredChoices();
	void observersCanReadDuringRestore();
	void selectionStates();
	void replacementIsNeverTheSelected();
	void deselectingIsNotAnExit();
	void deselectingInTopIsNotAnExit();
	void openFilesBelongToTheSelection();
	void openFilesPendingOrFailed();
	void detailsStayWithTheirProcess();
	void detailsOfAnExitedProcessAreNotGuessed();
	void detailsStartOverWithTheSelection();
	void targetIsTheVeryProcess();
	void moveSelectionInEveryView();
	void moveSelectionPassesExitedProcesses();
	void legacyListHasTopsRowsOnly();
	void legacyChangesNameTopsRoles();
	void legacyFollowsStructure();
	void legacyRowGoingAwayKeepsItsTypes();
	void legacyRowWithoutProcessKeepsItsTypes();
	void legacySectionsSort_data();
	void legacySectionsSort();
	void legacySectionsFilter();
	void legacyCollapseIsShared();
	//? Last, because nothing may run the event loop after it
	void followsTopsOwnSelection();
};

void ProcessesTest::init() {
	Settings* settings = Settings::instance();
	settings->set_uiProcSort(QString());
	settings->set_uiProcSortDescending(true);
	settings->set_procSorting(QStringLiteral("cpu lazy"));
	settings->set_procReversed(false);
	settings->set_procFilter(QString());
	settings->set_groupCollapsedApps(false);
	settings->set_groupCollapsedBackground(false);
	settings->set_groupCollapsedSystem(false);
}

void ProcessesTest::everyKeyRoundTrips() {
	const QStringList names = ProcSort::keyNames();
	QCOMPARE(names.size(), 11);
	for (const QString& name : names) {
		const auto key = ProcSort::keyFromName(name);
		QVERIFY2(key.has_value(), qPrintable(name));
		QCOMPARE(ProcSort::keyName(*key), name);
		for (const bool descending : {true, false}) {
			const Order order{*key, descending};
			QVERIFY(ProcSort::restoredOrder(name, descending, {}) == order);
			//? What the collector can name comes back from its settings alone
			if (const auto legacy = ProcSort::legacyOrder(order))
				QVERIFY(ProcSort::restoredOrder(QString(), true, *legacy) == order);
		}
	}
	QVERIFY(!ProcSort::keyFromName(QStringLiteral("nonsense")));
}

void ProcessesTest::collectorNames_data() {
	QTest::addColumn<QString>("sorting");
	QTest::addColumn<bool>("reversed");
	QTest::addColumn<QString>("key");
	QTest::addColumn<bool>("descending");
	QTest::newRow("default") << "cpu lazy" << false << "cpu" << true;
	QTest::newRow("cpu upwards") << "cpu direct" << true << "cpu" << false;
	QTest::newRow("memory") << "memory" << true << "memory" << true;
	QTest::newRow("name") << "program" << false << "name" << false;
	QTest::newRow("pid means the PID") << "pid" << true << "pid" << true;
	QTest::newRow("unknown") << "future" << true << "cpu" << true;
}

void ProcessesTest::collectorNames() {
	QFETCH(QString, sorting);
	QFETCH(bool, reversed);
	const Order order = ProcSort::restoredOrder(QString(), true, {sorting, reversed});
	QTEST(ProcSort::keyName(order.key), "key");
	QTEST(order.descending, "descending");
}

void ProcessesTest::ownOrderWinsOverTheCollectors() {
	const Order order = ProcSort::restoredOrder(QStringLiteral("write"), false, {QStringLiteral("memory"), true});
	QVERIFY((order == Order{Key::Write, false}));
	QVERIFY(!ProcSort::legacyOrder(order));
}

void ProcessesTest::sorts_data() {
	QTest::addColumn<QString>("key");
	QTest::addColumn<QString>("descending");
	QTest::addColumn<QString>("ascending");
	//? Unknown readings are last in both directions, ties go by id
	QTest::newRow("name") << "name" << "4 3 2 1" << "1 2 3 4";
	QTest::newRow("pid") << "pid" << "4 3 2 1" << "1 2 3 4";
	QTest::newRow("cpu") << "cpu" << "3 4 1 2" << "1 2 4 3";
	QTest::newRow("memory") << "memory" << "1 2 3 4" << "4 3 2 1";
	QTest::newRow("read") << "read" << "2 4 1 3" << "1 4 2 3";
	QTest::newRow("write") << "write" << "4 2 1 3" << "1 2 4 3";
	QTest::newRow("user") << "user" << "3 4 1 2" << "2 1 3 4";
	QTest::newRow("threads") << "threads" << "4 3 2 1" << "1 2 3 4";
	QTest::newRow("state") << "state" << "1 2 3 4" << "1 2 3 4";
	QTest::newRow("ppid") << "ppid" << "1 2 3 4" << "4 3 2 1";
	QTest::newRow("gpu") << "gpu" << "3 1 2 4" << "1 3 2 4";
}

void ProcessesTest::sorts() {
	QFETCH(QString, key);
	ProcessTable table;
	table.setGpu(true);
	table.add({.pid = 1, .name = QStringLiteral("alpha"), .cpu = 0, .memory = 40, .user = QStringLiteral("root"), .gpu = 0, .threads = 1, .ppid = 9});
	table.add({.pid = 2, .name = QStringLiteral("Beta"), .cpu = 0, .memory = 30, .user = QStringLiteral("Anna"), .read = 5, .write = 1, .threads = 2, .ppid = 8});
	table.add({.pid = 3, .name = QStringLiteral("gamma"), .cpu = 7, .memory = 20, .user = QStringLiteral("user"), .ioKnown = false, .gpu = 3, .threads = 3, .ppid = 7});
	table.add({.pid = 4, .name = QStringLiteral("Zeta"), .cpu = 2, .memory = 10, .user = QStringLiteral("user"), .read = 2, .write = 6, .threads = 12, .ppid = 6});
	GroupedProcModel flat(&table, {ProcCategoryProxy::AllCategories}, false);
	QAbstractItemModelTester tester(&flat, QAbstractItemModelTester::FailureReportingMode::QtTest);
	const Key wanted = *ProcSort::keyFromName(key);
	flat.sections().first()->setOrder({wanted, false});
	flat.reconcile();
	QTEST(rows(flat).join(QLatin1Char(' ')), "ascending");
	flat.sections().first()->setOrder({wanted, true});
	flat.reconcile();
	QTEST(rows(flat).join(QLatin1Char(' ')), "descending");
}

void ProcessesTest::gpuComesAndGoes() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.table.change(20, [](Process& row) { row.gpu = 30; });
	GroupedProcModel* all = fixture.view.list(QStringLiteral("all"));
	QVERIFY(fixture.view.sortBy(QStringLiteral("gpu"), true));
	QCOMPARE(fixture.view.sortKey(), QStringLiteral("cpu"));
	QCOMPARE(all->index(all->rowOfPid(20)).data(GroupedProcModel::GpuPctRole).toDouble(), -1.0);
	all->reconcile();
	QCOMPARE(rows(*all), list("21 11 10 20"));

	QSignalSpy changed(all, &QAbstractItemModel::dataChanged);
	fixture.table.setGpu(true);
	QVERIFY(!changed.isEmpty());
	QVERIFY(fixture.view.gpuAvailable());
	QCOMPARE(fixture.view.sortKey(), QStringLiteral("gpu"));
	QTRY_COMPARE(rows(*all), list("20 10 11 21"));
	QCOMPARE(all->index(0).data(GroupedProcModel::GpuPctRole).toDouble(), 30.0);

	fixture.table.setGpu(false);
	QCOMPARE(fixture.view.sortKey(), QStringLiteral("cpu"));
	QCOMPARE(Settings::instance()->uiProcSort(), QStringLiteral("gpu"));
	QTRY_COMPARE(rows(*all), list("21 11 10 20"));
}

void ProcessesTest::headingsStay() {
	ProcessTable table;
	GroupedProcModel grouped(&table, {0, 1, 2}, true);
	QAbstractItemModelTester tester(&grouped, QAbstractItemModelTester::FailureReportingMode::QtTest);
	QCOMPARE(rows(grouped), list("#0 #1 #2"));
	const QPersistentModelIndex system(grouped.index(2));
	fill(table);
	QTRY_COMPARE(rows(grouped), list("#0 11 10 #1 21 20 #2"));
	QCOMPARE(system.row(), 6);

	grouped.setCollapsed(0, true);
	QCOMPARE(rows(grouped), list("#0 #1 21 20 #2"));
	QCOMPARE(grouped.processCount(), 4);
	grouped.section(1)->setSectionFilter(QStringLiteral("nothing like it"));
	QCOMPARE(rows(grouped), list("#0 #1 #2"));
	QCOMPARE(grouped.processCount(), 2);
	QVERIFY(system.isValid());
	QCOMPARE(system.row(), 2);
	QCOMPARE(grouped.headerRow(1), 1);

	grouped.section(1)->setSectionFilter(QString());
	grouped.setCollapsed(0, false);
	QTRY_COMPARE(rows(grouped), list("#0 11 10 #1 21 20 #2"));
	QCOMPARE(system.row(), 6);
}

//? A view assigns every role to a property with a type
void ProcessesTest::headingValuesFitTypedProperties() {
	ProcessTable table;
	const GroupedProcModel grouped(&table, {0}, true);
	const auto names = grouped.roleNames();
	for (auto role = names.begin(); role != names.end(); ++role)
		QVERIFY2(grouped.index(0).data(role.key()).isValid(), role.value().constData());
	QCOMPARE(grouped.index(0).data(GroupedProcModel::PidRole).toInt(), 0);
	QCOMPARE(grouped.index(0).data(GroupedProcModel::IdentityRole).toString(), QString());
	QCOMPARE(grouped.rowOfPid(0), -1);
	QCOMPARE(grouped.rowOfIdentity({}), -1);
}

void ProcessesTest::filtersCombine() {
	ProcessTable table;
	fill(table);
	GroupedProcModel grouped(&table, {0, 1, 2}, true);
	for (ProcCategoryProxy* section : grouped.sections())
		section->setGlobalFilter(QStringLiteral("e"));
	grouped.reconcile();
	QCOMPARE(rows(grouped), list("#0 11 10 #1 21 20 #2"));
	grouped.section(0)->setSectionFilter(QStringLiteral("EDIT"));
	QCOMPARE(rows(grouped), list("#0 11 #1 21 20 #2"));
	for (ProcCategoryProxy* section : grouped.sections())
		section->setGlobalFilter(QStringLiteral("!^(make|firefox)$"));
	grouped.reconcile();
	QCOMPARE(rows(grouped), list("#0 #1 21 #2"));
	grouped.section(0)->setSectionFilter(QString());
	QTRY_COMPARE(rows(grouped), list("#0 10 #1 21 #2"));
}

void ProcessesTest::ticksOnlyTouchWhatChanged() {
	ProcessTable table;
	fill(table);
	GroupedProcModel grouped(&table, {0, 1, 2}, true);
	QSignalSpy reset(&grouped, &QAbstractItemModel::modelReset);
	QSignalSpy inserted(&grouped, &QAbstractItemModel::rowsInserted);
	QSignalSpy removed(&grouped, &QAbstractItemModel::rowsRemoved);
	QSignalSpy layout(&grouped, &QAbstractItemModel::layoutChanged);
	QSignalSpy changed(&grouped, &QAbstractItemModel::dataChanged);

	table.change(20, [](Process& row) { row.memory = 60; });
	QCOMPARE(changed.size(), 1);
	QCOMPARE(changed.first().at(0).toModelIndex().row(), 5);
	QCoreApplication::processEvents();
	QCOMPARE(layout.size(), 0);

	table.add({.pid = 12, .name = QStringLiteral("new"), .category = 0, .cpu = 7});
	QTRY_COMPARE(inserted.size(), 1);
	QCOMPARE(inserted.first().at(1).toInt(), 2);
	table.remove(11);
	QCOMPARE(removed.size(), 1);
	QCOMPARE(rows(grouped), list("#0 12 10 #1 21 20 #2"));
	QCOMPARE(reset.size(), 0);
	QCOMPARE(layout.size(), 0);
}

//? A frame drawn between a tick and the queued reorder once had the new
//? readings in the order of the last tick
void ProcessesTest::readingsArriveWithTheirOrder() {
	ProcessTable table;
	fill(table);
	GroupedProcModel flat(&table, {ProcCategoryProxy::AllCategories}, false);
	ShownCpu shown(flat);
	QCOMPARE(rows(flat), list("21 11 10 20"));
	QCOMPARE(shown.values, (QList<double>{20, 9, 5, 1}));

	//? The first one keeps its place, so it needs no wait
	table.change(11, [](Process& row) { row.cpu = 8; });
	QCOMPARE(shown.values, (QList<double>{20, 8, 5, 1}));
	table.change(21, [](Process& row) { row.cpu = 0; });
	table.change(11, [](Process& row) { row.cpu = 0; });
	table.change(10, [](Process& row) { row.cpu = 7; });
	table.change(20, [](Process& row) { row.cpu = 1.5; });
	QCOMPARE(rows(flat), list("21 11 10 20"));
	QCOMPARE(shown.values, (QList<double>{20, 8, 5, 1}));

	QTRY_COMPARE(rows(flat), list("10 20 11 21"));
	QCOMPARE(shown.values, (QList<double>{7, 1.5, 0, 0}));
}

void ProcessesTest::heldReadingsAreAlwaysAnnounced() {
	ProcessTable table;
	fill(table);
	GroupedProcModel flat(&table, {ProcCategoryProxy::AllCategories}, false);
	QSignalSpy layout(&flat, &QAbstractItemModel::layoutChanged);
	QSignalSpy changed(&flat, &QAbstractItemModel::dataChanged);

	//? Away and back within one tick: no new order to tell of, but a reading
	table.change(10, [](Process& row) { row.cpu = 50; });
	table.change(10, [](Process& row) { row.cpu = 6; });
	QCOMPARE(changed.size(), 0);
	QTRY_COMPARE(changed.size(), 1);
	QCOMPARE(changed.first().at(0).toModelIndex().row(), 2);
	QCOMPARE(layout.size(), 0);

	//? A removal brings the rows in line at once, and the readings with them
	changed.clear();
	table.change(10, [](Process& row) { row.cpu = 50; });
	QCOMPARE(changed.size(), 0);
	table.remove(20);
	QCOMPARE(rows(flat), list("10 21 11"));
	QCOMPARE(changed.size(), 1);
	QCOMPARE(changed.first().at(0).toModelIndex().row(), 0);
	QCoreApplication::processEvents();
	QCOMPARE(changed.size(), 1);
}

void ProcessesTest::reorderKeepsPersistentRows() {
	ProcessTable table;
	fill(table);
	GroupedProcModel grouped(&table, {0, 1, 2}, true);
	QAbstractItemModelTester tester(&grouped, QAbstractItemModelTester::FailureReportingMode::QtTest);
	const QPersistentModelIndex firefox(grouped.index(grouped.rowOfPid(10)));
	QSignalSpy layout(&grouped, &QAbstractItemModel::layoutChanged);
	table.change(10, [](Process& row) { row.cpu = 50; });
	table.change(20, [](Process& row) { row.cpu = 60; });
	QTRY_COMPARE(rows(grouped), list("#0 10 11 #1 20 21 #2"));
	QCOMPARE(layout.size(), 1);
	QCOMPARE(firefox.row(), 1);
	QCOMPARE(firefox.data(GroupedProcModel::PidRole).toInt(), 10);
}

void ProcessesTest::categoryChangeMovesTheProcess() {
	ProcessTable table;
	fill(table);
	GroupedProcModel grouped(&table, {0, 1, 2}, true);
	QAbstractItemModelTester tester(&grouped, QAbstractItemModelTester::FailureReportingMode::QtTest);
	table.change(21, [](Process& row) { row.category = 2; });
	QTRY_COMPARE(rows(grouped), list("#0 11 10 #1 20 #2 21"));
	QCOMPARE(grouped.rowOfPid(21), 6);
}

void ProcessesTest::reusedIdIsANewRow() {
	ProcessTable table;
	fill(table);
	GroupedProcModel flat(&table, {ProcCategoryProxy::AllCategories}, false);
	const QPersistentModelIndex old(flat.index(flat.rowOfPid(21)));
	table.remove(21);
	table.add({.pid = 21, .name = QStringLiteral("other"), .category = 1, .cpu = 20, .start = 2});
	QTRY_COMPARE(rows(flat), list("21 11 10 20"));
	QVERIFY(!old.isValid());
	QCOMPARE(flat.index(0).data(GroupedProcModel::NameRole).toString(), QStringLiteral("other"));
}

//? Top keeps the row of an id and changes what is in it. Nothing is removed
//? there, so the change itself has to tell that the process is another one
void ProcessesTest::replacedInPlaceIsANewRow() {
	ProcessTable table;
	fill(table);
	GroupedProcModel flat(&table, {ProcCategoryProxy::AllCategories}, false);
	QAbstractItemModelTester tester(&flat, QAbstractItemModelTester::FailureReportingMode::QtTest);
	const QPersistentModelIndex old(flat.index(flat.rowOfIdentity(identity(21))));
	const QPersistentModelIndex other(flat.index(flat.rowOfIdentity(identity(11))));
	QCOMPARE(old.row(), 0);
	table.change(21, [](Process& row) {
		row.start = 2;
		row.name = QStringLiteral("other");
	});
	//? At once, like a removal
	QVERIFY(!old.isValid());
	QVERIFY(other.isValid());
	QCOMPARE(rows(flat), list("21 11 10 20"));
	QCOMPARE(flat.rowOfIdentity(identity(21)), -1);
	QCOMPARE(flat.rowOfIdentity(identity(21, 2)), 0);
	QCOMPARE(flat.rowOfPid(21), 0);
	QCOMPARE(flat.index(0).data(GroupedProcModel::IdentityRole).toString(), identity(21, 2));
	QCOMPARE(flat.index(0).data(GroupedProcModel::NameRole).toString(), QStringLiteral("other"));

	//? A further reading of the new one is only a change
	QSignalSpy inserted(&flat, &QAbstractItemModel::rowsInserted);
	table.change(21, [](Process& row) { row.memory = 11; });
	QCOMPARE(inserted.size(), 0);
}

//? With another place or section the new process is there once, in its own
void ProcessesTest::replacedInPlaceMovesAlong() {
	ProcessTable table;
	fill(table);
	GroupedProcModel grouped(&table, {0, 1, 2}, true);
	QAbstractItemModelTester tester(&grouped, QAbstractItemModelTester::FailureReportingMode::QtTest);
	table.change(21, [](Process& row) {
		row.start = 2;
		row.cpu = 0;
	});
	QCOMPARE(rows(grouped), list("#0 11 10 #1 20 21 #2"));
	table.change(21, [](Process& row) {
		row.start = 3;
		row.category = 0;
	});
	QTRY_COMPARE(rows(grouped), list("#0 11 10 21 #1 20 #2"));
	QCOMPARE(grouped.rowOfIdentity(identity(21, 3)), 3);

	//? Collapsed, it only counts
	grouped.setCollapsed(0, true);
	table.change(21, [](Process& row) { row.start = 4; });
	QCOMPARE(rows(grouped), list("#0 #1 20 #2"));
	QCOMPARE(grouped.processCount(), 4);
}

void ProcessesTest::neighborFollowsTheProcess() {
	ProcessTable table;
	fill(table);
	GroupedProcModel grouped(&table, {0, 1, 2}, true);
	QCOMPARE(grouped.neighbor({}, 1), identity(11));
	QCOMPARE(grouped.neighbor({}, -1), identity(20));
	QCOMPARE(grouped.neighbor(identity(10), 1), identity(21));
	QCOMPARE(grouped.neighbor(identity(21), -1), identity(10));
	QCOMPARE(grouped.neighbor(identity(20), 1), identity(20));
	QCOMPARE(grouped.neighbor(identity(11), -1), identity(11));
	//? Another process with that id is not where it was
	QCOMPARE(grouped.neighbor(identity(10, 2), 1), identity(11));
	table.change(10, [](Process& row) { row.cpu = 50; });
	grouped.reconcile();
	QCOMPARE(grouped.neighbor(identity(10), 1), identity(11));
	grouped.setCollapsed(0, true);
	QCOMPARE(grouped.neighbor(identity(10), 1), identity(21));
	grouped.setCollapsed(1, true);
	QCOMPARE(grouped.neighbor(identity(10), 1), QString());
}

//? The next key can arrive before a queued collector update. No event loop
//? turn between a user command and the first navigation using its result.
void ProcessesTest::navigationAfterFilterClear() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.exitsWhilePaused(21);
	const QString grouped = QStringLiteral("grouped");
	const QString all = QStringLiteral("all");
	fixture.view.list(grouped)->reconcile();
	fixture.view.list(all);
	fixture.view.setFilter(QStringLiteral("make"));
	fixture.view.moveSelection(grouped, 1);
	QVERIFY(fixture.selected.isEmpty());
	fixture.view.setFilter({});
	fixture.view.moveSelection(grouped, 1);
	QCOMPARE(fixture.selected, identity(11));
	QCOMPARE(section(fixture.view, 1).value(QStringLiteral("row")).toInt(), 3);
	fixture.view.moveSelection(all, 1);
	QCOMPARE(fixture.selected, identity(10));
}

void ProcessesTest::navigationAfterSectionChange() {
	ViewFixture fixture;
	fill(fixture.table);
	const QString grouped = QStringLiteral("grouped");
	fixture.view.list(grouped)->reconcile();
	fixture.view.setSectionFilter(0, QStringLiteral("no match"));
	fixture.view.setSectionFilter(0, {});
	fixture.view.moveSelection(grouped, 1);
	QCOMPARE(fixture.selected, identity(11));
	fixture.view.sortSection(0, QStringLiteral("pid"), false);
	fixture.view.moveSelection(grouped, -1);
	QCOMPARE(fixture.selected, identity(10));
}

void ProcessesTest::navigationAfterSort() {
	ViewFixture fixture;
	fill(fixture.table);
	const QString all = QStringLiteral("all");
	fixture.view.list(all);
	QVERIFY(fixture.view.sortBy(QStringLiteral("pid"), false));
	fixture.view.moveSelection(all, 1);
	QCOMPARE(fixture.selected, identity(10));
}

void ProcessesTest::viewsShareOrderAndFilter() {
	ViewFixture fixture;
	fill(fixture.table);
	GroupedProcModel* grouped = fixture.view.list(QStringLiteral("grouped"));
	QVERIFY(fixture.view.sortBy(QStringLiteral("memory"), true));
	fixture.view.setFilter(QStringLiteral("e"));
	//? A list made later starts with the same choices
	GroupedProcModel* apps = fixture.view.list(QStringLiteral("apps"));
	QCOMPARE(rows(*apps), list("10 11"));
	QCOMPARE(fixture.view.list(QStringLiteral("apps")), apps);
	QTRY_COMPARE(rows(*grouped), list("#0 10 11 #1 20 21 #2"));
	fixture.view.setFilter(QStringLiteral("firefox"));
	QTRY_COMPARE(rows(*grouped), list("#0 10 #1 #2"));
	QCOMPARE(rows(*apps), list("10"));
	QCOMPARE(section(fixture.view, 1).value(QStringLiteral("count")).toInt(), 0);
	QCOMPARE(section(fixture.view, 2).value(QStringLiteral("row")).toInt(), 3);

	QVERIFY(!fixture.view.sortBy(QStringLiteral("nonsense"), true));
	QCOMPARE(fixture.view.sortKey(), QStringLiteral("memory"));
	QCOMPARE(fixture.view.list(QStringLiteral("nonsense")), nullptr);
}

void ProcessesTest::sectionOrderIsItsOwn() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.sortSection(0, QStringLiteral("name"), false);
	QCOMPARE(section(fixture.view, 0).value(QStringLiteral("sortKey")).toString(), QStringLiteral("name"));
	QCOMPARE(section(fixture.view, 1).value(QStringLiteral("sortKey")).toString(), QStringLiteral("cpu"));
	QCOMPARE(fixture.view.sortKey(), QStringLiteral("cpu"));
	QTRY_COMPARE(rows(*fixture.view.list(QStringLiteral("grouped"))), list("#0 11 10 #1 21 20 #2"));
	fixture.view.sortSection(0, QStringLiteral("name"), true);
	QTRY_COMPARE(rows(*fixture.view.list(QStringLiteral("grouped"))), list("#0 10 11 #1 21 20 #2"));
	QVERIFY(fixture.view.sortBy(QStringLiteral("pid"), false));
	QCOMPARE(section(fixture.view, 0).value(QStringLiteral("sortKey")).toString(), QStringLiteral("pid"));
}

void ProcessesTest::collapseIsStored() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.restore();
	fixture.view.setSectionCollapsed(1, true);
	QVERIFY(Settings::instance()->groupCollapsedBackground());
	QVERIFY(section(fixture.view, 1).value(QStringLiteral("collapsed")).toBool());
	fixture.table.remove(20);
	QCOMPARE(section(fixture.view, 1).value(QStringLiteral("count")).toInt(), 1);
	Settings::instance()->set_groupCollapsedBackground(false);
	QVERIFY(!section(fixture.view, 1).value(QStringLiteral("collapsed")).toBool());
}

void ProcessesTest::restoresStoredChoices() {
	Settings* settings = Settings::instance();
	{
		ViewFixture fixture;
		fixture.view.restore();
		QVERIFY(fixture.view.sortBy(QStringLiteral("name"), false));
		QCOMPARE(settings->procSorting(), QStringLiteral("name"));
		QCOMPARE(settings->procReversed(), false);
		QVERIFY(fixture.view.sortBy(QStringLiteral("write"), false));
		QCOMPARE(settings->procSorting(), QStringLiteral("name"));
		fixture.view.setFilter(QStringLiteral("fire"));
		QCOMPARE(settings->procFilter(), QString());
		fixture.view.saveFilter();
	}
	QSettings stored;
	QCOMPARE(stored.value(QStringLiteral("ui_proc_sort")).toString(), QStringLiteral("write"));
	QCOMPARE(stored.value(QStringLiteral("ui_proc_sort_descending")).toBool(), false);
	settings->set_groupCollapsedSystem(true);

	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.restore();
	QCOMPARE(fixture.view.sortKey(), QStringLiteral("write"));
	QCOMPARE(fixture.view.sortDescending(), false);
	QCOMPARE(fixture.view.filter(), QStringLiteral("fire"));
	QCOMPARE(rows(*fixture.view.list(QStringLiteral("all"))), list("10"));
	QVERIFY(section(fixture.view, 2).value(QStringLiteral("collapsed")).toBool());
}

//? A saved search once hung the start: an observer asked for the view while
//? it was still being made
void ProcessesTest::observersCanReadDuringRestore() {
	Settings::instance()->set_procFilter(QStringLiteral("fire"));
	ViewFixture fixture;
	fill(fixture.table);
	QString seen;
	connect(&fixture.view, &ProcView::filterChanged, this, [&] { seen = fixture.view.filter(); });
	fixture.view.restore();
	QCOMPARE(seen, QStringLiteral("fire"));
}

void ProcessesTest::selectionStates() {
	ViewFixture fixture;
	fill(fixture.table);
	QCOMPARE(fixture.view.selectedState(), QStringLiteral("none"));
	QCOMPARE(fixture.view.detailPid(), 0u);
	fixture.view.select(0);
	fixture.view.select(99);
	QCOMPARE(fixture.selections, 0);
	fixture.view.select(10);
	QCOMPARE(fixture.selected, identity(10));
	QCOMPARE(fixture.view.selectedState(), QStringLiteral("running"));
	QCOMPARE(fixture.view.selectedTarget(), (QVariantMap{{QStringLiteral("pid"), quint64(10)},
		{QStringLiteral("name"), QStringLiteral("firefox")}, {QStringLiteral("identity"), identity(10)}}));
	fixture.view.select(10);
	QVERIFY(fixture.view.selectIdentity(identity(10)));
	QCOMPARE(fixture.selections, 1);

	fixture.exitsWhilePaused(10);
	QCOMPARE(fixture.view.selectedState(), QStringLiteral("gone"));
	QVERIFY(fixture.view.selectedTarget().isEmpty());
	fixture.exits(10);
	QCoreApplication::processEvents();
	QCOMPARE(fixture.view.selectedState(), QStringLiteral("gone"));
	QCOMPARE(fixture.view.selectedName(), QStringLiteral("firefox"));
	QCOMPARE(fixture.view.detailPid(), 10u);

	//? The id returns: only choosing it again makes it the selected one
	fixture.table.add({.pid = 10, .name = QStringLiteral("other"), .start = 2});
	QCOMPARE(fixture.view.selectedState(), QStringLiteral("gone"));
	QVERIFY(!fixture.view.selectIdentity(identity(10)));
	QCOMPARE(fixture.view.selectedName(), QStringLiteral("firefox"));
	fixture.view.select(10);
	QCOMPARE(fixture.selected, identity(10, 2));
	QCOMPARE(fixture.view.selectedState(), QStringLiteral("running"));
	QCOMPARE(fixture.view.selectedName(), QStringLiteral("other"));

	//? One that has exited but is still listed cannot be chosen
	fixture.exitsWhilePaused(11);
	fixture.view.select(11);
	QCOMPARE(fixture.view.selectedName(), QStringLiteral("other"));
	fixture.table.change(20, [](Process& row) { row.state = QLatin1Char('Z'); });
	QVERIFY(!fixture.view.selectIdentity(identity(20)));
	QCOMPARE(fixture.view.selectedName(), QStringLiteral("other"));
}

//? The row stays, only what is in it changes
void ProcessesTest::replacementIsNeverTheSelected() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.select(10);
	fixture.view.detailsRead(details(4));
	QStringList seen;
	connect(&fixture.view, &ProcView::selectionChanged, this, [&] {
		seen.append(fixture.view.selectedState() + QLatin1Char(' ') + fixture.view.selectedName());
	});
	fixture.isReplaced(10, QStringLiteral("other"));
	fixture.view.detailsRead(details(9));
	QCoreApplication::processEvents();
	QCOMPARE(seen, QStringList{QStringLiteral("gone firefox")});
	QCOMPARE(fixture.view.detailPid(), 10u);
	QCOMPARE(fixture.view.details(), details(4));
	QVERIFY(fixture.view.selectedTarget().isEmpty());
	QVERIFY(fixture.selected.isEmpty());

	fixture.view.select(10);
	QCOMPARE(fixture.view.selectedTarget().value(QStringLiteral("identity")).toString(), identity(10, 2));
	QCOMPARE(fixture.view.selectedName(), QStringLiteral("other"));
	QVERIFY(fixture.view.details().isEmpty());
}

void ProcessesTest::deselectingIsNotAnExit() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.select(10);
	fixture.view.detailsRead(details(4));
	QStringList seen;
	connect(&fixture.view, &ProcView::selectionChanged, this, [&] { seen.append(fixture.view.selectedState()); });
	QVERIFY(fixture.view.selectIdentity({}));
	QVERIFY(fixture.selected.isEmpty());
	QCOMPARE(seen, QStringList{QStringLiteral("none")});
	QCOMPARE(fixture.view.selectedName(), QString());
	QCOMPARE(fixture.view.detailPid(), 0u);
	QVERIFY(fixture.view.details().isEmpty());

	//? Also puts away the details of an exited process
	fixture.view.select(10);
	fixture.exits(10);
	QCOMPARE(fixture.view.detailPid(), 10u);
	QVERIFY(fixture.view.selectIdentity({}));
	QCOMPARE(fixture.view.selectedState(), QStringLiteral("none"));
	QCOMPARE(fixture.view.detailPid(), 0u);
}

//? Top clears its selection in the same way for both, but after an exit the
//? process is no longer listed as running
void ProcessesTest::deselectingInTopIsNotAnExit() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.select(10);
	fixture.choose({});
	QVERIFY(fixture.view.selectedTarget().isEmpty());
	QTRY_COMPARE(fixture.view.selectedState(), QStringLiteral("none"));
	QCOMPARE(fixture.view.detailPid(), 0u);

	//? The next key press does not wait for that, nor start from there
	fixture.view.select(10);
	fixture.choose({});
	fixture.view.moveSelection(QStringLiteral("apps"), 1);
	QCOMPARE(fixture.selected, identity(11));
	QCoreApplication::processEvents();
	QCOMPARE(fixture.view.selectedState(), QStringLiteral("running"));
	QCOMPARE(fixture.view.detailPid(), 11u);
}

void ProcessesTest::openFilesBelongToTheSelection() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.select(10);
	QVERIFY(!fixture.view.openFilesKnown());
	fixture.view.openFilesRead({QStringLiteral("/a")}, true, {});
	QVERIFY(fixture.view.openFilesKnown());
	QCOMPARE(fixture.view.openFiles(), QStringList{QStringLiteral("/a")});
	// Synchronous consumers must never see the previous files under a new name.
	QList<QStringList> observed;
	connect(&fixture.view, &ProcView::selectionChanged, this, [&] {
		observed.append(fixture.view.openFiles());
	});
	fixture.view.select(11);
	QCOMPARE(observed.size(), 1);
	QVERIFY(observed.first().isEmpty());
	QVERIFY(!fixture.view.openFilesKnown());
	QVERIFY(fixture.view.openFiles().isEmpty());

	fixture.view.openFilesRead({QStringLiteral("/b")}, true, {});
	fixture.isReplaced(11, QStringLiteral("other"));
	fixture.view.openFilesRead({QStringLiteral("/c")}, true, {});
	QVERIFY(!fixture.view.openFilesKnown());
	QVERIFY(fixture.view.openFiles().isEmpty());
}

//? No files, no answer yet and no permission are three things
void ProcessesTest::openFilesPendingOrFailed() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.select(10);
	fixture.view.openFilesRead({}, false, {});
	QVERIFY(!fixture.view.openFilesKnown());
	QCOMPARE(fixture.view.openFilesError(), QString());
	fixture.view.openFilesRead({}, false, QStringLiteral("Permission denied"));
	QVERIFY(!fixture.view.openFilesKnown());
	QCOMPARE(fixture.view.openFilesError(), QStringLiteral("Permission denied"));
	fixture.view.openFilesRead({}, true, {});
	QVERIFY(fixture.view.openFilesKnown());
	QCOMPARE(fixture.view.openFilesError(), QString());

	fixture.view.openFilesRead({}, false, QStringLiteral("Permission denied"));
	fixture.view.select(11);
	QCOMPARE(fixture.view.openFilesError(), QString());
}

//? Whatever arrives once the process has exited, its last details stay
void ProcessesTest::detailsStayWithTheirProcess() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.select(10);
	const QSignalSpy changes(&fixture.view, &ProcView::detailsChanged);
	fixture.view.detailsRead(details(3));
	fixture.view.detailsRead(details(4));
	QCOMPARE(fixture.view.details(), details(4));
	fixture.view.detailsRead(details(4));
	QCOMPARE(changes.count(), 2);

	fixture.exitsWhilePaused(10);
	fixture.view.detailsRead(details(7));
	QCOMPARE(fixture.view.details(), details(4));
	fixture.exits(10);
	fixture.view.detailsRead(details(8));
	QCOMPARE(fixture.view.details(), details(4));
	fixture.table.add({.pid = 10, .name = QStringLiteral("other"), .start = 2});
	fixture.view.detailsRead(details(9));
	QCOMPARE(fixture.view.selectedName(), QStringLiteral("firefox"));
	QCOMPARE(fixture.view.details(), details(4));
	QCOMPARE(changes.count(), 2);
}

void ProcessesTest::detailsOfAnExitedProcessAreNotGuessed() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.detailsRead(details(1));
	QVERIFY(fixture.view.details().isEmpty());
	fixture.view.select(10);
	fixture.exits(10);
	fixture.table.add({.pid = 10, .name = QStringLiteral("other"), .start = 2});
	fixture.view.detailsRead(details(9));
	QVERIFY(fixture.view.details().isEmpty());
}

void ProcessesTest::detailsStartOverWithTheSelection() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.select(10);
	fixture.view.detailsRead(details(4));
	//? A reading that is not valid says nothing new
	fixture.view.detailsRead({});
	QCOMPARE(fixture.view.details(), details(4));
	fixture.view.select(10);
	QCOMPARE(fixture.view.details(), details(4));

	//? The same id again, but chosen as the new process
	fixture.exits(10);
	fixture.table.add({.pid = 10, .name = QStringLiteral("other"), .start = 2});
	const QSignalSpy changes(&fixture.view, &ProcView::detailsChanged);
	fixture.view.select(10);
	QVERIFY(fixture.view.details().isEmpty());
	QCOMPARE(changes.count(), 1);
	fixture.view.detailsRead(details(9));
	QCOMPARE(fixture.view.details(), details(9));

	fixture.view.select(11);
	QVERIFY(fixture.view.details().isEmpty());
}

void ProcessesTest::targetIsTheVeryProcess() {
	ViewFixture fixture;
	fill(fixture.table);
	QVERIFY(fixture.view.selectedTarget().isEmpty());
	fixture.view.select(10);
	const QVariantMap target = fixture.view.selectedTarget();
	const QString captured = target.value(QStringLiteral("identity")).toString();
	fixture.view.select(20);
	QVERIFY(fixture.table.isLive(captured));
	fixture.exits(10);
	fixture.table.add({.pid = 10, .name = QStringLiteral("other"), .start = 2});
	//? What was captured names the old process, never the new one
	QCOMPARE(target.value(QStringLiteral("name")).toString(), QStringLiteral("firefox"));
	QVERIFY(!fixture.table.isLive(captured));
	QVERIFY(!fixture.view.selectIdentity(captured));
	QCOMPARE(fixture.selected, identity(20));
	fixture.view.select(10);
	QVERIFY(fixture.view.selectedTarget().value(QStringLiteral("identity")).toString() != captured);
}

void ProcessesTest::moveSelectionInEveryView() {
	ViewFixture fixture;
	fill(fixture.table);
	GroupedProcModel* grouped = fixture.view.list(QStringLiteral("grouped"));
	grouped->reconcile();
	fixture.view.moveSelection(QStringLiteral("grouped"), 1);
	QCOMPARE(fixture.selected, identity(11));
	fixture.view.moveSelection(QStringLiteral("grouped"), 2);
	QCOMPARE(fixture.selected, identity(21));
	//? Not in this list, so it starts at the end the key points from
	fixture.view.moveSelection(QStringLiteral("apps"), -1);
	QCOMPARE(fixture.selected, identity(10));
	fixture.view.moveSelection(QStringLiteral("all"), -1);
	QCOMPARE(fixture.selected, identity(11));
	fixture.view.moveSelection(QStringLiteral("nonsense"), 1);
	QCOMPARE(fixture.selected, identity(11));
}

//? Paused lists keep them, and they cannot be selected
void ProcessesTest::moveSelectionPassesExitedProcesses() {
	ViewFixture fixture;
	fill(fixture.table);
	const QString all = QStringLiteral("all");
	fixture.view.list(all)->reconcile();
	QCOMPARE(rows(*fixture.view.list(all)), list("21 11 10 20"));
	fixture.view.select(21);
	fixture.exitsWhilePaused(11);
	fixture.view.moveSelection(all, 1);
	QCOMPARE(fixture.selected, identity(10));
	fixture.view.moveSelection(all, -1);
	QCOMPARE(fixture.selected, identity(21));

	//? From where the selected one was when it exited
	fixture.view.moveSelection(all, 1);
	fixture.exitsWhilePaused(10);
	QCoreApplication::processEvents();
	QCOMPARE(fixture.view.selectedState(), QStringLiteral("gone"));
	fixture.view.moveSelection(all, 1);
	QCOMPARE(fixture.selected, identity(20));
}

//? Panels of the first release: every role, with the value and type of Top
void ProcessesTest::legacyListHasTopsRowsOnly() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.table.add({.pid = 30, .name = QStringLiteral("kworker"), .category = 2, .ioKnown = false, .read = 5, .write = 6});
	LegacyGroupedProcModel legacy(fixture.view);
	QAbstractItemModelTester tester(&legacy, QAbstractItemModelTester::FailureReportingMode::QtTest);
	legacy.rebuild();
	QCOMPARE(pids(legacy), list("11 10 21 20 30"));
	QCOMPARE(rows(*fixture.view.list(QStringLiteral("grouped"))), list("#0 11 10 #1 21 20 #2 30"));

	const QHash<int, QByteArray> names = legacy.roleNames();
	QCOMPARE(names, fixture.table.roleNames());
	const QList<int> tableRows = {1, 0, 3, 2, 4};
	for (int row = 0; row < tableRows.size(); ++row) {
		for (auto role = names.begin(); role != names.end(); ++role) {
			const QVariant value = legacy.index(row, 0).data(role.key());
			QVERIFY2(value.isValid(), role.value().constData());
			QCOMPARE(value, fixture.table.index(tableRows.at(row), 0).data(role.key()));
		}
	}
	//? The new list says -1 for an unknown rate, the old one had ioKnown
	const QModelIndex worker = legacy.index(4, 0);
	QCOMPARE(worker.data(ProcessModel::IoReadRateRole).toDouble(), 5.0);
	QCOMPARE(worker.data(ProcessModel::IoKnownRole).toBool(), false);
	QCOMPARE(worker.data(ProcessModel::StateRole).typeId(), int(QMetaType::QChar));
	QCOMPARE(worker.data(Qt::DisplayRole).toString(), QStringLiteral("kworker"));
}

void ProcessesTest::legacyChangesNameTopsRoles() {
	ViewFixture fixture;
	fill(fixture.table);
	LegacyGroupedProcModel legacy(fixture.view);
	legacy.rebuild();
	QCOMPARE(pids(legacy), list("11 10 21 20"));
	QSignalSpy changed(&legacy, &QAbstractItemModel::dataChanged);
	fixture.table.change(20, [](Process& row) { row.memory = 60; });
	QCOMPARE(changed.size(), 1);
	QCOMPARE(changed.first().at(0).toModelIndex().row(), 3);
	QVERIFY(changed.first().at(2).value<QList<int>>().isEmpty());
	QCOMPARE(legacy.index(3, 0).data(ProcessModel::MemBytesRole).toInt(), 60);

	//? Named as in Top, where the column and the role have the GPU use
	changed.clear();
	fixture.table.setGpu(true);
	QVERIFY(!changed.isEmpty());
	for (const QList<QVariant>& change : std::as_const(changed))
		QCOMPARE(change.at(2).value<QList<int>>(), QList<int>{ProcessModel::GpuPctRole});
	QCOMPARE(legacy.roleNames().value(ProcessModel::GpuPctRole), QByteArray("gpuPct"));
}

void ProcessesTest::legacyFollowsStructure() {
	ViewFixture fixture;
	fill(fixture.table);
	LegacyGroupedProcModel legacy(fixture.view);
	QAbstractItemModelTester tester(&legacy, QAbstractItemModelTester::FailureReportingMode::QtTest);
	legacy.rebuild();
	const QPersistentModelIndex firefox(legacy.index(1, 0));
	const QPersistentModelIndex editor(legacy.index(0, 0));
	QCOMPARE(firefox.data(ProcessModel::PidRole).toInt(), 10);

	fixture.table.change(10, [](Process& row) { row.cpu = 50; });
	QTRY_COMPARE(pids(legacy), list("10 11 21 20"));
	QCOMPARE(firefox.row(), 0);
	fixture.table.remove(11);
	QCOMPARE(pids(legacy), list("10 21 20"));
	QVERIFY(!editor.isValid());
	QVERIFY(firefox.isValid());

	fixture.table.add({.pid = 12, .name = QStringLiteral("new"), .category = 0, .cpu = 7});
	legacy.rebuild();
	QCOMPARE(pids(legacy), list("10 12 21 20"));
	fixture.view.setFilter(QStringLiteral("firefox"));
	QTRY_COMPARE(pids(legacy), list("10"));
}

//? A view may still read a row while it is told that it goes
void ProcessesTest::legacyRowGoingAwayKeepsItsTypes() {
	ViewFixture fixture;
	fill(fixture.table);
	LegacyGroupedProcModel legacy(fixture.view);
	legacy.rebuild();
	QCOMPARE(pids(legacy), list("11 10 21 20"));
	QCOMPARE(typesOf(legacy.index(0, 0)), topTypes());
	const GroupedProcModel& grouped = *fixture.view.list(QStringLiteral("grouped"));
	int seen = 0;
	connect(&legacy, &QAbstractItemModel::rowsAboutToBeRemoved, this, [&](const QModelIndex&, int first, int last) {
		++seen;
		QCOMPARE(first, last);
		const QModelIndex going = legacy.index(first, 0);
		QCOMPARE(typesOf(going), topTypes());
		QCOMPARE(going.data(ProcessModel::PidRole).toULongLong(), 20u);
		QCOMPARE(going.data(ProcessModel::NameRole).toString(), QStringLiteral("pipewire"));
		QCOMPARE(going.data(ProcessModel::StateRole).toChar(), QChar(QLatin1Char('S')));
		QCOMPARE(going.data(ProcessModel::CategoryRole).toInt(), 1);
	});
	int seenGrouped = 0;
	connect(&grouped, &QAbstractItemModel::rowsAboutToBeRemoved, this, [&](const QModelIndex&, int first, int) {
		++seenGrouped;
		const QVariant state = grouped.index(first).data(GroupedProcModel::ProcessStateRole);
		QCOMPARE(state.typeId(), int(QMetaType::QString));
		QCOMPARE(state.toString(), QStringLiteral("S"));
	});
	fixture.table.remove(20);
	QCOMPARE(seen, 1);
	QCOMPARE(seenGrouped, 1);
	QCOMPARE(pids(legacy), list("11 10 21"));
}

//? The processes are already gone when the rows go, and others have their
//? places and one of their ids
void ProcessesTest::legacyRowWithoutProcessKeepsItsTypes() {
	ViewFixture fixture;
	fill(fixture.table);
	LegacyGroupedProcModel legacy(fixture.view);
	legacy.rebuild();
	QCOMPARE(pids(legacy), list("11 10 21 20"));
	const GroupedProcModel& grouped = *fixture.view.list(QStringLiteral("grouped"));
	int seen = 0;
	connect(&legacy, &QAbstractItemModel::rowsAboutToBeRemoved, this, [&](const QModelIndex&, int first, int last) {
		for (int row = first; row <= last; ++row) {
			++seen;
			const QModelIndex going = legacy.index(row, 0);
			QCOMPARE(typesOf(going), topTypes());
			QCOMPARE(going.data(ProcessModel::CategoryRole).toInt(), row < 2 ? 0 : 1);
			QCOMPARE(going.data(ProcessModel::PidRole).toULongLong(), 0u);
			QCOMPARE(going.data(ProcessModel::NameRole).toString(), QString());
			QCOMPARE(going.data(ProcessModel::IdentityRole).toString(), QString());
			QCOMPARE(going.data(ProcessModel::IoKnownRole).toBool(), false);
			//? Top names no such role
			QVERIFY(!going.data(GroupedProcModel::IsHeaderRole).isValid());
		}
	});
	int seenGrouped = 0;
	connect(&grouped, &QAbstractItemModel::rowsAboutToBeRemoved, this, [&](const QModelIndex&, int first, int last) {
		for (int row = first; row <= last; ++row) {
			++seenGrouped;
			const QModelIndex going = grouped.index(row);
			QVERIFY(!grouped.processAt(row).isValid());
			QCOMPARE(going.data(GroupedProcModel::ProcessStateRole).typeId(), int(QMetaType::QString));
			QCOMPARE(going.data(GroupedProcModel::ReadRateRole).toDouble(), -1.0);
		}
	});
	fixture.table.replaceAll({
		{.pid = 10, .name = QStringLiteral("other"), .category = 1},
		{.pid = 40, .name = QStringLiteral("new"), .category = 0},
	});
	QCOMPARE(seen, 4);
	QCOMPARE(seenGrouped, 4);
	QCOMPARE(rows(grouped), list("#0 40 #1 10 #2"));
	QCOMPARE(pids(legacy), list("40 10"));
	QCOMPARE(legacy.index(1, 0).data(ProcessModel::NameRole).toString(), QStringLiteral("other"));
	QCOMPARE(typesOf(legacy.index(1, 0)), topTypes());
}

void ProcessesTest::legacySectionsSort_data() {
	QTest::addColumn<int>("column");
	QTest::addColumn<QString>("key");
	QTest::newRow("name") << int(ProcessModel::NameCol) << "name";
	QTest::newRow("memory") << int(ProcessModel::MemCol) << "memory";
	QTest::newRow("user") << int(ProcessModel::UserCol) << "user";
	QTest::newRow("threads") << int(ProcessModel::ThreadsCol) << "threads";
	QTest::newRow("state") << int(ProcessModel::StateCol) << "state";
	QTest::newRow("ppid is the parent") << int(ProcessModel::PpidCol) << "ppid";
	QTest::newRow("cpu") << int(ProcessModel::CpuCol) << "cpu";
	QTest::newRow("gpu") << int(ProcessModel::GpuCol) << "gpu";
	QTest::newRow("no such column") << int(ProcessModel::ColumnCount) << "pid";
	QTest::newRow("negative") << -1 << "pid";
}

void ProcessesTest::legacySectionsSort() {
	QFETCH(int, column);
	ViewFixture fixture;
	fixture.table.setGpu(true);
	fill(fixture.table);
	fixture.table.change(10, [](Process& row) { row.ppid = 5; });
	fixture.table.change(11, [](Process& row) { row.ppid = 3; });
	LegacyGroupedProcModel legacy(fixture.view);
	//? What an unknown column leaves alone
	QVERIFY(fixture.view.sortBy(QStringLiteral("pid"), false));
	legacy.proxy(0)->sortBy(column, true);
	QTEST(section(fixture.view, 0).value(QStringLiteral("sortKey")).toString(), "key");
	QCOMPARE(section(fixture.view, 1).value(QStringLiteral("sortKey")).toString(), QStringLiteral("pid"));
	if (column == ProcessModel::PpidCol) {
		QTRY_COMPARE(pids(legacy), list("10 11 20 21"));
		legacy.proxy(0)->sortBy(column, false);
		QTRY_COMPARE(pids(legacy), list("11 10 20 21"));
	}
}

void ProcessesTest::legacySectionsFilter() {
	ViewFixture fixture;
	fill(fixture.table);
	LegacyGroupedProcModel legacy(fixture.view);
	legacy.rebuild();
	for (int category = 0; category < 3; ++category)
		QCOMPARE(legacy.proxy(category)->category(), category);
	QCOMPARE(legacy.proxy(-1), nullptr);
	QCOMPARE(legacy.proxy(3), nullptr);

	LegacyProcSection* apps = legacy.proxy(0);
	QSignalSpy filterChanged(apps, &LegacyProcSection::sectionFilterChanged);
	QSignalSpy otherChanged(legacy.proxy(1), &LegacyProcSection::sectionFilterChanged);
	apps->setSectionFilter(QStringLiteral("edit"));
	QCOMPARE(filterChanged.size(), 1);
	QCOMPARE(section(fixture.view, 0).value(QStringLiteral("filter")).toString(), QStringLiteral("edit"));
	QCOMPARE(pids(legacy), list("11 21 20"));
	QCOMPARE(pids(*apps), list("11"));
	apps->setSectionFilter(QStringLiteral("edit"));
	QCOMPARE(filterChanged.size(), 1);

	//? From the new table
	fixture.view.setSectionFilter(0, QStringLiteral("fire"));
	QCOMPARE(filterChanged.size(), 2);
	QCOMPARE(apps->sectionFilter(), QStringLiteral("fire"));
	QTRY_COMPARE(pids(legacy), list("10 21 20"));
	QCOMPARE(otherChanged.size(), 0);
}

void ProcessesTest::legacyCollapseIsShared() {
	ViewFixture fixture;
	fill(fixture.table);
	fixture.view.restore();
	LegacyGroupedProcModel legacy(fixture.view);
	legacy.rebuild();
	QSignalSpy collapsedChanged(&legacy, &LegacyGroupedProcModel::collapsedChanged);
	legacy.setBackgroundCollapsed(true);
	QCOMPARE(collapsedChanged.size(), 1);
	QCOMPARE(pids(legacy), list("11 10"));
	QVERIFY(section(fixture.view, 1).value(QStringLiteral("collapsed")).toBool());
	QVERIFY(Settings::instance()->groupCollapsedBackground());
	//? The section object keeps its processes, as before
	QCOMPARE(pids(*legacy.proxy(1)), list("21 20"));
	legacy.setBackgroundCollapsed(true);
	QCOMPARE(collapsedChanged.size(), 1);

	fixture.view.setSectionCollapsed(0, true);
	QVERIFY(legacy.appsCollapsed());
	QCOMPARE(collapsedChanged.size(), 2);
	Settings::instance()->set_groupCollapsedBackground(false);
	QVERIFY(!legacy.backgroundCollapsed());
	QCOMPARE(collapsedChanged.size(), 3);
	QTRY_COMPARE(pids(legacy), list("21 20"));
	legacy.setSystemCollapsed(true);
	QVERIFY(legacy.systemCollapsed());
	QVERIFY(Settings::instance()->groupCollapsedSystem());
}

//? The real ProcessModel fed by hand, for the order in which it tells of a
//? change. Its collector starts with the event loop, which never runs here
void ProcessesTest::followsTopsOwnSelection() {
	const auto reading = [](std::initializer_list<std::pair<quint64, const char*>> processes, quint64 start) {
		ProcSnapshot snapshot;
		snapshot.valid = true;
		for (const auto& [pid, name] : processes) {
			ProcSnapshot::Row row;
			row.pid = pid;
			row.startTicks = start;
			row.name = QString::fromLatin1(name);
			row.state = 'S';
			snapshot.rows.append(row);
		}
		return snapshot;
	};
	ProcessModel& top = ProcessModel::instance();
	ProcView& view = ProcView::instance();
	top.update(reading({{10, "firefox"}, {11, "editor"}}, 100));
	const GroupedProcModel* all = view.list(QStringLiteral("all"));
	view.select(10);
	QCOMPARE(top.selectedIdentity(), identity(10, 100));
	QCOMPARE(view.selectedTarget(), (QVariantMap{{QStringLiteral("pid"), quint64(10)},
		{QStringLiteral("name"), QStringLiteral("firefox")}, {QStringLiteral("identity"), identity(10, 100)}}));

	QStringList seen;
	const auto watching = connect(&view, &ProcView::selectionChanged, this, [&] {
		seen.append(view.selectedState() + QLatin1Char(' ') + view.selectedName());
	});
	top.update(reading({{10, "other"}, {11, "editor"}}, 200));
	disconnect(watching);
	QCOMPARE(seen, QStringList{QStringLiteral("gone firefox")});
	QCOMPARE(top.selectedPid(), 0u);
	QCOMPARE(view.detailPid(), 10u);
	QVERIFY(view.selectedTarget().isEmpty());
	QCOMPARE(all->rowOfIdentity(identity(10, 100)), -1);
	QVERIFY(all->rowOfIdentity(identity(10, 200)) >= 0);

	view.select(10);
	QCOMPARE(top.selectedIdentity(), identity(10, 200));
	QCOMPARE(view.selectedName(), QStringLiteral("other"));
	top.update(reading({{11, "editor"}}, 200));
	QCOMPARE(view.selectedState(), QStringLiteral("gone"));
	QCOMPARE(view.selectedName(), QStringLiteral("other"));
	QVERIFY(view.selectIdentity({}));
	QCOMPARE(view.selectedState(), QStringLiteral("none"));
}

int main(int argc, char* argv[]) {
	//? Before any singleton exists: a private config folder
	QTemporaryDir config;
	if (!PrivateConfig::use(config))
		return 1;
	QGuiApplication app(argc, argv);
	QGuiApplication::setOrganizationName(QStringLiteral("vostop"));
	QGuiApplication::setApplicationName(QStringLiteral("vostop"));
	ProcessesTest test;
	return QTest::qExec(&test, argc, argv);
}

#include "tst_processes.moc"
