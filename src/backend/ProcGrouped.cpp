/*
 * vostop - process lists (implementation).
 */
#include "ProcGrouped.h"

#include "ProcView.h"

#include <topqml/ProcFilterProxyModel.h>

#include <QQmlEngine>

#include <algorithm>
#include <utility>

namespace {

//? Values of a header, and of a process that is just going away: every role
//? has one, because views assign them to typed properties
QVariant placeholder(int role) {
	switch (role) {
	case GroupedProcModel::NameRole:
	case GroupedProcModel::CmdRole:
	case GroupedProcModel::UserRole:
	case GroupedProcModel::ProcessStateRole:
	case GroupedProcModel::IdentityRole:
		return QString();
	case GroupedProcModel::ReadRateRole:
	case GroupedProcModel::WriteRateRole:
	case GroupedProcModel::GpuPctRole:
		return -1.0;
	case GroupedProcModel::PidRole:
	case GroupedProcModel::CpuPctRole:
	case GroupedProcModel::MemBytesRole:
	case GroupedProcModel::ThreadsRole:
	case GroupedProcModel::PpidRole:
	case GroupedProcModel::CategoryRole:
		return 0;
	}
	return {};
}

//? The same for the first release's roles, with the types of ProcessModel and
//? the values of an empty row there. Nothing for a role it does not answer
QVariant topPlaceholder(int role) {
	switch (role) {
	case Qt::DisplayRole: //? the name column
	case ProcessModel::NameRole:
	case ProcessModel::CmdRole:
	case ProcessModel::UserRole:
	case ProcessModel::IdentityRole:
		return QString();
	case ProcessModel::StateRole:
		return QChar(QLatin1Char('0'));
	case ProcessModel::CpuPctRole:
	case ProcessModel::IoReadRateRole:
	case ProcessModel::IoWriteRateRole:
		return 0.0;
	case ProcessModel::PidRole:
	case ProcessModel::MemBytesRole:
	case ProcessModel::ThreadsRole:
	case ProcessModel::PpidRole:
		return QVariant::fromValue<qulonglong>(0);
	case ProcessModel::GpuPctRole:
		return -1.0;
	case ProcessModel::IoKnownRole:
		return false;
	}
	return {};
}

//? What a ProcessModel column is sorted by, empty for another number
QString columnSortKey(int column) {
	switch (column) {
	case ProcessModel::NameCol: return ProcSort::keyName(ProcSort::Key::Name);
	case ProcessModel::CpuCol: return ProcSort::keyName(ProcSort::Key::Cpu);
	case ProcessModel::MemCol: return ProcSort::keyName(ProcSort::Key::Memory);
	case ProcessModel::UserCol: return ProcSort::keyName(ProcSort::Key::User);
	case ProcessModel::ThreadsCol: return ProcSort::keyName(ProcSort::Key::Threads);
	case ProcessModel::StateCol: return ProcSort::keyName(ProcSort::Key::State);
	case ProcessModel::PpidCol: return ProcSort::keyName(ProcSort::Key::Ppid);
	case ProcessModel::GpuCol: return ProcSort::keyName(ProcSort::Key::Gpu);
	}
	return {};
}

bool matches(const QModelIndex& source, const QString& filter) {
	if (filter.isEmpty())
		return true;
	return ProcFilterProxyModel::matchesFilterRow(source.data(ProcessModel::PidRole).toULongLong(),
		source.data(ProcessModel::NameRole).toString().toStdString(),
		source.data(ProcessModel::CmdRole).toString().toStdString(),
		source.data(ProcessModel::UserRole).toString().toStdString(), filter.toStdString());
}

QString identityOf(const QModelIndex& process) {
	return process.data(ProcessModel::IdentityRole).toString();
}

}

bool isLiveProcess(const QModelIndex& source) {
	const QString state = source.data(ProcessModel::StateRole).toString();
	return !state.isEmpty() && !QStringLiteral("XxZ0").contains(state);
}

