cmake_minimum_required(VERSION 3.20)
project(kodabar VERSION 0.5 LANGUAGES CXX)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
set(QT_MAJOR_VERSION 6)
set(QT_NO_PRIVATE_MODULE_WARNING ON)   # Qt private API is used on purpose (the Wayland surface)
include(KDEInstallDirs6)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)

find_package(Qt6 REQUIRED COMPONENTS Core Gui GuiPrivate DBus Qml Quick Widgets)

find_package(PkgConfig REQUIRED)
pkg_check_modules(WaylandClient REQUIRED IMPORTED_TARGET wayland-client)
find_package(KF6 REQUIRED COMPONENTS WindowSystem CoreAddons Config Package GlobalAccel)
find_package(Plasma REQUIRED)
find_package(PlasmaQuick REQUIRED)
find_package(LayerShellQt REQUIRED)

qt_add_executable(kodabar src/main.cpp src/bar.cpp src/bar.h src/appmenu.cpp src/appmenu.h src/brightness.cpp src/brightness.h src/bluetooth.cpp src/bluetooth.h src/battery.cpp src/battery.h src/nightlight.cpp src/nightlight.h src/tray.cpp src/tray.h src/devices.cpp src/devices.h src/widgets.cpp src/widgets.h)
set_source_files_properties(qml/Main.qml PROPERTIES QT_RESOURCE_ALIAS Main.qml)
set_source_files_properties(qml/GlassMenu.qml PROPERTIES QT_RESOURCE_ALIAS GlassMenu.qml)
set_source_files_properties(qml/BarButton.qml PROPERTIES QT_RESOURCE_ALIAS BarButton.qml)
set_source_files_properties(qml/SliderRow.qml PROPERTIES QT_RESOURCE_ALIAS SliderRow.qml)
set_source_files_properties(qml/Dropdown.qml PROPERTIES QT_RESOURCE_ALIAS Dropdown.qml)
set_source_files_properties(qml/Calendar.qml PROPERTIES QT_RESOURCE_ALIAS Calendar.qml)
set_source_files_properties(qml/DropdownRow.qml PROPERTIES QT_RESOURCE_ALIAS DropdownRow.qml)
set_source_files_properties(qml/Volume.qml PROPERTIES QT_RESOURCE_ALIAS Volume.qml)
set_source_files_properties(qml/BluetoothPanel.qml PROPERTIES QT_RESOURCE_ALIAS BluetoothPanel.qml)
set_source_files_properties(qml/WifiPanel.qml PROPERTIES QT_RESOURCE_ALIAS WifiPanel.qml)
set_source_files_properties(qml/BatteryPanel.qml PROPERTIES QT_RESOURCE_ALIAS BatteryPanel.qml)
set_source_files_properties(qml/BrightnessPanel.qml PROPERTIES QT_RESOURCE_ALIAS BrightnessPanel.qml)
set_source_files_properties(qml/WeatherPanel.qml PROPERTIES QT_RESOURCE_ALIAS WeatherPanel.qml)
set_source_files_properties(qml/ClipboardPanel.qml PROPERTIES QT_RESOURCE_ALIAS ClipboardPanel.qml)
set_source_files_properties(qml/NotificationsPanel.qml PROPERTIES QT_RESOURCE_ALIAS NotificationsPanel.qml)
set_source_files_properties(qml/Settings.qml PROPERTIES QT_RESOURCE_ALIAS Settings.qml)
set_source_files_properties(qml/DevicesPanel.qml PROPERTIES QT_RESOURCE_ALIAS DevicesPanel.qml)
set_source_files_properties(qml/KdeConnect.qml PROPERTIES QT_RESOURCE_ALIAS KdeConnect.qml)
qt_policy(SET QTP0001 NEW)
qt_add_qml_module(kodabar
    URI KodaBar
    VERSION 1.0
    QML_FILES qml/Main.qml qml/GlassMenu.qml qml/BarButton.qml qml/SliderRow.qml qml/Dropdown.qml qml/Calendar.qml qml/DropdownRow.qml qml/Volume.qml qml/BluetoothPanel.qml qml/WifiPanel.qml qml/BatteryPanel.qml qml/BrightnessPanel.qml qml/WeatherPanel.qml qml/ClipboardPanel.qml qml/NotificationsPanel.qml qml/Settings.qml qml/DevicesPanel.qml qml/KdeConnect.qml qml/KodaSpring.qml
    NO_IMPORT_SCAN
)
target_compile_definitions(kodabar PRIVATE KODABAR_VERSION="${PROJECT_VERSION}")
target_link_libraries(kodabar PRIVATE
    Qt6::Quick
    Qt6::Widgets
    Qt6::DBus
    KF6::ConfigCore
    KF6::Package
    KF6::GlobalAccel
    Plasma::Plasma
    Plasma::PlasmaQuick
    KF6::WindowSystem
    KF6::CoreAddons
    LayerShellQt::Interface
    Qt6::GuiPrivate
    PkgConfig::WaylandClient
)

install(TARGETS kodabar DESTINATION ${KDE_INSTALL_BINDIR})
install(FILES data/io.github.jskrt.kodabar.desktop DESTINATION ${KDE_INSTALL_APPDIR})
install(FILES data/io.github.jskrt.kodabar.svg DESTINATION ${KDE_INSTALL_FULL_ICONDIR}/hicolor/scalable/apps)
install(FILES data/io.github.jskrt.kodabar.metainfo.xml DESTINATION ${KDE_INSTALL_METAINFODIR})
