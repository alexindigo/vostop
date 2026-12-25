//? Which interfaces are shown, over a model with the roles Top uses
#include "NetIfaceFilter.h"

#include <QSignalSpy>
#include <QStandardItemModel>
#include <QtTest>

namespace {

enum Role { Name = Qt::UserRole + 1, Ipv4, Ipv6, Connected, DownTotal, UpTotal };

struct Iface {
	QString name;
	QString ipv4;
	QString ipv6;
	bool connected = true;
	double down = 0;
	double up = 0;
};

class IfaceModel : public QStandardItemModel {
public:
	IfaceModel() {
		setItemRoleNames({{Name, "name"}, {Ipv4, "ipv4"}, {Ipv6, "ipv6"}, {Connected, "connected"},
			{DownTotal, "downTotal"}, {UpTotal, "upTotal"}});
	}

	void add(const Iface& iface) {
		auto* item = new QStandardItem;
		item->setData(iface.name, Name);
		item->setData(iface.ipv4, Ipv4);
		item->setData(iface.ipv6, Ipv6);
		item->setData(iface.connected, Connected);
		item->setData(iface.down, DownTotal);
		item->setData(iface.up, UpTotal);
		appendRow(item);
	}
};

QStringList names(const NetIfaceFilter& filter) {
	QStringList result;
	const QVariantList rows = filter.rows();
	for (const QVariant& row : rows)
		result.append(row.toMap().value(QStringLiteral("name")).toString());
	return result;
}

}

class NetIfaceFilterTest : public QObject {
	Q_OBJECT

private slots:
	void rule_data();
	void rule();
	void rowsCarryRolesAndAddress();
	void dockerFollowsTheSetting();
	void followsTheModel();
	void equalResetIsSilent();
	void sourceCanGoAway();
};

void NetIfaceFilterTest::rule_data() {
	QTest::addColumn<QString>("name");
	QTest::addColumn<QString>("ipv4");
	QTest::addColumn<QString>("ipv6");
	QTest::addColumn<bool>("connected");
	QTest::addColumn<bool>("hideDocker");
	QTest::addColumn<bool>("shown");
	const QString none;
	QTest::newRow("ipv4") << "wlan0" << "192.168.1.42" << none << true << true << true;
	QTest::newRow("ipv6 only") << "wg0" << none << "fd00::2" << true << true << true;
	QTest::newRow("down") << "wlan0" << "192.168.1.42" << none << false << true << false;
	QTest::newRow("no address") << "veth1" << none << none << true << true << false;
	QTest::newRow("loopback") << "lo" << "127.0.0.1" << "::1" << true << true << false;
	QTest::newRow("docker hidden") << "docker0" << "172.17.0.1" << none << true << true << false;
	QTest::newRow("docker shown") << "docker0" << "172.17.0.1" << none << true << false << true;
	QTest::newRow("other private range") << "br0" << "172.170.0.1" << none << true << true << true;
}

void NetIfaceFilterTest::rule() {
	QFETCH(QString, name);
	QFETCH(QString, ipv4);
	QFETCH(QString, ipv6);
	QFETCH(bool, connected);
	QFETCH(bool, hideDocker);
	QFETCH(bool, shown);
	IfaceModel model;
	model.add({name, ipv4, ipv6, connected});
	NetIfaceFilter filter;
	filter.setHideDocker(hideDocker);
	filter.setSourceModel(&model);
	QCOMPARE(filter.count(), shown ? 1 : 0);
}

void NetIfaceFilterTest::rowsCarryRolesAndAddress() {
	IfaceModel model;
	model.add({QStringLiteral("a"), QStringLiteral("10.0.0.1"), QStringLiteral("fd00::1"), true, 100, 10});
	model.add({QStringLiteral("lo"), QStringLiteral("127.0.0.1"), QString(), true, 5000, 5000});
	model.add({QStringLiteral("b"), QString(), QStringLiteral("fd00::2"), true, 20, 2});
	NetIfaceFilter filter;
	filter.setSourceModel(&model);
	QCOMPARE(names(filter), QStringList({QStringLiteral("a"), QStringLiteral("b")}));
	QCOMPARE(filter.rows().at(0).toMap().value(QStringLiteral("address")).toString(), QStringLiteral("10.0.0.1"));
	QCOMPARE(filter.rows().at(1).toMap().value(QStringLiteral("address")).toString(), QStringLiteral("fd00::2"));
	QCOMPARE(filter.downTotal(), 120.0);
	QCOMPARE(filter.upTotal(), 12.0);
}

void NetIfaceFilterTest::dockerFollowsTheSetting() {
	IfaceModel model;
	model.add({QStringLiteral("docker0"), QStringLiteral("172.17.0.1"), QString()});
	NetIfaceFilter filter;
	filter.setSourceModel(&model);
	QCOMPARE(filter.count(), 0);
	QSignalSpy count(&filter, &NetIfaceFilter::countChanged);
	filter.setHideDocker(false);
	QCOMPARE(filter.count(), 1);
	QCOMPARE(count.size(), 1);
	filter.setHideDocker(true);
	QCOMPARE(filter.count(), 0);
}

void NetIfaceFilterTest::followsTheModel() {
	IfaceModel model;
	model.add({QStringLiteral("a"), QStringLiteral("10.0.0.1"), QString()});
	NetIfaceFilter filter;
	filter.setSourceModel(&model);
	QSignalSpy rows(&filter, &NetIfaceFilter::rowsChanged);
	QSignalSpy count(&filter, &NetIfaceFilter::countChanged);

	//? New values keep the count, so views keep their items
	model.item(0)->setData(42.0, DownTotal);
	QCOMPARE(filter.downTotal(), 42.0);
	QVERIFY(!rows.isEmpty());
	QCOMPARE(count.size(), 0);

	model.add({QStringLiteral("b"), QStringLiteral("10.0.0.2"), QString()});
	QCOMPARE(names(filter), QStringList({QStringLiteral("a"), QStringLiteral("b")}));
	model.item(0)->setData(false, Connected);
	QCOMPARE(names(filter), QStringList({QStringLiteral("b")}));
	model.removeRow(1);
	QCOMPARE(filter.count(), 0);
}

void NetIfaceFilterTest::equalResetIsSilent() {
	class Resetting : public IfaceModel {
	public:
		void reset() { beginResetModel(); endResetModel(); }
	} model;
	model.add({QStringLiteral("a"), QStringLiteral("10.0.0.1"), QString()});
	NetIfaceFilter filter;
	filter.setSourceModel(&model);
	QSignalSpy rows(&filter, &NetIfaceFilter::rowsChanged);
	model.reset();
	QCOMPARE(rows.size(), 0);
	QCOMPARE(filter.count(), 1);
}

void NetIfaceFilterTest::sourceCanGoAway() {
	IfaceModel model;
	model.add({QStringLiteral("a"), QStringLiteral("10.0.0.1"), QString()});
	NetIfaceFilter filter;
	filter.setSourceModel(&model);
	filter.setSourceModel(nullptr);
	QCOMPARE(filter.count(), 0);
	model.item(0)->setData(1.0, DownTotal);
	QCOMPARE(filter.count(), 0);
}

QTEST_GUILESS_MAIN(NetIfaceFilterTest)

#include "tst_netifacefilter.moc"
