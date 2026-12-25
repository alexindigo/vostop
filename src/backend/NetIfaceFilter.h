/*
 * vostop - the network interfaces worth showing: connected, with an address,
 * not loopback, and not docker's default bridge range unless asked for. The
 * one place for this rule. The source model resets on every tick, so rows are
 * offered as a list with a count: views keep their items while the count
 * stays the same.
 */
#pragma once

#include <QAbstractItemModel>
#include <QObject>
#include <QPointer>
#include <QVariantList>
#include <QVariantMap>
#include <QtQmlIntegration/qqmlintegration.h>

class NetIfaceFilter : public QObject {
	Q_OBJECT
	QML_ELEMENT
	//? A model with the roles of Top's NetIfacesModel
	Q_PROPERTY(QAbstractItemModel* sourceModel READ sourceModel WRITE setSourceModel NOTIFY sourceModelChanged FINAL)
	Q_PROPERTY(bool hideDocker READ hideDocker WRITE setHideDocker NOTIFY hideDockerChanged FINAL)
	//? One map per interface: the source roles by name, and "address"
	Q_PROPERTY(QVariantList rows READ rows NOTIFY rowsChanged FINAL)
	Q_PROPERTY(int count READ count NOTIFY countChanged FINAL)
	//? Bytes over all shown interfaces
	Q_PROPERTY(double downTotal READ downTotal NOTIFY rowsChanged FINAL)
	Q_PROPERTY(double upTotal READ upTotal NOTIFY rowsChanged FINAL)

public:
	explicit NetIfaceFilter(QObject* parent = nullptr);

	QAbstractItemModel* sourceModel() const { return m_source; }
	void setSourceModel(QAbstractItemModel* model);
	bool hideDocker() const { return m_hideDocker; }
	void setHideDocker(bool hide);

	QVariantList rows() const { return m_rows; }
	int count() const { return static_cast<int>(m_rows.size()); }
	double downTotal() const { return sum(QStringLiteral("downTotal")); }
	double upTotal() const { return sum(QStringLiteral("upTotal")); }

	static bool isActive(const QVariantMap& row, bool hideDocker);
	//* IPv4 when there is one, else IPv6
	static QString displayAddress(const QVariantMap& row);

signals:
	void sourceModelChanged();
	void hideDockerChanged();
	void rowsChanged();
	void countChanged();

private:
	void rebuild();
	double sum(const QString& role) const;

	QPointer<QAbstractItemModel> m_source;
	bool m_hideDocker = true;
	QVariantList m_rows;
};
