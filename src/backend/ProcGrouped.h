/*
 * vostop - process lists. ProcCategoryProxy filters and sorts the processes of
 * one category (or all of them); GroupedProcModel puts one or more of those
 * into a single list for a ListView, with a header entry per section when
 * asked. Headers stay when a section is empty or collapsed, and only what
 * changed is removed, inserted or reordered, so a view keeps its place. New
 * readings are announced together with the order they lead to.
 *
 * LegacyGroupedProcModel gives personal panels written for the first release
 * the QML name, roles and section objects they use, over the same list.
 */
#pragma once

#include "ProcSort.h"

#include <topqml/ProcessModel.h>

#include <QAbstractListModel>
#include <QHash>
#include <QIdentityProxyModel>
#include <QPersistentModelIndex>
#include <QSet>
#include <QSortFilterProxyModel>
#include <QtQmlIntegration/qqmlintegration.h>

#include <utility>

QT_BEGIN_NAMESPACE
class QQmlEngine;
class QJSEngine;
QT_END_NAMESPACE

class ProcView;

//* False for a process that has exited: paused lists keep it, and one its
//* parent has not collected yet is listed too. Top lets neither be selected
bool isLiveProcess(const QModelIndex& source);

//* The processes of one category that match both filters, in one order
class ProcCategoryProxy : public QSortFilterProxyModel {
	Q_OBJECT

public:
	//? 0 Apps, 1 Background, 2 System as Top classifies them
	static constexpr int AllCategories = -1;

	explicit ProcCategoryProxy(int category, QObject* parent = nullptr);

	int category() const { return m_category; }
	//* Shared by every list, and one more of this section; both have to match
	QString globalFilter() const { return m_globalFilter; }
	void setGlobalFilter(const QString& filter);
	QString sectionFilter() const { return m_sectionFilter; }
	void setSectionFilter(const QString& filter);

	ProcSort::Order order() const { return m_order; }
	void setOrder(const ProcSort::Order& order);

signals:
	void sectionFilterChanged();

protected:
	bool filterAcceptsRow(int sourceRow, const QModelIndex& sourceParent) const override;
	bool lessThan(const QModelIndex& left, const QModelIndex& right) const override;

private:
	bool replaceFilter(QString& current, const QString& filter);

	const int m_category;
	QString m_globalFilter;
	QString m_sectionFilter;
	ProcSort::Order m_order;
};

class GroupedProcModel : public QAbstractListModel {
	Q_OBJECT
	QML_ANONYMOUS
	//? Processes that match the filters, collapsed or not
	Q_PROPERTY(int processCount READ processCount NOTIFY reconciled FINAL)

public:
	//? A reading has the number Top gives it, so a change announced here means
	//? the same to a model on top of this one
	enum Roles {
		PidRole = ProcessModel::PidRole,
		NameRole = ProcessModel::NameRole,
		CmdRole = ProcessModel::CmdRole,
		CpuPctRole = ProcessModel::CpuPctRole,
		MemBytesRole = ProcessModel::MemBytesRole,
		UserRole = ProcessModel::UserRole,
		ThreadsRole = ProcessModel::ThreadsRole,
		ProcessStateRole = ProcessModel::StateRole,
		PpidRole = ProcessModel::PpidRole,
		ReadRateRole = ProcessModel::IoReadRateRole,   //? bytes per second, -1 when unknown
		WriteRateRole = ProcessModel::IoWriteRateRole,
		GpuPctRole = ProcessModel::GpuPctRole,         //? -1 when unknown
		CategoryRole = ProcessModel::CategoryRole,
		//? Tells a process from a later one with the same id; empty for a header
		IdentityRole = ProcessModel::IdentityRole,
		IsHeaderRole = Qt::UserRole + 100,             //? ours, clear of Top's
	};

	//* `source` has the roles of ProcessModel and outlives this model
	GroupedProcModel(QAbstractItemModel* source, const QList<int>& categories, bool headers, QObject* parent = nullptr);

	int rowCount(const QModelIndex& parent = QModelIndex()) const override;
	QVariant data(const QModelIndex& index, int role) const override;
	QHash<int, QByteArray> roleNames() const override;

	const QList<ProcCategoryProxy*>& sections() const { return m_sections; }
	ProcCategoryProxy* section(int category) const;
	bool isCollapsed(int category) const { return m_collapsed.value(category, false); }
	void setCollapsed(int category, bool collapsed);

	int processCount() const;
	//* The process of a row in the source model. Invalid for a header and for
	//* a process that is just going away
	QModelIndex processAt(int row) const;
	int headerRow(int category) const { return m_rowOf.value(Key{category, QString()}, -1); }

