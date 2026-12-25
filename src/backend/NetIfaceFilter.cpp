/*
 * vostop - shown network interfaces (implementation).
 */
#include "NetIfaceFilter.h"

NetIfaceFilter::NetIfaceFilter(QObject* parent) : QObject(parent) {}

void NetIfaceFilter::setSourceModel(QAbstractItemModel* model) {
	if (m_source == model)
		return;
	if (m_source)
		disconnect(m_source, nullptr, this, nullptr);
	m_source = model;
	if (model) {
		connect(model, &QAbstractItemModel::modelReset, this, &NetIfaceFilter::rebuild);
		connect(model, &QAbstractItemModel::rowsInserted, this, &NetIfaceFilter::rebuild);
		connect(model, &QAbstractItemModel::rowsRemoved, this, &NetIfaceFilter::rebuild);
		connect(model, &QAbstractItemModel::dataChanged, this, &NetIfaceFilter::rebuild);
		connect(model, &QAbstractItemModel::layoutChanged, this, &NetIfaceFilter::rebuild);
	}
	emit sourceModelChanged();
	rebuild();
}

void NetIfaceFilter::setHideDocker(bool hide) {
	if (m_hideDocker == hide)
		return;
	m_hideDocker = hide;
	emit hideDockerChanged();
	rebuild();
}

bool NetIfaceFilter::isActive(const QVariantMap& row, bool hideDocker) {
	return row.value(QStringLiteral("connected")).toBool()
		&& !displayAddress(row).isEmpty()
		&& row.value(QStringLiteral("name")).toString() != QStringLiteral("lo")
		&& !(hideDocker && row.value(QStringLiteral("ipv4")).toString().startsWith(QStringLiteral("172.17.")));
}

QString NetIfaceFilter::displayAddress(const QVariantMap& row) {
	const QString ipv4 = row.value(QStringLiteral("ipv4")).toString();
	return ipv4.isEmpty() ? row.value(QStringLiteral("ipv6")).toString() : ipv4;
}

double NetIfaceFilter::sum(const QString& role) const {
	double total = 0;
	for (const QVariant& row : m_rows)
		total += row.toMap().value(role).toDouble();
	return total;
}

void NetIfaceFilter::rebuild() {
	QVariantList next;
	if (m_source) {
		const QHash<int, QByteArray> roles = m_source->roleNames();
		for (int i = 0; i < m_source->rowCount(); ++i) {
			const QModelIndex index = m_source->index(i, 0);
			QVariantMap row;
			for (auto role = roles.cbegin(); role != roles.cend(); ++role)
				row.insert(QString::fromUtf8(role.value()), index.data(role.key()));
			if (!isActive(row, m_hideDocker))
				continue;
			row.insert(QStringLiteral("address"), displayAddress(row));
			next.append(row);
		}
	}
	if (m_rows == next)
		return;
	const qsizetype previousCount = m_rows.size();
	m_rows = next;
	emit rowsChanged();
	if (previousCount != m_rows.size())
		emit countChanged();
}
