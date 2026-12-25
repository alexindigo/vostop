/*
 * vostop - opens a personal widget file in Atmosphera's QML Playground.
 *
 * Runs `atmosphera ipc plugin:qml-playground openFile <file>` without a shell.
 * Requests are independent of each other, and each one gets exactly one
 * completed() with its own ID. The file itself is never changed here.
 */
#pragma once

#include <QByteArray>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QtQmlIntegration/qqmlintegration.h>

QT_BEGIN_NAMESPACE
class QQmlEngine;
class QJSEngine;
QT_END_NAMESPACE

struct EditorCommand {
	QString program = QStringLiteral("atmosphera");   //? looked up in PATH
	//? The command itself gives up after two tries of 5 seconds
	int replyLimitMs = 15000;
};

namespace EditorProtocol {
QStringList arguments(const QString& path);
//* Why this file cannot be handed over, or empty
QString pathError(const QString& path);
//* Last line with text; startup and locale messages can come before it
QString lastLine(const QByteArray& output);
//* Why an ended command did not open the file, or empty when it was accepted
QString replyError(int exitCode, const QByteArray& output, const QByteArray& errorOutput);
}

class WidgetEditor : public QObject {
	Q_OBJECT
	QML_SINGLETON
	QML_ELEMENT

public:
	explicit WidgetEditor(const EditorCommand& command, QObject* parent = nullptr);
	~WidgetEditor() override;

	static WidgetEditor* instance();
	static WidgetEditor* create(QQmlEngine* engine, QJSEngine* jsEngine);

	//* Asks for `path` to be opened and returns the ID of the request.
	//* completed() always follows later, never from inside this call
	Q_INVOKABLE int open(const QString& name, const QString& path);

signals:
	//* `accepted` means the editor took the request, not that it shows the file.
	//* `error` is text for the user, empty when accepted
	void completed(int requestId, const QString& name, const QString& path, bool accepted, const QString& error);

private:
	struct Request {
		int id = 0;
		QString name;
		QString path;
	};

	void launch(const Request& request);
	void report(const Request& request, const QString& error);
	void stopAll();

	EditorCommand m_command;
	int m_lastId = 0;
};
