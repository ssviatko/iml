# qconsole: the IML console in Qt 6 (see README.md). It shares memio_driver.c, sound.c and
# the character ROM with fconsole, one directory up.
cmake_minimum_required(VERSION 3.19)
project(qconsole LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 6.5 REQUIRED COMPONENTS Widgets)
find_package(Threads REQUIRED)
# sound through ALSA when its headers are there (libasound2-dev / alsa-lib); without them it
# builds anyway and the sounds play in silence, as with fconsole
find_package(ALSA)

qt_standard_project_setup()

set(IML_DIR ${CMAKE_CURRENT_SOURCE_DIR}/..)

qt_add_executable(qconsole
    main.cpp
    consolewindow.cpp consolewindow.h
    screenwidget.cpp screenwidget.h
    preferencesdialog.cpp preferencesdialog.h
    iml_link.c iml_link.h
    ${IML_DIR}/memio_driver.c
    ${IML_DIR}/g3d.c
    ${IML_DIR}/sound.c
)
# memio_driver.c uses its const variables as case labels, which gcc only accepts when it
# optimizes: the C files are always built -O3, as the Makefile builds them (Debug too)
set_source_files_properties(iml_link.c ${IML_DIR}/memio_driver.c ${IML_DIR}/g3d.c ${IML_DIR}/sound.c
    PROPERTIES COMPILE_OPTIONS "-O3")
target_include_directories(qconsole PRIVATE ${CMAKE_CURRENT_SOURCE_DIR} ${IML_DIR})
target_link_libraries(qconsole PRIVATE Qt6::Widgets Threads::Threads m)
if(ALSA_FOUND)
    target_compile_definitions(qconsole PRIVATE HAVE_ALSA)
    target_link_libraries(qconsole PRIVATE ALSA::ALSA)
else()
    message(STATUS "qconsole: no ALSA headers, the sound plays in silence")
endif()
