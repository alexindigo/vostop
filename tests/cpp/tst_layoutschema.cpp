#include "LayoutSchema.h"

#include <QJsonArray>
#include <QJsonObject>
#include <QSet>
#include <QtTest>

class LayoutSchemaTest : public QObject {
	Q_OBJECT

private slots:
	void nonObjectNode_data();
	void nonObjectNode();
	void conflictingDiscriminators_data();
	void conflictingDiscriminators();
	void leafDefaults();
	void validScalars_data();
	void validScalars();
	void scalarFallbacks_data();
	void scalarFallbacks();
	void negativeScalars();
	void fractionalScalars();
	void nonArrayChildren_data();
	void nonArrayChildren();
	void nestedChildren();
	void invalidSource_data();
	void invalidSource();
	void unresolvedSource_data();
	void unresolvedSource();
	void emptyNode_data();
	void emptyNode();
	void defaultTreeGolden();
	void sourceTraversal();
	void panelProps();
	void propsMustBeAnObject_data();
	void propsMustBeAnObject();
	void frameTexts();
	void gridColumns_data();
	void gridColumns();
	void pagesNode();
	void pagesDefaults();
	void initialPage_data();
	void initialPage();
	void unusablePages_data();
	void unusablePages();
	void malformedPagesKeepTheirPlace();
	void pageActions();
	void pagesExcludeOtherKinds();
	void sourcesInsidePages();
	void errorDefaults();
	void parsesLayoutFile();
	void rejectsUnusableLayoutFile_data();
	void rejectsUnusableLayoutFile();
};

void LayoutSchemaTest::nonObjectNode_data() {
	QTest::addColumn<QJsonValue>("value");
	QTest::newRow("null") << QJsonValue(QJsonValue::Null);
	QTest::newRow("number") << QJsonValue(42);
	QTest::newRow("string") << QJsonValue(QStringLiteral("CpuCard"));
	QTest::newRow("array") << QJsonValue(QJsonArray{});
	QTest::newRow("boolean") << QJsonValue(true);
}

void LayoutSchemaTest::nonObjectNode() {
	QFETCH(QJsonValue, value);
	const QVariantMap expected{
		{QStringLiteral("_invalid"), true},
		{QStringLiteral("_error"), QStringLiteral("invalid node: not an object")},
		{QStringLiteral("direction"), QStringLiteral("rows")},
		{QStringLiteral("gap"), 0},
		{QStringLiteral("grow"), 1},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0}};
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(value), expected);
}

void LayoutSchemaTest::conflictingDiscriminators_data() {
	QTest::addColumn<QJsonValue>("source");
	QTest::addColumn<QJsonValue>("children");
	QTest::newRow("both-valid") << QJsonValue(QStringLiteral("CpuCard")) << QJsonValue(QJsonArray{});
	QTest::newRow("bad-children") << QJsonValue(QStringLiteral("CpuCard")) << QJsonValue(false);
	QTest::newRow("bad-source") << QJsonValue(7) << QJsonValue(QJsonArray{});
	QTest::newRow("both-malformed") << QJsonValue(QJsonValue::Null) << QJsonValue(7);
	QTest::newRow("both-null") << QJsonValue(QJsonValue::Null) << QJsonValue(QJsonValue::Null);
}

void LayoutSchemaTest::conflictingDiscriminators() {
	QFETCH(QJsonValue, source);
	QFETCH(QJsonValue, children);
	const QJsonObject input{
		{QStringLiteral("source"), source},
		{QStringLiteral("children"), children},
		{QStringLiteral("direction"), QStringLiteral("cols")},
		{QStringLiteral("gap"), 9}};
	const QVariantMap expected{
		{QStringLiteral("_invalid"), true},
		{QStringLiteral("_error"), QStringLiteral("node has both children and source")},
		{QStringLiteral("direction"), QStringLiteral("rows")},
		{QStringLiteral("gap"), 0},
		{QStringLiteral("grow"), 1},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0}};
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(input), expected);
}

