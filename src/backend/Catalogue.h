/*
 * vostop - resource catalogue: widgets, panels, themes and layouts.
 *
 * Each kind is looked up by name in the user's config folder first, then in
 * the installed folder. Only the user's widgets folder is ever written, and
 * only by ensurePersonalWidget and resetPersonalWidget. Files are watched, and
 * resourceChanged names exactly the resource whose effective file changed.
 */
#pragma once

#include <QByteArray>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QHash>
#include <QJSValue>
#include <QMap>
#include <QObject>
#include <QPointer>
#include <QQmlComponent>
#include <QQmlIncubator>
#include <QStringList>
#include <QTimer>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>
#include <QtQmlIntegration/qqmlintegration.h>

QT_BEGIN_NAMESPACE
class QQmlContext;
class QQmlEngine;
class QJSEngine;
QT_END_NAMESPACE

struct CatalogueRoots {
	QString configDir;                  //? parent of the four personal folders
	QMap<QString, QString> installed;   //? kind -> installed folder
};

namespace CataloguePaths {
QStringList kinds();
QString fileSuffix(const QString& kind);
bool validName(const QString& name);
//* vostop's folder in an absolute config home, spelled cleanly. It is always
//* the folder the system would open, and plain links stay in the path
QString personalRoot(const QString& configHome);
//* Canonical path of a regular file inside root, or empty
QString resolveUnder(const QString& root, const QString& fileName);
//* Canonical folders below root that the link fileName leads through. The
//* nearest existing one stands for a missing folder. Folders outside root and
//* root itself are left out
QStringList linkFolders(const QString& root, const QString& fileName);
}

class Catalogue : public QObject {
	Q_OBJECT
	QML_SINGLETON
	QML_ELEMENT
	//? [{name, origin, path, personalPath, bundled, personal}]
	Q_PROPERTY(QVariantList widgets READ widgets NOTIFY entriesChanged FINAL)
	Q_PROPERTY(QVariantList layouts READ layouts NOTIFY entriesChanged FINAL)
	//? [{kind, name, message}]
	Q_PROPERTY(QVariantList problems READ problems NOTIFY problemsChanged FINAL)

public:
	explicit Catalogue(const CatalogueRoots& roots, QObject* parent = nullptr);

	static Catalogue* instance();
	static Catalogue* create(QQmlEngine* engine, QJSEngine* jsEngine);

	static QString widgetsKind() { return QStringLiteral("widgets"); }
	static QString panelsKind() { return QStringLiteral("panels"); }
	static QString themesKind() { return QStringLiteral("themes"); }
	static QString layoutsKind() { return QStringLiteral("layouts"); }

	QVariantList widgets() const { return entries(widgetsKind()); }
	QVariantList layouts() const { return entries(layoutsKind()); }
	QVariantList problems() const { return m_problems; }

	//* The personal folder, for everything that reads or watches files in it
	const QString& configDir() const { return m_roots.configDir; }

	QStringList names(const QString& kind) const;
	QVariantList entries(const QString& kind) const;

	//* Effective file, or empty when there is none
	QString resolve(const QString& kind, const QString& name) const;
	//* "personal", "installed" or empty
	QString origin(const QString& kind, const QString& name) const;
	//* File URL with a revision that changes only when this resource changes,
	//* so the engine compiles the new file and keeps every other component
	Q_INVOKABLE QUrl sourceUrl(const QString& kind, const QString& name) const;
	//* Component of a widget or panel in the owner's engine, or null without a
	//* file. It is a child of the owner
	Q_INVOKABLE QQmlComponent* component(const QString& kind, const QString& name, QObject* owner, bool asynchronous) const;
	QByteArray read(const QString& kind, const QString& name, QString* error) const;

	//* Copies the installed widget once; an existing personal file is returned
	//* untouched. Returns {ok, path, created, error}
	Q_INVOKABLE QVariantMap ensurePersonalWidget(const QString& name);
	//* Deletes the personal copy of a bundled widget. The caller confirms
	//* with the user first. Returns {ok, path, created, error}
	Q_INVOKABLE QVariantMap resetPersonalWidget(const QString& name);

	//* Load failure seen by an object that uses the resource. It replaces the
	//* owner's earlier report, and goes away with the owner
	Q_INVOKABLE void reportFailure(QObject* owner, const QString& kind, const QString& name, const QString& message);
	Q_INVOKABLE void clearFailure(QObject* owner);
	//* Failures of a kind whose files are all read in one place
	void replaceFailures(const QString& kind, const QMap<QString, QString>& failures);

signals:
	void resourceChanged(const QString& kind, const QString& name);
	void entriesChanged();
	void problemsChanged();

private:
	struct Entry {
		QString path;           //? effective file, canonical
		QString installedPath;
		QString personalPath;   //? set when a personal file exists
		bool personalActive = false;
		QByteArray hash;
		quint64 revision = 0;
		bool operator==(const Entry& other) const = default;
	};
	using Entries = QMap<QString, Entry>;
	using Messages = QMap<QString, QMap<QString, QString>>;   //? kind -> name -> message
	struct Failure {
		QString kind;
		QString name;
		QString message;
		bool operator==(const Failure& other) const = default;
	};

	QString personalDir(const QString& kind) const;
	QString writableWidgetPath(const QString& name, QString* error) const;
	Entries scanKind(const QString& kind, QMap<QString, QString>* problems);
	void rescan();
	void watch(const QString& path, bool renew = false);
	void watchLinkFolders(const QString& root, const QFileInfoList& files);
	static QList<Failure> failureList(const Messages& messages);
	void updateProblems();

	CatalogueRoots m_roots;
	QMap<QString, Entries> m_entries;
	Messages m_scanProblems;
	Messages m_failures;
	QHash<QObject*, Failure> m_reports;        //? by owner, one each
	QMap<QString, QStringList> m_linkFolders;  //? watched, by root
	QVariantList m_problems;
	QFileSystemWatcher m_watcher;
	QTimer m_rescan;
	quint64 m_revision = 0;
};

//* Creates one item at a time as a child of a given parent. An incubator that
//* QML starts cannot be stopped, and its item can outlive the parent and even
//* the engine. Here clearing or deleting the creator ends an unfinished
//* creation and removes its item
class CatalogueCreator : public QObject {
	Q_OBJECT
	QML_ELEMENT

public:
	explicit CatalogueCreator(QObject* parent = nullptr);
	~CatalogueCreator() override;

	//* Takes the component over. The item has its parent, size and inputs
	//* before it is completed. A required input needs a synchronous creation
	Q_INVOKABLE void start(QQmlComponent* component, QObject* parent, const QJSValue& inputs, bool asynchronous);
	//* Removes the item, finished or not
	Q_INVOKABLE void clear();

signals:
	void created(QObject* object);
	void failed(const QString& message);

private:
	class Incubator : public QQmlIncubator {
	public:
		explicit Incubator(CatalogueCreator* creator) : QQmlIncubator(Asynchronous), m_creator(creator) {}

	protected:
		void statusChanged(Status status) override;
		void setInitialState(QObject* object) override { m_creator->adopt(object); }

	private:
		CatalogueCreator* m_creator;
	};

	void proceed();
	QQmlContext* creationContext() const;
	void createNow();
	void adopt(QObject* object);
	void release();
	void fail(const QList<QQmlError>& errors);

	Incubator m_incubator;
	QPointer<QQmlComponent> m_component;
	QPointer<QObject> m_parent;
	QPointer<QObject> m_object;
	QVariantMap m_inputs;
	bool m_asynchronous = false;
};
