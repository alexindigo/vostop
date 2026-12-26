/*
 * vostop — Settings singleton (implementation).
 */
#include "Settings.h"
#include "SettingsValues.h"

#include <topqml/TopConfig.h>

#include <QSettings>
#include <QQmlEngine>
#include <QLoggingCategory>

Q_LOGGING_CATEGORY(vostopSettings, "vostop.settings")

Settings* Settings::instance() {
	static Settings inst;
	return &inst;
}

Settings* Settings::create(QQmlEngine* engine, QJSEngine* jsEngine) {
	Q_UNUSED(engine);
	Q_UNUSED(jsEngine);
	Settings* obj = instance();
	QQmlEngine::setObjectOwnership(obj, QQmlEngine::CppOwnership);
	return obj;
}

Settings::Settings(QObject* parent)
	: QObject(parent) {
	loadCache();
}

void Settings::loadCache() {
	QSettings store;
	m_lock.lockForWrite();
	//? Missing and unusable values become the default in memory only. Loading
	//? never writes, so the file keeps them, and keys that are not known here
#define X(type, Name, key, def) \
	m_cache.insert(QStringLiteral(key), normalizedSettingValue(QStringLiteral(key), \
		store.value(QStringLiteral(key)), QVariant::fromValue<type>(def)));
	SETTINGS_DSL
	UI_SETTINGS_DSL
#undef X
	m_lock.unlock();
	//? Mirror every key into TopConfig (the library persists nothing — vostop
	//? owns persistence and forwards values collector-side; identical DSL
	//? shape on both sides, one macro line covers all 38 keys)
	auto* top = TopConfig::instance();
	QReadLocker lock(&m_lock);
#define X(type, Name, key, def) top->set_##Name(m_cache.value(QStringLiteral(key)).value<type>());
	SETTINGS_DSL
#undef X
}

void Settings::persist(const char* key, const QVariant& v) {
	QSettings store;
	store.setValue(QString::fromLatin1(key), v);
	store.sync();
	QString error;
	if (store.status() != QSettings::NoError) {
		error = QStringLiteral("cannot save settings to %1").arg(store.fileName());
		qCWarning(vostopSettings) << error;
	}
	if (m_storageError != error) {
		m_storageError = error;
		emit storageErrorChanged();
	}
}

bool Settings::getB(const QString& key) {
	Settings* s = instance();
	QReadLocker lock(&s->m_lock);
	return s->m_cache.value(key).toBool();
}

QString Settings::getS(const QString& key) {
	Settings* s = instance();
	QReadLocker lock(&s->m_lock);
	return s->m_cache.value(key).toString();
}

#define X(type, Name, key, def) \
	void Settings::set_##Name(const type& v) { \
		const QVariant effective = normalizedSettingValue(QStringLiteral(key), \
			QVariant::fromValue<type>(v), QVariant::fromValue<type>(def)); \
		{ \
			QWriteLocker lock(&m_lock); \
			if (m_cache.value(QStringLiteral(key)) == effective) return; \
			m_cache.insert(QStringLiteral(key), effective); \
		} \
		persist(key, effective); \
		TopConfig::instance()->set_##Name(effective.value<type>()); \
		emit Name##Changed(); \
	}
	SETTINGS_DSL
#undef X

//? Same cache/persist/emit shape, NO TopConfig forwarding (see UI_SETTINGS_DSL)
#define X(type, Name, key, def) \
	void Settings::set_##Name(const type& v) { \
		const QVariant effective = normalizedSettingValue(QStringLiteral(key), \
			QVariant::fromValue<type>(v), QVariant::fromValue<type>(def)); \
		{ \
			QWriteLocker lock(&m_lock); \
			if (m_cache.value(QStringLiteral(key)) == effective) return; \
			m_cache.insert(QStringLiteral(key), effective); \
		} \
		persist(key, effective); \
		emit Name##Changed(); \
	}
	UI_SETTINGS_DSL
#undef X