void LayoutSchemaTest::leafDefaults() {
	const QJsonObject input{{QStringLiteral("source"), QStringLiteral("CpuCard")}};
	const QVariantMap expected{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("direction"), QStringLiteral("rows")},
		{QStringLiteral("gap"), 0},
		{QStringLiteral("grow"), 1},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0}};
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(input), expected);
}

void LayoutSchemaTest::validScalars_data() {
	QTest::addColumn<QString>("direction");
	QTest::addColumn<int>("grow");
	QTest::newRow("cols") << QStringLiteral("cols") << 3;
	QTest::newRow("rows-zero-grow") << QStringLiteral("rows") << 0;
}

void LayoutSchemaTest::validScalars() {
	QFETCH(QString, direction);
	QFETCH(int, grow);
	const QJsonObject input{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("direction"), direction},
		{QStringLiteral("gap"), 7},
		{QStringLiteral("grow"), grow},
		{QStringLiteral("minWidth"), 123},
		{QStringLiteral("minHeight"), 456}};
	const QVariantMap expected{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("direction"), direction},
		{QStringLiteral("gap"), 7},
		{QStringLiteral("grow"), grow},
		{QStringLiteral("minWidth"), 123},
		{QStringLiteral("minHeight"), 456}};
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(input), expected);
}

void LayoutSchemaTest::scalarFallbacks_data() {
	QTest::addColumn<QJsonValue>("value");
	QTest::newRow("strings-and-wrong-types") << QJsonValue(QJsonObject{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("direction"), true},
		{QStringLiteral("gap"), QStringLiteral("9")},
		{QStringLiteral("grow"), QStringLiteral("3")},
		{QStringLiteral("minWidth"), false},
		{QStringLiteral("minHeight"), QJsonObject{}},
		{QStringLiteral("unknown"), 42}});
	QTest::newRow("unknown-direction") << QJsonValue(QJsonObject{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("direction"), QStringLiteral("grid")},
		{QStringLiteral("gap"), QJsonValue(QJsonValue::Null)},
		{QStringLiteral("grow"), QJsonArray{2}},
		{QStringLiteral("minWidth"), QJsonObject{}},
		{QStringLiteral("minHeight"), QStringLiteral("320")},
		{QStringLiteral("unknown"), QJsonArray{}}});
	QTest::newRow("object-direction") << QJsonValue(QJsonObject{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("direction"), QJsonObject{}},
		{QStringLiteral("gap"), true},
		{QStringLiteral("grow"), false},
		{QStringLiteral("minWidth"), QJsonArray{}},
		{QStringLiteral("minHeight"), QJsonValue(QJsonValue::Null)}});
	QTest::newRow("case-sensitive-direction") << QJsonValue(QJsonObject{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("direction"), QStringLiteral("COLS")},
		{QStringLiteral("gap"), QJsonObject{}},
		{QStringLiteral("grow"), QJsonValue(QJsonValue::Null)},
		{QStringLiteral("minWidth"), QStringLiteral("123")},
		{QStringLiteral("minHeight"), false}});
	QTest::newRow("numeric-direction") << QJsonValue(QJsonObject{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("direction"), 2}});
}

void LayoutSchemaTest::scalarFallbacks() {
	QFETCH(QJsonValue, value);
	const QVariantMap expected{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("direction"), QStringLiteral("rows")},
		{QStringLiteral("gap"), 0},
		{QStringLiteral("grow"), 1},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0}};
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(value), expected);
}

void LayoutSchemaTest::negativeScalars() {
	const QJsonObject input{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("gap"), -4},
		{QStringLiteral("grow"), -3},
		{QStringLiteral("minWidth"), -5},
		{QStringLiteral("minHeight"), -6}};
	const QVariantMap expected{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("direction"), QStringLiteral("rows")},
		{QStringLiteral("gap"), -4},
		{QStringLiteral("grow"), 0},
		{QStringLiteral("minWidth"), -5},
		{QStringLiteral("minHeight"), -6}};
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(input), expected);
}

