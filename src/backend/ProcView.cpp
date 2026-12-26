/*
 * vostop - shared state of the process views (implementation).
 */
#include "ProcView.h"

#include "Settings.h"

#include <topqml/ProcessModel.h>

#include <QQmlEngine>

#include <optional>
#include <utility>

namespace {

const QList<int> kCategories = {0, 1, 2};

//? Category of an ungrouped view, or nothing for an unknown name
std::optional<int> flatCategory(const QString& view) {
	if (view == QLatin1String("all"))
		return ProcCategoryProxy::AllCategories;
	const QStringList names = {QStringLiteral("apps"), QStringLiteral("background"), QStringLiteral("system")};
	const qsizetype category = names.indexOf(view);
	return category >= 0 ? std::optional<int>(static_cast<int>(category)) : std::nullopt;
}

bool storedCollapsed(int category) {
	const Settings* settings = Settings::instance();
	return category == 0 ? settings->groupCollapsedApps()
		: category == 1 ? settings->groupCollapsedBackground() : settings->groupCollapsedSystem();
}

void storeCollapsed(int category, bool collapsed) {
	Settings* settings = Settings::instance();
	switch (category) {
	case 0: settings->set_groupCollapsedApps(collapsed); break;
	case 1: settings->set_groupCollapsedBackground(collapsed); break;
	case 2: settings->set_groupCollapsedSystem(collapsed); break;
	}
}

//? The full choice is ours; the collector gets it too when it has a name for it
void storeOrder(const ProcSort::Order& order) {
	Settings* settings = Settings::instance();
	settings->set_uiProcSort(ProcSort::keyName(order.key));
	settings->set_uiProcSortDescending(order.descending);
	if (const auto legacy = ProcSort::legacyOrder(order)) {
		settings->set_procSorting(legacy->sorting);
		settings->set_procReversed(legacy->reversed);
	}
}

//? What ProcText.detailFacts reads, or nothing without a valid reading
QVariantMap readDetails(const ProcessModel& processes) {
	if (!processes.detailValid())
		return {};
	return {
		{QStringLiteral("detailValid"), true},
		{QStringLiteral("detailStatus"), processes.detailStatus()},
		{QStringLiteral("detailThreads"), processes.detailThreads()},
		{QStringLiteral("detailPpid"), processes.detailPpid()},
		{QStringLiteral("detailParent"), processes.detailParent()},
		{QStringLiteral("detailElapsed"), processes.detailElapsed()},
		{QStringLiteral("detailMemBytes"), processes.detailMemBytes()},
	};
}

}

ProcView::ProcView(QAbstractItemModel* source, Selection selection, QObject* parent)
	: QObject(parent), m_source(source), m_selection(std::move(selection)),
	  m_grouped(new GroupedProcModel(source, kCategories, true, this)) {
	connect(m_grouped, &GroupedProcModel::reconciled, this, &ProcView::refreshSections);
	connect(source, &QAbstractItemModel::columnsInserted, this, &ProcView::refreshGpuAvailable);
	connect(source, &QAbstractItemModel::columnsRemoved, this, &ProcView::refreshGpuAvailable);
	connect(source, &QAbstractItemModel::modelReset, this, &ProcView::refreshGpuAvailable);
	connect(source, &QAbstractItemModel::rowsRemoved, this, &ProcView::refreshSelected);
	connect(source, &QAbstractItemModel::modelReset, this, &ProcView::refreshSelected);
	connect(source, &QAbstractItemModel::dataChanged, this, [this](const QModelIndex& topLeft, const QModelIndex& bottomRight) {
		if (m_shownRow.isValid() && m_shownRow.row() >= topLeft.row() && m_shownRow.row() <= bottomRight.row())
			refreshSelected();
	});
	m_gpuAvailable = source->columnCount() > ProcessModel::GpuCol;
	refreshSections();
	selectionMoved();
}

ProcView& ProcView::instance() {
	static ProcView inst(&ProcessModel::instance(),
		Selection{[] { return ProcessModel::instance().selectedIdentity(); },
			[](const QString& identity) { return ProcessModel::instance().selectIdentity(identity); }});
	if (!inst.m_restored) {
		ProcessModel* processes = &ProcessModel::instance();
		ProcView* view = &inst;
		connect(processes, &ProcessModel::selectedIdentityChanged, view, &ProcView::selectionMoved);
		connect(processes, &ProcessModel::openFilesChanged, view, [view, processes] {
			view->openFilesRead(processes->openFiles(), processes->openFilesValid(), processes->openFilesError());
		});
		connect(processes, &ProcessModel::detailChanged, view, [view, processes] {
			view->detailsRead(readDetails(*processes));
		});
		inst.restore();
	}
	return inst;
}

ProcView* ProcView::create(QQmlEngine* engine, QJSEngine* jsEngine) {
	Q_UNUSED(engine);
	Q_UNUSED(jsEngine);
	ProcView* view = &instance();
	QQmlEngine::setObjectOwnership(view, QQmlEngine::CppOwnership);
	return view;
}

