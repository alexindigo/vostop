find_package(Qt6 REQUIRED COMPONENTS Test)

qt_add_executable(tst_layoutschema
    cpp/tst_layoutschema.cpp
    ../src/backend/LayoutSchema.h
    ../src/backend/LayoutSchema.cpp
)

target_link_libraries(tst_layoutschema PRIVATE Qt6::Core Qt6::Test)
target_include_directories(tst_layoutschema PRIVATE ${PROJECT_SOURCE_DIR}/src/backend)

add_test(NAME layoutschema COMMAND tst_layoutschema)
set_tests_properties(layoutschema PROPERTIES LABELS unit)

qt_add_executable(tst_themes
    cpp/tst_themes.cpp
    ../src/backend/Themes.h
    ../src/backend/Themes.cpp
)
target_link_libraries(tst_themes PRIVATE Qt6::Gui Qt6::Test)
target_include_directories(tst_themes PRIVATE ${PROJECT_SOURCE_DIR}/src/backend)
target_compile_definitions(tst_themes PRIVATE VOSTOP_SOURCE_DIR="${PROJECT_SOURCE_DIR}")
add_test(NAME themes COMMAND tst_themes)

qt_add_executable(tst_catalogue cpp/tst_catalogue.cpp)
target_link_libraries(tst_catalogue PRIVATE vostop_module Qt6::Test)
add_test(NAME catalogue COMMAND tst_catalogue)

qt_add_executable(tst_appearance cpp/tst_appearance.cpp)
target_link_libraries(tst_appearance PRIVATE vostop_module Qt6::Test)
target_compile_definitions(tst_appearance PRIVATE VOSTOP_SOURCE_DIR="${PROJECT_SOURCE_DIR}")
add_test(NAME appearance COMMAND tst_appearance)

qt_add_executable(tst_settings cpp/tst_settings.cpp)
target_link_libraries(tst_settings PRIVATE vostop_module Qt6::Test)
add_test(NAME settings COMMAND tst_settings)
set_tests_properties(settings PROPERTIES LABELS unit ENVIRONMENT "QT_QPA_PLATFORM=offscreen")

qt_add_executable(tst_processes cpp/tst_processes.cpp)
target_link_libraries(tst_processes PRIVATE vostop_module Qt6::Test)
add_test(NAME processes COMMAND tst_processes)

qt_add_executable(tst_netifacefilter
    cpp/tst_netifacefilter.cpp
    ../src/backend/NetIfaceFilter.h
    ../src/backend/NetIfaceFilter.cpp
)
#? Qml only for the registration macros of the header
target_link_libraries(tst_netifacefilter PRIVATE Qt6::Qml Qt6::Gui Qt6::Test)
target_include_directories(tst_netifacefilter PRIVATE ${PROJECT_SOURCE_DIR}/src/backend)
add_test(NAME netifacefilter COMMAND tst_netifacefilter)

set_tests_properties(themes catalogue appearance processes netifacefilter PROPERTIES
    LABELS unit
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen"
)

#? Runs stand-in commands from a temporary folder, never the real editor
qt_add_executable(tst_widgeteditor
    cpp/tst_widgeteditor.cpp
    ../src/backend/WidgetEditor.h
    ../src/backend/WidgetEditor.cpp
)
target_link_libraries(tst_widgeteditor PRIVATE Qt6::Qml Qt6::Test)
target_include_directories(tst_widgeteditor PRIVATE ${PROJECT_SOURCE_DIR}/src/backend)
add_test(NAME widgeteditor COMMAND tst_widgeteditor)
set_tests_properties(widgeteditor PROPERTIES LABELS unit)

find_package(Qt6 REQUIRED COMPONENTS QuickTest)

qt_add_executable(tst_qml qml/tst_qml.cpp live/LiveProbe.h live/LiveProbe.cpp)
target_link_libraries(tst_qml PRIVATE
    vostop_module vostop_moduleplugin Qt6::QuickControls2 Qt6::QuickTest)
target_include_directories(tst_qml PRIVATE live)
target_compile_definitions(tst_qml PRIVATE
    VOSTOP_SOURCE_DIR="${PROJECT_SOURCE_DIR}"
    QUICK_TEST_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}/qml"
)
add_test(NAME qml COMMAND tst_qml)
set_tests_properties(qml PROPERTIES
    LABELS qml
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen"
)

#? Real readings in a real window. Only runs when asked for, on a desktop
#? session: ctest -C Live -L live
qt_add_executable(tst_live qml/tst_qml.cpp live/LiveProbe.h live/LiveProbe.cpp)
target_link_libraries(tst_live PRIVATE
    vostop_module vostop_moduleplugin Qt6::QuickControls2 Qt6::QuickTest)
target_include_directories(tst_live PRIVATE live)
target_compile_definitions(tst_live PRIVATE
    VOSTOP_SOURCE_DIR="${PROJECT_SOURCE_DIR}"
    QUICK_TEST_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}/live"
)
add_test(NAME live COMMAND tst_live CONFIGURATIONS Live)
set_tests_properties(live PROPERTIES LABELS live)