void LayoutSchemaTest::fractionalScalars() {
	const QJsonObject input{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("gap"), 1.5},
		{QStringLiteral("grow"), 2.5},
		{QStringLiteral("minWidth"), 3.5},
		{QStringLiteral("minHeight"), 4.5}};
	const QVariantMap expected{
		{QStringLiteral("source"), QStringLiteral("CpuCard")},
		{QStringLiteral("direction"), QStringLiteral("rows")},
		{QStringLiteral("gap"), 0},
		{QStringLiteral("grow"), 0},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0}};
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(input), expected);
}

void LayoutSchemaTest::nonArrayChildren_data() {
	QTest::addColumn<QJsonValue>("children");
	QTest::newRow("null") << QJsonValue(QJsonValue::Null);
	QTest::newRow("number") << QJsonValue(2);
	QTest::newRow("string") << QJsonValue(QStringLiteral("CpuCard"));
	QTest::newRow("object") << QJsonValue(QJsonObject{});
	QTest::newRow("boolean") << QJsonValue(true);
}

void LayoutSchemaTest::nonArrayChildren() {
	QFETCH(QJsonValue, children);
	const QJsonObject input{
		{QStringLiteral("children"), children},
		{QStringLiteral("direction"), QStringLiteral("cols")},
		{QStringLiteral("gap"), 9}};
	const QVariantMap expected{
		{QStringLiteral("_invalid"), true},
		{QStringLiteral("_error"), QStringLiteral("children is not an array")},
		{QStringLiteral("direction"), QStringLiteral("rows")},
		{QStringLiteral("gap"), 0},
		{QStringLiteral("grow"), 1},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0}};
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(input), expected);
}

void LayoutSchemaTest::nestedChildren() {
	const QJsonObject input{
		{QStringLiteral("direction"), QStringLiteral("cols")},
		{QStringLiteral("gap"), 8},
		{QStringLiteral("children"), QJsonArray{
			QJsonObject{{QStringLiteral("source"), QStringLiteral("CpuCard")}},
			QJsonObject{{QStringLiteral("children"), QJsonArray{
				QJsonObject{{QStringLiteral("source"), QStringLiteral("MemCard")}},
				7,
				QJsonObject{}}}},
			QJsonObject{{QStringLiteral("children"), QJsonArray{}}}}}};
	const QVariantMap expected{
		{QStringLiteral("direction"), QStringLiteral("cols")},
		{QStringLiteral("gap"), 8},
		{QStringLiteral("grow"), 1},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0},
		{QStringLiteral("children"), QVariantList{
			QVariantMap{
				{QStringLiteral("source"), QStringLiteral("CpuCard")},
				{QStringLiteral("direction"), QStringLiteral("rows")},
				{QStringLiteral("gap"), 0},
				{QStringLiteral("grow"), 1},
				{QStringLiteral("minWidth"), 0},
				{QStringLiteral("minHeight"), 0}},
			QVariantMap{
				{QStringLiteral("direction"), QStringLiteral("rows")},
				{QStringLiteral("gap"), 0},
				{QStringLiteral("grow"), 1},
				{QStringLiteral("minWidth"), 0},
				{QStringLiteral("minHeight"), 0},
				{QStringLiteral("children"), QVariantList{
					QVariantMap{
						{QStringLiteral("source"), QStringLiteral("MemCard")},
						{QStringLiteral("direction"), QStringLiteral("rows")},
						{QStringLiteral("gap"), 0},
						{QStringLiteral("grow"), 1},
						{QStringLiteral("minWidth"), 0},
						{QStringLiteral("minHeight"), 0}},
					QVariantMap{
						{QStringLiteral("_invalid"), true},
						{QStringLiteral("_error"), QStringLiteral("invalid node: not an object")},
						{QStringLiteral("direction"), QStringLiteral("rows")},
						{QStringLiteral("gap"), 0},
						{QStringLiteral("grow"), 1},
						{QStringLiteral("minWidth"), 0},
						{QStringLiteral("minHeight"), 0}},
					QVariantMap{
						{QStringLiteral("_empty"), true},
						{QStringLiteral("direction"), QStringLiteral("rows")},
						{QStringLiteral("gap"), 0},
						{QStringLiteral("grow"), 1},
						{QStringLiteral("minWidth"), 0},
						{QStringLiteral("minHeight"), 0}}}}},
			QVariantMap{
				{QStringLiteral("direction"), QStringLiteral("rows")},
				{QStringLiteral("gap"), 0},
				{QStringLiteral("grow"), 1},
				{QStringLiteral("minWidth"), 0},
				{QStringLiteral("minHeight"), 0},
				{QStringLiteral("children"), QVariantList{}}}}}};
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(input), expected);
}

