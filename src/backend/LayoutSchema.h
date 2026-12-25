#pragma once

#include <QByteArray>
#include <QJsonValue>
#include <QStringList>
#include <QVariantMap>

//? A node is one of: children (container), source (panel), pages (one page at
//? a time) or nothing (empty box). The sanitized form carries direction, gap,
//? grow, minWidth and minHeight, plus
//?   grid container  maxColumns
//?   panel           props, title, icon when the file has them
//?   pages           group (always set), bar "top"|"none", and
//?                   [{title, child, icon?, onSelect? {action, arg?}}]
//? An unusable node becomes an error node in its place.
namespace LayoutSchema {

QVariantMap layoutErrorNode(const QString& message);
QVariantMap sanitizeLayoutNode(const QJsonValue& value);
QVariantMap builtInDefaultTree();
void collectLayoutSources(const QVariantMap& node, QStringList* out);

//* Sanitized tree of a layout file, or an empty map with `error` set
QVariantMap parseLayout(const QByteArray& json, QString* error);

}
