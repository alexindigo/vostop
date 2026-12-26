// The v0.2.0 topqml release lacks these APIs but newer sources still report 0.2.0,
// so find_package cannot tell them apart. Check the APIs themselves.
#include <topqml/ProcessModel.h>

#include <concepts>

namespace {
template<typename Model>
concept IdentityProcessApi = requires(Model& model, const Model& readOnly,
                                     const QString& identity, const QString& name) {
    { readOnly.selectedIdentity() } -> std::same_as<QString>;
    { model.selectIdentity(identity) } -> std::same_as<bool>;
    { readOnly.captureSelectedTarget() } -> std::same_as<QVariantMap>;
    { model.endProcess(identity, name) } -> std::same_as<bool>;
    { model.reniceIdentity(identity, 0) } -> std::same_as<bool>;
    { readOnly.lastActionResult() } -> std::same_as<QVariantMap>;
    { readOnly.totalProcs() } -> std::same_as<int>;
    { readOnly.threadsTotal() } -> std::same_as<quint64>;
    { readOnly.openFilesValid() } -> std::same_as<bool>;
    { readOnly.openFilesError() } -> std::same_as<QString>;
    &Model::selectedIdentityChanged;
    &Model::lastActionResultChanged;
    &Model::totalsChanged;
    Model::IdentityRole;
};

static_assert(IdentityProcessApi<ProcessModel>,
    "vostop needs a topqml newer than the v0.2.0 release (ProcessModel identity "
    "and action APIs). Install it and point CMAKE_PREFIX_PATH at its prefix.");
}
