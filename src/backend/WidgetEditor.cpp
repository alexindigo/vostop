/*
 * vostop - opens a personal widget file in QML Playground (implementation).
 */
#include "WidgetEditor.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QList>
#include <QProcess>
#include <QQmlEngine>
#include <QTimer>

namespace EditorProtocol {

QStringList arguments(const QString& path) {
	return {QStringLiteral("ipc"), QStringLiteral("plugin:qml-playground"), QStringLiteral("openFile"), path};
}

QString pathError(const QString& path) {
	const QFileInfo file(path);
	if (path.isEmpty() || !file.isAbsolute())
		return QStringLiteral("Not an absolute file path: \"%1\"").arg(path);
	if (!path.endsWith(QLatin1String(".qml")))
		return QStringLiteral("Not a QML file: %1").arg(path);
	if (!file.isFile())
		return QStringLiteral("File not found: %1").arg(path);
	return {};
}

QString lastLine(const QByteArray& output) {
	const QStringList lines = QString::fromLocal8Bit(output).split(QLatin1Char('\n'));
	for (auto it = lines.crbegin(); it != lines.crend(); ++it) {
		const QString line = it->trimmed();
		if (!line.isEmpty())
			return line;
	}
	return {};
}

QString replyError(int exitCode, const QByteArray& output, const QByteArray& errorOutput) {
	const QString reply = lastLine(output);
	if (exitCode == 0 && reply == QLatin1String("accepted"))
		return {};
	if (reply == QLatin1String("invalid"))
		return QStringLiteral("QML Playground cannot open this file");
	if (reply == QLatin1String("unavailable"))
		return QStringLiteral("QML Playground is not ready. Try again in a moment");
	if (reply == QLatin1String("Target not found."))
		return QStringLiteral("QML Playground is not enabled in Atmosphera");
	if (reply == QLatin1String("Function not found."))
		return QStringLiteral("This version of QML Playground cannot open files from other apps. Update the plugin");

	if (exitCode != 0) {
		const QString problem = lastLine(errorOutput);
		const QString detail = problem.isEmpty() ? reply : problem;
		return detail.isEmpty()
			? QStringLiteral("Atmosphera could not open QML Playground (exit code %1)").arg(exitCode)
			: QStringLiteral("Atmosphera could not open QML Playground (exit code %1): %2").arg(exitCode).arg(detail);
	}
	return reply.isEmpty()
		? QStringLiteral("QML Playground did not reply")
		: QStringLiteral("Unexpected reply from QML Playground: %1").arg(reply);
}

}

WidgetEditor::WidgetEditor(const EditorCommand& command, QObject* parent)
	: QObject(parent)
	, m_command(command) {
}

WidgetEditor::~WidgetEditor() {
	stopAll();
}

WidgetEditor* WidgetEditor::instance() {
	static WidgetEditor inst{EditorCommand{}};
	//? The static outlives the application, its processes must not
	static const auto stopOnQuit = connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit,
		&inst, &WidgetEditor::stopAll);
	Q_UNUSED(stopOnQuit);
	return &inst;
}

WidgetEditor* WidgetEditor::create(QQmlEngine* engine, QJSEngine* jsEngine) {
	Q_UNUSED(engine);
	Q_UNUSED(jsEngine);
	WidgetEditor* obj = instance();
	QQmlEngine::setObjectOwnership(obj, QQmlEngine::CppOwnership);
	return obj;
}

int WidgetEditor::open(const QString& name, const QString& path) {
	const Request request{++m_lastId, name, path};
	//? QProcess can report a failed start from inside start(), before the
	//? caller has the ID
	QMetaObject::invokeMethod(this, [this, request] { launch(request); }, Qt::QueuedConnection);
	return request.id;
}

void WidgetEditor::launch(const Request& request) {
	const QString invalid = EditorProtocol::pathError(request.path);
	if (!invalid.isEmpty()) {
		report(request, invalid);
		return;
	}

	auto* process = new QProcess(this);
	auto* limit = new QTimer(process);
	limit->setSingleShot(true);
	connect(limit, &QTimer::timeout, process, &QProcess::kill);

	//? Every other error is followed by finished()
	connect(process, &QProcess::errorOccurred, this, [this, process, request](QProcess::ProcessError error) {
		if (error != QProcess::FailedToStart)
			return;
		process->deleteLater();
		report(request, QStringLiteral("Cannot start \"%1\": %2").arg(process->program(), process->errorString()));
	});
	connect(process, &QProcess::finished, this, [this, process, limit, request](int exitCode, QProcess::ExitStatus status) {
		const bool expired = !limit->isActive();
		limit->stop();
		process->deleteLater();
		if (status == QProcess::NormalExit)
			report(request, EditorProtocol::replyError(exitCode, process->readAllStandardOutput(), process->readAllStandardError()));
		else if (expired)
			report(request, QStringLiteral("Atmosphera did not answer in time"));
		else
			report(request, QStringLiteral("The \"%1\" command stopped unexpectedly").arg(process->program()));
	});

	process->setStandardInputFile(QProcess::nullDevice());
	limit->start(m_command.replyLimitMs);
	process->start(m_command.program, EditorProtocol::arguments(request.path));
}

void WidgetEditor::report(const Request& request, const QString& error) {
	emit completed(request.id, request.name, request.path, error.isEmpty(), error);
}

void WidgetEditor::stopAll() {
	const QList<QProcess*> processes = findChildren<QProcess*>(Qt::FindDirectChildrenOnly);
	for (QProcess* process : processes) {
		//? Nobody is left to read the outcome
		process->disconnect(this);
		if (process->state() != QProcess::NotRunning) {
			process->kill();
			process->waitForFinished();
		}
		delete process;
	}
}
