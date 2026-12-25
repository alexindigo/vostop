//? The application singletons together: stored choices, theme and layout files
#include "../PrivateConfig.h"
#include "Catalogue.h"
#include "LayoutSchema.h"
#include "PanelLayout.h"
#include "Settings.h"
#include "Theme.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QSaveFile>
#include <QScopeGuard>
#include <QSettings>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>

#include <utility>

namespace {

QString configPath(const QString& name) {
	//? The clean spelling, although main() sets the variable with a slash at its end
	QString root = qEnvironmentVariable("XDG_CONFIG_HOME");
	while (root.endsWith(QLatin1Char('/')))
		root.chop(1);
	return root + QStringLiteral("/vostop/") + name;
}

bool save(const QString& name, const QByteArray& content) {
	QSaveFile file(configPath(name));
	return file.open(QIODevice::WriteOnly) && file.write(content) == content.size() && file.commit();
}

QByteArray load(const QString& path) {
	QFile file(path);
	return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

bool hasProblem(const QString& kind, const QString& name) {
	const QVariantList problems = Catalogue::instance()->problems();
	for (const QVariant& item : problems) {
		if (item.toMap().value(QStringLiteral("kind")) == kind && item.toMap().value(QStringLiteral("name")) == name)
			return true;
	}
	return false;
}

const QByteArray kLegacy = R"({"source": "MemCard"})";
const QByteArray kChosen = R"({"source": "CpuCard"})";
const QByteArray kDashboard = R"({"source": "DiskCard"})";

}

class AppearanceTest : public QObject {
	Q_OBJECT

private slots:
	void initTestCase();
	void privateConfigIsRequired();
	void unknownStoredIdsAreKept();
	void personalPathsAreClean();
	void configHomeThroughLinks();
	void themeFollowsChoice();
	void colorSchemeIsIndependent();
	void aliasesFollowTokens();
	void editedThemeIsApplied();
	void brokenActiveThemeFallsBack();
	void themeChangeLeavesLayoutAlone();
	void explicitLayoutWinsUntilAuto();
	void brokenLayoutFallsBack();
	void legacyLayoutIsLive();
	void dashboardWithoutLayoutFile();
	void missingDashboardUsesBuiltInTree();
	void shippedLayoutsAreComplete();
	void choicesPersist();
	void layoutFileWasNeverWritten();
};

void AppearanceTest::initTestCase() {
	for (const char* id : {"classic", "graphite", "instrumental"}) {
		const QString file = QLatin1String(id) + QStringLiteral(".json");
		QVERIFY(QFile::copy(QStringLiteral(VOSTOP_SOURCE_DIR "/themes/") + file, configPath(QStringLiteral("themes/") + file)));
	}
	QVERIFY(save(QStringLiteral("layout.json"), kLegacy));
	QVERIFY(save(QStringLiteral("layouts/mine.json"), kChosen));
	QVERIFY(save(QStringLiteral("layouts/dashboard.json"), kDashboard));
	QSettings stored;
	stored.setValue(QStringLiteral("ui_theme_id"), QStringLiteral("future-x"));
	stored.setValue(QStringLiteral("ui_layout_id"), QStringLiteral("future-y"));
	stored.sync();
}

//? With a variable of its own, so the config of this run stays in place
void AppearanceTest::privateConfigIsRequired() {
	const char* variable = "VOSTOP_TEST_FOLDER";
	const auto cleanup = qScopeGuard([variable] { qunsetenv(variable); });
	const QTemporaryDir folder;
	QVERIFY(folder.isValid());
	const QTemporaryDir missing(folder.filePath(QStringLiteral("missing/config-XXXXXX")));
	QVERIFY(!missing.isValid());
	QVERIFY(PrivateConfig::pointTo(variable, missing).contains(missing.errorString()));
	QVERIFY(!qEnvironmentVariableIsSet(variable));

	QCOMPARE(PrivateConfig::pointTo(variable, folder), QString());
	QCOMPARE(qEnvironmentVariable(variable), folder.path());
	QCOMPARE(PrivateConfig::pointTo(variable, folder, QStringLiteral("/")), QString());
	QCOMPARE(qEnvironmentVariable(variable), folder.path() + QLatin1Char('/'));
	//? No variable can have this name
	QVERIFY(!PrivateConfig::pointTo("VOSTOP=TEST", folder).isEmpty());
}

void AppearanceTest::unknownStoredIdsAreKept() {
	QCOMPARE(Theme::instance().activeId(), QStringLiteral("instrumental"));
	QCOMPARE(PanelLayout::instance()->activeId(), QStringLiteral("auto"));
	QCOMPARE(PanelLayout::instance()->tree().value(QStringLiteral("source")).toString(), QStringLiteral("MemCard"));
	QVERIFY(hasProblem(QStringLiteral("themes"), QStringLiteral("future-x")));
	QVERIFY(hasProblem(QStringLiteral("layouts"), QStringLiteral("future-y")));
	QSettings stored;
	QCOMPARE(stored.value(QStringLiteral("ui_theme_id")).toString(), QStringLiteral("future-x"));
	QCOMPARE(stored.value(QStringLiteral("ui_layout_id")).toString(), QStringLiteral("future-y"));
	QCOMPARE(Settings::instance()->uiThemeId(), QStringLiteral("future-x"));
	Settings::instance()->set_uiLayoutId(QStringLiteral("auto"));
	QVERIFY(!hasProblem(QStringLiteral("layouts"), QStringLiteral("future-y")));
}

//? Editors know a file by the exact spelling of its path
void AppearanceTest::personalPathsAreClean() {
	QVERIFY(qEnvironmentVariable("XDG_CONFIG_HOME").endsWith(QLatin1Char('/')));
	const QString name = QStringLiteral("PathProbe");
	const QString path = configPath(QStringLiteral("widgets/PathProbe.qml"));
	Catalogue* catalogue = Catalogue::instance();
	const auto listedPath = [catalogue, name] {
		const QVariantList widgets = catalogue->widgets();
		for (const QVariant& item : widgets) {
			if (item.toMap().value(QStringLiteral("name")) == name)
				return item.toMap().value(QStringLiteral("personalPath")).toString();
		}
		return QString();
	};
	QCOMPARE(catalogue->configDir() + QStringLiteral("/widgets/PathProbe.qml"), path);

	const auto cleanup = qScopeGuard([path] { QFile::remove(path); });
	QVERIFY(save(QStringLiteral("widgets/PathProbe.qml"), "import QtQuick\nItem {}\n"));
	QTRY_COMPARE(listedPath(), path);
	const QVariantMap result = catalogue->ensurePersonalWidget(name);
	QVERIFY(result.value(QStringLiteral("ok")).toBool());
	QVERIFY(!result.value(QStringLiteral("created")).toBool());
	QCOMPARE(result.value(QStringLiteral("path")).toString(), path);

	QVERIFY(QFile::remove(path));
	QTRY_COMPARE(listedPath(), QString());
}

void AppearanceTest::configHomeThroughLinks() {
	QTemporaryDir dir;
	const QString root = QFileInfo(dir.path()).canonicalFilePath();
	QVERIFY(!root.isEmpty());
	QVERIFY(QDir(root).mkpath(QStringLiteral("target/inner")));
	QVERIFY(QFile::link(root + QStringLiteral("/target/inner"), root + QStringLiteral("/link")));
	QVERIFY(QFile::link(root + QStringLiteral("/loop"), root + QStringLiteral("/loop")));
	const auto personal = [root](const char* home) { return CataloguePaths::personalRoot(root + QLatin1String(home)); };

	//? The parent of the folder the link leads to, before "new" exists
	QVERIFY(!QFileInfo::exists(root + QStringLiteral("/target/new")));
	QCOMPARE(personal("/link/../new/"), root + QStringLiteral("/target/new/vostop"));
	QCOMPARE(personal("/link/.."), root + QStringLiteral("/target/vostop"));
	//? Not resolvable, missing or a link to itself: kept, not pointed elsewhere
	QCOMPARE(personal("/missing/../new"), root + QStringLiteral("/missing/../new/vostop"));
	QCOMPARE(personal("/loop/../new"), root + QStringLiteral("/loop/../new/vostop"));
	//? An ordinary link keeps its spelling
	QCOMPARE(personal("/link/"), root + QStringLiteral("/link/vostop"));
}

void AppearanceTest::themeFollowsChoice() {
	QSignalSpy changed(&Theme::instance(), &Theme::themeChanged);
	Settings::instance()->set_uiThemeId(QStringLiteral("classic"));
	QCOMPARE(changed.size(), 1);
	QCOMPARE(Theme::instance().activeId(), QStringLiteral("classic"));
	QCOMPARE(Theme::instance().frame(), QStringLiteral("groupbox"));
	QVERIFY(!Theme::instance().dark());
	QVERIFY(!hasProblem(QStringLiteral("themes"), QStringLiteral("future-x")));
	QCOMPARE(Theme::instance().available().size(), 3);
}

void AppearanceTest::colorSchemeIsIndependent() {
	Settings::instance()->set_uiColorScheme(QStringLiteral("dark"));
	QCOMPARE(Theme::instance().activeId(), QStringLiteral("classic"));
	QVERIFY(Theme::instance().dark());
	QCOMPARE(Theme::instance().bg(), QColor(0x3a, 0x3a, 0x3a));
	Settings::instance()->set_uiColorScheme(QStringLiteral("light"));
	QCOMPARE(Theme::instance().bg(), QColor(0xc0, 0xc0, 0xc0));
}

void AppearanceTest::aliasesFollowTokens() {
	const Theme& theme = Theme::instance();
#define X(Alias, Token) QCOMPARE(theme.Alias(), theme.tokens().value(QStringLiteral(#Token)).value<QColor>());
	THEME_ALIAS_DSL
#undef X
}

void AppearanceTest::editedThemeIsApplied() {
	QByteArray json = load(configPath(QStringLiteral("themes/classic.json")));
	json.replace("\"bg\": \"#c0c0c0\"", "\"bg\": \"#123456\"");
	QVERIFY(save(QStringLiteral("themes/classic.json"), json));
	QTRY_COMPARE(Theme::instance().bg(), QColor(0x12, 0x34, 0x56));
}

void AppearanceTest::brokenActiveThemeFallsBack() {
	const QByteArray good = load(configPath(QStringLiteral("themes/classic.json")));
	QVERIFY(save(QStringLiteral("themes/classic.json"), "{ broken"));
	QTRY_COMPARE(Theme::instance().activeId(), QStringLiteral("instrumental"));
	QVERIFY(hasProblem(QStringLiteral("themes"), QStringLiteral("classic")));
	QCOMPARE(Settings::instance()->uiThemeId(), QStringLiteral("classic"));
	QVERIFY(save(QStringLiteral("themes/classic.json"), good));
	QTRY_COMPARE(Theme::instance().activeId(), QStringLiteral("classic"));
	QVERIFY(!hasProblem(QStringLiteral("themes"), QStringLiteral("classic")));
}

void AppearanceTest::themeChangeLeavesLayoutAlone() {
	QSignalSpy tree(PanelLayout::instance(), &PanelLayout::treeChanged);
	Settings::instance()->set_uiThemeId(QStringLiteral("graphite"));
	Settings::instance()->set_uiColorScheme(QStringLiteral("dark"));
	QCOMPARE(tree.size(), 0);
	QCOMPARE(Settings::instance()->uiLayoutId(), QStringLiteral("auto"));
}

void AppearanceTest::explicitLayoutWinsUntilAuto() {
	PanelLayout* layout = PanelLayout::instance();
	Settings::instance()->set_uiLayoutId(QStringLiteral("mine"));
	QCOMPARE(layout->activeId(), QStringLiteral("mine"));
	QCOMPARE(layout->shownName(), QStringLiteral("mine"));
	QCOMPARE(layout->tree().value(QStringLiteral("source")).toString(), QStringLiteral("CpuCard"));
	QCOMPARE(Settings::instance()->uiThemeId(), QStringLiteral("graphite"));
	Settings::instance()->set_uiLayoutId(QStringLiteral("auto"));
	QCOMPARE(layout->tree().value(QStringLiteral("source")).toString(), QStringLiteral("MemCard"));
}

void AppearanceTest::brokenLayoutFallsBack() {
	PanelLayout* layout = PanelLayout::instance();
	Settings::instance()->set_uiLayoutId(QStringLiteral("mine"));
	QVERIFY(save(QStringLiteral("layouts/mine.json"), "{ broken"));
	QTRY_COMPARE(layout->activeId(), QStringLiteral("auto"));
	QVERIFY(hasProblem(QStringLiteral("layouts"), QStringLiteral("mine")));
	QCOMPARE(Settings::instance()->uiLayoutId(), QStringLiteral("mine"));
	QVERIFY(save(QStringLiteral("layouts/mine.json"), kChosen));
	QTRY_COMPARE(layout->activeId(), QStringLiteral("mine"));
	Settings::instance()->set_uiLayoutId(QStringLiteral("auto"));
}

void AppearanceTest::legacyLayoutIsLive() {
	PanelLayout* layout = PanelLayout::instance();
	QVERIFY(save(QStringLiteral("layout.json"), R"({"source": "NetCard"})"));
	QTRY_COMPARE(layout->tree().value(QStringLiteral("source")).toString(), QStringLiteral("NetCard"));
	QVERIFY(save(QStringLiteral("layout.json"), "nonsense"));
	QTRY_COMPARE(layout->tree().value(QStringLiteral("source")).toString(), QStringLiteral("DiskCard"));
	QVERIFY(hasProblem(QStringLiteral("layouts"), QStringLiteral("layout.json")));
	QVERIFY(save(QStringLiteral("layout.json"), kLegacy));
	QTRY_COMPARE(layout->tree().value(QStringLiteral("source")).toString(), QStringLiteral("MemCard"));
}

//? Automatic without a layout.json is the dashboard, and follows its file
void AppearanceTest::dashboardWithoutLayoutFile() {
	PanelLayout* layout = PanelLayout::instance();
	const auto source = [layout] { return layout->tree().value(QStringLiteral("source")).toString(); };
	QVERIFY(QFile::remove(configPath(QStringLiteral("layout.json"))));
	QTRY_COMPARE(source(), QStringLiteral("DiskCard"));
	QCOMPARE(layout->activeId(), QStringLiteral("auto"));
	QCOMPARE(layout->shownName(), QStringLiteral("dashboard"));
	QVERIFY(save(QStringLiteral("layouts/dashboard.json"), R"({"source": "GpuCard"})"));
	QTRY_COMPARE(source(), QStringLiteral("GpuCard"));
	QVERIFY(save(QStringLiteral("layouts/dashboard.json"), "{ broken"));
	QTRY_COMPARE(layout->tree(), LayoutSchema::builtInDefaultTree());
	QCOMPARE(layout->shownName(), QString());
	QVERIFY(hasProblem(QStringLiteral("layouts"), QStringLiteral("dashboard")));
	QVERIFY(save(QStringLiteral("layouts/dashboard.json"), kDashboard));
	QTRY_COMPARE(source(), QStringLiteral("DiskCard"));
	QVERIFY(!hasProblem(QStringLiteral("layouts"), QStringLiteral("dashboard")));
	QVERIFY(save(QStringLiteral("layout.json"), kLegacy));
	QTRY_COMPARE(source(), QStringLiteral("MemCard"));
	QCOMPARE(layout->shownName(), QStringLiteral("layout.json"));
}

//? A catalogue of its own, because an installed dashboard may exist
void AppearanceTest::missingDashboardUsesBuiltInTree() {
	QTemporaryDir dir;
	const Catalogue empty({dir.filePath(QStringLiteral("config")), {}});
	QMap<QString, QString> problems;
	const PanelLayout::Shown shown = PanelLayout::dashboard(empty, &problems);
	QCOMPARE(shown.tree, LayoutSchema::builtInDefaultTree());
	QCOMPARE(shown.name, QString());
	QVERIFY(problems.isEmpty());
}

void AppearanceTest::shippedLayoutsAreComplete() {
	const QDir layouts(QStringLiteral(VOSTOP_SOURCE_DIR "/layouts"));
	const QStringList files = layouts.entryList({QStringLiteral("*.json")}, QDir::Files);
	for (const char* name : {"dashboard.json", "task-manager.json", "activity-monitor.json"})
		QVERIFY(files.contains(QLatin1String(name)));
	for (const QString& file : files) {
		QString error;
		const QVariantMap tree = LayoutSchema::parseLayout(load(layouts.filePath(file)), &error);
		QCOMPARE(error, QString());
		QVERIFY2(!QJsonDocument::fromVariant(tree).toJson().contains("_error"), qPrintable(file));
		QStringList sources;
		LayoutSchema::collectLayoutSources(tree, &sources);
		QVERIFY(!sources.isEmpty());
		for (const QString& source : std::as_const(sources))
			QVERIFY2(QFile::exists(QStringLiteral(VOSTOP_SOURCE_DIR "/panels/%1.qml").arg(source)), qPrintable(source));
	}
}

void AppearanceTest::choicesPersist() {
	QSettings stored;
	QCOMPARE(stored.value(QStringLiteral("ui_theme_id")).toString(), QStringLiteral("graphite"));
	QCOMPARE(stored.value(QStringLiteral("ui_color_scheme")).toString(), QStringLiteral("dark"));
	QCOMPARE(stored.value(QStringLiteral("ui_layout_id")).toString(), QStringLiteral("auto"));
	QCOMPARE(Settings::instance()->storageError(), QString());
	QVERIFY(Settings::instance()->netHideDocker());
}

void AppearanceTest::layoutFileWasNeverWritten() {
	QCOMPARE(load(configPath(QStringLiteral("layout.json"))), kLegacy);
	QCOMPARE(QDir(configPath(QStringLiteral("layouts"))).entryList(QDir::Files), (QStringList{QStringLiteral("dashboard.json"), QStringLiteral("mine.json")}));
	QCOMPARE(QDir(configPath(QStringLiteral("widgets"))).entryList(QDir::Files), QStringList());
}

int main(int argc, char* argv[]) {
	//? Before any singleton exists: a private config folder
	QTemporaryDir config;
	if (!PrivateConfig::use(config, QStringLiteral("/")))
		return 1;
	QDir().mkpath(configPath(QStringLiteral("themes")));
	QDir().mkpath(configPath(QStringLiteral("layouts")));

	QGuiApplication app(argc, argv);
	QGuiApplication::setOrganizationName(QStringLiteral("vostop"));
	QGuiApplication::setApplicationName(QStringLiteral("vostop"));
	AppearanceTest test;
	return QTest::qExec(&test, argc, argv);
}

#include "tst_appearance.moc"
