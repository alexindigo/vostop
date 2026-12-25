#include "Catalogue.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJSValue>
#include <QPointer>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlIncubationController>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>

#include <memory>

namespace {

bool writeFile(const QString& path, const QByteArray& content) {
	QDir().mkpath(QFileInfo(path).path());
	QFile file(path);
	return file.open(QIODevice::WriteOnly) && file.write(content) == content.size();
}

bool replaceFile(const QString& path, const QByteArray& content) {
	QSaveFile file(path);
	return file.open(QIODevice::WriteOnly) && file.write(content) == content.size() && file.commit();
}

QByteArray readFile(const QString& path) {
	QFile file(path);
	return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

//? Stands for a monitor: it lives on when an engine is gone
class Source : public QObject {
	Q_OBJECT
	Q_PROPERTY(int value READ value NOTIFY valueChanged FINAL)

public:
	int value() { ++reads; return m_value; }
	void advance() { ++m_value; emit valueChanged(); }
	int reads = 0;

signals:
	void valueChanged();

private:
	int m_value = 1;
};

//? Several bindings, so that a creation can be left in the middle of them
const QByteArray kFollower = "import QtQml\nQtObject {\n"
	"    property int a: source.value\n    property int b: source.value + 1\n"
	"    property QtObject inner: QtObject {\n        property int c: source.value + 2\n        Component.onCompleted: c\n    }\n}\n";

QQmlComponent* dataComponent(QQmlEngine* engine, const QByteArray& content) {
	auto* component = new QQmlComponent(engine);
	component->setData(content, QUrl(QStringLiteral("file:///nowhere/Test.qml")));
	return component;
}

const QString kWidgets = QStringLiteral("widgets");
const QString kPanels = QStringLiteral("panels");
const QString kGraph = QStringLiteral("Graph");

//? Long enough for the rescans that follow a change to end
constexpr int kQuietMs = 250;

}

class CatalogueTest : public QObject {
	Q_OBJECT

private slots:
	void init();
	void cleanup();
	void validatesNames_data();
	void validatesNames();
	void personalFileShadowsInstalled();
	void personalFilesWorkForEveryKind_data();
	void personalFilesWorkForEveryKind();
	void startupWritesNoCopies();
	void copiesOnceAndKeepsEdits();
	void refusesUnknownOrUnsafeCopy_data();
	void refusesUnknownOrUnsafeCopy();
	void refusesLinkedPersonalFile();
	void refusesLinkedPersonalFolder();
	void ignoresPersonalLinkLeadingOutside();
	void resetRestoresInstalledFile();
	void resetKeepsUnbundledWidget();
	void editChangesOnlyThatResource_data();
	void editChangesOnlyThatResource();
	void repeatedAtomicSavesAreSeen();
	void addAndRemoveAreSeen();
	void linkFoldersStayInsideRoot();
	void linkFoldersFollowDirectoryLinks();
	void linkFoldersStopAtTheLinkLimit();
	void directoryLinkRetargetIsSeen_data();
	void directoryLinkRetargetIsSeen();
	void nestedLinkTargetRecovers_data();
	void nestedLinkTargetRecovers();
	void failuresAreListedAndCleared();
	void ownerHasOneReport();
	void ownersReportSeparately();
	void destroyedOwnerTakesItsReport();
	void otherProblemsOutliveReports();
	void changedFileDropsItsFailure();
	void badFileNameIsReported();
	void newPersonalFilesCompile_data();
	void newPersonalFilesCompile();
	void installedComponentLoadsByUrl();
	void missingComponentIsNull();
	void creatorPassesInputs();
	void creatorReportsItsError_data();
	void creatorReportsItsError();
	void creatorEndsUnfinishedCreation_data();
	void creatorEndsUnfinishedCreation();

private:
	QString config(const QString& path) const { return m_dir->filePath(QStringLiteral("config/") + path); }
	QString installed(const QString& path) const { return m_dir->filePath(QStringLiteral("share/") + path); }
	void open();
	bool hasProblem(const QString& kind, const QString& name) const;
	QStringList messages(const QString& kind, const QString& name) const;

