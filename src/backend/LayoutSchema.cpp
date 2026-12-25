#include "LayoutSchema.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QLoggingCategory>

Q_LOGGING_CATEGORY(vostopLayout, "vostop.layout")

namespace LayoutSchema {

namespace {

constexpr int kDefaultGridColumns = 3;

QVariantMap sanitizeNodeAt(const QJsonValue& value, const QString& path);

//? Where a node sits in the file, "0.2" for the third child of the first
QString childPath(const QString& path, qsizetype index) {
	return path.isEmpty() ? QString::number(index) : QStringLiteral("%1.%2").arg(path).arg(index);
}

//? Copies an optional text key; anything but a filled string is left out
void copyText(const QJsonObject& obj, const QString& key, QVariantMap* out) {
	if (!obj.contains(key))
		return;
	const QString text = obj.value(key).toString();
	if (text.isEmpty())
		qCWarning(vostopLayout) << "ignored" << key << "that is not a text";
	else
		out->insert(key, text);
}

//? The page to start on, counted from 0. Left out unless there is such a page,
//? which means the first one
void copyInitialIndex(const QJsonObject& obj, qsizetype pageCount, QVariantMap* out) {
	const QString key = QStringLiteral("initialIndex");
	if (!obj.contains(key))
		return;
	const int index = obj.value(key).toInt(-1);
	if (index < 0 || index >= pageCount)
		qCWarning(vostopLayout) << "ignored" << key << "that is not the place of a page";
	else
		out->insert(key, index);
}

//? {"action", "arg"?} of a page. `arg` stays absent unless the file has it,
//? so 0, false and "" reach the action
QVariantMap sanitizeAction(const QJsonValue& value) {
	const QJsonObject obj = value.toObject();
	const QString action = obj.value(QStringLiteral("action")).toString();
	if (action.isEmpty()) {
		qCWarning(vostopLayout) << "ignored onSelect without an action name";
		return {};
	}
	QVariantMap out{{QStringLiteral("action"), action}};
	if (obj.contains(QStringLiteral("arg")))
		out.insert(QStringLiteral("arg"), obj.value(QStringLiteral("arg")).toVariant());
	return out;
}

//? A malformed page keeps its place and shows the error, so the other pages
//? stay reachable
QVariantMap sanitizePage(const QJsonValue& value, qsizetype index, const QString& path) {
	const QJsonObject obj = value.toObject();
	const QString title = obj.value(QStringLiteral("title")).toString();
	QVariantMap out;
	if (!value.isObject() || title.isEmpty()) {
		out[QStringLiteral("title")] = QStringLiteral("Page %1").arg(index + 1);
		out[QStringLiteral("child")] = layoutErrorNode(value.isObject()
			? QStringLiteral("page has no title") : QStringLiteral("page is not an object"));
		return out;
	}
	out[QStringLiteral("title")] = title;
	copyText(obj, QStringLiteral("icon"), &out);
	if (obj.contains(QStringLiteral("onSelect"))) {
		const QVariantMap action = sanitizeAction(obj.value(QStringLiteral("onSelect")));
		if (!action.isEmpty())
			out[QStringLiteral("onSelect")] = action;
	}
	//? Without a child the page is an empty box
	out[QStringLiteral("child")] = sanitizeNodeAt(obj.value(QStringLiteral("child")).isUndefined()
		? QJsonValue(QJsonObject{}) : obj.value(QStringLiteral("child")), childPath(path, index));
	return out;
}

}

QVariantMap layoutErrorNode(const QString& message) {
	QVariantMap m;
	m[QStringLiteral("_invalid")] = true;
	m[QStringLiteral("_error")] = message;
	//? Same default field set a sanitized node carries, so the QML delegate
	//? treats an invalid node like a default panel slot - otherwise nested
	//? error tiles get fillWidth: false + preferredWidth: 0 and collapse to
	//? zero size (invisible)
	m[QStringLiteral("direction")] = QStringLiteral("rows");
	m[QStringLiteral("gap")] = 0;
	m[QStringLiteral("grow")] = 1;
	m[QStringLiteral("minWidth")] = 0;
	m[QStringLiteral("minHeight")] = 0;
	return m;
}

QVariantMap sanitizeLayoutNode(const QJsonValue& value) {
	return sanitizeNodeAt(value, QString());
}

namespace {

QVariantMap sanitizeNodeAt(const QJsonValue& value, const QString& path) {
	if (!value.isObject())
		return layoutErrorNode(QStringLiteral("invalid node: not an object"));

	const QJsonObject obj = value.toObject();
	const bool hasChildren = obj.contains(QStringLiteral("children"));
	const bool hasSource = obj.contains(QStringLiteral("source"));
	const bool hasPages = obj.contains(QStringLiteral("pages"));

	//? A node is one kind of thing; anything else -> error tile
	if (hasPages && (hasChildren || hasSource))
		return layoutErrorNode(QStringLiteral("node has pages together with children or source"));
	if (hasChildren && hasSource)
		return layoutErrorNode(QStringLiteral("node has both children and source"));

	QVariantMap out;

	//? Unknown keys ignored; direction default "rows". A grid needs children
	QString dir = QStringLiteral("rows");
	if (obj.contains(QStringLiteral("direction")) && obj.value(QStringLiteral("direction")).isString()) {
		const QString d = obj.value(QStringLiteral("direction")).toString();
		if (d == QStringLiteral("rows") || d == QStringLiteral("cols") || (d == QStringLiteral("grid") && hasChildren))
			dir = d;
	}
	out[QStringLiteral("direction")] = dir;
	if (dir == QStringLiteral("grid")) {
		const int columns = obj.value(QStringLiteral("maxColumns")).toInt(kDefaultGridColumns);
		out[QStringLiteral("maxColumns")] = columns > 0 ? columns : kDefaultGridColumns;
	}

	int gap = 0;
	if (obj.contains(QStringLiteral("gap")) && obj.value(QStringLiteral("gap")).isDouble())
		gap = obj.value(QStringLiteral("gap")).toInt();
	out[QStringLiteral("gap")] = gap;

	//? grow default 1 (panels fill by default); negative clamps to 0
	int grow = 1;
	if (obj.contains(QStringLiteral("grow")) && obj.value(QStringLiteral("grow")).isDouble()) {
		grow = obj.value(QStringLiteral("grow")).toInt();
		if (grow < 0)
			grow = 0;
	}
	out[QStringLiteral("grow")] = grow;

	int minW = 0;
	int minH = 0;
	if (obj.contains(QStringLiteral("minWidth")) && obj.value(QStringLiteral("minWidth")).isDouble())
		minW = obj.value(QStringLiteral("minWidth")).toInt();
	if (obj.contains(QStringLiteral("minHeight")) && obj.value(QStringLiteral("minHeight")).isDouble())
		minH = obj.value(QStringLiteral("minHeight")).toInt();
	out[QStringLiteral("minWidth")] = minW;
	out[QStringLiteral("minHeight")] = minH;

	if (hasChildren) {
		const QJsonValue childrenVal = obj.value(QStringLiteral("children"));
		if (!childrenVal.isArray())
			return layoutErrorNode(QStringLiteral("children is not an array"));
		const QJsonArray arr = childrenVal.toArray();
		QVariantList childrenOut;
		childrenOut.reserve(arr.size());
		for (qsizetype i = 0; i < arr.size(); ++i)
			childrenOut.append(sanitizeNodeAt(arr.at(i), childPath(path, i)));
		out[QStringLiteral("children")] = childrenOut;
		return out;
	}
	if (hasPages) {
		const QJsonValue pagesVal = obj.value(QStringLiteral("pages"));
		if (!pagesVal.isArray())
			return layoutErrorNode(QStringLiteral("pages is not an array"));
		const QJsonArray arr = pagesVal.toArray();
		if (arr.isEmpty())
			return layoutErrorNode(QStringLiteral("pages is empty"));
		QVariantList pagesOut;
		pagesOut.reserve(arr.size());
		for (qsizetype i = 0; i < arr.size(); ++i)
			pagesOut.append(sanitizePage(arr.at(i), i, path));
		out[QStringLiteral("pages")] = pagesOut;
		copyText(obj, QStringLiteral("group"), &out);
		//? Unnamed groups are told apart by their place in the file
		if (!out.contains(QStringLiteral("group")))
			out[QStringLiteral("group")] = QStringLiteral("pages:") + path;
		copyInitialIndex(obj, arr.size(), &out);
		out[QStringLiteral("bar")] = obj.value(QStringLiteral("bar")).toString() == QStringLiteral("none")
			? QStringLiteral("none") : QStringLiteral("top");
		return out;
	}
	if (hasSource) {
		const QJsonValue srcVal = obj.value(QStringLiteral("source"));
		if (!srcVal.isString() || srcVal.toString().isEmpty())
			return layoutErrorNode(QStringLiteral("source is not a string"));
		out[QStringLiteral("source")] = srcVal.toString();
		if (obj.contains(QStringLiteral("props"))) {
			if (!obj.value(QStringLiteral("props")).isObject())
				return layoutErrorNode(QStringLiteral("props is not an object"));
			out[QStringLiteral("props")] = obj.value(QStringLiteral("props")).toObject().toVariantMap();
		}
		copyText(obj, QStringLiteral("title"), &out);
		copyText(obj, QStringLiteral("icon"), &out);
		return out;
	}
	//? Neither: renders as an empty gapless box
	out[QStringLiteral("_empty")] = true;
	return out;
}

}

//? Interim default = today's arrangement (design spec section 2 example):
//? two card rows over the full-width process list with its 320px minimum.
QVariantMap builtInDefaultTree() {
	auto leaf = [](const QString& source) {
		QVariantMap m;
		m[QStringLiteral("source")] = source;
		m[QStringLiteral("gap")] = 0;
		m[QStringLiteral("grow")] = 1;
		m[QStringLiteral("minWidth")] = 0;
		m[QStringLiteral("minHeight")] = 0;
		return m;
	};
	auto row = [](const QVariantList& children) {
		QVariantMap m;
		m[QStringLiteral("direction")] = QStringLiteral("rows");
		m[QStringLiteral("gap")] = 8;
		m[QStringLiteral("grow")] = 1;
		m[QStringLiteral("minWidth")] = 0;
		m[QStringLiteral("minHeight")] = 0;
		m[QStringLiteral("children")] = children;
		return m;
	};

	QVariantMap top;
	top[QStringLiteral("direction")] = QStringLiteral("cols");
	top[QStringLiteral("gap")] = 8;
	top[QStringLiteral("grow")] = 1;
	top[QStringLiteral("minWidth")] = 0;
	top[QStringLiteral("minHeight")] = 0;

	QVariantMap proc = leaf(QStringLiteral("ProcessList"));
	proc[QStringLiteral("grow")] = 2;
	proc[QStringLiteral("minHeight")] = 320;

	top[QStringLiteral("children")] = QVariantList{
		row(QVariantList{leaf(QStringLiteral("CpuCard")), leaf(QStringLiteral("MemCard")), leaf(QStringLiteral("DiskCard"))}),
		row(QVariantList{leaf(QStringLiteral("NetCard")), leaf(QStringLiteral("GpuCard")), leaf(QStringLiteral("TempCard"))}),
		proc};
	return top;
}

void collectLayoutSources(const QVariantMap& node, QStringList* out) {
	if (node.contains(QStringLiteral("source"))) {
		out->append(node.value(QStringLiteral("source")).toString());
		return;
	}
	const QVariantList children = node.value(QStringLiteral("children")).toList();
	for (const QVariant& child : children)
		collectLayoutSources(child.toMap(), out);
	const QVariantList pages = node.value(QStringLiteral("pages")).toList();
	for (const QVariant& page : pages)
		collectLayoutSources(page.toMap().value(QStringLiteral("child")).toMap(), out);
}

QVariantMap parseLayout(const QByteArray& json, QString* error) {
	QJsonParseError parseError;
	const QJsonDocument document = QJsonDocument::fromJson(json, &parseError);
	if (parseError.error != QJsonParseError::NoError) {
		*error = QStringLiteral("not valid JSON at byte %1: %2").arg(parseError.offset).arg(parseError.errorString());
		return {};
	}
	if (!document.isObject()) {
		*error = QStringLiteral("not a JSON object");
		return {};
	}
	return sanitizeLayoutNode(document.object());
}

}
