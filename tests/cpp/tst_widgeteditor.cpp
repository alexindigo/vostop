//? Opening a widget file in QML Playground, against stand-ins for `atmosphera`
#include "WidgetEditor.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QQmlEngine>
#include <QSaveFile>
#include <QScopeGuard>
#include <QSet>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>

#include <cerrno>
#include <csignal>
#include <memory>

namespace {

//? How long to wait for a stand-in process, not a speed check
constexpr int kWaitMs = 20000;

const QByteArray kWidget = "import QtQuick\nItem {}\n";

//? Appends the argument count and every argument to a log beside the command
const QByteArray kLogArguments = "printf '%s\\n' \"$#\" \"$@\" >> \"$(dirname \"$0\")/arguments\"\n";

//? Replies with the content of <file>.reply once the test has written it
const QByteArray kReplyOnCue = "while [ ! -e \"$4.reply\" ]; do sleep 0.05; done\ncat \"$4.reply\"\n";

bool save(const QString& path, const QByteArray& content) {
	QSaveFile file(path);
	return file.open(QIODevice::WriteOnly) && file.write(content) == content.size() && file.commit();
}

QByteArray load(const QString& path) {
	QFile file(path);
	return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

struct Outcome {
	int id;
	QString name;
	QString path;
	bool accepted;
	QString error;
};

Outcome outcome(const QSignalSpy& spy, int index) {
	const QList<QVariant> values = spy.at(index);
	return {values.at(0).toInt(), values.at(1).toString(), values.at(2).toString(), values.at(3).toBool(), values.at(4).toString()};
}

}

class WidgetEditorTest : public QObject {
	Q_OBJECT

private slots:
	void init();
	void cleanup();
	void lastLineSkipsBlankLines();
	void replyDecidesOutcome_data();
	void replyDecidesOutcome();
	void unusableFileIsNotSent_data();
	void unusableFileIsNotSent();
	void defaultCommandGetsFourArguments();
	void missingCommandIsReportedLater();
	void refusalKeepsTheFile();
	void crashIsReported();
	void silentCommandIsStopped();
	void laterRequestCanFinishFirst();
	void sameFileCanBeOpenedTwice();
	void runningCommandEndsWithTheEditor();
	void qmlSharesOneInstance();

private:
	QString path(const QString& name) const { return m_dir->filePath(name); }
	QString command() const { return path(QStringLiteral("atmosphera")); }
	bool saveCommand(const QByteArray& body) const;
	QString saveWidget(const QString& name) const;