ProcCategoryProxy::ProcCategoryProxy(int category, QObject* parent)
	: QSortFilterProxyModel(parent), m_category(category) {
	sort(0, Qt::DescendingOrder);
}

//? False when it is the same filter
bool ProcCategoryProxy::replaceFilter(QString& current, const QString& filter) {
	if (current == filter)
		return false;
	beginFilterChange();
	current = filter;
	endFilterChange(QSortFilterProxyModel::Direction::Rows);
	return true;
}

void ProcCategoryProxy::setGlobalFilter(const QString& filter) {
	replaceFilter(m_globalFilter, filter);
}

void ProcCategoryProxy::setSectionFilter(const QString& filter) {
	if (replaceFilter(m_sectionFilter, filter))
		emit sectionFilterChanged();
}

//? The proxy only knows a column and a direction, so another reading in the
//? same direction needs a push
void ProcCategoryProxy::setOrder(const ProcSort::Order& order) {
	if (m_order == order)
		return;
	m_order = order;
	const Qt::SortOrder direction = order.descending ? Qt::DescendingOrder : Qt::AscendingOrder;
	if (sortOrder() == direction)
		invalidate();
	else
		sort(0, direction);
}

bool ProcCategoryProxy::filterAcceptsRow(int sourceRow, const QModelIndex& sourceParent) const {
	const QModelIndex source = sourceModel()->index(sourceRow, 0, sourceParent);
	if (m_category != AllCategories && source.data(ProcessModel::CategoryRole).toInt() != m_category)
		return false;
	return matches(source, m_globalFilter) && matches(source, m_sectionFilter);
}

bool ProcCategoryProxy::lessThan(const QModelIndex& left, const QModelIndex& right) const {
	return ProcSort::lessThan(left, right, m_order);
}

GroupedProcModel::GroupedProcModel(QAbstractItemModel* source, const QList<int>& categories, bool headers, QObject* parent)
	: QAbstractListModel(parent), m_headers(headers) {
	for (const int category : categories) {
		auto* section = new ProcCategoryProxy(category, this);
		section->setSourceModel(source);
		m_sections.append(section);
		//? A removed process must be gone at once, the rest can wait for the
		//? end of the tick that sends one change per process
		connect(section, &QAbstractItemModel::rowsRemoved, this, &GroupedProcModel::reconcile);
		connect(section, &QAbstractItemModel::rowsInserted, this, &GroupedProcModel::scheduleReconcile);
		connect(section, &QAbstractItemModel::layoutChanged, this, &GroupedProcModel::scheduleReconcile);
		connect(section, &QAbstractItemModel::dataChanged, this,
			[this, section](const QModelIndex& topLeft, const QModelIndex& bottomRight) {
				forwardChange(section, topLeft.row(), bottomRight.row());
			});
	}
	//? Connected after the sections, so all of them have let go of the old rows.
	//? On the reset of one section the next would still map to them
	connect(source, &QAbstractItemModel::modelReset, this, &GroupedProcModel::reconcile);
	//? The GPU column of the source is a role here
	const auto gpuChanged = [this] {
		if (!m_rows.isEmpty())
			emit dataChanged(index(0), index(rowCount() - 1), {GpuPctRole});
	};
	connect(source, &QAbstractItemModel::columnsInserted, this, gpuChanged);
	connect(source, &QAbstractItemModel::columnsRemoved, this, gpuChanged);
	reconcile();
}

int GroupedProcModel::rowCount(const QModelIndex& parent) const {
	return parent.isValid() ? 0 : static_cast<int>(m_rows.size());
}

