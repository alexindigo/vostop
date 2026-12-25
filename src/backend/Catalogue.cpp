/*
 * vostop - resource catalogue (implementation).
 */
#include "Catalogue.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJSValueIterator>
#include <QLoggingCategory>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickItem>
#include <QRegularExpression>
#include <QStandardPaths>

#include <algorithm>
#include <iterator>
#include <tuple>
#include <utility>

Q_LOGGING_CATEGORY(vostopCatalogue, "vostop.catalogue")

#ifndef VOSTOP_DATA_DIR
#define VOSTOP_DATA_DIR "/usr/share/vostop"
#endif
#ifndef VOSTOP_PANELS_DIR
#define VOSTOP_PANELS_DIR VOSTOP_DATA_DIR "/panels"
#endif

namespace {

//? Groups the bursts one save produces, so a half-written file is not shown
constexpr int kSettleMs = 50;
//? As many links in a row as Linux follows
constexpr int kMaxLinks = 40;

CatalogueRoots standardRoots() {
	const QString data = QStringLiteral(VOSTOP_DATA_DIR);
	return {
		CataloguePaths::personalRoot(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation)),
		{
			{Catalogue::widgetsKind(), data + QStringLiteral("/widgets")},
			{Catalogue::panelsKind(), QStringLiteral(VOSTOP_PANELS_DIR)},
			{Catalogue::themesKind(), data + QStringLiteral("/themes")},
			{Catalogue::layoutsKind(), data + QStringLiteral("/layouts")},
		}};
}

QVariantMap operationResult(const QString& path, bool created, const QString& error) {
	return {
		{QStringLiteral("ok"), error.isEmpty()},
		{QStringLiteral("path"), path},
		{QStringLiteral("created"), created},
		{QStringLiteral("error"), error}};
}

QFileInfoList listFiles(const QString& dir, const QString& suffix) {
	if (dir.isEmpty())
		return {};
	//? System includes broken links, which are reported rather than hidden
	return QDir(dir).entryInfoList({QLatin1Char('*') + suffix}, QDir::Files | QDir::System, QDir::Name);
}

//? Objects, arrays and functions stay the same JavaScript values
QVariantMap inputMap(const QJSValue& inputs) {
	QVariantMap map;
	QJSValueIterator it(inputs);
	while (it.next()) {
		const QJSValue value = it.value();
		map.insert(it.name(), value.isObject() && !value.isQObject() ? QVariant::fromValue(value) : value.toVariant());
	}
	return map;
}

//? An item may leave out inputs it does not use
QVariantMap acceptedInputs(const QObject* object, const QVariantMap& inputs) {
	QVariantMap accepted;
	for (auto it = inputs.cbegin(); it != inputs.cend(); ++it) {
		if (object->metaObject()->indexOfProperty(it.key().toUtf8().constData()) >= 0)
			accepted.insert(it.key(), it.value());
	}
	return accepted;
}

}