	std::unique_ptr<QTemporaryDir> m_dir;
};

void WidgetEditorTest::init() {
	m_dir = std::make_unique<QTemporaryDir>();
	QVERIFY(m_dir->isValid());
}

void WidgetEditorTest::cleanup() {
	m_dir.reset();
}

bool WidgetEditorTest::saveCommand(const QByteArray& body) const {
	return save(command(), "#!/bin/sh\n" + body)
		&& QFile::setPermissions(command(), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
}

QString WidgetEditorTest::saveWidget(const QString& name) const {
	return save(path(name), kWidget) ? path(name) : QString();
}

void WidgetEditorTest::lastLineSkipsBlankLines() {
	QCOMPARE(EditorProtocol::lastLine(""), QString());
	QCOMPARE(EditorProtocol::lastLine("\n \n"), QString());
	QCOMPARE(EditorProtocol::lastLine("accepted"), QStringLiteral("accepted"));
	QCOMPARE(EditorProtocol::lastLine("Detected locale \"C\"\n\naccepted\r\n\n"), QStringLiteral("accepted"));
}

void WidgetEditorTest::replyDecidesOutcome_data() {
	QTest::addColumn<int>("exitCode");
	QTest::addColumn<QByteArray>("output");
	QTest::addColumn<QByteArray>("errorOutput");
	QTest::addColumn<QString>("expected");   //? part of the message, empty when accepted

	QTest::newRow("accepted") << 0 << QByteArray("accepted\n") << QByteArray() << QString();
	QTest::newRow("accepted after locale text") << 0 << QByteArray("WARN: Detected locale \"C\"\naccepted\n") << QByteArray() << QString();
	QTest::newRow("accepted with a warning") << 0 << QByteArray("accepted\n") << QByteArray("note\n") << QString();
	QTest::newRow("accepted but failed") << 1 << QByteArray("accepted\n") << QByteArray() << QStringLiteral("exit code 1");
	QTest::newRow("last line counts") << 0 << QByteArray("accepted\ninvalid\n") << QByteArray() << QStringLiteral("cannot open this file");
	QTest::newRow("invalid") << 0 << QByteArray("invalid\n") << QByteArray() << QStringLiteral("cannot open this file");
	QTest::newRow("unavailable") << 0 << QByteArray("unavailable\n") << QByteArray() << QStringLiteral("not ready");
	QTest::newRow("no plugin") << 1 << QByteArray("Target not found.\n") << QByteArray() << QStringLiteral("not enabled");
	QTest::newRow("old plugin") << 1 << QByteArray("Function not found.\n") << QByteArray() << QStringLiteral("Update the plugin");
	QTest::newRow("no shell") << 1 << QByteArray() << QByteArray("atmosphera: no ready registered shell\n") << QStringLiteral("no ready registered shell");
	QTest::newRow("silent failure") << 3 << QByteArray() << QByteArray() << QStringLiteral("exit code 3");
	QTest::newRow("no reply") << 0 << QByteArray("\n") << QByteArray() << QStringLiteral("did not reply");
	QTest::newRow("unexpected") << 0 << QByteArray("accepted later\n") << QByteArray() << QStringLiteral("accepted later");
	QTest::newRow("percent signs") << 1 << QByteArray() << QByteArray("bad %1 %2\n") << QStringLiteral("bad %1 %2");
}

void WidgetEditorTest::replyDecidesOutcome() {
	QFETCH(int, exitCode);
	QFETCH(QByteArray, output);
	QFETCH(QByteArray, errorOutput);
	QFETCH(QString, expected);

	const QString error = EditorProtocol::replyError(exitCode, output, errorOutput);
	QCOMPARE(error.isEmpty(), expected.isEmpty());
	QVERIFY2(error.contains(expected), qPrintable(error));
}

void WidgetEditorTest::unusableFileIsNotSent_data() {
	QTest::addColumn<QString>("name");
	QTest::addColumn<bool>("inFolder");
	QTest::newRow("empty") << QString() << false;
	QTest::newRow("relative") << QStringLiteral("Meter.qml") << false;
	QTest::newRow("url") << QStringLiteral("file:///Meter.qml") << false;
	QTest::newRow("missing") << QStringLiteral("Missing.qml") << true;
	QTest::newRow("folder") << QStringLiteral("Folder.qml") << true;
	QTest::newRow("other type") << QStringLiteral("notes.txt") << true;
}

void WidgetEditorTest::unusableFileIsNotSent() {
	QFETCH(QString, name);
	QFETCH(bool, inFolder);
	QVERIFY(saveCommand(kLogArguments + "echo accepted\n"));
	QVERIFY(QDir(m_dir->path()).mkdir(QStringLiteral("Folder.qml")));
	QVERIFY(save(path(QStringLiteral("notes.txt")), "text"));

	WidgetEditor editor{EditorCommand{command()}};
	QSignalSpy spy(&editor, &WidgetEditor::completed);
	const QString file = inFolder ? path(name) : name;
	const int id = editor.open(QStringLiteral("Meter"), file);
	QCOMPARE(spy.count(), 0);
	QTRY_COMPARE_WITH_TIMEOUT(spy.count(), 1, kWaitMs);
	const Outcome result = outcome(spy, 0);
	QCOMPARE(result.id, id);
	QCOMPARE(result.path, file);
	QVERIFY(!result.accepted);
	QVERIFY(!result.error.isEmpty());
	QVERIFY(!QFile::exists(path(QStringLiteral("arguments"))));
}

void WidgetEditorTest::defaultCommandGetsFourArguments() {
	QVERIFY(saveCommand(kLogArguments + "echo 'Detected locale \"C\"'\necho accepted\n"));
	const QString file = saveWidget(QStringLiteral("My $(touch x) 'Meter' #1 %20;.qml"));
	QVERIFY(!file.isEmpty());

	const QByteArray searchPath = qgetenv("PATH");
	const auto restore = qScopeGuard([&searchPath] { qputenv("PATH", searchPath); });
	qputenv("PATH", QFile::encodeName(m_dir->path()) + ':' + searchPath);

	WidgetEditor editor{EditorCommand{}};
	QSignalSpy spy(&editor, &WidgetEditor::completed);
	const int id = editor.open(QStringLiteral("Meter"), file);
	QTRY_COMPARE_WITH_TIMEOUT(spy.count(), 1, kWaitMs);
	const Outcome result = outcome(spy, 0);
	QCOMPARE(result.id, id);
	QCOMPARE(result.name, QStringLiteral("Meter"));
	QCOMPARE(result.path, file);
	QVERIFY2(result.accepted, qPrintable(result.error));
	QCOMPARE(result.error, QString());
	QCOMPARE(load(path(QStringLiteral("arguments"))),
		"4\nipc\nplugin:qml-playground\nopenFile\n" + QFile::encodeName(file) + '\n');
}

void WidgetEditorTest::missingCommandIsReportedLater() {
	const QString file = saveWidget(QStringLiteral("Meter.qml"));
	WidgetEditor editor{EditorCommand{command()}};
	QSignalSpy spy(&editor, &WidgetEditor::completed);
	const int id = editor.open(QStringLiteral("Meter"), file);
	QCOMPARE(spy.count(), 0);
	QTRY_COMPARE_WITH_TIMEOUT(spy.count(), 1, kWaitMs);
	const Outcome result = outcome(spy, 0);
	QCOMPARE(result.id, id);
	QVERIFY(!result.accepted);
	QVERIFY2(result.error.contains(command()), qPrintable(result.error));
	QCOMPARE(load(file), kWidget);
}

void WidgetEditorTest::refusalKeepsTheFile() {
	QVERIFY(saveCommand("echo 'no ready registered shell' >&2\nexit 1\n"));
	const QString file = saveWidget(QStringLiteral("Meter.qml"));
	WidgetEditor editor{EditorCommand{command()}};
	QSignalSpy spy(&editor, &WidgetEditor::completed);
	editor.open(QStringLiteral("Meter"), file);
	QTRY_COMPARE_WITH_TIMEOUT(spy.count(), 1, kWaitMs);
	const Outcome result = outcome(spy, 0);
	QVERIFY(!result.accepted);
	QVERIFY2(result.error.contains(QStringLiteral("no ready registered shell")), qPrintable(result.error));
	QCOMPARE(result.path, file);
	QCOMPARE(load(file), kWidget);
}

void WidgetEditorTest::crashIsReported() {
	QVERIFY(saveCommand("echo accepted\nkill -9 $$\n"));
	WidgetEditor editor{EditorCommand{command()}};
	QSignalSpy spy(&editor, &WidgetEditor::completed);
	editor.open(QStringLiteral("Meter"), saveWidget(QStringLiteral("Meter.qml")));
	QTRY_COMPARE_WITH_TIMEOUT(spy.count(), 1, kWaitMs);
	const Outcome result = outcome(spy, 0);
	QVERIFY(!result.accepted);
	QVERIFY2(result.error.contains(QStringLiteral("stopped unexpectedly")), qPrintable(result.error));
}

void WidgetEditorTest::silentCommandIsStopped() {
	QVERIFY(saveCommand("exec sleep 600\n"));
	WidgetEditor editor{EditorCommand{command(), 200}};
	QSignalSpy spy(&editor, &WidgetEditor::completed);
	editor.open(QStringLiteral("Meter"), saveWidget(QStringLiteral("Meter.qml")));
	QTRY_COMPARE_WITH_TIMEOUT(spy.count(), 1, kWaitMs);
	const Outcome result = outcome(spy, 0);
	QVERIFY(!result.accepted);
	QVERIFY2(result.error.contains(QStringLiteral("did not answer")), qPrintable(result.error));
}

void WidgetEditorTest::laterRequestCanFinishFirst() {
	QVERIFY(saveCommand(kReplyOnCue));
	const QString meter = saveWidget(QStringLiteral("Meter.qml"));
	const QString graph = saveWidget(QStringLiteral("Graph.qml"));
	WidgetEditor editor{EditorCommand{command(), kWaitMs * 2}};
	QSignalSpy spy(&editor, &WidgetEditor::completed);
	const int first = editor.open(QStringLiteral("Meter"), meter);
	const int second = editor.open(QStringLiteral("Graph"), graph);
	QVERIFY(first != second);

	QVERIFY(save(graph + QStringLiteral(".reply"), "accepted\n"));
	QTRY_COMPARE_WITH_TIMEOUT(spy.count(), 1, kWaitMs);
	QVERIFY(save(meter + QStringLiteral(".reply"), "invalid\n"));
	QTRY_COMPARE_WITH_TIMEOUT(spy.count(), 2, kWaitMs);

	const Outcome early = outcome(spy, 0);
	QCOMPARE(early.id, second);
	QCOMPARE(early.name, QStringLiteral("Graph"));
	QCOMPARE(early.path, graph);
	QVERIFY(early.accepted);
	const Outcome late = outcome(spy, 1);
	QCOMPARE(late.id, first);
	QCOMPARE(late.name, QStringLiteral("Meter"));
	QCOMPARE(late.path, meter);
	QVERIFY(!late.accepted);
}

void WidgetEditorTest::sameFileCanBeOpenedTwice() {
	QVERIFY(saveCommand("echo run >> \"$(dirname \"$0\")/runs\"\n" + kReplyOnCue));
	const QString file = saveWidget(QStringLiteral("Meter.qml"));
	WidgetEditor editor{EditorCommand{command(), kWaitMs * 2}};
	QSignalSpy spy(&editor, &WidgetEditor::completed);
	const int first = editor.open(QStringLiteral("Meter"), file);
	const int second = editor.open(QStringLiteral("Meter"), file);
	QVERIFY(first != second);
	QTRY_COMPARE_WITH_TIMEOUT(load(path(QStringLiteral("runs"))), QByteArray("run\nrun\n"), kWaitMs);
	QCOMPARE(spy.count(), 0);

	QVERIFY(save(file + QStringLiteral(".reply"), "accepted\n"));
	QTRY_COMPARE_WITH_TIMEOUT(spy.count(), 2, kWaitMs);
	QCOMPARE((QSet<int>{outcome(spy, 0).id, outcome(spy, 1).id}), (QSet<int>{first, second}));
	QVERIFY(outcome(spy, 0).accepted);
	QVERIFY(outcome(spy, 1).accepted);
}

void WidgetEditorTest::runningCommandEndsWithTheEditor() {
	QVERIFY(saveCommand("echo $$ > \"$(dirname \"$0\")/pid\"\nexec sleep 600\n"));
	auto editor = std::make_unique<WidgetEditor>(EditorCommand{command()});
	QSignalSpy spy(editor.get(), &WidgetEditor::completed);
	editor->open(QStringLiteral("Meter"), saveWidget(QStringLiteral("Meter.qml")));
	QTRY_VERIFY_WITH_TIMEOUT(load(path(QStringLiteral("pid"))).endsWith('\n'), kWaitMs);
	const pid_t pid = load(path(QStringLiteral("pid"))).trimmed().toInt();
	QVERIFY(pid > 0);

	editor.reset();
	QCOMPARE(spy.count(), 0);
	const bool gone = ::kill(pid, 0) == -1 && errno == ESRCH;
	QVERIFY(gone);
}

void WidgetEditorTest::qmlSharesOneInstance() {
	WidgetEditor* editor = WidgetEditor::create(nullptr, nullptr);
	QCOMPARE(editor, WidgetEditor::instance());
	QCOMPARE(QQmlEngine::objectOwnership(editor), QQmlEngine::CppOwnership);
}

QTEST_GUILESS_MAIN(WidgetEditorTest)

#include "tst_widgeteditor.moc"