QVariant GroupedProcModel::data(const QModelIndex& index, int role) const {
	if (!checkIndex(index, CheckIndexOption::IndexIsValid | CheckIndexOption::ParentIsInvalid))
		return {};
	const Entry& entry = m_rows.at(index.row());
	const bool isHeader = entry.key.second.isEmpty();
	if (role == IsHeaderRole)
		return isHeader;
	//? Also right for a process that is just going away
	if (role == CategoryRole && entry.key.first != ProcCategoryProxy::AllCategories)
		return entry.key.first;
	if (!entry.source.isValid())
		return placeholder(role);
	const QModelIndex source = entry.source;
	switch (role) {
	case PidRole: return source.data(ProcessModel::PidRole);
	case NameRole: return source.data(ProcessModel::NameRole);
	case CmdRole: return source.data(ProcessModel::CmdRole);
	case CpuPctRole: return source.data(ProcessModel::CpuPctRole);
	case MemBytesRole: return source.data(ProcessModel::MemBytesRole);
	case UserRole: return source.data(ProcessModel::UserRole);
	case ThreadsRole: return source.data(ProcessModel::ThreadsRole);
	case ProcessStateRole: return source.data(ProcessModel::StateRole).toString();
	case PpidRole: return source.data(ProcessModel::PpidRole);
	case ReadRateRole: return ProcSort::readRate(source);
	case WriteRateRole: return ProcSort::writeRate(source);
	case GpuPctRole: return ProcSort::gpuReading(source);
	case CategoryRole: return source.data(ProcessModel::CategoryRole);
	case IdentityRole: return source.data(ProcessModel::IdentityRole);
	}
	return {};
}

QHash<int, QByteArray> GroupedProcModel::roleNames() const {
	return {
		{PidRole, "pid"}, {NameRole, "name"}, {CmdRole, "cmd"}, {CpuPctRole, "cpuPct"},
		{MemBytesRole, "memBytes"}, {UserRole, "user"}, {ThreadsRole, "threads"},
		{ProcessStateRole, "processState"}, {PpidRole, "ppid"}, {ReadRateRole, "readRate"},
		{WriteRateRole, "writeRate"}, {GpuPctRole, "gpuPct"}, {CategoryRole, "category"},
		{IdentityRole, "identity"}, {IsHeaderRole, "isHeader"},
	};
}

ProcCategoryProxy* GroupedProcModel::section(int category) const {
	const auto found = std::find_if(m_sections.begin(), m_sections.end(),
		[category](const ProcCategoryProxy* section) { return section->category() == category; });
	return found != m_sections.end() ? *found : nullptr;
}

void GroupedProcModel::setCollapsed(int category, bool collapsed) {
	if (isCollapsed(category) == collapsed)
		return;
	m_collapsed.insert(category, collapsed);
	reconcile();
	emit collapsedChanged(category);
}

QModelIndex GroupedProcModel::processAt(int row) const {
	return row >= 0 && row < m_rows.size() ? QModelIndex(m_rows.at(row).source) : QModelIndex();
}

int GroupedProcModel::processCount() const {
	int count = 0;
	for (const ProcCategoryProxy* section : m_sections)
		count += section->rowCount();
	return count;
}

int GroupedProcModel::rowOfIdentity(const QString& identity) const {
	if (identity.isEmpty())
		return -1;
	for (const ProcCategoryProxy* section : m_sections) {
		const int row = m_rowOf.value(Key{section->category(), identity}, -1);
		if (row >= 0)
			return row;
	}
	return -1;
}

int GroupedProcModel::rowOfPid(quint64 pid) const {
	if (pid == 0)
		return -1;
	for (int row = 0; row < m_rows.size(); ++row) {
		if (m_rows.at(row).source.data(ProcessModel::PidRole).toULongLong() == pid)
			return row;
	}
	return -1;
}

QString GroupedProcModel::neighbor(const QString& identity, int steps) const {
	QStringList shown;
	for (const Entry& entry : m_rows) {
		const QString& process = entry.key.second;
		//? An exited one still counts as the place to go on from
		if (!process.isEmpty() && (process == identity || isLiveProcess(entry.source)))
			shown.append(process);
	}
	if (shown.isEmpty())
		return {};
	const qsizetype at = identity.isEmpty() ? -1 : shown.indexOf(identity);
	if (at < 0)
		return steps < 0 ? shown.last() : shown.first();
	return shown.at(std::clamp<qsizetype>(at + steps, 0, shown.size() - 1));
}