namespace CataloguePaths {

QStringList kinds() {
	return {Catalogue::widgetsKind(), Catalogue::panelsKind(), Catalogue::themesKind(), Catalogue::layoutsKind()};
}

QString fileSuffix(const QString& kind) {
	return kind == Catalogue::widgetsKind() || kind == Catalogue::panelsKind()
		? QStringLiteral(".qml") : QStringLiteral(".json");
}

bool validName(const QString& name) {
	static const QRegularExpression identifier(
		QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_-]+")));
	return identifier.match(name).hasMatch();
}

//? Qt hands XDG_CONFIG_HOME over as written, for example with a slash at its
//? end. cleanPath only edits the text, so "link/.." must be looked up first:
//? it is the parent of the folder the link leads to
QString personalRoot(const QString& configHome) {
	const QString parentSegment = QStringLiteral("/..");
	const QString path = QDir(configHome).filePath(QStringLiteral("vostop"));
	const qsizetype last = path.lastIndexOf(parentSegment + QLatin1Char('/'));
	if (last < 0)
		return QDir::cleanPath(path);
	const qsizetype end = last + parentSegment.size();
	const QString parent = QFileInfo(path.left(end)).canonicalFilePath();
	//? Empty when missing, but returned as given on other errors such as no access
	if (parent.isEmpty() || parent.endsWith(parentSegment))
		return path;
	return QDir::cleanPath(parent + path.mid(end));
}

QString resolveUnder(const QString& root, const QString& fileName) {
	const QString rootPath = QFileInfo(root).canonicalFilePath();
	if (root.isEmpty() || rootPath.isEmpty())
		return {};
	const QFileInfo file(rootPath + QLatin1Char('/') + fileName);
	if (!file.isFile())
		return {};
	const QString path = file.canonicalFilePath();
	return path.startsWith(rootPath + QLatin1Char('/')) ? path : QString();
}

QStringList linkFolders(const QString& root, const QString& fileName) {
	const QString rootPath = QFileInfo(root).canonicalFilePath();
	if (root.isEmpty() || rootPath.isEmpty())
		return {};
	QStringList folders;
	const auto add = [&](const QString& folder) {
		if (folder.startsWith(rootPath + QLatin1Char('/')) && !folders.contains(folder))
			folders.append(folder);
	};
	//? One segment at a time, as the system does, so the folder reached so far
	//? is always canonical and exists
	QString folder = rootPath;
	QStringList pending = fileName.split(QLatin1Char('/'), Qt::SkipEmptyParts);
	int links = 0;
	while (!pending.isEmpty()) {
		const QString segment = pending.takeFirst();
		if (segment == QLatin1String("."))
			continue;
		if (segment == QLatin1String("..")) {
			folder = QFileInfo(folder).path();
			continue;
		}
		const QFileInfo entry(QDir(folder).filePath(segment));
		if (entry.isSymLink()) {
			add(folder);
			if (++links > kMaxLinks)
				break;
			//? As written: symLinkTarget would shorten "link/.." as mere text
			const QString target = entry.readSymLink();
			if (QDir::isAbsolutePath(target))
				folder = QDir::rootPath();
			pending = target.split(QLatin1Char('/'), Qt::SkipEmptyParts) + pending;
		} else if (!pending.isEmpty() && entry.isDir()) {
			folder = entry.filePath();
		} else {
			break;
		}
	}
	//? The parent of the file, or the nearest folder to a missing part
	add(folder);
	return folders;
}

}

Catalogue::Catalogue(const CatalogueRoots& roots, QObject* parent)
	: QObject(parent)
	, m_roots(roots) {
	m_rescan.setSingleShot(true);
	m_rescan.setInterval(kSettleMs);
	connect(&m_rescan, &QTimer::timeout, this, &Catalogue::rescan);
	connect(&m_watcher, &QFileSystemWatcher::fileChanged, &m_rescan, qOverload<>(&QTimer::start));
	connect(&m_watcher, &QFileSystemWatcher::directoryChanged, &m_rescan, qOverload<>(&QTimer::start));
	rescan();
}

Catalogue* Catalogue::instance() {
	static Catalogue inst(standardRoots());
	return &inst;
}

Catalogue* Catalogue::create(QQmlEngine* engine, QJSEngine* jsEngine) {
	Q_UNUSED(engine);
	Q_UNUSED(jsEngine);
	Catalogue* obj = instance();
	QQmlEngine::setObjectOwnership(obj, QQmlEngine::CppOwnership);
	return obj;
}

QString Catalogue::personalDir(const QString& kind) const {
	return m_roots.configDir + QLatin1Char('/') + kind;
}

QStringList Catalogue::names(const QString& kind) const {
	return m_entries.value(kind).keys();
}

QVariantList Catalogue::entries(const QString& kind) const {
	QVariantList list;
	const Entries known = m_entries.value(kind);
	for (auto it = known.cbegin(); it != known.cend(); ++it) {
		list.append(QVariantMap{
			{QStringLiteral("name"), it.key()},
			{QStringLiteral("origin"), origin(kind, it.key())},
			{QStringLiteral("path"), it->path},
			{QStringLiteral("personalPath"), personalDir(kind) + QLatin1Char('/') + it.key() + CataloguePaths::fileSuffix(kind)},
			{QStringLiteral("bundled"), !it->installedPath.isEmpty()},
			{QStringLiteral("personal"), !it->personalPath.isEmpty()}});
	}
	return list;
}

