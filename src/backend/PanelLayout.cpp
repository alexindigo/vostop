/*
 * vostop - PanelLayout singleton: exposes the sanitized panel tree to the QML
 * layout engine. The layout chosen in Settings comes from the catalogue;
 * "auto" reads ~/.config/vostop/layout.json, or shows the catalogue's
 * dashboard without one. layout.json is only ever read. An unusable choice shows
 * the automatic layout and stays stored. Changes on disk reload the tree,
 * which is replaced only when its content differs.
 */
#include "PanelLayout.h"

#include "Catalogue.h"
#include "LayoutSchema.h"
#include "Settings.h"

#include <QFile>
#include <QLoggingCategory>
#include <QQmlEngine>

Q_LOGGING_CATEGORY(vostopPanels, "vostop.panels")

#ifndef VOSTOP_PANELS_DIR
#define VOSTOP_PANELS_DIR "/usr/share/vostop/panels"
#endif

namespace {

const QString kAutomaticId = QStringLiteral("auto");
const QString kDashboardId = QStringLiteral("dashboard");
const QString kLegacyName = QStringLiteral("layout.json");

//? Groups the bursts one save produces, so a half-written file is not shown
constexpr int kSettleMs = 50;

}

PanelLayout* PanelLayout::instance() {
	static PanelLayout inst;
	return &inst;
}

PanelLayout* PanelLayout::create(QQmlEngine* engine, QJSEngine* jsEngine) {
	Q_UNUSED(engine);
	Q_UNUSED(jsEngine);
	PanelLayout* obj = instance();
	QQmlEngine::setObjectOwnership(obj, QQmlEngine::CppOwnership);
	return obj;
}

PanelLayout::PanelLayout(QObject* parent)
	: QObject(parent)
	, m_builtInDir(QStringLiteral(VOSTOP_PANELS_DIR)) {
	m_configDir = Catalogue::instance()->configDir();
	m_configFile = m_configDir + QLatin1Char('/') + kLegacyName;

	m_reload.setSingleShot(true);
	m_reload.setInterval(kSettleMs);
	connect(&m_reload, &QTimer::timeout, this, &PanelLayout::load);
	//? Re-arm on every event: the directory catches create, delete and atomic
	//? rename of the file, the file itself catches in-place writes
	const auto onChanged = [this] {
		watchConfigFile();
		m_reload.start();
	};
	connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, onChanged);
	connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, onChanged);

	//? The catalogue creates the config folder this watches
	connect(Catalogue::instance(), &Catalogue::resourceChanged, this, [this](const QString& kind, const QString& name) {
		//? The automatic layout may be the dashboard
		if (kind == Catalogue::layoutsKind()
			&& (name == Settings::instance()->uiLayoutId() || (m_activeId == kAutomaticId && name == kDashboardId)))
			load();
	});
	connect(Settings::instance(), &Settings::uiLayoutIdChanged, this, &PanelLayout::load);

	watchConfigFile();
	load();
}

QString PanelLayout::resolveSource(const QString& name) const {
	const QString path = Catalogue::instance()->resolve(Catalogue::panelsKind(), name);
	if (path.isEmpty())
		qCWarning(vostopPanels) << "panel not found in the personal or built-in panels:" << name;
	return path;
}

PanelLayout::Shown PanelLayout::dashboard(const Catalogue& catalogue, QMap<QString, QString>* problems) {
	if (catalogue.resolve(Catalogue::layoutsKind(), kDashboardId).isEmpty()) {
		qCDebug(vostopPanels) << "no dashboard layout installed, using built-in default tree";
		return {LayoutSchema::builtInDefaultTree(), {}};
	}
	QString error;
	const QByteArray content = catalogue.read(Catalogue::layoutsKind(), kDashboardId, &error);
	QVariantMap tree;
	if (error.isEmpty())
		tree = LayoutSchema::parseLayout(content, &error);
	if (error.isEmpty())
		return {tree, kDashboardId};
	qCWarning(vostopPanels) << "dashboard layout invalid:" << error << "- using built-in default tree";
	problems->insert(kDashboardId, error);
	return {LayoutSchema::builtInDefaultTree(), {}};
}

PanelLayout::Shown PanelLayout::loadAutomatic(QMap<QString, QString>* problems) const {
	const Catalogue& catalogue = *Catalogue::instance();
	QFile file(m_configFile);
	if (!file.exists()) {
		qCDebug(vostopPanels) << "layout.json missing, using the dashboard";
		return dashboard(catalogue, problems);
	}
	QString error;
	if (file.open(QIODevice::ReadOnly)) {
		const QByteArray content = file.readAll();
		if (content.trimmed().isEmpty())
			return dashboard(catalogue, problems);
		const QVariantMap tree = LayoutSchema::parseLayout(content, &error);
		if (error.isEmpty())
			return {tree, kLegacyName};
	} else {
		error = file.errorString();
	}
	//? Anything file-level invalid shows what a missing file would
	qCWarning(vostopPanels) << "layout.json invalid:" << error << "- using the dashboard";
	problems->insert(kLegacyName, error);
	return dashboard(catalogue, problems);
}

void PanelLayout::load() {
	const QString stored = Settings::instance()->uiLayoutId();
	Catalogue* catalogue = Catalogue::instance();
	QMap<QString, QString> problems;
	Shown next;
	QString activeId = kAutomaticId;

	if (stored != kAutomaticId) {
		QString error;
		const QByteArray content = catalogue->read(Catalogue::layoutsKind(), stored, &error);
		if (error.isEmpty())
			next = {LayoutSchema::parseLayout(content, &error), stored};
		if (error.isEmpty())
			activeId = stored;
		else
			problems.insert(stored, QStringLiteral("%1, showing the automatic layout").arg(error));
	}
	if (activeId == kAutomaticId)
		next = loadAutomatic(&problems);

	catalogue->replaceFailures(Catalogue::layoutsKind(), problems);
	if (m_activeId != activeId) {
		m_activeId = activeId;
		emit activeIdChanged();
	}
	if (m_shownName != next.name) {
		m_shownName = next.name;
		emit shownNameChanged();
	}
	if (m_tree != next.tree) {
		m_tree = next.tree;
		emit treeChanged();
		logResolved();
	}
}

//? Verification aid, mirrors the worker tick-debug pattern: resolved panel
//* list per load, debug-gated under vostop.panels
void PanelLayout::logResolved() const {
	if (!vostopPanels().isDebugEnabled())
		return;
	QStringList sources;
	LayoutSchema::collectLayoutSources(m_tree, &sources);
	for (const QString& name : sources) {
		const QString path = resolveSource(name);
		qCDebug(vostopPanels) << "panel:" << name << "->" << (path.isEmpty() ? QStringLiteral("<unresolved>") : path);
	}
}

void PanelLayout::watchConfigFile() {
	if (!m_watcher.directories().contains(m_configDir) && QFile::exists(m_configDir))
		m_watcher.addPath(m_configDir);
	//? Renewed each time: after an atomic replace the watch can still belong
	//? to the previous file
	if (m_watcher.files().contains(m_configFile))
		m_watcher.removePath(m_configFile);
	if (QFile::exists(m_configFile))
		m_watcher.addPath(m_configFile);
}
