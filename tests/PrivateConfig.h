//? A private config folder for tests that write settings and files
#pragma once

#include <QByteArray>
#include <QFile>
#include <QString>
#include <QTemporaryDir>
#include <QtEnvironmentVariables>

#include <cstdio>

namespace PrivateConfig {

//? Points an environment variable to the folder. Returns why it could not, or
//? an empty text. The variable is never set to a folder that does not exist
inline QString pointTo(const char* variable, const QTemporaryDir& folder, const QString& suffix = {}) {
	if (!folder.isValid())
		return QStringLiteral("no private folder for %1: %2").arg(QLatin1String(variable), folder.errorString());
	if (!qputenv(variable, QFile::encodeName(folder.path() + suffix)))
		return QStringLiteral("cannot set %1").arg(QLatin1String(variable));
	return {};
}

//? For main(), before anything reads the config folder. The caller must exit
//? on false: the tests would write to the real config of the user
[[nodiscard]] inline bool use(const QTemporaryDir& folder, const QString& suffix = {}) {
	const QString error = pointTo("XDG_CONFIG_HOME", folder, suffix);
	if (error.isEmpty())
		return true;
	std::fprintf(stderr, "Tests not started: %s\n", qPrintable(error));
	return false;
}

}