QString Catalogue::resolve(const QString& kind, const QString& name) const {
	return m_entries.value(kind).value(name).path;
}

QString Catalogue::origin(const QString& kind, const QString& name) const {
	const Entry entry = m_entries.value(kind).value(name);
	if (entry.path.isEmpty())
		return {};
	return entry.personalActive ? QStringLiteral("personal") : QStringLiteral("installed");
}

QUrl Catalogue::sourceUrl(const QString& kind, const QString& name) const {
	const Entry entry = m_entries.value(kind).value(name);
	if (entry.path.isEmpty())
		return {};
	QUrl url = QUrl::fromLocalFile(entry.path);
	url.setQuery(QStringLiteral("v=%1").arg(entry.revision));
	return url;
}

//? The engine lists a folder once and then rejects every file added to it
//? later, whatever the URL's query. Personal files come and go while vostop
//? runs, so they are handed over as data. Installed files load by URL and keep
//? the engine's caches
QQmlComponent* Catalogue::component(const QString& kind, const QString& name, QObject* owner, bool asynchronous) const {
	QQmlEngine* engine = qmlEngine(owner);
	const QUrl url = sourceUrl(kind, name);
	if (!engine || url.isEmpty())
		return nullptr;
	const bool personal = m_entries.value(kind).value(name).personalActive;
	QString error;
	const QByteArray content = personal ? read(kind, name, &error) : QByteArray();
	QQmlComponent* component = nullptr;
	if (personal && error.isEmpty()) {
		component = new QQmlComponent(engine, owner);
		component->setData(content, url);
	} else {
		//? Also for an unreadable personal file: the engine reports the error
		component = new QQmlComponent(engine, url,
			asynchronous ? QQmlComponent::Asynchronous : QQmlComponent::PreferSynchronous, owner);
	}
	return component;
}

QByteArray Catalogue::read(const QString& kind, const QString& name, QString* error) const {
	const QString path = resolve(kind, name);
	if (path.isEmpty()) {
		*error = QStringLiteral("not found in the personal or installed %1").arg(kind);
		return {};
	}
	QFile file(path);
	if (!file.open(QIODevice::ReadOnly)) {
		*error = QStringLiteral("cannot read %1: %2").arg(path, file.errorString());
		return {};
	}
	return file.readAll();
}

//? A write must land in the personal folder itself: neither the folder nor
//? the file may be a link that leads somewhere else
QString Catalogue::writableWidgetPath(const QString& name, QString* error) const {
	if (!CataloguePaths::validName(name)) {
		*error = QStringLiteral("\"%1\" is not a widget name").arg(name);
		return {};
	}
	const QString dir = personalDir(widgetsKind());
	if (!QDir().mkpath(dir)) {
		*error = QStringLiteral("cannot create %1").arg(dir);
		return {};
	}
	const QString configPath = QFileInfo(m_roots.configDir).canonicalFilePath();
	if (QFileInfo(dir).canonicalFilePath() != configPath + QLatin1Char('/') + widgetsKind()) {
		*error = QStringLiteral("%1 is a link to another folder").arg(dir);
		return {};
	}
	const QString path = dir + QLatin1Char('/') + name + CataloguePaths::fileSuffix(widgetsKind());
	const QFileInfo file(path);
	if (file.isSymLink()) {
		*error = QStringLiteral("%1 is a link, replace it with a regular file first").arg(path);
		return {};
	}
	if (file.exists() && !file.isFile()) {
		*error = QStringLiteral("%1 is not a regular file").arg(path);
		return {};
	}
	return path;
}