QList<GroupedProcModel::Entry> GroupedProcModel::wantedEntries() const {
	QList<Entry> wanted;
	for (const ProcCategoryProxy* section : m_sections) {
		const int category = section->category();
		if (m_headers)
			wanted.append(Entry{Key{category, QString()}, QPersistentModelIndex()});
		if (isCollapsed(category))
			continue;
		for (int row = 0; row < section->rowCount(); ++row) {
			const QModelIndex source = section->mapToSource(section->index(row, 0));
			wanted.append(Entry{Key{category, identityOf(source)}, QPersistentModelIndex(source)});
		}
	}
	return wanted;
}

void GroupedProcModel::scheduleReconcile() {
	if (m_scheduled)
		return;
	m_scheduled = true;
	QMetaObject::invokeMethod(this, &GroupedProcModel::settle, Qt::QueuedConnection);
}

void GroupedProcModel::settle() {
	if (m_scheduled)
		reconcile();
}

//? A view reads a row again when it is told of a change. While the rows still
//? have the old order that would show new readings in it, and a frame can be
//? drawn before the queued reconcile. A section announces its new order before
//? the reading that caused it, so that reading is already held.
//?
//? Top keeps the row of a process id that is used again and only changes it. The
//? process that had the row is gone then, and must go at once like a removed one
void GroupedProcModel::forwardChange(const ProcCategoryProxy* section, int firstRow, int lastRow) {
	const int category = section->category();
	for (int row = firstRow; row <= lastRow; ++row) {
		const Key key{category, identityOf(section->index(row, 0))};
		if (!isCollapsed(category) && !m_rowOf.contains(key))
			reconcile();
		else if (m_scheduled)
			m_held.insert(key);
		else
			announceChange(key);
	}
}

void GroupedProcModel::announceChange(const Key& key) {
	//? Not there while its section is collapsed or when it is gone
	const int shown = m_rowOf.value(key, -1);
	if (shown >= 0)
		emit dataChanged(index(shown), index(shown));
}

void GroupedProcModel::announceHeld() {
	const QSet<Key> held = std::exchange(m_held, {});
	for (const Key& key : held)
		announceChange(key);
}

void GroupedProcModel::reconcile() {
	m_scheduled = false;
	const QList<Entry> wanted = wantedEntries();
	QHash<Key, int> wantedRows;
	wantedRows.reserve(wanted.size());
	for (int row = 0; row < wanted.size(); ++row)
		wantedRows.insert(wanted.at(row).key, row);

	removeGone(wantedRows);
	insertNew(wanted);
	applyOrder(wantedRows);
	m_rowOf = wantedRows;
	announceHeld();
	emit reconciled();
}

//? An entry whose own row is gone goes too, even when its process is listed
//? again after a reset
void GroupedProcModel::removeGone(const QHash<Key, int>& wantedRows) {
	const auto stays = [&wantedRows](const Entry& entry) {
		return wantedRows.contains(entry.key) && (entry.key.second.isEmpty() || entry.source.isValid());
	};
	for (int last = rowCount() - 1; last >= 0; --last) {
		if (stays(m_rows.at(last)))
			continue;
		int first = last;
		while (first > 0 && !stays(m_rows.at(first - 1)))
			--first;
		beginRemoveRows({}, first, last);
		m_rows.remove(first, last - first + 1);
		endRemoveRows();
		last = first;
	}
}

//? Everything before a new entry is already there when its turn comes, so its
//? wanted row is always inside its own section
void GroupedProcModel::insertNew(const QList<Entry>& wanted) {
	QSet<Key> present;
	for (const Entry& entry : std::as_const(m_rows))
		present.insert(entry.key);
	for (int first = 0; first < wanted.size(); ++first) {
		if (present.contains(wanted.at(first).key))
			continue;
		int last = first;
		while (last + 1 < wanted.size() && !present.contains(wanted.at(last + 1).key))
			++last;
		beginInsertRows({}, first, last);
		for (int row = first; row <= last; ++row)
			m_rows.insert(row, wanted.at(row));
		endInsertRows();
		first = last;
	}
}

