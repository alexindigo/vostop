// A stale header can shadow the one from the selected CMake package.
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
    "Vostop needs the ProcessModel identity and action APIs from topqml 0.3.0. "
    "Check the installed headers and CMAKE_PREFIX_PATH.");
}