QVariantMap Catalogue::ensurePersonalWidget(const QString& name) {
	QString error;
	const QString path = writableWidgetPath(name, &error);
	if (path.isEmpty())
		return operationResult({}, false, error);
	if (QFileInfo::exists(path))
		return operationResult(path, false, {});

	const QString installed = m_entries.value(widgetsKind()).value(name).installedPath;
	if (installed.isEmpty())
		return operationResult({}, false, QStringLiteral("there is no installed widget \"%1\"").arg(name));
	QFile source(installed);
	if (!source.open(QIODevice::ReadOnly))
		return operationResult({}, false, QStringLiteral("cannot read %1: %2").arg(installed, source.errorString()));
	const QByteArray content = source.readAll();
	if (source.error() != QFileDevice::NoError)
		return operationResult({}, false, QStringLiteral("cannot read %1: %2").arg(installed, source.errorString()));

	//? NewOnly fails if the file appeared meanwhile, so edits are never overwritten
	QFile copy(path);
	if (!copy.open(QIODevice::WriteOnly | QIODevice::NewOnly))
		return operationResult({}, false, QStringLiteral("cannot create %1: %2").arg(path, copy.errorString()));
	if (copy.write(content) != content.size() || !copy.flush()) {
		error = QStringLiteral("cannot write %1: %2").arg(path, copy.errorString());
		copy.close();
		copy.remove();
		return operationResult({}, false, error);
	}
	copy.close();
	rescan();
	return operationResult(path, true, {});
}

QVariantMap Catalogue::resetPersonalWidget(const QString& name) {
	QString error;
	const QString path = writableWidgetPath(name, &error);
	if (path.isEmpty())
		return operationResult({}, false, error);
	if (m_entries.value(widgetsKind()).value(name).installedPath.isEmpty())
		return operationResult({}, false, QStringLiteral("\"%1\" is not a bundled widget, its file is kept").arg(name));
	QFile file(path);
	if (!file.exists())
		return operationResult({}, false, QStringLiteral("there is no personal copy of \"%1\"").arg(name));
	if (!file.remove())
		return operationResult({}, false, QStringLiteral("cannot remove %1: %2").arg(path, file.errorString()));
	rescan();
	return operationResult(resolve(widgetsKind(), name), false, {});
}

void Catalogue::reportFailure(QObject* owner, const QString& kind, const QString& name, const QString& message) {
	if (!owner)
		return;
	connect(owner, &QObject::destroyed, this, &Catalogue::clearFailure, Qt::UniqueConnection);
	m_reports.insert(owner, Failure{kind, name, message});
	updateProblems();
}

//? Also called for an owner that is being destroyed, so it is only a key here
void Catalogue::clearFailure(QObject* owner) {
	if (m_reports.remove(owner))
		updateProblems();
}

void Catalogue::replaceFailures(const QString& kind, const QMap<QString, QString>& failures) {
	m_failures.insert(kind, failures);
	updateProblems();
}

QList<Catalogue::Failure> Catalogue::failureList(const Messages& messages) {
	QList<Failure> list;
	for (auto kind = messages.cbegin(); kind != messages.cend(); ++kind) {
		for (auto item = kind->cbegin(); item != kind->cend(); ++item)
			list.append(Failure{kind.key(), item.key(), item.value()});
	}
	return list;
}

//? Several owners often fail on the same file in the same way, which is one
//? problem to the user. Sorted, because owners have no order of their own
void Catalogue::updateProblems() {
	QList<Failure> failures = failureList(m_failures) + m_reports.values();
	std::sort(failures.begin(), failures.end(), [](const Failure& a, const Failure& b) {
		return std::tie(a.kind, a.name, a.message) < std::tie(b.kind, b.name, b.message);
	});
	failures.erase(std::unique(failures.begin(), failures.end()), failures.end());

	QVariantList problems;
	const QList<Failure> all = failureList(m_scanProblems) + failures;
	for (const Failure& failure : all) {
		problems.append(QVariantMap{
			{QStringLiteral("kind"), failure.kind},
			{QStringLiteral("name"), failure.name},
			{QStringLiteral("message"), failure.message}});
	}
	if (m_problems == problems)
		return;
	m_problems = problems;
	emit problemsChanged();
}

//? renew drops the old watch first: after an atomic replace it can still be
//? attached to the previous file
void Catalogue::watch(const QString& path, bool renew) {
	if (path.isEmpty())
		return;
	const bool watched = m_watcher.files().contains(path) || m_watcher.directories().contains(path);
	if (watched && renew)
		m_watcher.removePath(path);
	if ((!watched || renew) && QFileInfo::exists(path))
		m_watcher.addPath(path);
}