void LayoutSchemaTest::invalidSource_data() {
	QTest::addColumn<QJsonValue>("source");
	QTest::newRow("empty-string") << QJsonValue(QStringLiteral(""));
	QTest::newRow("null") << QJsonValue(QJsonValue::Null);
	QTest::newRow("number") << QJsonValue(3);
	QTest::newRow("array") << QJsonValue(QJsonArray{});
	QTest::newRow("object") << QJsonValue(QJsonObject{});
	QTest::newRow("boolean") << QJsonValue(false);
}

void LayoutSchemaTest::invalidSource() {
	QFETCH(QJsonValue, source);
	const QJsonObject input{
		{QStringLiteral("source"), source},
		{QStringLiteral("direction"), QStringLiteral("cols")},
		{QStringLiteral("minHeight"), 320}};
	const QVariantMap expected{
		{QStringLiteral("_invalid"), true},
		{QStringLiteral("_error"), QStringLiteral("source is not a string")},
		{QStringLiteral("direction"), QStringLiteral("rows")},
		{QStringLiteral("gap"), 0},
		{QStringLiteral("grow"), 1},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0}};
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(input), expected);
}

void LayoutSchemaTest::unresolvedSource_data() {
	QTest::addColumn<QString>("source");
	QTest::newRow("relative-path") << QStringLiteral("../CpuCard");
	QTest::newRow("absolute-path") << QStringLiteral("/panels/CpuCard.qml");
	QTest::newRow("whitespace") << QStringLiteral(" ");
}

void LayoutSchemaTest::unresolvedSource() {
	QFETCH(QString, source);
	const QJsonObject input{{QStringLiteral("source"), source}};
	const QVariantMap expected{
		{QStringLiteral("source"), source},
		{QStringLiteral("direction"), QStringLiteral("rows")},
		{QStringLiteral("gap"), 0},
		{QStringLiteral("grow"), 1},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0}};
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(input), expected);
}

void LayoutSchemaTest::emptyNode_data() {
	QTest::addColumn<QJsonValue>("value");
	QTest::addColumn<QVariantMap>("expected");
	const QVariantMap defaults{
		{QStringLiteral("_empty"), true},
		{QStringLiteral("direction"), QStringLiteral("rows")},
		{QStringLiteral("gap"), 0},
		{QStringLiteral("grow"), 1},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0}};
	QTest::newRow("empty-object") << QJsonValue(QJsonObject{}) << defaults;
	QTest::newRow("unknown-only") << QJsonValue(QJsonObject{{QStringLiteral("unknown"), true}}) << defaults;
	QTest::newRow("explicit-scalars") << QJsonValue(QJsonObject{
		{QStringLiteral("direction"), QStringLiteral("cols")},
		{QStringLiteral("gap"), 2},
		{QStringLiteral("grow"), 3},
		{QStringLiteral("minWidth"), 4},
		{QStringLiteral("minHeight"), 5}}) << QVariantMap{
		{QStringLiteral("_empty"), true},
		{QStringLiteral("direction"), QStringLiteral("cols")},
		{QStringLiteral("gap"), 2},
		{QStringLiteral("grow"), 3},
		{QStringLiteral("minWidth"), 4},
		{QStringLiteral("minHeight"), 5}};
}

void LayoutSchemaTest::emptyNode() {
	QFETCH(QJsonValue, value);
	QFETCH(QVariantMap, expected);
	QCOMPARE(LayoutSchema::sanitizeLayoutNode(value), expected);
}

