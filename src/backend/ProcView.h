/*
 * vostop - what every process view shares: search, order, grouping, sections
 * and what is known about the selected process. Top's ProcessModel owns the
 * selection and reads the details; this keeps the lists and the choices
 * around it, so toolbars, tables and layouts agree. Top ends the selection
 * when the process exits; its name, id and last details stay here for display.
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
	//? "none", "running" or "gone", and the last known name and process id.
	//? The id is for display: a new process can have it once this one is gone.
	//? ProcessModel.selectedPid is what to highlight, 0 when gone
	Q_PROPERTY(QString selectedState READ selectedState NOTIFY selectionChanged FINAL)
	Q_PROPERTY(QString selectedName READ selectedName NOTIFY selectionChanged FINAL)
	Q_PROPERTY(quint64 detailPid READ detailPid NOTIFY selectionChanged FINAL)
	//? Of the selected process only and while it runs. Not known and without an
	//? error, they are still being read
	Q_PROPERTY(QStringList openFiles READ openFiles NOTIFY openFilesChanged FINAL)
	Q_PROPERTY(bool openFilesKnown READ openFilesKnown NOTIFY openFilesChanged FINAL)
	Q_PROPERTY(QString openFilesError READ openFilesError NOTIFY openFilesChanged FINAL)
	//? The last details read while it ran, named as in ProcessModel. Empty
	//? until there are any; they stay when the process exits
	Q_PROPERTY(QVariantMap details READ details NOTIFY detailsChanged FINAL)

public:
	//? Where the selection lives, by identity and empty without one. `select`
	//? is false, and changes nothing, for a process that is not running
	struct Selection {
		std::function<QString()> identity;
		std::function<bool(const QString&)> select;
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

	//* False when this very process is not running any more. An empty identity
	//* deselects, and puts away what is left of an exited process
	Q_INVOKABLE bool selectIdentity(const QString& identity);
	//* Whichever process has this id now. Changes nothing without one
	Q_INVOKABLE void select(quint64 pid);
	//* Selects the process `steps` rows from the selected one in that view
	Q_INVOKABLE void moveSelection(const QString& view, int steps);

	QString selectedState() const { return m_selectedState; }
	QString selectedName() const { return m_selectedName; }
	quint64 detailPid() const { return m_detailPid; }
	QStringList openFiles() const { return m_openFiles; }
	bool openFilesKnown() const { return m_openFilesKnown; }
	QString openFilesError() const { return m_openFilesError; }
	QVariantMap details() const { return m_details; }

	//* {pid, name, identity} of the selected process while it runs, else empty.
	//* A copy to act on later, whatever is selected by then
	Q_INVOKABLE QVariantMap selectedTarget() const;

public slots:
	//* The selection has changed at its owner
	void selectionMoved();
	//* `valid` for a complete answer, also one without files
	void openFilesRead(const QStringList& files, bool valid, const QString& error);
	//* Ignored when empty, and once the selected process has exited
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
	void settleLists();
	void refreshSections();
	void refreshSelected();
	void replaceDetails(const QVariantMap& details);
	void replaceOpenFiles(const QStringList& files, bool known, const QString& error);
	QModelIndex findProcess(int role, const QVariant& value) const;
	bool showsListedProcess() const;
	bool showsRunningProcess() const;
	void forgetProcess();
	void settleDeparture();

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

	//? The process on display: the selected one, or the last one after its exit.
	//? Top can put another process into its row, so the row alone says nothing
	QString m_shownIdentity;
	QPersistentModelIndex m_shownRow;
	//? The selection has ended and it is not known yet why
	bool m_departing = false;
	QString m_selectedState = QStringLiteral("none");
	QString m_selectedName;
	quint64 m_detailPid = 0;
	QStringList m_openFiles;
	bool m_openFilesKnown = false;
	QString m_openFilesError;
	QVariantMap m_details;
	bool m_restored = false;
};