	std::unique_ptr<QTemporaryDir> m_dir;
	std::unique_ptr<Catalogue> m_catalogue;
};

void CatalogueTest::init() {
	m_dir = std::make_unique<QTemporaryDir>();
	QVERIFY(m_dir->isValid());
	QVERIFY(writeFile(installed(QStringLiteral("widgets/Graph.qml")), "installed graph"));
	QVERIFY(writeFile(installed(QStringLiteral("widgets/Meter.qml")), "installed meter"));
	QVERIFY(writeFile(installed(QStringLiteral("panels/Graph.qml")), "installed panel"));
}

void CatalogueTest::cleanup() {
	m_catalogue.reset();
	m_dir.reset();
}

void CatalogueTest::open() {
	QMap<QString, QString> folders;
	const QStringList kinds = CataloguePaths::kinds();
	for (const QString& kind : kinds)
		folders.insert(kind, installed(kind));
	m_catalogue = std::make_unique<Catalogue>(CatalogueRoots{m_dir->filePath(QStringLiteral("config")), folders});
}

bool CatalogueTest::hasProblem(const QString& kind, const QString& name) const {
	return !messages(kind, name).isEmpty();
}

QStringList CatalogueTest::messages(const QString& kind, const QString& name) const {
	QStringList found;
	const QVariantList problems = m_catalogue->problems();
	for (const QVariant& item : problems) {
		const QVariantMap problem = item.toMap();
		if (problem.value(QStringLiteral("kind")) == kind && problem.value(QStringLiteral("name")) == name)
			found.append(problem.value(QStringLiteral("message")).toString());
	}
	return found;
}

void CatalogueTest::validatesNames_data() {
	QTest::addColumn<QString>("name");
	QTest::addColumn<bool>("valid");
	QTest::newRow("plain") << QStringLiteral("CpuCard") << true;
	QTest::newRow("dash") << QStringLiteral("task-manager_2") << true;
	QTest::newRow("empty") << QString() << false;
	QTest::newRow("parent") << QStringLiteral("../Graph") << false;
	QTest::newRow("absolute") << QStringLiteral("/etc/passwd") << false;
	QTest::newRow("dots") << QStringLiteral("..") << false;
	QTest::newRow("newline") << QStringLiteral("Graph\n") << false;
	QTest::newRow("space") << QStringLiteral("My Graph") << false;
}

void CatalogueTest::validatesNames() {
	QFETCH(QString, name);
	QFETCH(bool, valid);
	QCOMPARE(CataloguePaths::validName(name), valid);
}

void CatalogueTest::personalFileShadowsInstalled() {
	QVERIFY(writeFile(config(QStringLiteral("widgets/Graph.qml")), "mine"));
	open();
	QString error;
	QCOMPARE(m_catalogue->read(kWidgets, kGraph, &error), QByteArray("mine"));
	QCOMPARE(m_catalogue->origin(kWidgets, kGraph), QStringLiteral("personal"));
	QCOMPARE(m_catalogue->origin(kWidgets, QStringLiteral("Meter")), QStringLiteral("installed"));
	QCOMPARE(m_catalogue->read(kPanels, kGraph, &error), QByteArray("installed panel"));
	QCOMPARE(error, QString());
	const QUrl url = m_catalogue->sourceUrl(kWidgets, kGraph);
	QCOMPARE(url.toLocalFile(), QFileInfo(config(QStringLiteral("widgets/Graph.qml"))).canonicalFilePath());
	QVERIFY(url.hasQuery());
	QVERIFY(m_catalogue->sourceUrl(kWidgets, QStringLiteral("Nope")).isEmpty());
	m_catalogue->read(kWidgets, QStringLiteral("Nope"), &error);
	QVERIFY(!error.isEmpty());
}

void CatalogueTest::personalFilesWorkForEveryKind_data() {
	QTest::addColumn<QString>("kind");
	QTest::addColumn<QString>("file");
	QTest::newRow("widgets") << QStringLiteral("widgets") << QStringLiteral("Own.qml");
	QTest::newRow("panels") << QStringLiteral("panels") << QStringLiteral("Own.qml");
	QTest::newRow("themes") << QStringLiteral("themes") << QStringLiteral("Own.json");
	QTest::newRow("layouts") << QStringLiteral("layouts") << QStringLiteral("Own.json");
}

void CatalogueTest::personalFilesWorkForEveryKind() {
	QFETCH(QString, kind);
	QFETCH(QString, file);
	QVERIFY(writeFile(config(kind + QLatin1Char('/') + file), "mine"));
	open();
	QVERIFY(m_catalogue->names(kind).contains(QStringLiteral("Own")));
	QString error;
	QCOMPARE(m_catalogue->read(kind, QStringLiteral("Own"), &error), QByteArray("mine"));
}

void CatalogueTest::startupWritesNoCopies() {
	open();
	for (const char* kind : {"widgets", "panels", "themes", "layouts"}) {
		const QDir dir(config(QLatin1String(kind)));
		QVERIFY(dir.exists());
		QCOMPARE(dir.entryList(QDir::AllEntries | QDir::NoDotAndDotDot), QStringList());
	}
}

void CatalogueTest::copiesOnceAndKeepsEdits() {
	open();
	const QVariantMap first = m_catalogue->ensurePersonalWidget(kGraph);
	QVERIFY2(first.value(QStringLiteral("ok")).toBool(), qPrintable(first.value(QStringLiteral("error")).toString()));
	QVERIFY(first.value(QStringLiteral("created")).toBool());
	const QString path = first.value(QStringLiteral("path")).toString();
	QCOMPARE(path, config(QStringLiteral("widgets/Graph.qml")));
	QCOMPARE(readFile(path), QByteArray("installed graph"));
	QCOMPARE(m_catalogue->origin(kWidgets, kGraph), QStringLiteral("personal"));

	QVERIFY(writeFile(path, "my edit"));
	const QVariantMap second = m_catalogue->ensurePersonalWidget(kGraph);
	QVERIFY(second.value(QStringLiteral("ok")).toBool());
	QVERIFY(!second.value(QStringLiteral("created")).toBool());
	QCOMPARE(second.value(QStringLiteral("path")).toString(), path);
	QCOMPARE(readFile(path), QByteArray("my edit"));
}

void CatalogueTest::refusesUnknownOrUnsafeCopy_data() {
	QTest::addColumn<QString>("name");
	QTest::newRow("unknown") << QStringLiteral("Nope");
	QTest::newRow("panel-escape") << QStringLiteral("../panels/Graph");
	QTest::newRow("empty") << QString();
}

void CatalogueTest::refusesUnknownOrUnsafeCopy() {
	QFETCH(QString, name);
	open();
	const QVariantMap copy = m_catalogue->ensurePersonalWidget(name);
	QVERIFY(!copy.value(QStringLiteral("ok")).toBool());
	QVERIFY(!copy.value(QStringLiteral("error")).toString().isEmpty());
	QVERIFY(!m_catalogue->resetPersonalWidget(name).value(QStringLiteral("ok")).toBool());
	QCOMPARE(QDir(config(kPanels)).entryList(QDir::Files), QStringList());
	QCOMPARE(QDir(config(kWidgets)).entryList(QDir::Files), QStringList());
}

void CatalogueTest::refusesLinkedPersonalFile() {
	const QString outside = m_dir->filePath(QStringLiteral("outside.qml"));
	QVERIFY(writeFile(outside, "outside"));
	QVERIFY(QDir().mkpath(config(kWidgets)));
	const QString link = config(QStringLiteral("widgets/Graph.qml"));
	QVERIFY(QFile::link(outside, link));
	open();
	QVERIFY(!m_catalogue->ensurePersonalWidget(kGraph).value(QStringLiteral("ok")).toBool());
	QVERIFY(!m_catalogue->resetPersonalWidget(kGraph).value(QStringLiteral("ok")).toBool());
	QVERIFY(QFileInfo(link).isSymLink());
	QCOMPARE(readFile(outside), QByteArray("outside"));
}

void CatalogueTest::refusesLinkedPersonalFolder() {
	const QString outside = m_dir->filePath(QStringLiteral("outside"));
	QVERIFY(QDir().mkpath(outside));
	QVERIFY(QDir().mkpath(m_dir->filePath(QStringLiteral("config"))));
	QVERIFY(QFile::link(outside, config(kWidgets)));
	open();
	QVERIFY(!m_catalogue->ensurePersonalWidget(kGraph).value(QStringLiteral("ok")).toBool());
	QCOMPARE(QDir(outside).entryList(QDir::Files), QStringList());
}

void CatalogueTest::ignoresPersonalLinkLeadingOutside() {
	const QString outside = m_dir->filePath(QStringLiteral("outside.qml"));
	QVERIFY(writeFile(outside, "outside"));
	QVERIFY(QDir().mkpath(config(kPanels)));
	QVERIFY(QFile::link(outside, config(QStringLiteral("panels/Graph.qml"))));
	QVERIFY(QFile::link(m_dir->filePath(QStringLiteral("gone.qml")), config(QStringLiteral("panels/Broken.qml"))));
	open();
	QString error;
	QCOMPARE(m_catalogue->read(kPanels, kGraph, &error), QByteArray("installed panel"));
	QVERIFY(hasProblem(kPanels, kGraph));
	QVERIFY(hasProblem(kPanels, QStringLiteral("Broken")));
	QVERIFY(m_catalogue->resolve(kPanels, QStringLiteral("Broken")).isEmpty());
}

void CatalogueTest::resetRestoresInstalledFile() {
	open();
	QVERIFY(m_catalogue->ensurePersonalWidget(kGraph).value(QStringLiteral("ok")).toBool());
	const QUrl personal = m_catalogue->sourceUrl(kWidgets, kGraph);
	QSignalSpy changed(m_catalogue.get(), &Catalogue::resourceChanged);
	const QVariantMap result = m_catalogue->resetPersonalWidget(kGraph);
	QVERIFY2(result.value(QStringLiteral("ok")).toBool(), qPrintable(result.value(QStringLiteral("error")).toString()));
	QVERIFY(!QFile::exists(config(QStringLiteral("widgets/Graph.qml"))));
	QCOMPARE(m_catalogue->origin(kWidgets, kGraph), QStringLiteral("installed"));
	QVERIFY(m_catalogue->sourceUrl(kWidgets, kGraph) != personal);
	QCOMPARE(changed.size(), 1);
	QCOMPARE(readFile(installed(QStringLiteral("widgets/Graph.qml"))), QByteArray("installed graph"));
	QVERIFY(!m_catalogue->resetPersonalWidget(kGraph).value(QStringLiteral("ok")).toBool());
}

void CatalogueTest::resetKeepsUnbundledWidget() {
	const QString own = config(QStringLiteral("widgets/Own.qml"));
	QVERIFY(writeFile(own, "only copy"));
	open();
	QVERIFY(!m_catalogue->resetPersonalWidget(QStringLiteral("Own")).value(QStringLiteral("ok")).toBool());
	QCOMPARE(readFile(own), QByteArray("only copy"));
}

void CatalogueTest::editChangesOnlyThatResource_data() {
	QTest::addColumn<bool>("atomic");
	QTest::newRow("in-place") << false;
	QTest::newRow("atomic") << true;
}

void CatalogueTest::editChangesOnlyThatResource() {
	QFETCH(bool, atomic);
	const QString path = config(QStringLiteral("widgets/Graph.qml"));
	QVERIFY(writeFile(path, "one"));
	open();
	const QUrl graph = m_catalogue->sourceUrl(kWidgets, kGraph);
	const QUrl meter = m_catalogue->sourceUrl(kWidgets, QStringLiteral("Meter"));
	const QUrl panel = m_catalogue->sourceUrl(kPanels, kGraph);
	QSignalSpy changed(m_catalogue.get(), &Catalogue::resourceChanged);

	QVERIFY(atomic ? replaceFile(path, "two") : writeFile(path, "two"));
	QTRY_VERIFY(m_catalogue->sourceUrl(kWidgets, kGraph) != graph);
	QString error;
	QCOMPARE(m_catalogue->read(kWidgets, kGraph, &error), QByteArray("two"));
	for (const QList<QVariant>& arguments : std::as_const(changed)) {
		QCOMPARE(arguments.at(0).toString(), kWidgets);
		QCOMPARE(arguments.at(1).toString(), kGraph);
	}
	QCOMPARE(m_catalogue->sourceUrl(kWidgets, QStringLiteral("Meter")), meter);
	QCOMPARE(m_catalogue->sourceUrl(kPanels, kGraph), panel);
}

void CatalogueTest::repeatedAtomicSavesAreSeen() {
	const QString path = config(QStringLiteral("widgets/Graph.qml"));
	QVERIFY(writeFile(path, "0"));
	open();
	for (int i = 1; i <= 4; ++i) {
		const QUrl before = m_catalogue->sourceUrl(kWidgets, kGraph);
		QVERIFY(replaceFile(path, QByteArray::number(i)));
		QTRY_VERIFY(m_catalogue->sourceUrl(kWidgets, kGraph) != before);
	}
	//? An in-place write after atomic ones proves the file watch was renewed
	const QUrl before = m_catalogue->sourceUrl(kWidgets, kGraph);
	QVERIFY(writeFile(path, "in place"));
	QTRY_VERIFY(m_catalogue->sourceUrl(kWidgets, kGraph) != before);
}

void CatalogueTest::addAndRemoveAreSeen() {
	open();
	const QString themes = QStringLiteral("themes");
	const QString path = config(QStringLiteral("themes/mine.json"));
	QVERIFY(writeFile(path, "{}"));
	QTRY_COMPARE(m_catalogue->names(themes), QStringList{QStringLiteral("mine")});
	QVERIFY(QFile::remove(path));
	QTRY_COMPARE(m_catalogue->names(themes), QStringList());
}

void CatalogueTest::linkFoldersStayInsideRoot() {
	const QString root = config(kWidgets);
	const QString outside = m_dir->filePath(QStringLiteral("outside"));
	QVERIFY(writeFile(config(QStringLiteral("widgets/deep/Last.qml")), "last"));
	QVERIFY(writeFile(outside + QStringLiteral("/Out.qml"), "outside"));
	QVERIFY(QDir().mkpath(config(QStringLiteral("widgets/parts"))));
	QVERIFY(writeFile(config(QStringLiteral("widgets/Plain.qml")), "plain"));
	const auto link = [&](const QString& target, const QString& name) {
		return QFile::link(target, config(QStringLiteral("widgets/") + name));
	};
	QVERIFY(link(QStringLiteral("../deep/Last.qml"), QStringLiteral("parts/Hop.qml")));
	QVERIFY(link(QStringLiteral("parts/Hop.qml"), QStringLiteral("Chain.qml")));
	QVERIFY(link(QStringLiteral("parts/gone/Lost.qml"), QStringLiteral("Lost.qml")));
	QVERIFY(link(outside + QStringLiteral("/Out.qml"), QStringLiteral("Out.qml")));
	QVERIFY(link(outside + QStringLiteral("/gone/Lost.qml"), QStringLiteral("OutLost.qml")));
	QVERIFY(link(QStringLiteral("Loop.qml"), QStringLiteral("Loop.qml")));

	const QString canonical = QFileInfo(root).canonicalFilePath();
	const auto folders = [&](const QString& name) {
		QStringList found = CataloguePaths::linkFolders(root, name);
		found.sort();
		return found;
	};
	QCOMPARE(folders(QStringLiteral("Plain.qml")), QStringList());
	QCOMPARE(folders(QStringLiteral("Chain.qml")),
		(QStringList{canonical + QStringLiteral("/deep"), canonical + QStringLiteral("/parts")}));
	//? The nearest folder that exists sees the missing one appear
	QCOMPARE(folders(QStringLiteral("Lost.qml")), QStringList{canonical + QStringLiteral("/parts")});
	QCOMPARE(folders(QStringLiteral("Out.qml")), QStringList());
	QCOMPARE(folders(QStringLiteral("OutLost.qml")), QStringList());
	QCOMPARE(folders(QStringLiteral("Loop.qml")), QStringList());
}

void CatalogueTest::linkFoldersFollowDirectoryLinks() {
	const QString root = config(kWidgets);
	const QString outside = m_dir->filePath(QStringLiteral("outside"));
	QVERIFY(writeFile(root + QStringLiteral("/v1/sub/Own.qml"), "one"));
	QVERIFY(writeFile(root + QStringLiteral("/v1/Own.qml"), "beside sub"));
	QVERIFY(writeFile(outside + QStringLiteral("/Own.qml"), "outside"));
	QVERIFY(QDir().mkpath(root + QStringLiteral("/parts")));
	QVERIFY(QDir().mkpath(root + QStringLiteral("/hops")));
	const QString canonical = QFileInfo(root).canonicalFilePath();
	const auto link = [&](const QString& target, const QString& name) {
		return QFile::link(target, root + QLatin1Char('/') + name);
	};
	QVERIFY(link(QStringLiteral("../v1"), QStringLiteral("parts/current")));
	QVERIFY(link(QStringLiteral("../parts/current"), QStringLiteral("hops/next")));
	QVERIFY(link(canonical + QStringLiteral("/parts/current/sub"), QStringLiteral("hops/absolute")));
	QVERIFY(link(QStringLiteral("../gone"), QStringLiteral("parts/broken")));
	QVERIFY(link(QStringLiteral("../hops/loop"), QStringLiteral("parts/loop")));
	QVERIFY(link(QStringLiteral("../parts/loop"), QStringLiteral("hops/loop")));
	QVERIFY(link(outside, QStringLiteral("parts/out")));
	QVERIFY(link(QStringLiteral("parts/current/sub/Own.qml"), QStringLiteral("Relative.qml")));
	QVERIFY(link(QStringLiteral("hops/next/sub/Own.qml"), QStringLiteral("Chain.qml")));
	QVERIFY(link(QStringLiteral("hops/absolute/Own.qml"), QStringLiteral("Absolute.qml")));
	QVERIFY(link(QStringLiteral("hops/absolute/../Own.qml"), QStringLiteral("Parent.qml")));
	QVERIFY(link(QStringLiteral("parts/current/gone/Own.qml"), QStringLiteral("Lost.qml")));
	QVERIFY(link(QStringLiteral("parts/broken/Own.qml"), QStringLiteral("Broken.qml")));
	QVERIFY(link(QStringLiteral("parts/loop/Own.qml"), QStringLiteral("Loop.qml")));
	QVERIFY(link(QStringLiteral("parts/out/Own.qml"), QStringLiteral("Out.qml")));

	const QString hops = canonical + QStringLiteral("/hops");
	const QString parts = canonical + QStringLiteral("/parts");
	const QString first = canonical + QStringLiteral("/v1");
	const QString sub = first + QStringLiteral("/sub");
	const auto folders = [&](const QString& name) {
		QStringList found = CataloguePaths::linkFolders(root, name);
		found.sort();
		return found;
	};
	QCOMPARE(folders(QStringLiteral("Relative.qml")), (QStringList{parts, sub}));
	QCOMPARE(folders(QStringLiteral("Chain.qml")), (QStringList{hops, parts, sub}));
	QCOMPARE(folders(QStringLiteral("Absolute.qml")), (QStringList{hops, parts, sub}));
	//? ".." after a link is the parent of the folder the link leads to
	QCOMPARE(CataloguePaths::resolveUnder(root, QStringLiteral("Parent.qml")), first + QStringLiteral("/Own.qml"));
	QCOMPARE(folders(QStringLiteral("Parent.qml")), (QStringList{hops, parts, first}));
	QCOMPARE(folders(QStringLiteral("Lost.qml")), (QStringList{parts, first}));
	QCOMPARE(folders(QStringLiteral("Broken.qml")), QStringList{parts});
	QCOMPARE(folders(QStringLiteral("Loop.qml")), (QStringList{hops, parts}));
	//? The link itself is inside and can be turned back, its target is not watched
	QCOMPARE(CataloguePaths::resolveUnder(root, QStringLiteral("Out.qml")), QString());
	QCOMPARE(folders(QStringLiteral("Out.qml")), QStringList{parts});
}

void CatalogueTest::linkFoldersStopAtTheLinkLimit() {
	const QString root = config(kWidgets);
	QVERIFY(writeFile(root + QStringLiteral("/deep/Last.qml"), "last"));
	QVERIFY(QDir().mkpath(root + QStringLiteral("/hops")));
	//? Linux follows 40 links: hops/40 to hops/1, and one more is too many
	QVERIFY(QFile::link(QStringLiteral("../deep"), root + QStringLiteral("/hops/1")));
	for (int i = 2; i <= 40; ++i)
		QVERIFY(QFile::link(QString::number(i - 1), root + QStringLiteral("/hops/%1").arg(i)));
	QVERIFY(QFile::link(QStringLiteral("hops/39/Last.qml"), root + QStringLiteral("/Most.qml")));
	QVERIFY(QFile::link(QStringLiteral("hops/40/Last.qml"), root + QStringLiteral("/TooMany.qml")));

	const QString canonical = QFileInfo(root).canonicalFilePath();
	const QString hops = canonical + QStringLiteral("/hops");
	const QString deep = canonical + QStringLiteral("/deep");
	QCOMPARE(CataloguePaths::resolveUnder(root, QStringLiteral("Most.qml")), deep + QStringLiteral("/Last.qml"));
	QCOMPARE(CataloguePaths::linkFolders(root, QStringLiteral("Most.qml")), (QStringList{hops, deep}));
	QCOMPARE(CataloguePaths::resolveUnder(root, QStringLiteral("TooMany.qml")), QString());
	QCOMPARE(CataloguePaths::linkFolders(root, QStringLiteral("TooMany.qml")), QStringList{hops});
}

void CatalogueTest::directoryLinkRetargetIsSeen_data() {
	QTest::addColumn<QString>("kind");
	const QStringList kinds = CataloguePaths::kinds();
	for (const QString& kind : kinds)
		QTest::newRow(qPrintable(kind)) << kind;
}

void CatalogueTest::directoryLinkRetargetIsSeen() {
	QFETCH(QString, kind);
	const QString name = QStringLiteral("Probe");
	const QString file = QLatin1Char('/') + name + CataloguePaths::fileSuffix(kind);
	const QString first = config(kind + QStringLiteral("/v1")) + file;
	const QString second = config(kind + QStringLiteral("/v2")) + file;
	const QString current = config(kind + QStringLiteral("/parts/current"));
	QVERIFY(writeFile(first, "one"));
	QVERIFY(writeFile(second, "two"));
	QVERIFY(QDir().mkpath(config(kind + QStringLiteral("/parts"))));
	QVERIFY(QFile::link(QStringLiteral("../v1"), current));
	QVERIFY(QFile::link(QStringLiteral("parts/current") + file, config(kind + file)));
	const QString firstPath = QFileInfo(first).canonicalFilePath();
	const QString secondPath = QFileInfo(second).canonicalFilePath();
	open();
	const auto content = [&] {
		QString error;
		return m_catalogue->read(kind, name, &error);
	};
	QCOMPARE(m_catalogue->resolve(kind, name), firstPath);
	QCOMPARE(content(), QByteArray("one"));
	//? A rescan still pending from the start would hide a missing watch
	QTest::qWait(kQuietMs);

	QSignalSpy changed(m_catalogue.get(), &Catalogue::resourceChanged);
	const QUrl before = m_catalogue->sourceUrl(kind, name);
	QVERIFY(QFile::remove(current));
	QVERIFY(QFile::link(QStringLiteral("../v2"), current));
	QTRY_COMPARE(m_catalogue->resolve(kind, name), secondPath);
	QVERIFY(m_catalogue->sourceUrl(kind, name) != before);
	QCOMPARE(content(), QByteArray("two"));
	QVERIFY(!changed.isEmpty());
	for (const QList<QVariant>& arguments : std::as_const(changed)) {
		QCOMPARE(arguments.at(0).toString(), kind);
		QCOMPARE(arguments.at(1).toString(), name);
	}
	QCOMPARE(readFile(first), QByteArray("one"));
	QCOMPARE(readFile(second), QByteArray("two"));

	//? The link goes away for a while, and comes back to the first folder
	QTest::qWait(kQuietMs);
	QVERIFY(QFile::remove(current));
	QTRY_COMPARE(m_catalogue->resolve(kind, name), QString());
	QVERIFY(hasProblem(kind, name));
	QTest::qWait(kQuietMs);
	QVERIFY(QFile::link(QStringLiteral("../v1"), current));
	QTRY_COMPARE(m_catalogue->resolve(kind, name), firstPath);
	QCOMPARE(content(), QByteArray("one"));
	QVERIFY(!hasProblem(kind, name));
}

void CatalogueTest::nestedLinkTargetRecovers_data() {
	QTest::addColumn<QString>("kind");
	QTest::addColumn<bool>("bundled");
	const QStringList kinds = CataloguePaths::kinds();
	for (const QString& kind : kinds) {
		QTest::addRow("%s-bundled", qPrintable(kind)) << kind << true;
		QTest::addRow("%s-own", qPrintable(kind)) << kind << false;
	}
}

void CatalogueTest::nestedLinkTargetRecovers() {
	QFETCH(QString, kind);
	QFETCH(bool, bundled);
	const QString name = QStringLiteral("Own");
	const QString file = QLatin1Char('/') + name + CataloguePaths::fileSuffix(kind);
	const QString parts = config(kind + QStringLiteral("/parts"));
	const QString target = parts + file;
	const QByteArray fallback = bundled ? "installed" : "";
	if (bundled)
		QVERIFY(writeFile(installed(kind + file), fallback));
	QVERIFY(writeFile(target, "one"));
	const QString fallbackPath = QFileInfo(installed(kind + file)).canonicalFilePath();
	const QString personalPath = QFileInfo(target).canonicalFilePath();
	QVERIFY(QFile::link(QStringLiteral("parts") + file, config(kind + file)));
	open();
	const auto content = [&] {
		QString error;
		return m_catalogue->read(kind, name, &error);
	};
	QCOMPARE(content(), QByteArray("one"));

	QVERIFY(QFile::remove(target));
	//? A read of the old path also returns empty before the watcher fires.
	QTRY_COMPARE(m_catalogue->resolve(kind, name), fallbackPath);
	QCOMPARE(content(), fallback);
	QVERIFY(hasProblem(kind, name));
	//? One more scan while the target is missing, caused by another file
	const QString extra = QStringLiteral("Extra");
	QVERIFY(writeFile(config(kind + QLatin1Char('/') + extra + CataloguePaths::fileSuffix(kind)), "extra"));
	QTRY_VERIFY(m_catalogue->names(kind).contains(extra));
	QTest::qWait(kQuietMs);
	QVERIFY(writeFile(target, "two"));
	QTRY_COMPARE(m_catalogue->resolve(kind, name), personalPath);
	QCOMPARE(content(), QByteArray("two"));
	QVERIFY(!hasProblem(kind, name));

	//? The folder goes too, and comes back before the file does
	QVERIFY(QDir(parts).removeRecursively());
	QTRY_COMPARE(m_catalogue->resolve(kind, name), fallbackPath);
	QCOMPARE(content(), fallback);
	QVERIFY(hasProblem(kind, name));
	QTest::qWait(kQuietMs);
	QVERIFY(QDir().mkpath(parts));
	QTest::qWait(kQuietMs);
	QVERIFY(writeFile(target, "three"));
	QTRY_COMPARE(m_catalogue->resolve(kind, name), personalPath);
	QCOMPARE(content(), QByteArray("three"));
	QVERIFY(!hasProblem(kind, name));
	const QUrl before = m_catalogue->sourceUrl(kind, name);
	QVERIFY(replaceFile(target, "four"));
	QTRY_VERIFY(m_catalogue->sourceUrl(kind, name) != before);
	QCOMPARE(content(), QByteArray("four"));
}

void CatalogueTest::failuresAreListedAndCleared() {
	open();
	QObject owner;
	QSignalSpy changed(m_catalogue.get(), &Catalogue::problemsChanged);
	m_catalogue->reportFailure(&owner, kWidgets, kGraph, QStringLiteral("line 3"));
	m_catalogue->reportFailure(&owner, kWidgets, kGraph, QStringLiteral("line 3"));
	QCOMPARE(changed.size(), 1);
	QVERIFY(hasProblem(kWidgets, kGraph));
	m_catalogue->replaceFailures(QStringLiteral("themes"), {{QStringLiteral("mine"), QStringLiteral("bad")}});
	QVERIFY(hasProblem(QStringLiteral("themes"), QStringLiteral("mine")));
	m_catalogue->replaceFailures(QStringLiteral("themes"), {});
	m_catalogue->clearFailure(&owner);
	QCOMPARE(m_catalogue->problems(), QVariantList());
}

void CatalogueTest::ownerHasOneReport() {
	open();
	QObject owner;
	m_catalogue->reportFailure(&owner, kWidgets, kGraph, QStringLiteral("line 3"));
	m_catalogue->reportFailure(&owner, kWidgets, kGraph, QStringLiteral("line 5"));
	QCOMPARE(messages(kWidgets, kGraph), QStringList{QStringLiteral("line 5")});
	m_catalogue->reportFailure(&owner, kPanels, QStringLiteral("Nope"), QStringLiteral("not found"));
	QVERIFY(!hasProblem(kWidgets, kGraph));
	QCOMPARE(messages(kPanels, QStringLiteral("Nope")), QStringList{QStringLiteral("not found")});
}

void CatalogueTest::ownersReportSeparately() {
	open();
	QObject first;
	QObject second;
	QObject third;
	const QString same = QStringLiteral("line 3");
	const QString other = QStringLiteral("line 4");
	m_catalogue->reportFailure(&first, kWidgets, kGraph, same);
	QSignalSpy changed(m_catalogue.get(), &Catalogue::problemsChanged);
	m_catalogue->reportFailure(&second, kWidgets, kGraph, same);
	QCOMPARE(changed.size(), 0);
	QCOMPARE(messages(kWidgets, kGraph), QStringList{same});
	m_catalogue->reportFailure(&third, kWidgets, kGraph, other);
	QCOMPARE(messages(kWidgets, kGraph), (QStringList{same, other}));
	m_catalogue->clearFailure(&first);
	QCOMPARE(messages(kWidgets, kGraph), (QStringList{same, other}));
	m_catalogue->clearFailure(&second);
	QCOMPARE(messages(kWidgets, kGraph), QStringList{other});
}

void CatalogueTest::destroyedOwnerTakesItsReport() {
	open();
	QObject staying;
	auto leaving = std::make_unique<QObject>();
	m_catalogue->reportFailure(&staying, kWidgets, kGraph, QStringLiteral("line 3"));
	m_catalogue->reportFailure(leaving.get(), kWidgets, QStringLiteral("Nope"), QStringLiteral("not found"));
	leaving.reset();
	QVERIFY(!hasProblem(kWidgets, QStringLiteral("Nope")));
	QVERIFY(hasProblem(kWidgets, kGraph));
}

void CatalogueTest::otherProblemsOutliveReports() {
	const QString themes = QStringLiteral("themes");
	const QString mine = QStringLiteral("mine");
	const QString broken = QStringLiteral("Broken");
	QVERIFY(QDir().mkpath(config(kPanels)));
	QVERIFY(QFile::link(m_dir->filePath(QStringLiteral("gone.qml")), config(QStringLiteral("panels/Broken.qml"))));
	open();
	const QStringList scanned = messages(kPanels, broken);
	QCOMPARE(scanned.size(), 1);
	m_catalogue->replaceFailures(themes, {{mine, QStringLiteral("bad")}});
	QObject owner;
	m_catalogue->reportFailure(&owner, kPanels, broken, QStringLiteral("not found"));
	QCOMPARE(messages(kPanels, broken).size(), 2);
	m_catalogue->reportFailure(&owner, themes, mine, QStringLiteral("other"));
	QCOMPARE(messages(kPanels, broken), scanned);
	QCOMPARE(messages(themes, mine).size(), 2);
	m_catalogue->clearFailure(&owner);
	QCOMPARE(messages(themes, mine), QStringList{QStringLiteral("bad")});
	QCOMPARE(messages(kPanels, broken), scanned);
}

void CatalogueTest::changedFileDropsItsFailure() {
	const QString path = config(QStringLiteral("widgets/Graph.qml"));
	QVERIFY(writeFile(path, "broken"));
	open();
	QObject graphOwner;
	QObject meterOwner;
	m_catalogue->reportFailure(&graphOwner, kWidgets, kGraph, QStringLiteral("line 3"));
	m_catalogue->reportFailure(&meterOwner, kWidgets, QStringLiteral("Meter"), QStringLiteral("line 4"));
	QVERIFY(replaceFile(path, "fixed"));
	QTRY_VERIFY(!hasProblem(kWidgets, kGraph));
	QVERIFY(hasProblem(kWidgets, QStringLiteral("Meter")));
}

void CatalogueTest::badFileNameIsReported() {
	QVERIFY(writeFile(config(QStringLiteral("widgets/My Graph.qml")), "x"));
	open();
	QVERIFY(hasProblem(kWidgets, QStringLiteral("My Graph.qml")));
	QCOMPARE(m_catalogue->names(kWidgets), (QStringList{kGraph, QStringLiteral("Meter")}));
}

void CatalogueTest::newPersonalFilesCompile_data() {
	QTest::addColumn<QString>("kind");
	QTest::newRow("widgets") << kWidgets;
	QTest::newRow("panels") << kPanels;
}

void CatalogueTest::newPersonalFilesCompile() {
	QFETCH(QString, kind);
	open();
	QQmlEngine engine;
	QObject owner;
	QQmlEngine::setContextForObject(&owner, engine.rootContext());
	const auto save = [&](const QString& name, const QByteArray& content) {
		const QUrl before = m_catalogue->sourceUrl(kind, name);
		return replaceFile(config(kind + QLatin1Char('/') + name + QStringLiteral(".qml")), content)
			&& QTest::qWaitFor([&] { return m_catalogue->sourceUrl(kind, name) != before; });
	};

	//? Looking for the unknown type makes the engine list the folder
	const QString broken = QStringLiteral("Broken");
	QVERIFY(save(broken, "import QtQml\nNoSuchType {}\n"));
	const QQmlComponent* failing = m_catalogue->component(kind, broken, &owner, false);
	QVERIFY(failing);
	QVERIFY(failing->isError());
	QVERIFY2(failing->errorString().contains(QStringLiteral("Broken.qml")), qPrintable(failing->errorString()));

	for (const QString& name : {QStringLiteral("First"), QStringLiteral("Second"), broken}) {
		for (int version = 1; version <= 2; ++version) {
			QVERIFY(save(name, "import QtQml\nQtObject { property int version: " + QByteArray::number(version) + " }\n"));
			QQmlComponent* component = m_catalogue->component(kind, name, &owner, false);
			QVERIFY(component);
			QVERIFY2(component->isReady(), qPrintable(component->errorString()));
			QCOMPARE(component->url(), m_catalogue->sourceUrl(kind, name));
			QCOMPARE(component->parent(), &owner);
			const std::unique_ptr<QObject> object(component->create());
			QVERIFY(object);
			QCOMPARE(object->property("version").toInt(), version);
		}
	}
}

void CatalogueTest::installedComponentLoadsByUrl() {
	QVERIFY(writeFile(installed(QStringLiteral("widgets/Plain.qml")), "import QtQml\nQtObject {}\n"));
	open();
	QQmlEngine engine;
	QObject owner;
	QQmlEngine::setContextForObject(&owner, engine.rootContext());
	const QString name = QStringLiteral("Plain");
	const QQmlComponent* component = m_catalogue->component(kWidgets, name, &owner, true);
	QVERIFY(component);
	QTRY_VERIFY2(component->isReady(), qPrintable(component->errorString()));
	QCOMPARE(component->url(), m_catalogue->sourceUrl(kWidgets, name));
}

void CatalogueTest::missingComponentIsNull() {
	open();
	QQmlEngine engine;
	QObject owner;
	QVERIFY(!m_catalogue->component(kWidgets, kGraph, &owner, false));
	QQmlEngine::setContextForObject(&owner, engine.rootContext());
	QVERIFY(!m_catalogue->component(kWidgets, QStringLiteral("Nope"), &owner, false));
}

void CatalogueTest::creatorPassesInputs() {
	QTest::failOnWarning(QRegularExpression(QStringLiteral(".")));
	QQmlEngine engine;
	QObject holder;
	CatalogueCreator creator;
	QSignalSpy created(&creator, &CatalogueCreator::created);
	QSignalSpy failed(&creator, &CatalogueCreator::failed);
	const QJSValue inputs = engine.evaluate(QStringLiteral(
		"({ needed: { list: [1, 2] }, action: () => 7, count: 3, unknown: 1 })"));
	creator.start(dataComponent(&engine, "import QtQml\nQtObject {\n    required property var needed\n"
		"    property var action: null\n    property int count: 0\n    property int seen: 0\n"
		"    Component.onCompleted: seen = needed.list.length + action() + count\n}\n"), &holder, inputs, false);
	QCOMPARE(failed.size(), 0);
	QCOMPARE(created.size(), 1);
	const QPointer<QObject> object = created.first().first().value<QObject*>();
	QVERIFY(object);
	QCOMPARE(object->parent(), &holder);
	QCOMPARE(object->property("seen").toInt(), 12);
	creator.clear();
	QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
	QVERIFY(!object);
}

void CatalogueTest::creatorReportsItsError_data() {
	QTest::addColumn<QByteArray>("content");
	QTest::addColumn<bool>("asynchronous");
	QTest::addColumn<QString>("text");
	const QByteArray required = "import QtQml\nQtObject { required property int neverGiven }\n";
	QTest::newRow("compile") << QByteArray("import QtQml\nNoSuchType {}\n") << false << QStringLiteral("NoSuchType");
	QTest::newRow("create") << required << false << QStringLiteral("neverGiven");
	QTest::newRow("incubate") << required << true << QStringLiteral("neverGiven");
}

void CatalogueTest::creatorReportsItsError() {
	QFETCH(QByteArray, content);
	QFETCH(bool, asynchronous);
	QFETCH(QString, text);
	QQmlEngine engine;
	QObject holder;
	CatalogueCreator creator;
	QSignalSpy created(&creator, &CatalogueCreator::created);
	QSignalSpy failed(&creator, &CatalogueCreator::failed);
	//? Without an incubation controller the engine incubates at once
	creator.start(dataComponent(&engine, content), &holder, QJSValue(), asynchronous);
	QCOMPARE(created.size(), 0);
	QCOMPARE(failed.size(), 1);
	const QString message = failed.first().first().toString();
	QVERIFY2(message.contains(text), qPrintable(message));
	QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
	QCOMPARE(holder.children(), QObjectList());
}

void CatalogueTest::creatorEndsUnfinishedCreation_data() {
	QTest::addColumn<int>("steps");
	QTest::addColumn<bool>("holderFirst");
	for (int steps = 0; steps <= 4; ++steps) {
		QTest::addRow("creator-first-%d", steps) << steps << false;
		QTest::addRow("holder-first-%d", steps) << steps << true;
	}
}

//? The engine goes last, and then the source of the bindings speaks up
void CatalogueTest::creatorEndsUnfinishedCreation() {
	QFETCH(int, steps);
	QFETCH(bool, holderFirst);
	Source source;
	QQmlIncubationController controller;
	auto engine = std::make_unique<QQmlEngine>();
	engine->setIncubationController(&controller);
	engine->rootContext()->setContextProperty(QStringLiteral("source"), &source);
	auto holder = std::make_unique<QObject>();
	auto creator = std::make_unique<CatalogueCreator>();
	QSignalSpy created(creator.get(), &CatalogueCreator::created);
	creator->start(dataComponent(engine.get(), kFollower), holder.get(), QJSValue(), true);
	//? The first turn can yield inside object creation, before setInitialState.
	//? For later cases advance to adoption, then to successive binding reads.
	if (steps > 0)
		controller.incubateFor(0);
	if (steps >= 2) {
		const auto reachedStage = [&] {
			return !holder->children().isEmpty() && source.reads >= steps - 2;
		};
		while (controller.incubatingObjectCount() && !reachedStage())
			controller.incubateFor(0);
		QVERIFY(reachedStage());
	}
	QCOMPARE(created.size(), 0);
	QCOMPARE(controller.incubatingObjectCount(), 1);
	const QPointer<QObject> object = holder->children().value(0);
	QCOMPARE(holder->children().size(), object ? 1 : 0);
	if (steps == 0)
		QVERIFY(!object);

	if (holderFirst)
		holder.reset();
	creator.reset();
	QCOMPARE(controller.incubatingObjectCount(), 0);
	holder.reset();
	QVERIFY(!object);
	controller.incubateFor(1000);
	source.advance();
	engine.reset();
	const int reads = source.reads;
	source.advance();
	QCOMPARE(source.reads, reads);
}

QTEST_GUILESS_MAIN(CatalogueTest)

#include "tst_catalogue.moc"