void LayoutSchemaTest::defaultTreeGolden() {
	const QVariantMap expected{
		{QStringLiteral("direction"), QStringLiteral("cols")},
		{QStringLiteral("gap"), 8},
		{QStringLiteral("grow"), 1},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0},
		{QStringLiteral("children"), QVariantList{
			QVariantMap{
				{QStringLiteral("direction"), QStringLiteral("rows")},
				{QStringLiteral("gap"), 8},
				{QStringLiteral("grow"), 1},
				{QStringLiteral("minWidth"), 0},
				{QStringLiteral("minHeight"), 0},
				{QStringLiteral("children"), QVariantList{
					QVariantMap{
						{QStringLiteral("source"), QStringLiteral("CpuCard")},
						{QStringLiteral("gap"), 0},
						{QStringLiteral("grow"), 1},
						{QStringLiteral("minWidth"), 0},
						{QStringLiteral("minHeight"), 0}},
					QVariantMap{
						{QStringLiteral("source"), QStringLiteral("MemCard")},
						{QStringLiteral("gap"), 0},
						{QStringLiteral("grow"), 1},
						{QStringLiteral("minWidth"), 0},
						{QStringLiteral("minHeight"), 0}},
					QVariantMap{
						{QStringLiteral("source"), QStringLiteral("DiskCard")},
						{QStringLiteral("gap"), 0},
						{QStringLiteral("grow"), 1},
						{QStringLiteral("minWidth"), 0},
						{QStringLiteral("minHeight"), 0}}}}},
			QVariantMap{
				{QStringLiteral("direction"), QStringLiteral("rows")},
				{QStringLiteral("gap"), 8},
				{QStringLiteral("grow"), 1},
				{QStringLiteral("minWidth"), 0},
				{QStringLiteral("minHeight"), 0},
				{QStringLiteral("children"), QVariantList{
					QVariantMap{
						{QStringLiteral("source"), QStringLiteral("NetCard")},
						{QStringLiteral("gap"), 0},
						{QStringLiteral("grow"), 1},
						{QStringLiteral("minWidth"), 0},
						{QStringLiteral("minHeight"), 0}},
					QVariantMap{
						{QStringLiteral("source"), QStringLiteral("GpuCard")},
						{QStringLiteral("gap"), 0},
						{QStringLiteral("grow"), 1},
						{QStringLiteral("minWidth"), 0},
						{QStringLiteral("minHeight"), 0}},
					QVariantMap{
						{QStringLiteral("source"), QStringLiteral("TempCard")},
						{QStringLiteral("gap"), 0},
						{QStringLiteral("grow"), 1},
						{QStringLiteral("minWidth"), 0},
						{QStringLiteral("minHeight"), 0}}}}},
			QVariantMap{
				{QStringLiteral("source"), QStringLiteral("ProcessList")},
				{QStringLiteral("gap"), 0},
				{QStringLiteral("grow"), 2},
				{QStringLiteral("minWidth"), 0},
				{QStringLiteral("minHeight"), 320}}}}};
	QCOMPARE(LayoutSchema::builtInDefaultTree(), expected);
}

void LayoutSchemaTest::sourceTraversal() {
	const QVariantMap tree{
		{QStringLiteral("children"), QVariantList{
			QVariantMap{{QStringLiteral("source"), QStringLiteral("CpuCard")}},
			QVariantMap{{QStringLiteral("_empty"), true}},
			QVariantMap{{QStringLiteral("children"), QVariantList{
				QVariantMap{{QStringLiteral("source"), QStringLiteral("MemCard")}},
				QVariantMap{
					{QStringLiteral("_invalid"), true},
					{QStringLiteral("_error"), QStringLiteral("invalid node: not an object")}},
				QVariantMap{{QStringLiteral("source"), QStringLiteral("CpuCard")}},
				QVariantMap{}}}},
			QVariantMap{{QStringLiteral("children"), QVariantList{}}},
			QVariantMap{{QStringLiteral("source"), QStringLiteral("GpuCard")}}}}};
	QStringList sources{QStringLiteral("AlreadyPresent")};
	LayoutSchema::collectLayoutSources(tree, &sources);
	const QStringList expected{
		QStringLiteral("AlreadyPresent"), QStringLiteral("CpuCard"),
		QStringLiteral("MemCard"), QStringLiteral("CpuCard"), QStringLiteral("GpuCard")};
	QCOMPARE(sources, expected);
}

