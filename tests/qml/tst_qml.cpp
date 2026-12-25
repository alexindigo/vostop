//? Runs the QML tests of QUICK_TEST_SOURCE_DIR against the real Vostop module with a private config
//? folder. The bundled widgets, panels, themes and layouts are placed there as personal
//? files, so the tests always use the sources of this tree.
#include "../PrivateConfig.h"
#include "LiveProbe.h"

#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QQmlEngine>
#include <QQuickStyle>
#include <QSaveFile>
#include <QTemporaryDir>
#include <QtQuickTest/quicktest.h>

namespace {

QString configPath(const QString& name) {
	return qEnvironmentVariable("XDG_CONFIG_HOME") + QStringLiteral("/vostop/") + name;
}

void copyFolder(const QString& name) {
	QDir().mkpath(configPath(name));
	const QDir source(QStringLiteral(VOSTOP_SOURCE_DIR "/") + name);
	const QStringList files = source.entryList(QDir::Files);
	for (const QString& file : files)
		QFile::copy(source.filePath(file), configPath(name + QLatin1Char('/') + file));
}

}

//? Edits config files the way an editor does
class ConfigFiles : public QObject {
	Q_OBJECT

public:
	using QObject::QObject;

	Q_INVOKABLE bool save(const QString& name, const QString& text) {
		QSaveFile file(configPath(name));
		const QByteArray content = text.toUtf8();
		return file.open(QIODevice::WriteOnly) && file.write(content) == content.size() && file.commit();
	}

	Q_INVOKABLE bool remove(const QString& name) {
		return QFile::remove(configPath(name));
	}

	Q_INVOKABLE QString read(const QString& name) {
		QFile file(configPath(name));
		return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()) : QString();
	}
};

class TestSetup : public QObject {
	Q_OBJECT

public slots:
	void applicationAvailable() {
		QGuiApplication::setOrganizationName(QStringLiteral("vostop"));
		QGuiApplication::setApplicationName(QStringLiteral("vostop"));
		//? A factory, because each test file may get its own engine
		qmlRegisterSingletonType<ConfigFiles>("VostopTest", 1, 0, "ConfigFiles",
			[](QQmlEngine*, QJSEngine*) -> QObject* { return new ConfigFiles; });
		qmlRegisterSingletonType<LiveProbe>("VostopTest", 1, 0, "LiveProbe",
			[](QQmlEngine*, QJSEngine*) -> QObject* { return new LiveProbe; });
	}
};

int main(int argc, char* argv[]) {
	QTemporaryDir config;
	if (!PrivateConfig::use(config))
		return 1;
	copyFolder(QStringLiteral("widgets"));
	copyFolder(QStringLiteral("panels"));
	copyFolder(QStringLiteral("themes"));
	copyFolder(QStringLiteral("layouts"));
	QQuickStyle::setStyle(QStringLiteral("Basic"));
	TestSetup setup;
	return quick_test_main_with_setup(argc, argv, "vostop", QUICK_TEST_SOURCE_DIR, &setup);
}

#include "tst_qml.moc"