//? The root's own watch does not see into the folders its links lead to. They
//? stay watched while a target is missing, so that its return is noticed.
//? Renewed every time: a folder can be replaced by another of the same name
void Catalogue::watchLinkFolders(const QString& root, const QFileInfoList& files) {
	QStringList folders;
	for (const QFileInfo& file : files)
		folders.append(CataloguePaths::linkFolders(root, file.fileName()));
	folders.removeDuplicates();
	const QStringList previous = m_linkFolders.value(root);
	for (const QString& folder : previous) {
		if (!folders.contains(folder))
			m_watcher.removePath(folder);
	}
	m_linkFolders.insert(root, folders);
	for (const QString& folder : std::as_const(folders))
		watch(folder, true);
}

Catalogue::Entries Catalogue::scanKind(const QString& kind, QMap<QString, QString>* problems) {
	const QString suffix = CataloguePaths::fileSuffix(kind);
	const QString installedDir = m_roots.installed.value(kind);
	const QString userDir = personalDir(kind);
	if (!QDir().mkpath(userDir))
		problems->insert(kind, QStringLiteral("cannot create %1").arg(userDir));
	watch(installedDir);
	watch(userDir);

	Entries found;
	const QFileInfoList installedFiles = listFiles(installedDir, suffix);
	//? Before any link is resolved, so that no change falls in between
	watchLinkFolders(installedDir, installedFiles);
	for (const QFileInfo& file : installedFiles) {
		const QString name = file.completeBaseName();
		const QString path = CataloguePaths::validName(name)
			? CataloguePaths::resolveUnder(installedDir, file.fileName()) : QString();
		if (path.isEmpty())
			continue;
		Entry& entry = found[name];
		entry.installedPath = path;
		entry.path = path;
	}
	const QFileInfoList personalFiles = listFiles(userDir, suffix);
	watchLinkFolders(userDir, personalFiles);
	for (const QFileInfo& file : personalFiles) {
		const QString name = file.completeBaseName();
		if (!CataloguePaths::validName(name)) {
			problems->insert(file.fileName(), QStringLiteral("ignored: names use only letters, digits, \"_\" and \"-\""));
			continue;
		}
		const QString path = CataloguePaths::resolveUnder(userDir, file.fileName());
		if (path.isEmpty()) {
			problems->insert(name, QStringLiteral("%1 is ignored: it does not lead to a file inside %2").arg(file.filePath(), userDir));
			if (found.contains(name))
				found[name].personalPath = file.filePath();
			continue;
		}
		Entry& entry = found[name];
		entry.personalPath = file.filePath();
		entry.path = path;
		entry.personalActive = true;
	}

	for (auto it = found.begin(); it != found.end(); ++it) {
		watch(it->path);
		QFile file(it->path);
		if (file.open(QIODevice::ReadOnly))
			it->hash = QCryptographicHash::hash(file.readAll(), QCryptographicHash::Sha1);
		else
			problems->insert(it.key(), QStringLiteral("cannot read %1: %2").arg(it->path, file.errorString()));
	}
	return found;
}

void Catalogue::rescan() {
	watch(m_roots.configDir);
	QList<std::pair<QString, QString>> changed;
	bool listsChanged = false;
	Messages problems;

	const QStringList kinds = CataloguePaths::kinds();
	for (const QString& kind : kinds) {
		QMap<QString, QString> kindProblems;
		Entries next = scanKind(kind, &kindProblems);
		if (!kindProblems.isEmpty())
			problems.insert(kind, kindProblems);

		const Entries previous = m_entries.value(kind);
		for (auto it = next.begin(); it != next.end(); ++it) {
			const auto old = previous.constFind(it.key());
			if (old != previous.cend() && old->path == it->path && old->hash == it->hash) {
				it->revision = old->revision;
				continue;
			}
			it->revision = ++m_revision;
			watch(it->path, true);
			changed.append({kind, it.key()});
		}
		for (auto it = previous.cbegin(); it != previous.cend(); ++it) {
			if (!next.contains(it.key()))
				changed.append({kind, it.key()});
		}
		if (next != previous) {
			listsChanged = true;
			m_entries.insert(kind, next);
		}
	}
	m_scanProblems = problems;

	//? A changed QML file gets a fresh verdict from whoever loads it. Theme
	//? and layout failures are replaced by their owners instead
	for (const auto& [kind, name] : std::as_const(changed)) {
		if (kind != widgetsKind() && kind != panelsKind())
			continue;
		for (auto report = m_reports.begin(); report != m_reports.end();)
			report = report->kind == kind && report->name == name ? m_reports.erase(report) : std::next(report);
	}
	updateProblems();

	if (listsChanged)
		emit entriesChanged();
	for (const auto& [kind, name] : std::as_const(changed)) {
		qCDebug(vostopCatalogue) << "changed:" << kind << name << "->" << resolve(kind, name);
		emit resourceChanged(kind, name);
	}

	//? Look once more after renewing watches, in case a write slipped between
	if (!changed.isEmpty())
		m_rescan.start();
}

