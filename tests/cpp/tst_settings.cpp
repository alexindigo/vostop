//? Stored settings: accepted values, the state right after startup, and changes
#include "../PrivateConfig.h"
#include "Settings.h"
#include "SettingsValues.h"

#include <topqml/TopConfig.h>

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QProcessEnvironment>
#include <QSettings>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>

#include <limits>

namespace {

//? Set only for the new processes that check a startup
constexpr const char* kStartupConfig = "VOSTOP_TEST_STARTUP_CONFIG";
constexpr const char* kExpectedPoll = "VOSTOP_TEST_EXPECTED_POLL";

QByteArray load(const QString& path) {
	QFile file(path);
	return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

QString settingsFile(const QTemporaryDir& config) {
	return config.filePath(QStringLiteral("vostop/vostop.conf"));
}

//? Settings are read once per process, so each startup needs its own. Returns
//? the output of a failed check, or an empty text
QString checkStartup(const QTemporaryDir& config, const QString& check, int expectedPoll = 1000) {
	QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
	environment.insert(QLatin1String(kStartupConfig), config.path());
	environment.insert(QLatin1String(kExpectedPoll), QString::number(expectedPoll));
	QProcess child;
	child.setProcessChannelMode(QProcess::MergedChannels);
	child.setProcessEnvironment(environment);
	child.start(QCoreApplication::applicationFilePath(), {check});
	if (!child.waitForFinished())
		return QStringLiteral("%1 did not finish: %2").arg(check, child.errorString());
	if (child.exitStatus() == QProcess::NormalExit && child.exitCode() == 0)
		return {};
	return QStringLiteral("%1 failed: %2").arg(check, QString::fromLocal8Bit(child.readAll()));
}

}

//? Runs in a new process, after main() loaded the settings. No QML engine and
//? no collector exists there
class StartupChecks : public QObject {
	Q_OBJECT

private slots:
	void storedValues();
	void damagedValues();
	void storageFailure();
};

void StartupChecks::storedValues() {
	const Settings* settings = Settings::instance();
	const TopConfig* top = TopConfig::instance();
	QCOMPARE(settings->pollIntervalMs(), qEnvironmentVariableIntValue(kExpectedPoll));
	QVERIFY(!settings->showSwap());
	QVERIFY(!settings->procIoReads());
	QVERIFY(settings->checkTemp());
	QVERIFY(settings->showDisks());
	QVERIFY(!settings->showBattery());
	QCOMPARE(settings->netIface(), QString());
	QCOMPARE(settings->procFilter(), QStringLiteral("browser"));
#define X(type, Name, key, def) QCOMPARE(top->Name(), settings->Name());
	SETTINGS_DSL
#undef X

	QVERIFY(!settings->netHideDocker());
	QVERIFY(!settings->uiProcSortDescending());
	QCOMPARE(settings->uiThemeId(), QStringLiteral("future-theme"));
	QCOMPARE(settings->uiColorScheme(), QStringLiteral("system"));
	QCOMPARE(settings->uiLayoutId(), QStringLiteral("auto"));
	QCOMPARE(settings->storageError(), QString());

	//? Unknown keys stay in the file, but are not settings
	QCOMPARE(Settings::getS(QStringLiteral("future_setting")), QString());
	QCOMPARE(QSettings().value(QStringLiteral("future_setting")).toString(), QStringLiteral("keep me"));
}

void StartupChecks::damagedValues() {
	const Settings* settings = Settings::instance();
	const TopConfig* top = TopConfig::instance();
#define X(type, Name, key, def) QCOMPARE(settings->Name(), type(def));
	SETTINGS_DSL
	UI_SETTINGS_DSL
#undef X
#define X(type, Name, key, def) QCOMPARE(top->Name(), type(def));
	SETTINGS_DSL
#undef X
}

//? A file is in the place of the settings folder, until the test removes it
void StartupChecks::storageFailure() {
	Settings* settings = Settings::instance();
	QCOMPARE(settings->storageError(), QString());
	QSignalSpy errorChanged(settings, &Settings::storageErrorChanged);
	settings->set_showSwap(false);
	QCOMPARE(errorChanged.size(), 1);
	QVERIFY(settings->storageError().contains(QStringLiteral("vostop.conf")));
	//? The choice still applies to this run
	QVERIFY(!settings->showSwap());
	QVERIFY(!TopConfig::instance()->showSwap());

	settings->set_uiThemeId(QStringLiteral("classic"));
	QCOMPARE(settings->uiThemeId(), QStringLiteral("classic"));
	QCOMPARE(errorChanged.size(), 1);

	QVERIFY(QFile::remove(qEnvironmentVariable(kStartupConfig) + QStringLiteral("/vostop")));
	settings->set_uiThemeId(QStringLiteral("graphite"));
	QCOMPARE(settings->storageError(), QString());
	QCOMPARE(errorChanged.size(), 2);
	QCOMPARE(QSettings().value(QStringLiteral("ui_theme_id")).toString(), QStringLiteral("graphite"));
}

class SettingsTest : public QObject {
	Q_OBJECT

private slots:
	void acceptedValues_data();
	void acceptedValues();
	void pollInterval_data();
	void pollInterval();
	void startupUsesStoredValues_data();
	void startupUsesStoredValues();
	void startupReplacesDamagedValues();
	void storageErrorIsReported();
	void invalidPollChangeIsCorrected();
	void collectorChangesReachTop();
	void uiChangesStayInVostop();
};

void SettingsTest::acceptedValues_data() {
	QTest::addColumn<QVariant>("input");
	QTest::addColumn<QVariant>("fallback");
	QTest::addColumn<QVariant>("expected");

	QTest::newRow("true") << QVariant(true) << QVariant(false) << QVariant(true);
	QTest::newRow("false") << QVariant(false) << QVariant(true) << QVariant(false);
	QTest::newRow("true text") << QVariant("TrUe") << QVariant(false) << QVariant(true);
	QTest::newRow("false text") << QVariant("FaLsE") << QVariant(true) << QVariant(false);
	QTest::newRow("1 text") << QVariant("1") << QVariant(false) << QVariant(true);
	QTest::newRow("0 text") << QVariant("0") << QVariant(true) << QVariant(false);
	QTest::newRow("1 int") << QVariant(1) << QVariant(false) << QVariant(true);
	QTest::newRow("0 int") << QVariant(0) << QVariant(true) << QVariant(false);
	QTest::newRow("1 uint") << QVariant(1u) << QVariant(false) << QVariant(true);
	QTest::newRow("0 longlong") << QVariant::fromValue<qlonglong>(0) << QVariant(true) << QVariant(false);
	QTest::newRow("1 ulonglong") << QVariant::fromValue<qulonglong>(1) << QVariant(false) << QVariant(true);
	QTest::newRow("1 double") << QVariant(1.0) << QVariant(false) << QVariant(true);
	QTest::newRow("0 float") << QVariant(0.0f) << QVariant(true) << QVariant(false);

	//? QVariant alone would turn most of these into true
	QTest::newRow("word, default true") << QVariant("no") << QVariant(true) << QVariant(true);
	QTest::newRow("word, default false") << QVariant("yes") << QVariant(false) << QVariant(false);
	QTest::newRow("spaces") << QVariant(" true ") << QVariant(false) << QVariant(false);
	QTest::newRow("empty text") << QVariant("") << QVariant(true) << QVariant(true);
	QTest::newRow("2") << QVariant(2) << QVariant(false) << QVariant(false);
	QTest::newRow("negative") << QVariant(-1) << QVariant(false) << QVariant(false);
	QTest::newRow("fraction") << QVariant(0.5) << QVariant(false) << QVariant(false);
	QTest::newRow("nan") << QVariant(std::numeric_limits<double>::quiet_NaN()) << QVariant(false) << QVariant(false);
	QTest::newRow("infinity") << QVariant(std::numeric_limits<double>::infinity()) << QVariant(false) << QVariant(false);
	QTest::newRow("list") << QVariant(QVariantList{true}) << QVariant(false) << QVariant(false);
	QTest::newRow("map") << QVariant(QVariantMap{{"value", false}}) << QVariant(true) << QVariant(true);
	QTest::newRow("bytes") << QVariant(QByteArray("false")) << QVariant(true) << QVariant(true);
	QTest::newRow("missing") << QVariant() << QVariant(true) << QVariant(true);

	const QVariant automatic(QStringLiteral("Auto"));
	QTest::newRow("text") << QVariant("eth0") << automatic << QVariant("eth0");
	QTest::newRow("empty text is a choice") << QVariant("") << automatic << QVariant("");
	QTest::newRow("text from int") << QVariant(12) << automatic << automatic;
	QTest::newRow("text from bool") << QVariant(true) << automatic << automatic;
	QTest::newRow("text from list") << QVariant(QStringList{"eth0", "eth1"}) << automatic << automatic;
	QTest::newRow("text from bytes") << QVariant(QByteArray("eth0")) << automatic << automatic;
	QTest::newRow("missing text") << QVariant() << automatic << automatic;
}

void SettingsTest::acceptedValues() {
	QFETCH(QVariant, input);
	QFETCH(QVariant, fallback);
	QFETCH(QVariant, expected);
	const QVariant actual = normalizedSettingValue(QStringLiteral("any_key"), input, fallback);
	QCOMPARE(actual.metaType(), expected.metaType());
	QCOMPARE(actual, expected);
}

void SettingsTest::pollInterval_data() {
	QTest::addColumn<QVariant>("input");
	QTest::addColumn<int>("expected");

	constexpr int maximum = std::numeric_limits<int>::max();
	QTest::newRow("valid") << QVariant(2400) << 2400;
	QTest::newRow("one") << QVariant(1) << 1;
	QTest::newRow("text") << QVariant("1750") << 1750;
	QTest::newRow("whole double") << QVariant(1250.0) << 1250;
	QTest::newRow("maximum") << QVariant(maximum) << maximum;
	QTest::newRow("missing") << QVariant() << 1000;
	QTest::newRow("word") << QVariant("many") << 1000;
	QTest::newRow("boolean") << QVariant(true) << 1000;
	QTest::newRow("zero") << QVariant(0) << 1000;
	QTest::newRow("negative") << QVariant(-10) << 1000;
	QTest::newRow("fraction") << QVariant(1.5) << 1000;
	QTest::newRow("text fraction") << QVariant("1.5") << 1000;
	QTest::newRow("overflow") << QVariant::fromValue(qlonglong(maximum) + 1) << 1000;
	QTest::newRow("text overflow") << QVariant("999999999999999999999999999999") << 1000;
	QTest::newRow("nan") << QVariant(std::numeric_limits<double>::quiet_NaN()) << 1000;
	QTest::newRow("infinity") << QVariant(std::numeric_limits<double>::infinity()) << 1000;
	QTest::newRow("list") << QVariant(QVariantList{500}) << 1000;
}

void SettingsTest::pollInterval() {
	QFETCH(QVariant, input);
	QFETCH(int, expected);
	const QVariant actual = normalizedSettingValue(QStringLiteral("poll_interval_ms"), input, 1000);
	QCOMPARE(actual.metaType(), QMetaType::fromType<int>());
	QCOMPARE(actual.toInt(), expected);
}

void SettingsTest::startupUsesStoredValues_data() {
	pollInterval_data();
}

void SettingsTest::startupUsesStoredValues() {
	QFETCH(QVariant, input);
	QFETCH(int, expected);
	const QTemporaryDir config;
	QVERIFY(config.isValid());
	const QString path = settingsFile(config);
	{
		QSettings stored(path, QSettings::NativeFormat);
		if (input.isValid())
			stored.setValue("poll_interval_ms", input);
		stored.setValue("show_swap", "FaLsE");
		stored.setValue("proc_io_reads", 0);
		stored.setValue("check_temp", "TrUe");
		stored.setValue("show_disks", "nonsense");
		stored.setValue("show_battery", QVariantList{true});
		stored.setValue("net_iface", QVariantMap{{"bad", "eth0"}});
		stored.setValue("proc_filter", "browser");
		stored.setValue("net_hide_docker", "0");
		stored.setValue("ui_proc_sort_descending", "false");
		stored.setValue("ui_theme_id", "future-theme");
		stored.setValue("ui_color_scheme", QVariantMap{{"bad", "dark"}});
		stored.setValue("ui_layout_id", QStringList{"mine", "other"});
		stored.setValue("future_setting", "keep me");
		stored.sync();
		QCOMPARE(stored.status(), QSettings::NoError);
	}
	const QByteArray before = load(path);
	QVERIFY(!before.isEmpty());
	const QString failure = checkStartup(config, QStringLiteral("storedValues"), expected);
	QVERIFY2(failure.isEmpty(), qPrintable(failure));
	//? Values that were not usable are left for the user to correct
	QCOMPARE(load(path), before);
}

void SettingsTest::startupReplacesDamagedValues() {
	const QTemporaryDir config;
	QVERIFY(config.isValid());
	const QString path = settingsFile(config);
	{
		QSettings stored(path, QSettings::NativeFormat);
#define X(type, Name, key, def) stored.setValue(key, QVariantMap{{"damaged", true}});
		SETTINGS_DSL
		UI_SETTINGS_DSL
#undef X
		stored.sync();
		QCOMPARE(stored.status(), QSettings::NoError);
	}
	const QByteArray before = load(path);
	QVERIFY(!before.isEmpty());
	const QString failure = checkStartup(config, QStringLiteral("damagedValues"));
	QVERIFY2(failure.isEmpty(), qPrintable(failure));
	QCOMPARE(load(path), before);
}

void SettingsTest::storageErrorIsReported() {
	const QTemporaryDir config;
	QVERIFY(config.isValid());
	QFile blocker(config.filePath(QStringLiteral("vostop")));
	QVERIFY(blocker.open(QIODevice::WriteOnly));
	blocker.close();
	const QString failure = checkStartup(config, QStringLiteral("storageFailure"));
	QVERIFY2(failure.isEmpty(), qPrintable(failure));
}

void SettingsTest::invalidPollChangeIsCorrected() {
	Settings* settings = Settings::instance();
	const TopConfig* top = TopConfig::instance();
	settings->set_pollIntervalMs(2500);
	QCOMPARE(top->pollIntervalMs(), 2500);

	QSignalSpy changed(settings, &Settings::pollIntervalMsChanged);
	bool sameEverywhere = false;
	const auto connection = connect(settings, &Settings::pollIntervalMsChanged, this, [&] {
		sameEverywhere = settings->pollIntervalMs() == 1000 && top->pollIntervalMs() == 1000
			&& QSettings().value(QStringLiteral("poll_interval_ms")).toInt() == 1000;
	});
	settings->set_pollIntervalMs(-1);
	disconnect(connection);
	QCOMPARE(changed.size(), 1);
	QVERIFY(sameEverywhere);
	settings->set_pollIntervalMs(0);
	QCOMPARE(changed.size(), 1);
}

void SettingsTest::collectorChangesReachTop() {
	Settings* settings = Settings::instance();
	const TopConfig* top = TopConfig::instance();
	QSignalSpy topChanged(TopConfig::instance(), &TopConfig::procFilterChanged);
	settings->set_procFilter(QStringLiteral("editor"));
	QCOMPARE(settings->procFilter(), QStringLiteral("editor"));
	QCOMPARE(top->procFilter(), QStringLiteral("editor"));
	QCOMPARE(topChanged.size(), 1);
	QCOMPARE(QSettings().value(QStringLiteral("proc_filter")).toString(), QStringLiteral("editor"));

	settings->set_showSwap(false);
	QVERIFY(!settings->showSwap());
	QVERIFY(!top->showSwap());
	QCOMPARE(QSettings().value(QStringLiteral("show_swap")).toString(), QStringLiteral("false"));
}

void SettingsTest::uiChangesStayInVostop() {
	Settings* settings = Settings::instance();
	QSignalSpy changed(settings, &Settings::netHideDockerChanged);
	settings->set_netHideDocker(false);
	settings->set_netHideDocker(false);
	QCOMPARE(changed.size(), 1);
	QVERIFY(!settings->netHideDocker());
	QCOMPARE(QSettings().value(QStringLiteral("net_hide_docker")).toString(), QStringLiteral("false"));

	//? An id that is not known yet is a valid choice
	settings->set_uiThemeId(QStringLiteral("future-theme"));
	QCOMPARE(settings->uiThemeId(), QStringLiteral("future-theme"));
	QCOMPARE(QSettings().value(QStringLiteral("ui_theme_id")).toString(), QStringLiteral("future-theme"));

#define X(type, Name, key, def) QVERIFY(TopConfig::getS(QStringLiteral(key)).isEmpty());
	UI_SETTINGS_DSL
#undef X
}

int main(int argc, char* argv[]) {
	//? Before any singleton exists: a private config folder
	const bool startup = qEnvironmentVariableIsSet(kStartupConfig);
	const QTemporaryDir config;
	if (startup)
		qputenv("XDG_CONFIG_HOME", qgetenv(kStartupConfig));
	else if (!PrivateConfig::use(config))
		return 1;
	QCoreApplication app(argc, argv);
	QCoreApplication::setOrganizationName(QStringLiteral("vostop"));
	QCoreApplication::setApplicationName(QStringLiteral("vostop"));
	if (startup) {
		Settings::instance();
		StartupChecks checks;
		return QTest::qExec(&checks, argc, argv);
	}
	SettingsTest test;
	return QTest::qExec(&test, argc, argv);
}

#include "tst_settings.moc"
