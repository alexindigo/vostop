/*
 * vostop - theme singleton: the active theme file resolved for the active
 * color scheme. Every token is a typed property for shell and panel QML and
 * an entry of `tokens`, the plain map catalogue widgets receive as `style`.
 * The older palette names stay as aliases for existing user panels.
 */
#pragma once

#include "Themes.h"

#include <QColor>
#include <QObject>
#include <QVariantList>
#include <QVariantMap>
#include <QtQmlIntegration/qqmlintegration.h>

QT_BEGIN_NAMESPACE
class QQmlEngine;
class QJSEngine;
QT_END_NAMESPACE

//? Earlier property names: X(Alias, Token)
#define THEME_ALIAS_DSL \
	X(windowBg, bg) \
	X(cardBg, surface) \
	X(cardBgAlt, rowAlt) \
	X(cardBorder, stroke) \
	X(innerBg, track) \
	X(textBright, text) \
	X(textDim, text2) \
	X(textFaint, text3) \
	X(textGhost, text3) \
	X(textDead, textDisabled) \
	X(accentCpu, seriesCpu) \
	X(accentMem, seriesMem) \
	X(accentGpu, seriesGpu) \
	X(accentWarn, warn) \
	X(accentHot, hot) \
	X(accentDanger, dangerText) \
	X(selection, sel)

class Theme : public QObject {
	Q_OBJECT
	QML_SINGLETON
	QML_ELEMENT
	Q_PROPERTY(bool dark READ dark NOTIFY themeChanged FINAL)
	Q_PROPERTY(QVariantMap tokens READ tokens NOTIFY themeChanged FINAL)
	//? Usable themes as [{id, title, origin}] and the one being shown
	Q_PROPERTY(QVariantList available READ available NOTIFY availableChanged FINAL)
	Q_PROPERTY(QString activeId READ activeId NOTIFY activeIdChanged FINAL)

#define X(Name) Q_PROPERTY(QColor Name READ Name NOTIFY themeChanged FINAL)
	THEME_COLOR_DSL
#undef X
#define X(Name) Q_PROPERTY(double Name READ Name NOTIFY themeChanged FINAL)
	THEME_METRIC_DSL
#undef X
#define X(type, Name, allowed) Q_PROPERTY(type Name READ Name NOTIFY themeChanged FINAL)
	THEME_CHROME_DSL
#undef X
#define X(Name, key) Q_PROPERTY(QString Name READ Name NOTIFY themeChanged FINAL)
	THEME_FONT_DSL
#undef X
#define X(Alias, Token) Q_PROPERTY(QColor Alias READ Alias NOTIFY themeChanged FINAL)
	THEME_ALIAS_DSL
#undef X

public:
	static Theme& instance();
	static Theme* create(QQmlEngine* engine, QJSEngine* jsEngine);

	bool dark() const { return token<bool>(QStringLiteral("dark")); }
	QVariantMap tokens() const { return m_tokens; }
	QVariantList available() const { return m_available; }
	QString activeId() const { return m_activeId; }

#define X(Name) QColor Name() const { return token<QColor>(QStringLiteral(#Name)); }
	THEME_COLOR_DSL
#undef X
#define X(Name) double Name() const { return token<double>(QStringLiteral(#Name)); }
	THEME_METRIC_DSL
#undef X
#define X(type, Name, allowed) type Name() const { return token<type>(QStringLiteral(#Name)); }
	THEME_CHROME_DSL
#undef X
#define X(Name, key) QString Name() const { return token<QString>(QStringLiteral(#Name)); }
	THEME_FONT_DSL
#undef X
#define X(Alias, Token) QColor Alias() const { return Token(); }
	THEME_ALIAS_DSL
#undef X

	//* Heat-map ramp for cpu% cells (alpha follows value)
	Q_INVOKABLE double heatAlpha(double v) const;

signals:
	void themeChanged();
	void availableChanged();
	void activeIdChanged();

private:
	explicit Theme(QObject* parent = nullptr);

	template <typename T>
	T token(const QString& name) const { return m_tokens.value(name).value<T>(); }

	//* Reads the theme files and selects the stored one
	void reload();
	//* Resolves the selected theme for the current color scheme
	void applyScheme();

	Themes::ThemeData m_base;   //? compiled in, so a theme always exists
	Themes::ThemeData m_active;
	QString m_activeId;
	QVariantList m_available;
	QVariantMap m_tokens;
};
