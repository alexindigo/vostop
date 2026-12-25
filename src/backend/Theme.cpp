/*
 * vostop - theme singleton (implementation).
 */
#include "Theme.h"

#include "Catalogue.h"
#include "Settings.h"

#include <QFile>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QLoggingCategory>
#include <QQmlEngine>
#include <QStyleHints>

Q_LOGGING_CATEGORY(vostopTheme, "vostop.theme")

namespace {

const QString kDefaultThemeId = QStringLiteral("instrumental");

Themes::ThemeData loadCompiledTheme() {
	QFile file(QStringLiteral(":/qt/qml/Vostop/themes/instrumental.json"));
	if (!file.open(QIODevice::ReadOnly)) {
		qCCritical(vostopTheme) << "compiled-in theme is missing";
		return {};
	}
	const Themes::ParsedTheme parsed = Themes::parseTheme(file.readAll(), kDefaultThemeId, {});
	if (!parsed.ok)
		qCCritical(vostopTheme) << "compiled-in theme is invalid:" << parsed.error;
	return parsed.data;
}

}

Theme::Theme(QObject* parent)
	: QObject(parent)
	, m_base(loadCompiledTheme()) {
	const Settings* settings = Settings::instance();
	connect(settings, &Settings::uiThemeIdChanged, this, &Theme::reload);
	connect(settings, &Settings::uiColorSchemeChanged, this, &Theme::applyScheme);
	connect(Catalogue::instance(), &Catalogue::resourceChanged, this, [this](const QString& kind) {
		if (kind == Catalogue::themesKind())
			reload();
	});
	//? Follows the desktop color scheme while the preference is "system"
	connect(QGuiApplication::styleHints(), &QStyleHints::colorSchemeChanged, this, &Theme::applyScheme);
	reload();
}

Theme& Theme::instance() {
	static Theme inst;
	return inst;
}

Theme* Theme::create(QQmlEngine* engine, QJSEngine* jsEngine) {
	Q_UNUSED(engine);
	Q_UNUSED(jsEngine);
	Theme* obj = &instance();
	QQmlEngine::setObjectOwnership(obj, QQmlEngine::CppOwnership);
	return obj;
}

void Theme::reload() {
	Catalogue* catalogue = Catalogue::instance();
	QMap<QString, Themes::ThemeData> usable;
	QMap<QString, QString> problems;
	QVariantList available;

	const QStringList names = catalogue->names(Catalogue::themesKind());
	for (const QString& name : names) {
		QString error;
		const QByteArray json = catalogue->read(Catalogue::themesKind(), name, &error);
		if (!error.isEmpty()) {
			problems.insert(name, error);
			continue;
		}
		const Themes::ParsedTheme parsed = Themes::parseTheme(json, name, m_base);
		if (!parsed.ok) {
			problems.insert(name, parsed.error);
			continue;
		}
		if (!parsed.notices.isEmpty())
			problems.insert(name, parsed.notices.join(QLatin1Char('\n')));
		usable.insert(name, parsed.data);
		available.append(QVariantMap{
			{QStringLiteral("id"), name},
			{QStringLiteral("title"), parsed.data.title},
			{QStringLiteral("origin"), catalogue->origin(Catalogue::themesKind(), name)}});
	}

	//? An unusable stored id is kept in Settings; only the display falls back
	const QString stored = Settings::instance()->uiThemeId();
	const QString activeId = Themes::resolveThemeId(stored, usable.keys(), kDefaultThemeId);
	if (activeId != stored && !problems.contains(stored))
		problems.insert(stored, QStringLiteral("this theme is not available, showing \"%1\"").arg(activeId));
	m_active = usable.value(activeId, m_base);

	catalogue->replaceFailures(Catalogue::themesKind(), problems);
	if (m_available != available) {
		m_available = available;
		emit availableChanged();
	}
	if (m_activeId != activeId) {
		m_activeId = activeId;
		qCDebug(vostopTheme) << "active theme:" << m_activeId;
		emit activeIdChanged();
	}
	applyScheme();
}

void Theme::applyScheme() {
	const QString scheme = Themes::resolveColorScheme(m_active.systemScheme,
		Settings::instance()->uiColorScheme(), QGuiApplication::styleHints()->colorScheme());
	const QVariantMap tokens = Themes::buildTokens(m_active, scheme, QFontDatabase::families(),
		QGuiApplication::font().family(), QFontDatabase::systemFont(QFontDatabase::FixedFont).family());
	if (m_tokens == tokens)
		return;
	m_tokens = tokens;
	emit themeChanged();
}

double Theme::heatAlpha(double v) const {
	const double c = v < 0.0 ? 0.0 : (v > 100.0 ? 100.0 : v);
	return 0.15 + 0.75 * (c / 100.0);
}
