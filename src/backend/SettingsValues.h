/*
 * vostop — which stored values a setting accepts.
 */
#pragma once

#include <topqml/ConfigValues.h>

#include <QString>
#include <QVariant>

//? The type of the default decides what is accepted. QVariant's own conversions
//? are too permissive, for example they turn almost any text into true.
//? Returns the default for everything else
inline QVariant normalizedSettingValue(const QString& key, const QVariant& value, const QVariant& defaultValue) {
	if (key == QStringLiteral("poll_interval_ms"))
		return normalizedPollInterval(value);
	if (defaultValue.metaType().id() == QMetaType::QString)
		return value.metaType().id() == QMetaType::QString ? value : defaultValue;
	if (defaultValue.metaType().id() != QMetaType::Bool)
		return defaultValue;

	switch (value.metaType().id()) {
	case QMetaType::Bool:
		return value;
	case QMetaType::QString: {
		const QString text = value.toString();
		if (text.compare(QStringLiteral("true"), Qt::CaseInsensitive) == 0 || text == QStringLiteral("1"))
			return true;
		if (text.compare(QStringLiteral("false"), Qt::CaseInsensitive) == 0 || text == QStringLiteral("0"))
			return false;
		return defaultValue;
	}
	case QMetaType::Int:
	case QMetaType::UInt:
	case QMetaType::LongLong:
	case QMetaType::ULongLong:
	case QMetaType::Double:
	case QMetaType::Float: {
		const double number = value.toDouble();
		if (number == 0.0 || number == 1.0)
			return number == 1.0;
		return defaultValue;
	}
	default:
		return defaultValue;
	}
}
