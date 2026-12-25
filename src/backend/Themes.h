/*
 * vostop - theme file format: token vocabulary, parsing and resolution.
 * A theme describes appearance only. Layout, page or behavior keys are
 * rejected, so a theme can never select what is on screen.
 */
#pragma once

#include <QByteArray>
#include <QString>
#include <QStringList>
#include <QVariantMap>
#include <Qt>

//? Colors, defined per scheme: X(Name)
#define THEME_COLOR_DSL \
	X(bg) X(chrome) X(surface) X(stroke) X(strokeStrong) \
	X(text) X(text2) X(text3) X(textDisabled) \
	X(accent) X(onAccent) \
	X(controlBg) X(controlBorder) X(controlBorderStrong) X(controlHover) \
	X(fieldBg) X(segmentBg) X(segmentOn) \
	X(hoverBg) X(rowAlt) X(headerBg) X(sel) X(selText) X(focus) X(detailBg) \
	X(screen) X(screenText) X(chartBorder) X(grid) X(track) \
	X(heat1) X(heat2) X(heat3) \
	X(dangerText) X(dangerBg) X(onDanger) X(warn) X(hot) \
	X(seriesCpu) X(seriesMem) X(seriesSwap) X(seriesNetDown) X(seriesNetUp) X(seriesGpu) X(seriesDisk) \
	X(meterOn) X(meterOff) \
	X(bevelHighlight) X(bevelLight) X(bevelShadow) X(bevelDark)

//? Sizes in logical pixels: X(Name)
#define THEME_METRIC_DSL \
	X(fontBody) X(fontSmall) X(fontTitle) X(fontValue) \
	X(pad) X(gap) X(controlHeight) X(controlPadding) X(rowHeight) X(headerHeight) X(titleHeight) X(iconSize) \
	X(radiusControl) X(radiusCard) X(borderWidth) X(focusWidth) X(focusOffset) \
	X(chartStroke) X(historyMinHeight)

//? Drawing switches: X(type, Name, "allowed|values"), empty for booleans
#define THEME_CHROME_DSL \
	X(QString, frame, "card|groupbox") \
	X(QString, bevel, "none|classic") \
	X(QString, choiceInline, "radio|segmented") \
	X(QString, toggle, "checkbox|switch") \
	X(QString, tabs, "raised|segmented") \
	X(QString, statIndicator, "ring|bar|swatch|none") \
	X(QString, chartGrid, "cells|fraction|none") \
	X(bool, hover, "")

//? Font families: X(Name, "key in the fonts section")
#define THEME_FONT_DSL \
	X(fontFamily, "body") \
	X(monoFamily, "mono") \
	X(valueFamily, "value")

namespace Themes {

struct ThemeData {
	QString title;
	QString systemScheme = QStringLiteral("os");
	QVariantMap fonts;    //? fonts key -> QStringList of candidates
	QVariantMap metrics;
	QVariantMap chrome;
	QVariantMap light;
	QVariantMap dark;
};

struct ParsedTheme {
	bool ok = false;
	ThemeData data;
	QString error;        //? set when the file cannot be used at all
	QStringList notices;  //? values that were ignored or taken from the base
};

QStringList colorNames();
QStringList metricNames();
QStringList chromeNames();
QStringList fontNames();

//* Missing or unusable values come from `base`, each with a notice
ParsedTheme parseTheme(const QByteArray& json, const QString& fileId, const ThemeData& base);

QString resolveThemeId(const QString& stored, const QStringList& known, const QString& fallback);

//* Returns "light" or "dark"; an unknown OS scheme is dark
QString resolveColorScheme(const QString& systemScheme, const QString& preference, Qt::ColorScheme os);

QString pickFontFamily(const QStringList& candidates, const QStringList& available, const QString& fallback);

//* Flat map handed to widgets as `style`
QVariantMap buildTokens(const ThemeData& theme, const QString& scheme, const QStringList& families,
	const QString& systemFamily, const QString& systemMono);

}