namespace {

QVariantMap sanitized(const QByteArray& json) {
	QString error;
	const QVariantMap node = LayoutSchema::parseLayout(json, &error);
	return error.isEmpty() ? node : QVariantMap{{QStringLiteral("parseError"), error}};
}

QVariantMap pageAt(const QVariantMap& node, int index) {
	return node.value(QStringLiteral("pages")).toList().value(index).toMap();
}

}

//? Values stay as the file has them, 0, false, "" and null included
void LayoutSchemaTest::panelProps() {
	const QVariantMap props = sanitized(R"({"source": "Meter",
		"props": {"zero": 0, "off": false, "blank": "", "none": null, "list": ["a", 0]}})")
		.value(QStringLiteral("props")).toMap();
	QCOMPARE(props.size(), 5);
	QCOMPARE(props.value(QStringLiteral("zero")).toInt(), 0);
	QVERIFY(props.value(QStringLiteral("zero")).isValid());
	QCOMPARE(props.value(QStringLiteral("off")), QVariant(false));
	QCOMPARE(props.value(QStringLiteral("blank")), QVariant(QString()));
	QVERIFY(props.contains(QStringLiteral("none")));
	QCOMPARE(props.value(QStringLiteral("list")).toList().size(), 2);
}

void LayoutSchemaTest::propsMustBeAnObject_data() {
	QTest::addColumn<QByteArray>("json");
	QTest::newRow("array") << QByteArray(R"({"source": "Meter", "props": []})");
	QTest::newRow("null") << QByteArray(R"({"source": "Meter", "props": null})");
	QTest::newRow("string") << QByteArray(R"({"source": "Meter", "props": "cpu"})");
}

void LayoutSchemaTest::propsMustBeAnObject() {
	QFETCH(QByteArray, json);
	QCOMPARE(sanitized(json), LayoutSchema::layoutErrorNode(QStringLiteral("props is not an object")));
}

void LayoutSchemaTest::frameTexts() {
	const QVariantMap framed = sanitized(R"({"source": "Meter", "title": "CPU", "icon": "cpu"})");
	QCOMPARE(framed.value(QStringLiteral("title")).toString(), QStringLiteral("CPU"));
	QCOMPARE(framed.value(QStringLiteral("icon")).toString(), QStringLiteral("cpu"));
	const QVariantMap plain = sanitized(R"({"source": "Meter", "title": 5, "icon": ""})");
	QCOMPARE(plain, sanitized(R"({"source": "Meter"})"));
}

void LayoutSchemaTest::gridColumns_data() {
	QTest::addColumn<QByteArray>("json");
	QTest::addColumn<int>("columns");
	QTest::newRow("default") << QByteArray(R"({"direction": "grid", "children": []})") << 3;
	QTest::newRow("given") << QByteArray(R"({"direction": "grid", "maxColumns": 5, "children": []})") << 5;
	QTest::newRow("zero") << QByteArray(R"({"direction": "grid", "maxColumns": 0, "children": []})") << 3;
	QTest::newRow("text") << QByteArray(R"({"direction": "grid", "maxColumns": "2", "children": []})") << 3;
}

void LayoutSchemaTest::gridColumns() {
	QFETCH(QByteArray, json);
	QFETCH(int, columns);
	const QVariantMap node = sanitized(json);
	QCOMPARE(node.value(QStringLiteral("direction")).toString(), QStringLiteral("grid"));
	QCOMPARE(node.value(QStringLiteral("maxColumns")).toInt(), columns);
}

void LayoutSchemaTest::pagesNode() {
	const QVariantMap node = sanitized(R"({"group": "tm", "bar": "none", "pages": [
		{"title": "CPU", "icon": "cpu", "child": {"source": "Meter"}}, {"title": "Later"}]})");
	QCOMPARE(node.value(QStringLiteral("group")).toString(), QStringLiteral("tm"));
	QCOMPARE(node.value(QStringLiteral("bar")).toString(), QStringLiteral("none"));
	QCOMPARE(node.value(QStringLiteral("grow")).toInt(), 1);
	const QVariantMap first{
		{QStringLiteral("title"), QStringLiteral("CPU")},
		{QStringLiteral("icon"), QStringLiteral("cpu")},
		{QStringLiteral("child"), sanitized(R"({"source": "Meter"})")}};
	QCOMPARE(pageAt(node, 0), first);
	QCOMPARE(pageAt(node, 1).value(QStringLiteral("child")).toMap(), sanitized("{}"));
}