CatalogueCreator::CatalogueCreator(QObject* parent)
	: QObject(parent)
	, m_incubator(this) {
}

CatalogueCreator::~CatalogueCreator() {
	clear();
}

void CatalogueCreator::start(QQmlComponent* component, QObject* parent, const QJSValue& inputs, bool asynchronous) {
	clear();
	if (!component)
		return;
	component->setParent(this);
	m_component = component;
	m_parent = parent;
	m_inputs = inputMap(inputs);
	m_asynchronous = asynchronous;
	connect(component, &QQmlComponent::statusChanged, this, &CatalogueCreator::proceed);
	proceed();
}

void CatalogueCreator::clear() {
	//? Lets go of the creation and its contexts; deleting the incubator alone
	//? would leave the unfinished item behind
	m_incubator.clear();
	release();
	if (m_component) {
		m_component->disconnect(this);
		m_component->deleteLater();
		m_component = nullptr;
	}
	m_inputs.clear();
}

//? Runs again when a component that is still loading is done
void CatalogueCreator::proceed() {
	if (!m_component || m_component->isLoading())
		return;
	m_component->disconnect(this);
	if (m_component->isError())
		fail(m_component->errors());
	else if (m_asynchronous)
		m_component->create(m_incubator, creationContext());
	else
		createNow();
}

//? The place the creator is used in, so that its end also ends the item's
//? bindings. A creator made in C++ has only the engine's own context
QQmlContext* CatalogueCreator::creationContext() const {
	QQmlContext* context = qmlContext(this);
	return context ? context : m_component->engine()->rootContext();
}

//? Inputs can only be matched to the item once it exists. A component still
//? counts them as given to required properties then, an incubator does not
void CatalogueCreator::createNow() {
	const QPointer<QQmlComponent> component = m_component;
	QObject* object = component->beginCreate(creationContext());
	if (object)
		adopt(object);
	component->completeCreate();
	//? Completing runs the item's own code, which may have led to another start
	if (!component || component != m_component)
		return;
	if (object && !component->isError())
		emit created(object);
	else
		fail(component->errors());
}

void CatalogueCreator::adopt(QObject* object) {
	m_object = object;
	object->setParent(m_parent);
	auto* item = qobject_cast<QQuickItem*>(object);
	auto* parentItem = qobject_cast<QQuickItem*>(m_parent.data());
	if (item && parentItem) {
		item->setParentItem(parentItem);
		item->setSize(parentItem->size());
	}
	m_component->setInitialProperties(object, acceptedInputs(object, m_inputs));
}

//? Deleted later, because the item itself may have asked for this
void CatalogueCreator::release() {
	if (!m_object)
		return;
	if (auto* item = qobject_cast<QQuickItem*>(m_object.data()))
		item->setVisible(false);
	m_object->deleteLater();
	m_object = nullptr;
}

void CatalogueCreator::fail(const QList<QQmlError>& errors) {
	release();
	QStringList lines;
	for (const QQmlError& error : errors)
		lines.append(error.toString());
	emit failed(lines.join(QLatin1Char('\n')));
}

void CatalogueCreator::Incubator::statusChanged(Status status) {
	if (status == Ready)
		emit m_creator->created(object());
	else if (status == Error)
		m_creator->fail(errors());
}