//? Rows and wanted rows are the same set by now. Sections keep their size, so
//? headers never move here
void GroupedProcModel::applyOrder(const QHash<Key, int>& wantedRows) {
	bool sorted = true;
	for (int row = 0; sorted && row < m_rows.size(); ++row)
		sorted = wantedRows.value(m_rows.at(row).key) == row;
	if (sorted)
		return;

	emit layoutAboutToBeChanged({}, QAbstractItemModel::VerticalSortHint);
	const QModelIndexList before = persistentIndexList();
	QModelIndexList after;
	for (const QModelIndex& old : before)
		after.append(index(wantedRows.value(m_rows.at(old.row()).key)));
	QList<Entry> ordered(m_rows.size());
	for (const Entry& entry : std::as_const(m_rows))
		ordered[wantedRows.value(entry.key)] = entry;
	m_rows = ordered;
	changePersistentIndexList(before, after);
	emit layoutChanged({}, QAbstractItemModel::VerticalSortHint);
}

LegacyProcSection::LegacyProcSection(ProcView& view, ProcCategoryProxy* section, QObject* parent)
	: QIdentityProxyModel(parent), m_view(view), m_section(section) {
	setSourceModel(section);
	connect(section, &ProcCategoryProxy::sectionFilterChanged, this, &LegacyProcSection::sectionFilterChanged);
}

void LegacyProcSection::setSectionFilter(const QString& filter) {
	m_view.setSectionFilter(category(), filter);
}

void LegacyProcSection::sortBy(int column, bool descending) {
	m_view.sortSection(category(), columnSortKey(column), descending);
}

LegacyGroupedProcModel::LegacyGroupedProcModel(ProcView& view, QObject* parent)
	: QSortFilterProxyModel(parent), m_view(view), m_grouped(view.list(QStringLiteral("grouped"))) {
	for (ProcCategoryProxy* section : m_grouped->sections())
		m_sections.append(new LegacyProcSection(view, section, this));
	connect(m_grouped, &GroupedProcModel::collapsedChanged, this, &LegacyGroupedProcModel::collapsedChanged);
	setSourceModel(m_grouped);
}

LegacyGroupedProcModel* LegacyGroupedProcModel::create(QQmlEngine* engine, QJSEngine* jsEngine) {
	Q_UNUSED(engine);
	Q_UNUSED(jsEngine);
	static LegacyGroupedProcModel inst(ProcView::instance());
	QQmlEngine::setObjectOwnership(&inst, QQmlEngine::CppOwnership);
	return &inst;
}

bool LegacyGroupedProcModel::filterAcceptsRow(int sourceRow, const QModelIndex& sourceParent) const {
	return !m_grouped->index(sourceRow, 0, sourceParent).data(GroupedProcModel::IsHeaderRole).toBool();
}

//? Straight from Top's row, so values and types are those of ProcessModel. The
//? grouped list has other types for some roles, so it only tells the section
QVariant LegacyGroupedProcModel::data(const QModelIndex& index, int role) const {
	const QModelIndex row = mapToSource(index);
	if (!row.isValid())
		return {};
	const QModelIndex process = m_grouped->processAt(row.row());
	if (process.isValid())
		return process.data(role);
	return role == ProcessModel::CategoryRole ? row.data(GroupedProcModel::CategoryRole) : topPlaceholder(role);
}

QHash<int, QByteArray> LegacyGroupedProcModel::roleNames() const {
	return m_sections.first()->roleNames();
}

void LegacyGroupedProcModel::setCollapsed(int category, bool collapsed) {
	m_view.setSectionCollapsed(category, collapsed);
}

LegacyProcSection* LegacyGroupedProcModel::proxy(int category) const {
	const auto found = std::find_if(m_sections.begin(), m_sections.end(),
		[category](const LegacyProcSection* section) { return section->category() == category; });
	return found != m_sections.end() ? *found : nullptr;
}

void LegacyGroupedProcModel::rebuild() {
	m_grouped->reconcile();
}