void ProcView::restore() {
	//? First, so an observer asking for the instance does not start over
	m_restored = true;
	const Settings* settings = Settings::instance();
	const auto followCollapsed = [this] {
		for (const int category : kCategories)
			setSectionCollapsed(category, storedCollapsed(category));
	};
	connect(settings, &Settings::groupCollapsedAppsChanged, this, followCollapsed);
	connect(settings, &Settings::groupCollapsedBackgroundChanged, this, followCollapsed);
	connect(settings, &Settings::groupCollapsedSystemChanged, this, followCollapsed);
	connect(settings, &Settings::procFilterChanged, this, [this, settings] { setFilter(settings->procFilter()); });

	followCollapsed();
	setFilter(settings->procFilter());
	replaceOrder(ProcSort::restoredOrder(settings->uiProcSort(), settings->uiProcSortDescending(),
		{settings->procSorting(), settings->procReversed()}));
}

void ProcView::setFilter(const QString& filter) {
	if (m_filter == filter)
		return;
	m_filter = filter;
	for (ProcCategoryProxy* section : m_grouped->sections())
		section->setGlobalFilter(filter);
	for (const GroupedProcModel* flat : std::as_const(m_flat))
		flat->sections().first()->setGlobalFilter(filter);
	settleLists();
	emit filterChanged();
}

void ProcView::saveFilter() {
	Settings::instance()->set_procFilter(m_filter);
}

bool ProcView::sortBy(const QString& key, bool descending) {
	const auto known = ProcSort::keyFromName(key);
	if (!known)
		return false;
	const ProcSort::Order order{*known, descending};
	replaceOrder(order);
	storeOrder(order);
	return true;
}

void ProcView::replaceOrder(const ProcSort::Order& order) {
	m_order = order;
	m_sectionOrders.clear();
	applyOrders();
}

void ProcView::sortSection(int category, const QString& key, bool descending) {
	const auto known = ProcSort::keyFromName(key);
	if (!known || !m_grouped->section(category))
		return;
	m_sectionOrders.insert(category, ProcSort::Order{*known, descending});
	applyOrders();
}

void ProcView::applyOrders() {
	for (ProcCategoryProxy* section : m_grouped->sections())
		section->setOrder(ProcSort::effectiveOrder(m_sectionOrders.value(section->category(), m_order), m_gpuAvailable));
	for (const GroupedProcModel* flat : std::as_const(m_flat))
		flat->sections().first()->setOrder(shownOrder());
	settleLists();
	emit sortChanged();
}

//? Collector changes are batched, but a filter or sort may be followed by
//? a key press in the same turn. Publish the choices with their rows.
void ProcView::settleLists() {
	for (GroupedProcModel* flat : m_flat.values())
		flat->settle();
	m_grouped->settle();
	//? A choice can change without moving a row.
	refreshSections();
}

void ProcView::setGrouped(bool grouped) {
	if (m_isGrouped == grouped)
		return;
	m_isGrouped = grouped;
	emit groupedChanged();
}

void ProcView::refreshGpuAvailable() {
	const bool available = m_source->columnCount() > ProcessModel::GpuCol;
	if (m_gpuAvailable == available)
		return;
	m_gpuAvailable = available;
	emit gpuAvailableChanged();
	applyOrders();
}

void ProcView::refreshSections() {
	QVariantList sections;
	for (const ProcCategoryProxy* section : m_grouped->sections()) {
		const int category = section->category();
		sections.append(QVariantMap{
			{QStringLiteral("category"), category},
			{QStringLiteral("row"), m_grouped->headerRow(category)},
			{QStringLiteral("count"), section->rowCount()},
			{QStringLiteral("collapsed"), m_grouped->isCollapsed(category)},
			{QStringLiteral("filter"), section->sectionFilter()},
			{QStringLiteral("sortKey"), ProcSort::keyName(section->order().key)},
			{QStringLiteral("sortDescending"), section->order().descending},
		});
	}
	if (m_sections == sections)
		return;
	m_sections = sections;
	emit sectionsChanged();
}

void ProcView::setSectionFilter(int category, const QString& filter) {
	if (ProcCategoryProxy* section = m_grouped->section(category)) {
		section->setSectionFilter(filter);
		settleLists();
	}
}

void ProcView::setSectionCollapsed(int category, bool collapsed) {
	if (!m_grouped->section(category) || m_grouped->isCollapsed(category) == collapsed)
		return;
	m_grouped->setCollapsed(category, collapsed);
	storeCollapsed(category, collapsed);
}

GroupedProcModel* ProcView::list(const QString& view) {
	if (view == QLatin1String("grouped"))
		return m_grouped;
	if (GroupedProcModel* known = m_flat.value(view))
		return known;
	const auto category = flatCategory(view);
	if (!category)
		return nullptr;
	auto* flat = new GroupedProcModel(m_source, {*category}, false, this);
	flat->sections().first()->setGlobalFilter(m_filter);
	flat->sections().first()->setOrder(shownOrder());
	flat->reconcile();
	m_flat.insert(view, flat);
	return flat;
}

