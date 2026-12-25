#pragma once

#include <QFileSystemWatcher>
#include <QMap>
#include <QObject>
#include <QTimer>
#include <QVariantMap>
#include <QtQmlIntegration/qqmlintegration.h>

QT_BEGIN_NAMESPACE
class QQmlEngine;
class QJSEngine;
QT_END_NAMESPACE

class Catalogue;

class PanelLayout : public QObject {
	Q_OBJECT
	QML_SINGLETON
	QML_NAMED_ELEMENT(PanelLayoutBackend)
	Q_PROPERTY(QVariantMap tree READ tree NOTIFY treeChanged FINAL)
	Q_PROPERTY(QString builtInDir READ builtInDir CONSTANT FINAL)
	//? Layout being shown: a catalogue name, or "auto"
	Q_PROPERTY(QString activeId READ activeId NOTIFY activeIdChanged FINAL)
	//? Where the tree comes from: a catalogue name, "layout.json", or empty
	//? for the built-in tree. With "auto" this tells what is really shown
	Q_PROPERTY(QString shownName READ shownName NOTIFY shownNameChanged FINAL)

public:
	struct Shown {
		QVariantMap tree;
		QString name;   //? as in shownName
	};

	static PanelLayout* instance();
	static PanelLayout* create(QQmlEngine* engine, QJSEngine* jsEngine);

	QVariantMap tree() const { return m_tree; }
	QString builtInDir() const { return m_builtInDir; }
	QString activeId() const { return m_activeId; }
	QString shownName() const { return m_shownName; }

	//* User dir first (shadows built-ins by design), then the CMake-baked
	//* dir; identifier-only names, canonical result must stay under a root
	Q_INVOKABLE QString resolveSource(const QString& name) const;

	//* The dashboard layout of the catalogue. Without that file, or with an
	//* unusable one, which is noted in `problems`: the built-in tree
	static Shown dashboard(const Catalogue& catalogue, QMap<QString, QString>* problems);

signals:
	void treeChanged();
	void activeIdChanged();
	void shownNameChanged();

private:
	explicit PanelLayout(QObject* parent = nullptr);
	void load();
	//* The user's layout.json when it is usable, else the dashboard
	Shown loadAutomatic(QMap<QString, QString>* problems) const;
	void watchConfigFile();
	void logResolved() const;

	QFileSystemWatcher m_watcher;
	QTimer m_reload;
	QString m_configFile;
	QString m_configDir;
	QVariantMap m_tree;
	QString m_activeId;
	QString m_shownName;
	QString m_builtInDir;
};
