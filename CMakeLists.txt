cmake_minimum_required(VERSION 3.21)
project(vostop VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.10 REQUIRED COMPONENTS Quick QuickControls2)
find_package(topqml 0.3.0 REQUIRED)

# Check the installed headers as well as the package version.
function(check_topqml)
    set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
    try_compile(has_process_identity "${CMAKE_CURRENT_BINARY_DIR}/topqml-check"
        "${CMAKE_CURRENT_SOURCE_DIR}/src/backend/TopqmlContract.cpp"
        LINK_LIBRARIES topqml::topqml
        OUTPUT_VARIABLE details)
    if(NOT has_process_identity)
        message(FATAL_ERROR
            "Vostop needs topqml with process identity support. "
            "Update topqml and check CMAKE_PREFIX_PATH.\n${details}")
    endif()
endfunction()
check_topqml()

qt_standard_project_setup()

qt_policy(SET QTP0001 NEW)
qt_policy(SET QTP0004 NEW)

set(VOSTOP_DATA_DIR "${CMAKE_INSTALL_PREFIX}/share/vostop" CACHE STRING "Directory for built-in widgets, themes and layouts")
set(VOSTOP_PANELS_DIR "${CMAKE_INSTALL_PREFIX}/share/vostop/panels" CACHE STRING "Directory for built-in panels")

#? Root of the QML modules installed next to the topqml package that was found,
#? so the QML tools see the same Top module the application links to
cmake_path(SET TOPQML_IMPORT_PATH NORMALIZE "${topqml_DIR}/../../qt6/qml")

#? The Vostop QML module is a static library, so the tests use the same types
#? as the application
qt_add_library(vostop_module STATIC)

#? Imported by path, not part of the module's public types
set_source_files_properties(
    qml/logic/Chart.js
    qml/logic/Choices.js
    qml/logic/Format.js
    qml/logic/LayoutTree.js
    qml/logic/Menus.js
    qml/logic/Pages.js
    qml/logic/PanelProps.js
    qml/logic/Peaks.js
    qml/logic/Presets.js
    qml/logic/ProcActions.js
    qml/logic/ProcText.js
    qml/logic/StatCatalog.js
    qml/logic/Toolbar.js
    PROPERTIES QT_QML_SKIP_QMLDIR_ENTRY TRUE
)

set_source_files_properties(
    qml/AppActions.qml
    qml/PageState.qml
    qml/ProcessActions.qml
    qml/Resources.qml
    PROPERTIES QT_QML_SINGLETON_TYPE TRUE
)

qt_add_qml_module(vostop_module
    URI Vostop
    VERSION 1.0
    OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/Vostop
    IMPORT_PATH ${TOPQML_IMPORT_PATH}
    SOURCES
        src/backend/Settings.h
        src/backend/SettingsValues.h
        src/backend/Settings.cpp
        src/backend/ProcGrouped.h
        src/backend/ProcGrouped.cpp
        src/backend/ProcSort.h
        src/backend/ProcSort.cpp
        src/backend/ProcView.h
        src/backend/ProcView.cpp
        src/backend/NetIfaceFilter.h
        src/backend/NetIfaceFilter.cpp
        src/backend/Catalogue.h
        src/backend/Catalogue.cpp
        src/backend/Themes.h
        src/backend/Themes.cpp
        src/backend/Theme.h
        src/backend/Theme.cpp
        src/backend/PanelLayout.h
        src/backend/PanelLayout.cpp
        src/backend/LayoutSchema.h
        src/backend/LayoutSchema.cpp
        src/backend/WidgetEditor.h
        src/backend/WidgetEditor.cpp
    QML_FILES
        qml/Main.qml
        qml/PanelLayout.qml
        qml/VostopPanel.qml
        qml/CatalogueLoader.qml
        qml/ErrorTile.qml
        qml/WidgetHost.qml
        qml/PanelFrame.qml
        qml/PageBar.qml
        qml/PageState.qml
        qml/AppActions.qml
        qml/HistoryGraph.qml
        qml/Resources.qml
        qml/HistoryView.qml
        qml/MemoryView.qml
        qml/MenuBarView.qml
        qml/MeterView.qml
        qml/CoreView.qml
        qml/StatView.qml
        qml/MountView.qml
        qml/IfaceView.qml
        qml/GpuView.qml
        qml/SensorView.qml
        qml/PressureRow.qml
        qml/ProcessActions.qml
        qml/ProcessTableView.qml
        qml/ProcessToolbarView.qml
        qml/ProcessDetailView.qml
        qml/EndTaskDialog.qml
        qml/PreferencesDialog.qml
        qml/logic/Chart.js
        qml/logic/Choices.js
        qml/logic/Format.js
        qml/logic/LayoutTree.js
        qml/logic/Menus.js
        qml/logic/Pages.js
        qml/logic/PanelProps.js
        qml/logic/Peaks.js
        qml/logic/Presets.js
        qml/logic/ProcActions.js
        qml/logic/ProcText.js
        qml/logic/StatCatalog.js
        qml/logic/Toolbar.js
    RESOURCES
        themes/instrumental.json
)

target_link_libraries(vostop_module PUBLIC Qt6::Quick topqml::topqml)

target_compile_definitions(vostop_module PRIVATE
    VOSTOP_DATA_DIR="${VOSTOP_DATA_DIR}"
    VOSTOP_PANELS_DIR="${VOSTOP_PANELS_DIR}"
)

target_include_directories(vostop_module PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${CMAKE_CURRENT_SOURCE_DIR}/src/backend
)

qt_add_executable(vostop src/main.cpp)
target_compile_definitions(vostop PRIVATE VOSTOP_VERSION="${PROJECT_VERSION}")
target_link_libraries(vostop PRIVATE vostop_module vostop_moduleplugin Qt6::QuickControls2)

include(GNUInstallDirs)
install(TARGETS vostop RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/vostop)
install(FILES THIRD-PARTY-NOTICES DESTINATION ${CMAKE_INSTALL_DOCDIR})
install(DIRECTORY panels/ DESTINATION share/vostop/panels FILES_MATCHING PATTERN "*.qml")
install(DIRECTORY widgets/ DESTINATION share/vostop/widgets FILES_MATCHING PATTERN "*.qml")
install(DIRECTORY layouts/ DESTINATION share/vostop/layouts FILES_MATCHING PATTERN "*.json")
install(DIRECTORY themes/ DESTINATION share/vostop/themes FILES_MATCHING PATTERN "*.json")

include(CTest)
if(BUILD_TESTING)
    add_subdirectory(tests)
endif()