	//* Row of a process, -1 when it is not listed
	Q_INVOKABLE int rowOfIdentity(const QString& identity) const;
	//* Row of whichever process has this id now
	Q_INVOKABLE int rowOfPid(quint64 pid) const;
	//* The process `steps` rows further, counted from where `identity` is now
	//* and not leaving the list. Without `identity` in it, the first or the last
	//* one; empty when no process is shown. Passes over exited ones
	QString neighbor(const QString& identity, int steps) const;
	//* Finish a pending batch before the next user command reads the list
	void settle();

public slots:
	//* Brings the rows in line with the sections, telling views only what
	//* changed. Runs by itself, once for everything that happened in a tick
	void reconcile();

signals:
	//? Rows or the counts of collapsed sections may have changed
	void reconciled();
	void collapsedChanged(int category);

private:
	//? Section and identity of the process, empty for the section's header
	using Key = std::pair<int, QString>;

	struct Entry {
		Key key;
		QPersistentModelIndex source;
	};

	QList<Entry> wantedEntries() const;
	void scheduleReconcile();
	void forwardChange(const ProcCategoryProxy* section, int firstRow, int lastRow);
	void announceChange(const Key& key);
	void announceHeld();
	void removeGone(const QHash<Key, int>& wantedRows);
	void insertNew(const QList<Entry>& wanted);
	void applyOrder(const QHash<Key, int>& wantedRows);

	QList<ProcCategoryProxy*> m_sections;
	const bool m_headers;
	QHash<int, bool> m_collapsed;
	QList<Entry> m_rows;
	QHash<Key, int> m_rowOf;
	bool m_scheduled = false;
	//? Changed since the rows fell behind the sections, announced once they
	//? have caught up
	QSet<Key> m_held;
};

//* What the first release's GroupedProcModel.proxy() returned: the processes of
//* one section, collapsed or not, with its filter and order. The state is
//* that of ProcView
class LegacyProcSection : public QIdentityProxyModel {
	Q_OBJECT
	QML_ANONYMOUS
	Q_PROPERTY(int category READ category CONSTANT FINAL)
	Q_PROPERTY(QString sectionFilter READ sectionFilter WRITE setSectionFilter NOTIFY sectionFilterChanged FINAL)

public:
	LegacyProcSection(ProcView& view, ProcCategoryProxy* section, QObject* parent);

	int category() const { return m_section->category(); }
	QString sectionFilter() const { return m_section->sectionFilter(); }
	void setSectionFilter(const QString& filter);

	//* By a column of ProcessModel. Another number changes nothing
	Q_INVOKABLE void sortBy(int column, bool descending);

signals:
	void sectionFilterChanged();

private:
	ProcView& m_view;
	ProcCategoryProxy* m_section;
};

//* The first release's GroupedProcModel for personal panels: the grouped list
//* of ProcView without its headers and with the roles of ProcessModel. Holds
//* no rows, order or choices of its own
class LegacyGroupedProcModel : public QSortFilterProxyModel {
	Q_OBJECT
	QML_NAMED_ELEMENT(GroupedProcModel)
	QML_SINGLETON
	Q_PROPERTY(bool appsCollapsed READ appsCollapsed WRITE setAppsCollapsed NOTIFY collapsedChanged FINAL)
	Q_PROPERTY(bool backgroundCollapsed READ backgroundCollapsed WRITE setBackgroundCollapsed NOTIFY collapsedChanged FINAL)
	Q_PROPERTY(bool systemCollapsed READ systemCollapsed WRITE setSystemCollapsed NOTIFY collapsedChanged FINAL)

public:
	//* `view` outlives this model
	explicit LegacyGroupedProcModel(ProcView& view, QObject* parent = nullptr);

	//? Made when the first panel asks for it
	static LegacyGroupedProcModel* create(QQmlEngine* engine, QJSEngine* jsEngine);

	QVariant data(const QModelIndex& index, int role = Qt::DisplayRole) const override;
	QHash<int, QByteArray> roleNames() const override;

	bool appsCollapsed() const { return m_grouped->isCollapsed(0); }
	void setAppsCollapsed(bool collapsed) { setCollapsed(0, collapsed); }
	bool backgroundCollapsed() const { return m_grouped->isCollapsed(1); }
	void setBackgroundCollapsed(bool collapsed) { setCollapsed(1, collapsed); }
	bool systemCollapsed() const { return m_grouped->isCollapsed(2); }
	void setSystemCollapsed(bool collapsed) { setCollapsed(2, collapsed); }

	//* Null for a category that does not exist
	Q_INVOKABLE LegacyProcSection* proxy(int category) const;

public slots:
	void rebuild();

signals:
	void collapsedChanged();

protected:
	bool filterAcceptsRow(int sourceRow, const QModelIndex& sourceParent) const override;

private:
	void setCollapsed(int category, bool collapsed);

	ProcView& m_view;
	GroupedProcModel* m_grouped;
	QList<LegacyProcSection*> m_sections;
};
