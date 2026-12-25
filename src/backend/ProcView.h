/*
 * vostop - what every process view shares: search, order, grouping, sections
 * and what is known about the selected process. Top's ProcessModel owns the
 * selection and reads the details; this keeps the lists and the choices
 * around it, and the last details of the very process that was selected, so
 * toolbars, tables and layouts agree.
 */
#pragma once

#include "ProcGrouped.h"
#include "ProcSort.h"

#include <QHash>
#include <QObject>
#include <QPersistentModelIndex>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <QtQmlIntegration/qqmlintegration.h>

#include <functional>

QT_BEGIN_NAMESPACE
class QQmlEngine;
class QJSEngine;
QT_END_NAMESPACE

class ProcView : public QObject {
	Q_OBJECT
	QML_SINGLETON
	QML_ELEMENT
	Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged FINAL)
	//? The order of the ungrouped lists, by a name of ProcSort
	Q_PROPERTY(QString sortKey READ sortKey NOTIFY sortChanged FINAL)
	Q_PROPERTY(bool sortDescending READ sortDescending NOTIFY sortChanged FINAL)
	Q_PROPERTY(bool grouped READ grouped WRITE setGrouped NOTIFY groupedChanged FINAL)
	Q_PROPERTY(bool gpuAvailable READ gpuAvailable NOTIFY gpuAvailableChanged FINAL)
	//? {category, row, count, collapsed, filter, sortKey, sortDescending}
	Q_PROPERTY(QVariantList sections READ sections NOTIFY sectionsChanged FINAL)
	//? "none", "running" or "gone", and the last known name
	Q_PROPERTY(QString selectedState READ selectedState NOTIFY selectionChanged FINAL)
	Q_PROPERTY(QString selectedName READ selectedName NOTIFY selectionChanged FINAL)
	//? Of the selected process only; unknown until they have been read
	Q_PROPERTY(QStringList openFiles READ openFiles NOTIFY openFilesChanged FINAL)
	Q_PROPERTY(bool openFilesKnown READ openFilesKnown NOTIFY openFilesChanged FINAL)
	//? The last details read while it ran, named as in ProcessModel. Empty
	//? until there are any; they stay when the process exits
	Q_PROPERTY(QVariantMap details READ details NOTIFY detailsChanged FINAL)

public:
	//? Where the selection lives. `select` is also called for the process id
	//? that is selected already, when it belongs to a new process
	struct Selection {
		std::function<quint64()> pid;
		std::function<void(quint64)> select;
	};

	ProcView(QAbstractItemModel* source, Selection selection, QObject* parent = nullptr);

	static ProcView& instance();
	static ProcView* create(QQmlEngine* engine, QJSEngine* jsEngine);

	//* Takes over the stored choices. Separate from construction, because
	//* observers of the changes read this object back
	void restore();

	QString filter() const { return m_filter; }
	void setFilter(const QString& filter);
	//* Stores the search text, once typing is done
	Q_INVOKABLE void saveFilter();

	QString sortKey() const { return ProcSort::keyName(shownOrder().key); }
	bool sortDescending() const { return shownOrder().descending; }
	//* Sorts every list and section, and remembers it. False for a key that
	//* does not exist
	Q_INVOKABLE bool sortBy(const QString& key, bool descending);
	//* One section only, for this session
	Q_INVOKABLE void sortSection(int category, const QString& key, bool descending);

	bool grouped() const { return m_isGrouped; }
	void setGrouped(bool grouped);
	bool gpuAvailable() const { return m_gpuAvailable; }

	QVariantList sections() const { return m_sections; }
	Q_INVOKABLE void setSectionFilter(int category, const QString& filter);
	Q_INVOKABLE void setSectionCollapsed(int category, bool collapsed);

	//* The rows of a view: "grouped", "all", "apps", "background" or "system".
	//* Null for another name
	Q_INVOKABLE GroupedProcModel* list(const QString& view);

	Q_INVOKABLE void select(quint64 pid);
	//* Selects the process `steps` rows from the selected one in that view
	Q_INVOKABLE void moveSelection(const QString& view, int steps);

	QString selectedState() const { return m_selectedState; }
	QString selectedName() const { return m_selectedName; }
	QStringList openFiles() const { return m_openFiles; }
	bool openFilesKnown() const { return m_openFilesKnown; }
	QVariantMap details() const { return m_details; }

	//* {pid, name} of the selected process while it runs, else empty
	Q_INVOKABLE QVariantMap selectedTarget() const;
	//* Follows this very process, whatever is selected later. A new process
	//* with the same id does not count
	Q_INVOKABLE void watchTarget(quint64 pid);
	Q_INVOKABLE bool isTargetRunning() const;

public slots:
	//* The selection has changed at its owner
	void selectionMoved();
	void openFilesRead(const QStringList& files);
	//* Ignored when empty, and once the selected process has exited: the
	//* reading then belongs to another process with the same id
	void detailsRead(const QVariantMap& details);

signals:
	void filterChanged();
	void sortChanged();
	void groupedChanged();
	void gpuAvailableChanged();
	void sectionsChanged();
	void selectionChanged();
	void openFilesChanged();
	void detailsChanged();

private:
	ProcSort::Order shownOrder() const { return ProcSort::effectiveOrder(m_order, m_gpuAvailable); }
	void replaceOrder(const ProcSort::Order& order);
	void applyOrders();
	void refreshGpuAvailable();
	void refreshSections();
	void refreshSelected();
	void replaceDetails(const QVariantMap& details);
	QPersistentModelIndex findProcess(quint64 pid) const;

	QAbstractItemModel* m_source;
	Selection m_selection;
	GroupedProcModel* m_grouped;
	QHash<QString, GroupedProcModel*> m_flat;

	QString m_filter;
	//? As chosen; what is shown differs while there is no GPU reading
	ProcSort::Order m_order;
	QHash<int, ProcSort::Order> m_sectionOrders;
	bool m_isGrouped = false;
	bool m_gpuAvailable = false;
	QVariantList m_sections;

	QPersistentModelIndex m_selected;
	QString m_selectedState = QStringLiteral("none");
	QString m_selectedName;
	QStringList m_openFiles;
	bool m_openFilesKnown = false;
	QVariantMap m_details;
	QPersistentModelIndex m_target;
	bool m_restored = false;
};