bool ProcView::selectIdentity(const QString& identity) {
	settleDeparture();
	if (identity.isEmpty()) {
		//? First, so the end of the selection is not taken for an exit
		forgetProcess();
		return m_selection.select(identity);
	}
	return m_selection.identity() == identity || m_selection.select(identity);
}

void ProcView::select(quint64 pid) {
	if (pid == 0)
		return;
	const QModelIndex process = findProcess(ProcessModel::PidRole, pid);
	if (process.isValid())
		selectIdentity(process.data(ProcessModel::IdentityRole).toString());
}

void ProcView::moveSelection(const QString& view, int steps) {
	settleDeparture();
	const GroupedProcModel* rows = list(view);
	const QString next = rows ? rows->neighbor(m_shownIdentity, steps) : QString();
	if (!next.isEmpty())
		selectIdentity(next);
}

QModelIndex ProcView::findProcess(int role, const QVariant& value) const {
	for (int row = 0; row < m_source->rowCount(); ++row) {
		const QModelIndex process = m_source->index(row, 0);
		if (process.data(role) == value)
			return process;
	}
	return {};
}

//? Its row can be gone, or have another process by now
bool ProcView::showsListedProcess() const {
	return m_shownRow.isValid() && m_shownRow.data(ProcessModel::IdentityRole).toString() == m_shownIdentity;
}

bool ProcView::showsRunningProcess() const {
	return showsListedProcess() && isLiveProcess(m_shownRow);
}

void ProcView::selectionMoved() {
	//? Clear the previous reply before any change can publish a new name.
	replaceOpenFiles({}, false, {});
	const QString identity = m_selection.identity();
	if (!identity.isEmpty()) {
		m_departing = false;
		//? First, so no observer sees them under the name of the next process
		replaceDetails({});
		m_shownIdentity = identity;
		m_shownRow = findProcess(ProcessModel::IdentityRole, identity);
		m_selectedName.clear();
		m_detailPid = 0;
	} else if (!m_shownIdentity.isEmpty() && !m_departing) {
		//? Top ends the selection before it changes the rows, all in one go. So
		//? only after that can an exit be told from a deselection there
		m_departing = true;
		QMetaObject::invokeMethod(this, &ProcView::settleDeparture, Qt::QueuedConnection);
	}
	refreshSelected();
}

//? A process that is still running was deselected, any other one has exited and
//? stays on display
void ProcView::settleDeparture() {
	if (!m_departing)
		return;
	m_departing = false;
	if (showsRunningProcess())
		forgetProcess();
}

void ProcView::forgetProcess() {
	m_departing = false;
	replaceOpenFiles({}, false, {});
	replaceDetails({});
	m_shownIdentity.clear();
	m_shownRow = QPersistentModelIndex();
	m_selectedName.clear();
	m_detailPid = 0;
	refreshSelected();
}

void ProcView::refreshSelected() {
	const bool isSelected = m_selection.identity() == m_shownIdentity;
	const QString state = m_shownIdentity.isEmpty() ? QStringLiteral("none")
		: isSelected && showsRunningProcess() ? QStringLiteral("running") : QStringLiteral("gone");
	const bool isListed = showsListedProcess();
	const QString name = isListed ? m_shownRow.data(ProcessModel::NameRole).toString() : m_selectedName;
	const quint64 pid = isListed ? m_shownRow.data(ProcessModel::PidRole).toULongLong() : m_detailPid;
	if (m_selectedState == state && m_selectedName == name && m_detailPid == pid)
		return;
	m_selectedState = state;
	m_selectedName = name;
	m_detailPid = pid;
	emit selectionChanged();
}

void ProcView::openFilesRead(const QStringList& files, bool valid, const QString& error) {
	if (m_selectedState == QLatin1String("running"))
		replaceOpenFiles(valid ? files : QStringList(), valid, error);
}

void ProcView::replaceOpenFiles(const QStringList& files, bool known, const QString& error) {
	if (m_openFiles == files && m_openFilesKnown == known && m_openFilesError == error)
		return;
	m_openFiles = files;
	m_openFilesKnown = known;
	m_openFilesError = error;
	emit openFilesChanged();
}

void ProcView::detailsRead(const QVariantMap& details) {
	if (!details.isEmpty() && m_selectedState == QLatin1String("running"))
		replaceDetails(details);
}

void ProcView::replaceDetails(const QVariantMap& details) {
	if (m_details == details)
		return;
	m_details = details;
	emit detailsChanged();
}

QVariantMap ProcView::selectedTarget() const {
	if (m_selection.identity() != m_shownIdentity || !showsRunningProcess())
		return {};
	return {{QStringLiteral("pid"), m_detailPid}, {QStringLiteral("name"), m_selectedName},
		{QStringLiteral("identity"), m_shownIdentity}};
}
