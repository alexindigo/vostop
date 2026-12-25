#include "Themes.h"

#include <QColor>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QtTest>

namespace {

QByteArray bundled(const QString& id) {
	QFile file(QStringLiteral(VOSTOP_SOURCE_DIR "/themes/") + id + QStringLiteral(".json"));
	return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

QJsonObject bundledObject(const QString& id) {
	return QJsonDocument::fromJson(bundled(id)).object();
}

QByteArray toJson(const QJsonObject& object) {
	return QJsonDocument(object).toJson();
}

Themes::ThemeData baseTheme() {
	return Themes::parseTheme(bundled(QStringLiteral("instrumental")), QStringLiteral("instrumental"), {}).data;
}

}

class ThemesTest : public QObject {
	Q_OBJECT

private slots:
	void bundledThemesAreComplete_data();
	void bundledThemesAreComplete();
	void rejectsUnusableFile_data();
	void rejectsUnusableFile();
	void missingValuesComeFromBase();
	void invalidValuesComeFromBase_data();
	void invalidValuesComeFromBase();
	void acceptsUsableMetrics_data();
	void acceptsUsableMetrics();
	void unknownValueIsNoticedAndIgnored();
	void fileNameIsTheIdentity();
	void resolvesThemeId();
	void resolvesColorScheme_data();
	void resolvesColorScheme();
	void picksFontFamily();
	void tokensFollowScheme();
	void tokenNamesDoNotCollide();
};

void ThemesTest::bundledThemesAreComplete_data() {
	QTest::addColumn<QString>("id");
	QTest::addColumn<QString>("title");
	QTest::addColumn<QString>("systemScheme");
	QTest::newRow("classic") << QStringLiteral("classic") << QStringLiteral("Classic 3D") << QStringLiteral("light");
	QTest::newRow("graphite") << QStringLiteral("graphite") << QStringLiteral("Graphite") << QStringLiteral("os");
	QTest::newRow("instrumental") << QStringLiteral("instrumental") << QStringLiteral("Instrumental") << QStringLiteral("os");
}

void ThemesTest::bundledThemesAreComplete() {
	QFETCH(QString, id);
	QFETCH(QString, title);
	QFETCH(QString, systemScheme);
	//? No base: every missing, unknown or invalid value shows up as a notice
	const Themes::ParsedTheme parsed = Themes::parseTheme(bundled(id), id, {});
	QVERIFY2(parsed.ok, qPrintable(parsed.error));
	QCOMPARE(parsed.notices, QStringList());
	QCOMPARE(parsed.data.title, title);
	QCOMPARE(parsed.data.systemScheme, systemScheme);
	QCOMPARE(parsed.data.light.size(), Themes::colorNames().size());
	QCOMPARE(parsed.data.dark.size(), Themes::colorNames().size());
	QCOMPARE(parsed.data.metrics.size(), Themes::metricNames().size());
	QCOMPARE(parsed.data.chrome.size(), Themes::chromeNames().size());
	QCOMPARE(parsed.data.fonts.size(), Themes::fontNames().size());
}

void ThemesTest::rejectsUnusableFile_data() {
	QTest::addColumn<QByteArray>("json");
	QTest::newRow("empty") << QByteArray();
	QTest::newRow("truncated") << bundled(QStringLiteral("classic")).left(200);
	QTest::newRow("array") << QByteArray("[]");

	for (const char* key : {"layout", "pages", "behavior", "panels"}) {
		QJsonObject theme = bundledObject(QStringLiteral("classic"));
		theme.insert(QLatin1String(key), QJsonObject{});
		QTest::newRow(key) << toJson(theme);
	}
	QJsonObject version = bundledObject(QStringLiteral("classic"));
	version.insert(QStringLiteral("schemaVersion"), 2);
	QTest::newRow("newer-schema") << toJson(version);
	QJsonObject colors = bundledObject(QStringLiteral("classic"));
	colors.remove(QStringLiteral("colors"));
	QTest::newRow("no-colors") << toJson(colors);
	QJsonObject metrics = bundledObject(QStringLiteral("classic"));
	metrics.insert(QStringLiteral("metrics"), 3);
	QTest::newRow("metrics-not-an-object") << toJson(metrics);
}

void ThemesTest::rejectsUnusableFile() {
	QFETCH(QByteArray, json);
	const Themes::ParsedTheme parsed = Themes::parseTheme(json, QStringLiteral("classic"), baseTheme());
	QVERIFY(!parsed.ok);
	QVERIFY(!parsed.error.isEmpty());
}

void ThemesTest::missingValuesComeFromBase() {
	const Themes::ThemeData base = baseTheme();
	const Themes::ParsedTheme parsed = Themes::parseTheme(
		R"({"schemaVersion": 1, "title": "Mine", "colors": {"dark": {"bg": "#102030"}}})", QStringLiteral("mine"), base);
	QVERIFY2(parsed.ok, qPrintable(parsed.error));
	QVERIFY(!parsed.notices.isEmpty());
	QCOMPARE(parsed.data.dark.value(QStringLiteral("bg")).value<QColor>(), QColor(0x10, 0x20, 0x30));
	QCOMPARE(parsed.data.dark.value(QStringLiteral("text")), base.dark.value(QStringLiteral("text")));
	QCOMPARE(parsed.data.light, base.light);
	QCOMPARE(parsed.data.metrics, base.metrics);
	QCOMPARE(parsed.data.chrome, base.chrome);
	QCOMPARE(parsed.data.fonts, base.fonts);
}

void ThemesTest::invalidValuesComeFromBase_data() {
	QTest::addColumn<QString>("section");
	QTest::addColumn<QString>("name");
	QTest::addColumn<QJsonValue>("value");
	QTest::newRow("metric-string") << QStringLiteral("metrics") << QStringLiteral("pad") << QJsonValue(QStringLiteral("12"));
	QTest::newRow("metric-negative") << QStringLiteral("metrics") << QStringLiteral("pad") << QJsonValue(-1);
	QTest::newRow("metric-huge") << QStringLiteral("metrics") << QStringLiteral("rowHeight") << QJsonValue(16777216);
	QTest::newRow("metric-null") << QStringLiteral("metrics") << QStringLiteral("pad") << QJsonValue(QJsonValue::Null);
	QTest::newRow("metric-bool") << QStringLiteral("metrics") << QStringLiteral("borderWidth") << QJsonValue(true);
	QTest::newRow("stroke-negative") << QStringLiteral("metrics") << QStringLiteral("chartStroke") << QJsonValue(-0.5);
	for (const char* name : {"fontBody", "fontSmall", "fontTitle", "fontValue"}) {
		QTest::addRow("%s-zero", name) << QStringLiteral("metrics") << QString::fromLatin1(name) << QJsonValue(0);
		QTest::addRow("%s-below-one-pixel", name) << QStringLiteral("metrics") << QString::fromLatin1(name) << QJsonValue(0.5);
		QTest::addRow("%s-huge", name) << QStringLiteral("metrics") << QString::fromLatin1(name) << QJsonValue(335545);
	}
	for (const char* name : {"controlHeight", "rowHeight", "headerHeight", "titleHeight"})
		QTest::addRow("%s-zero", name) << QStringLiteral("metrics") << QString::fromLatin1(name) << QJsonValue(0);
	QTest::newRow("chrome-unknown") << QStringLiteral("chrome") << QStringLiteral("tabs") << QJsonValue(QStringLiteral("round"));
	QTest::newRow("chrome-hover-string") << QStringLiteral("chrome") << QStringLiteral("hover") << QJsonValue(QStringLiteral("yes"));
	QTest::newRow("font-string") << QStringLiteral("fonts") << QStringLiteral("body") << QJsonValue(QStringLiteral("Inter"));
}

void ThemesTest::invalidValuesComeFromBase() {
	QFETCH(QString, section);
	QFETCH(QString, name);
	QFETCH(QJsonValue, value);
	QJsonObject theme = bundledObject(QStringLiteral("instrumental"));
	QJsonObject values = theme.value(section).toObject();
	values.insert(name, value);
	theme.insert(section, values);
	const Themes::ThemeData base = baseTheme();
	const Themes::ParsedTheme parsed = Themes::parseTheme(toJson(theme), QStringLiteral("instrumental"), base);
	QVERIFY(parsed.ok);
	QCOMPARE(parsed.notices.size(), 1);
	QVERIFY(parsed.notices.first().contains(name));
	QCOMPARE(parsed.data.metrics, base.metrics);
	QCOMPARE(parsed.data.chrome, base.chrome);
	QCOMPARE(parsed.data.fonts, base.fonts);
}

void ThemesTest::acceptsUsableMetrics_data() {
	QTest::addColumn<QString>("name");
	QTest::addColumn<double>("value");
	QTest::newRow("tall-history") << QStringLiteral("historyMinHeight") << 900.0;
	QTest::newRow("largest-geometry") << QStringLiteral("historyMinHeight") << 16777215.0;
	for (const char* name : {"fontBody", "fontSmall", "fontTitle", "fontValue"}) {
		QTest::addRow("%s-smallest", name) << QString::fromLatin1(name) << 1.0;
		QTest::addRow("%s-large", name) << QString::fromLatin1(name) << 480.0;
	}
	for (const char* name : {"controlHeight", "rowHeight", "headerHeight", "titleHeight"})
		QTest::addRow("%s-smallest", name) << QString::fromLatin1(name) << 1.0;
	for (const char* name : {"chartStroke", "borderWidth", "focusWidth"})
		QTest::addRow("%s-fraction", name) << QString::fromLatin1(name) << 0.75;
	for (const char* name : {"pad", "gap", "controlPadding", "radiusControl", "radiusCard", "borderWidth"})
		QTest::addRow("%s-zero", name) << QString::fromLatin1(name) << 0.0;
}

void ThemesTest::acceptsUsableMetrics() {
	QFETCH(QString, name);
	QFETCH(double, value);
	QJsonObject theme = bundledObject(QStringLiteral("instrumental"));
	QJsonObject metrics = theme.value(QStringLiteral("metrics")).toObject();
	metrics.insert(name, value);
	theme.insert(QStringLiteral("metrics"), metrics);
	const Themes::ParsedTheme parsed = Themes::parseTheme(toJson(theme), QStringLiteral("instrumental"), baseTheme());
	QVERIFY2(parsed.ok, qPrintable(parsed.error));
	QCOMPARE(parsed.notices, QStringList());
	const QVariantMap tokens = Themes::buildTokens(parsed.data, QStringLiteral("dark"), {}, QString(), QString());
	QCOMPARE(tokens.value(name).toDouble(), value);
}

void ThemesTest::unknownValueIsNoticedAndIgnored() {
	QJsonObject theme = bundledObject(QStringLiteral("instrumental"));
	QJsonObject metrics = theme.value(QStringLiteral("metrics")).toObject();
	metrics.insert(QStringLiteral("padd"), 4);
	theme.insert(QStringLiteral("metrics"), metrics);
	const Themes::ParsedTheme parsed = Themes::parseTheme(toJson(theme), QStringLiteral("instrumental"), baseTheme());
	QVERIFY(parsed.ok);
	QCOMPARE(parsed.notices.size(), 1);
	QVERIFY(!parsed.data.metrics.contains(QStringLiteral("padd")));
}

void ThemesTest::fileNameIsTheIdentity() {
	const Themes::ParsedTheme parsed = Themes::parseTheme(bundled(QStringLiteral("classic")), QStringLiteral("mine"), baseTheme());
	QVERIFY(parsed.ok);
	QCOMPARE(parsed.notices.size(), 1);
	QVERIFY(parsed.notices.first().contains(QStringLiteral("mine")));
}

void ThemesTest::resolvesThemeId() {
	const QStringList known{QStringLiteral("classic"), QStringLiteral("instrumental")};
	QCOMPARE(Themes::resolveThemeId(QStringLiteral("classic"), known, QStringLiteral("instrumental")), QStringLiteral("classic"));
	QCOMPARE(Themes::resolveThemeId(QStringLiteral("future-x"), known, QStringLiteral("instrumental")), QStringLiteral("instrumental"));
	QCOMPARE(Themes::resolveThemeId(QString(), known, QStringLiteral("instrumental")), QStringLiteral("instrumental"));
}

void ThemesTest::resolvesColorScheme_data() {
	QTest::addColumn<QString>("systemScheme");
	QTest::addColumn<QString>("preference");
	QTest::addColumn<Qt::ColorScheme>("os");
	QTest::addColumn<QString>("expected");
	const QString os = QStringLiteral("os");
	const QString light = QStringLiteral("light");
	const QString dark = QStringLiteral("dark");
	const QString system = QStringLiteral("system");
	QTest::newRow("follow-light") << os << system << Qt::ColorScheme::Light << light;
	QTest::newRow("follow-dark") << os << system << Qt::ColorScheme::Dark << dark;
	QTest::newRow("follow-unknown") << os << system << Qt::ColorScheme::Unknown << dark;
	QTest::newRow("classic-stays-light") << light << system << Qt::ColorScheme::Dark << light;
	QTest::newRow("classic-explicit-dark") << light << dark << Qt::ColorScheme::Light << dark;
	QTest::newRow("explicit-light") << os << light << Qt::ColorScheme::Dark << light;
	QTest::newRow("unknown-preference") << os << QStringLiteral("sepia") << Qt::ColorScheme::Light << light;
}

void ThemesTest::resolvesColorScheme() {
	QFETCH(QString, systemScheme);
	QFETCH(QString, preference);
	QFETCH(Qt::ColorScheme, os);
	QFETCH(QString, expected);
	QCOMPARE(Themes::resolveColorScheme(systemScheme, preference, os), expected);
}

void ThemesTest::picksFontFamily() {
	const QStringList available{QStringLiteral("DejaVu Sans"), QStringLiteral("Noto Sans")};
	QCOMPARE(Themes::pickFontFamily({QStringLiteral("Inter"), QStringLiteral("noto sans")}, available, QStringLiteral("Sys")),
		QStringLiteral("Noto Sans"));
	QCOMPARE(Themes::pickFontFamily({QStringLiteral("Inter")}, available, QStringLiteral("Sys")), QStringLiteral("Sys"));
}

void ThemesTest::tokensFollowScheme() {
	const Themes::ThemeData theme = baseTheme();
	const QVariantMap light = Themes::buildTokens(theme, QStringLiteral("light"), {}, QStringLiteral("Sys"), QStringLiteral("Mono"));
	const QVariantMap dark = Themes::buildTokens(theme, QStringLiteral("dark"), {}, QStringLiteral("Sys"), QStringLiteral("Mono"));
	QCOMPARE(light.value(QStringLiteral("dark")).toBool(), false);
	QCOMPARE(dark.value(QStringLiteral("dark")).toBool(), true);
	QCOMPARE(light.value(QStringLiteral("bg")).value<QColor>(), QColor(0xef, 0xf0, 0xf1));
	QCOMPARE(dark.value(QStringLiteral("bg")).value<QColor>(), QColor(0x20, 0x23, 0x26));
	QCOMPARE(light.value(QStringLiteral("rowHeight")), dark.value(QStringLiteral("rowHeight")));
	QCOMPARE(dark.value(QStringLiteral("fontFamily")).toString(), QStringLiteral("Sys"));
	QCOMPARE(dark.value(QStringLiteral("monoFamily")).toString(), QStringLiteral("Mono"));
}

void ThemesTest::tokenNamesDoNotCollide() {
	const QVariantMap tokens = Themes::buildTokens(baseTheme(), QStringLiteral("dark"), {}, QString(), QString());
	QCOMPARE(tokens.size(), Themes::colorNames().size() + Themes::metricNames().size()
		+ Themes::chromeNames().size() + Themes::fontNames().size() + 1);
}

QTEST_GUILESS_MAIN(ThemesTest)

#include "tst_themes.moc"