void LayoutSchemaTest::initialPage_data() {
	QTest::addColumn<QByteArray>("value");
	QTest::addColumn<QVariant>("kept");
	QTest::newRow("first") << QByteArray("0") << QVariant(0);
	QTest::newRow("last") << QByteArray("1") << QVariant(1);
	QTest::newRow("beyond") << QByteArray("2") << QVariant();
	QTest::newRow("negative") << QByteArray("-1") << QVariant();
	QTest::newRow("fraction") << QByteArray("0.5") << QVariant();
	QTest::newRow("text") << QByteArray("\"1\"") << QVariant();
	QTest::newRow("null") << QByteArray("null") << QVariant();
}

void LayoutSchemaTest::initialPage() {
	QFETCH(QByteArray, value);
	QFETCH(QVariant, kept);
	const QVariantMap node = sanitized(R"({"pages": [{"title": "A"}, {"title": "B"}], "initialIndex": )" + value + "}");
	QCOMPARE(node.value(QStringLiteral("initialIndex")), kept);
	QCOMPARE(node.contains(QStringLiteral("initialIndex")), kept.isValid());
	QCOMPARE(node.value(QStringLiteral("pages")).toList().size(), 2);
}

//? Two unnamed groups must not share their page
void LayoutSchemaTest::pagesDefaults() {
	const QVariantMap node = sanitized(R"({"children": [
		{"pages": [{"title": "A"}], "bar": "left"},
		{"pages": [{"title": "B", "child": {"pages": [{"title": "C"}]}}], "group": 4}]})");
	const QVariantList children = node.value(QStringLiteral("children")).toList();
	const QVariantMap a = children.at(0).toMap();
	const QVariantMap b = children.at(1).toMap();
	const QVariantMap c = pageAt(b, 0).value(QStringLiteral("child")).toMap();
	QCOMPARE(a.value(QStringLiteral("bar")).toString(), QStringLiteral("top"));
	QSet<QString> groups;
	for (const QVariantMap& pages : {a, b, c}) {
		const QString group = pages.value(QStringLiteral("group")).toString();
		QVERIFY(!group.isEmpty());
		groups.insert(group);
	}
	QCOMPARE(groups.size(), 3);
}

void LayoutSchemaTest::unusablePages_data() {
	QTest::addColumn<QByteArray>("json");
	QTest::addColumn<QString>("message");
	QTest::newRow("empty") << QByteArray(R"({"pages": []})") << QStringLiteral("pages is empty");
	QTest::newRow("object") << QByteArray(R"({"pages": {}})") << QStringLiteral("pages is not an array");
}

void LayoutSchemaTest::unusablePages() {
	QFETCH(QByteArray, json);
	QFETCH(QString, message);
	QCOMPARE(sanitized(json), LayoutSchema::layoutErrorNode(message));
}

void LayoutSchemaTest::malformedPagesKeepTheirPlace() {
	const QVariantMap node = sanitized(R"({"pages": [7, {"child": {"source": "Meter"}}, {"title": "Good"},
		{"title": "Bad child", "child": 3}]})");
	QCOMPARE(node.value(QStringLiteral("pages")).toList().size(), 4);
	QCOMPARE(pageAt(node, 0).value(QStringLiteral("title")).toString(), QStringLiteral("Page 1"));
	QCOMPARE(pageAt(node, 0).value(QStringLiteral("child")).toMap(),
		LayoutSchema::layoutErrorNode(QStringLiteral("page is not an object")));
	QCOMPARE(pageAt(node, 1).value(QStringLiteral("child")).toMap(),
		LayoutSchema::layoutErrorNode(QStringLiteral("page has no title")));
	QCOMPARE(pageAt(node, 2).value(QStringLiteral("title")).toString(), QStringLiteral("Good"));
	QCOMPARE(pageAt(node, 3).value(QStringLiteral("child")).toMap(),
		LayoutSchema::layoutErrorNode(QStringLiteral("invalid node: not an object")));
}

