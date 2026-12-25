/*
 * vostop - theme file format (implementation).
 */
#include "Themes.h"

#include <QColor>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>

#include <functional>
#include <limits>

namespace {

constexpr int kSchemaVersion = 1;
//? Scene graph vertices are floats, exact to a whole pixel up to here; Qt caps window sizes at the same value
constexpr double kMaxGeometry = (1 << 24) - 1;
//? Font engines hold the pixel size in 1/64 px and multiply it by the stretch percentage, both as int
constexpr double kMaxFontSize = std::numeric_limits<int>::max() / (64 * 100);

using Convert = std::function<QVariant(const QString& name, const QJsonValue& value)>;

//? Reads the known names of one section over the base values
QVariantMap readSection(const QJsonObject& parent, const QString& key, const QString& label, const QStringList& names,
	const QVariantMap& base, const Convert& convert, Themes::ParsedTheme* result) {
	const QJsonValue value = parent.value(key);
	if (value.isUndefined()) {
		result->notices.append(QStringLiteral("%1 is missing, using the default theme").arg(label));
		return base;
	}
	if (!value.isObject()) {
		result->error = QStringLiteral("%1 is not an object").arg(label);
		return base;
	}
	const QJsonObject section = value.toObject();
	QVariantMap out = base;
	for (const QString& name : names) {
		if (!section.contains(name)) {
			result->notices.append(QStringLiteral("%1.%2 is missing, using the default theme").arg(label, name));
			continue;
		}
		const QVariant converted = convert(name, section.value(name));
		if (!converted.isValid()) {
			result->notices.append(QStringLiteral("%1.%2 has an invalid value, using the default theme").arg(label, name));
			continue;
		}
		out.insert(name, converted);
	}
	const QStringList present = section.keys();
	for (const QString& name : present) {
		if (!names.contains(name))
			result->notices.append(QStringLiteral("%1.%2 is not a known setting").arg(label, name));
	}
	return out;
}

QVariant convertColor(const QString&, const QJsonValue& value) {
	const QColor color = QColor::fromString(value.toString());
	return color.isValid() ? QVariant::fromValue(color) : QVariant();
}

struct MetricRange {
	double min;
	double max;
};

MetricRange metricRange(const QString& name) {
	static const QStringList fontSizes{
		QStringLiteral("fontBody"), QStringLiteral("fontSmall"), QStringLiteral("fontTitle"), QStringLiteral("fontValue")};
	static const QStringList textRows{
		QStringLiteral("controlHeight"), QStringLiteral("rowHeight"), QStringLiteral("headerHeight"), QStringLiteral("titleHeight")};
	//? font.pixelSize is an int in QML, so a size below 1 would be dropped
	if (fontSizes.contains(name))
		return {1.0, kMaxFontSize};
	if (textRows.contains(name))
		return {1.0, kMaxGeometry};
	return {0.0, kMaxGeometry};
}

QVariant convertMetric(const QString& name, const QJsonValue& value) {
	if (!value.isDouble())
		return {};
	const double number = value.toDouble();
	const MetricRange range = metricRange(name);
	return number >= range.min && number <= range.max ? QVariant(number) : QVariant();
}

QVariant convertChrome(const QString& name, const QJsonValue& value) {
#define X(type, Name, allowed) \
	if (name == QStringLiteral(#Name)) { \
		const QString choices = QStringLiteral(allowed); \
		if (choices.isEmpty()) \
			return value.isBool() ? QVariant(value.toBool()) : QVariant(); \
		return value.isString() && choices.split(QLatin1Char('|')).contains(value.toString()) \
			? QVariant(value.toString()) : QVariant(); \
	}
	THEME_CHROME_DSL
#undef X
	return {};
}

QVariant convertFamilies(const QString&, const QJsonValue& value) {
	QStringList families;
	const QJsonArray array = value.toArray();
	for (const QJsonValue& item : array) {
		if (item.isString() && !item.toString().isEmpty())
			families.append(item.toString());
	}
	return families.isEmpty() ? QVariant() : QVariant(families);
}

}

namespace Themes {

QStringList colorNames() {
	return {
#define X(Name) QStringLiteral(#Name),
		THEME_COLOR_DSL
#undef X
	};
}

QStringList metricNames() {
	return {
#define X(Name) QStringLiteral(#Name),
		THEME_METRIC_DSL
#undef X
	};
}

QStringList chromeNames() {
	return {
#define X(type, Name, allowed) QStringLiteral(#Name),
		THEME_CHROME_DSL
#undef X
	};
}

QStringList fontNames() {
	return {
#define X(Name, key) QStringLiteral(key),
		THEME_FONT_DSL
#undef X
	};
}

ParsedTheme parseTheme(const QByteArray& json, const QString& fileId, const ThemeData& base) {
	ParsedTheme result;
	QJsonParseError parseError;
	const QJsonDocument document = QJsonDocument::fromJson(json, &parseError);
	if (parseError.error != QJsonParseError::NoError) {
		result.error = QStringLiteral("not valid JSON at byte %1: %2").arg(parseError.offset).arg(parseError.errorString());
		return result;
	}
	if (!document.isObject()) {
		result.error = QStringLiteral("not a JSON object");
		return result;
	}
	const QJsonObject root = document.object();

	static const QStringList known{
		QStringLiteral("schemaVersion"), QStringLiteral("id"), QStringLiteral("title"), QStringLiteral("systemScheme"),
		QStringLiteral("fonts"), QStringLiteral("metrics"), QStringLiteral("chrome"), QStringLiteral("colors")};
	const QStringList present = root.keys();
	for (const QString& key : present) {
		if (!known.contains(key)) {
			result.error = QStringLiteral("\"%1\" does not belong in a theme").arg(key);
			return result;
		}
	}
	if (root.value(QStringLiteral("schemaVersion")).toInt() != kSchemaVersion) {
		result.error = QStringLiteral("schemaVersion must be %1").arg(kSchemaVersion);
		return result;
	}

	//? The file name is the identity; a stale id left by copying a theme is harmless
	if (root.contains(QStringLiteral("id")) && root.value(QStringLiteral("id")).toString() != fileId)
		result.notices.append(QStringLiteral("id differs from the file name, using \"%1\"").arg(fileId));

	ThemeData& data = result.data;
	data.title = root.value(QStringLiteral("title")).toString().trimmed();
	if (data.title.isEmpty())
		data.title = fileId;

	const QString systemScheme = root.value(QStringLiteral("systemScheme")).toString(QStringLiteral("os"));
	if (systemScheme == QStringLiteral("os") || systemScheme == QStringLiteral("light"))
		data.systemScheme = systemScheme;
	else
		result.notices.append(QStringLiteral("systemScheme must be \"os\" or \"light\""));

	data.fonts = readSection(root, QStringLiteral("fonts"), QStringLiteral("fonts"), fontNames(), base.fonts, convertFamilies, &result);
	data.metrics = readSection(root, QStringLiteral("metrics"), QStringLiteral("metrics"), metricNames(), base.metrics, convertMetric, &result);
	data.chrome = readSection(root, QStringLiteral("chrome"), QStringLiteral("chrome"), chromeNames(), base.chrome, convertChrome, &result);

	const QJsonValue colorsValue = root.value(QStringLiteral("colors"));
	if (!colorsValue.isObject()) {
		result.error = QStringLiteral("colors is not an object");
		return result;
	}
	const QJsonObject colors = colorsValue.toObject();
	data.light = readSection(colors, QStringLiteral("light"), QStringLiteral("colors.light"), colorNames(), base.light, convertColor, &result);
	data.dark = readSection(colors, QStringLiteral("dark"), QStringLiteral("colors.dark"), colorNames(), base.dark, convertColor, &result);
	const QStringList schemes = colors.keys();
	for (const QString& scheme : schemes) {
		if (scheme != QStringLiteral("light") && scheme != QStringLiteral("dark"))
			result.notices.append(QStringLiteral("colors.%1 is not a known scheme").arg(scheme));
	}

	result.ok = result.error.isEmpty();
	return result;
}

QString resolveThemeId(const QString& stored, const QStringList& known, const QString& fallback) {
	return known.contains(stored) ? stored : fallback;
}

QString resolveColorScheme(const QString& systemScheme, const QString& preference, Qt::ColorScheme os) {
	const QString light = QStringLiteral("light");
	const QString dark = QStringLiteral("dark");
	if (preference == light || preference == dark)
		return preference;
	if (systemScheme == light)
		return light;
	return os == Qt::ColorScheme::Light ? light : dark;
}

QString pickFontFamily(const QStringList& candidates, const QStringList& available, const QString& fallback) {
	for (const QString& candidate : candidates) {
		for (const QString& family : available) {
			if (family.compare(candidate, Qt::CaseInsensitive) == 0)
				return family;
		}
	}
	return fallback;
}

QVariantMap buildTokens(const ThemeData& theme, const QString& scheme, const QStringList& families,
	const QString& systemFamily, const QString& systemMono) {
	const bool dark = scheme == QStringLiteral("dark");
	QVariantMap tokens = dark ? theme.dark : theme.light;
	tokens.insert(theme.metrics);
	tokens.insert(theme.chrome);
#define X(Name, key) \
	tokens.insert(QStringLiteral(#Name), pickFontFamily(theme.fonts.value(QStringLiteral(key)).toStringList(), families, \
		QLatin1String(key) == QLatin1String("mono") ? systemMono : systemFamily));
	THEME_FONT_DSL
#undef X
	tokens.insert(QStringLiteral("dark"), dark);
	return tokens;
}

}