void LayoutSchemaTest::pageActions() {
	const QVariantMap node = sanitized(R"({"pages": [
		{"title": "A", "onSelect": {"action": "proc.sort", "arg": "memory"}},
		{"title": "B", "onSelect": {"action": "proc.view", "arg": false}},
		{"title": "C", "onSelect": {"action": "app.preferences"}},
		{"title": "D", "onSelect": "proc.sort"},
		{"title": "E", "onSelect": {"arg": 1}}]})");
	const auto action = [&node](int index) { return pageAt(node, index).value(QStringLiteral("onSelect")).toMap(); };
	QCOMPARE(action(0).value(QStringLiteral("action")).toString(), QStringLiteral("proc.sort"));
	QCOMPARE(action(0).value(QStringLiteral("arg")).toString(), QStringLiteral("memory"));
	QCOMPARE(action(1).value(QStringLiteral("arg")), QVariant(false));
	QVERIFY(!action(2).contains(QStringLiteral("arg")));
	QVERIFY(!pageAt(node, 3).contains(QStringLiteral("onSelect")));
	QVERIFY(!pageAt(node, 4).contains(QStringLiteral("onSelect")));
}

void LayoutSchemaTest::pagesExcludeOtherKinds() {
	const QVariantMap expected = LayoutSchema::layoutErrorNode(
		QStringLiteral("node has pages together with children or source"));
	QCOMPARE(sanitized(R"({"pages": [{"title": "A"}], "source": "Meter"})"), expected);
	QCOMPARE(sanitized(R"({"pages": [{"title": "A"}], "children": []})"), expected);
}

void LayoutSchemaTest::sourcesInsidePages() {
	QStringList sources;
	LayoutSchema::collectLayoutSources(sanitized(R"({"children": [{"source": "Heading"}, {"pages": [
		{"title": "A", "child": {"source": "Meter"}}, {"title": "B"},
		{"title": "C", "child": {"children": [{"source": "History"}]}}]}]})"), &sources);
	QCOMPARE(sources, QStringList({QStringLiteral("Heading"), QStringLiteral("Meter"), QStringLiteral("History")}));
}

void LayoutSchemaTest::errorDefaults() {
	const QVariantMap expected{
		{QStringLiteral("_invalid"), true},
		{QStringLiteral("_error"), QStringLiteral("custom diagnostic")},
		{QStringLiteral("direction"), QStringLiteral("rows")},
		{QStringLiteral("gap"), 0},
		{QStringLiteral("grow"), 1},
		{QStringLiteral("minWidth"), 0},
		{QStringLiteral("minHeight"), 0}};
	QCOMPARE(LayoutSchema::layoutErrorNode(QStringLiteral("custom diagnostic")), expected);
}

void LayoutSchemaTest::parsesLayoutFile() {
	QString error;
	const QVariantMap tree = LayoutSchema::parseLayout(R"({"source": "CpuCard", "grow": 2})", &error);
	QCOMPARE(error, QString());
	QCOMPARE(tree, LayoutSchema::sanitizeLayoutNode(QJsonObject{
		{QStringLiteral("source"), QStringLiteral("CpuCard")}, {QStringLiteral("grow"), 2}}));
}

void LayoutSchemaTest::rejectsUnusableLayoutFile_data() {
	QTest::addColumn<QByteArray>("json");
	QTest::newRow("empty") << QByteArray();
	QTest::newRow("truncated") << QByteArray("{\"source\": ");
	QTest::newRow("array") << QByteArray("[]");
}

void LayoutSchemaTest::rejectsUnusableLayoutFile() {
	QFETCH(QByteArray, json);
	QString error;
	QCOMPARE(LayoutSchema::parseLayout(json, &error), QVariantMap());
	QVERIFY(!error.isEmpty());
}

QTEST_APPLESS_MAIN(LayoutSchemaTest)

#include "tst_layoutschema.moc"
