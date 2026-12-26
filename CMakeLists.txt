cmake_minimum_required(VERSION 3.25) # Debian Trixie 3.31

project(libmcp2221a_hid VERSION 0.0.4)

# C++17 — public buffers use ConstByteSpan / MutableByteSpan (mcp2221a_hid_types.hpp)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(MAIN_SRCS
    src/mcp2221a/hid/mcp2221a_hid.cpp
)

set(MAIN_HDRS
    src/mcp2221a/hid/mcp2221a_hid.hpp
    src/mcp2221a/hid/mcp2221a_hid_types.hpp
)

include(tools/LibDist.cmake)
set(_DIST_ROOT "${MCP2221A_HID_DIST_ROOT}")

################################################################################
# Library build
################################################################################
add_library(${PROJECT_NAME} STATIC ${MAIN_SRCS} ${MAIN_HDRS})
set_source_files_properties(${MAIN_HDRS} PROPERTIES HEADER_FILE_ONLY TRUE)

source_group(TREE "${CMAKE_CURRENT_SOURCE_DIR}/src" PREFIX "Source Files" FILES ${MAIN_SRCS})
source_group(TREE "${CMAKE_CURRENT_SOURCE_DIR}/src" PREFIX "Header Files" FILES ${MAIN_HDRS})

target_include_directories(${PROJECT_NAME}
    PUBLIC
        $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src>
        $<INSTALL_INTERFACE:include>
)

################################################################################
# Compiler warnings & platform definitions
################################################################################
set(_MCP_COMMON_CLANG_GCC_WARNINGS
    -Wall
    -Wextra
    -Wnon-virtual-dtor
    -Wcast-align
    -Wunused
    -Wno-overloaded-virtual
    -Wdouble-promotion
    -Wshadow
    -Wpedantic
    -Wmisleading-indentation
    -Wnull-dereference
)

set(_MCP_GCC_EXTRA_WARNINGS
    -Wlogical-op
    -Wduplicated-cond
)

target_compile_options(${PROJECT_NAME} PRIVATE
    $<$<CXX_COMPILER_ID:Clang>:${_MCP_COMMON_CLANG_GCC_WARNINGS}>
    $<$<CXX_COMPILER_ID:GNU>:${_MCP_COMMON_CLANG_GCC_WARNINGS} ${_MCP_GCC_EXTRA_WARNINGS}>
    $<$<CXX_COMPILER_ID:MSVC>:/MP /permissive- /Zc:__cplusplus /EHsc /W4>
)

if(WIN32)
    target_compile_definitions(${PROJECT_NAME} PUBLIC NOMINMAX NOGDI)
endif()

if(MSVC)
    target_compile_definitions(${PROJECT_NAME} PRIVATE _CRTDBG_MAP_ALLOC _BIND_TO_CURRENT_CRT_VERSION)
endif()

################################################################################
# Dependencies (libusb-1.0)
################################################################################
include(tools/Fetchlibusb.cmake)

if(ANDROID)
    find_package(PkgConfig QUIET)
    if(PkgConfig_FOUND)
        pkg_check_modules(LIBUSB QUIET IMPORTED_TARGET libusb-1.0)
    endif()
    if(TARGET PkgConfig::LIBUSB)
        target_link_libraries(${PROJECT_NAME} PUBLIC PkgConfig::LIBUSB)
    endif()
elseif(UNIX AND NOT APPLE)
    find_package(PkgConfig REQUIRED)
    pkg_check_modules(LIBUSB REQUIRED IMPORTED_TARGET libusb-1.0)
    target_link_libraries(${PROJECT_NAME} PUBLIC PkgConfig::LIBUSB)
elseif(MINGW)
    find_package(PkgConfig QUIET)
    if(PkgConfig_FOUND)
        pkg_check_modules(LIBUSB QUIET IMPORTED_TARGET libusb-1.0)
    endif()
    if(TARGET PkgConfig::LIBUSB)
        target_link_libraries(${PROJECT_NAME} PUBLIC PkgConfig::LIBUSB)
    else()
        target_link_libraries(${PROJECT_NAME} PUBLIC usb-1.0)
    endif()
elseif(MSVC)
    target_link_libraries(${PROJECT_NAME} PUBLIC libusb::libusb)
endif()

################################################################################
# Install
################################################################################
option(MCP2221A_HID_INSTALL_PUBLIC_HEADERS "Install public headers of libmcp2221a_hid" ON)

install(TARGETS ${PROJECT_NAME}
        ARCHIVE DESTINATION ${_DIST_ROOT}/lib
        LIBRARY DESTINATION ${_DIST_ROOT}/lib
        RUNTIME DESTINATION ${_DIST_ROOT})

if(MCP2221A_HID_INSTALL_PUBLIC_HEADERS)
    install(FILES
            src/mcp2221a/hid/mcp2221a_hid.hpp
            src/mcp2221a/hid/mcp2221a_hid_types.hpp
            DESTINATION ${_DIST_ROOT}/include/mcp2221a/hid)
endif()

if(MSVC)
    if(TARGET libusb::libusb)
        get_target_property(_LIBUSB_RUNTIME_DLL libusb::libusb IMPORTED_LOCATION_RELEASE)
        if(NOT _LIBUSB_RUNTIME_DLL OR _LIBUSB_RUNTIME_DLL MATCHES "NOTFOUND")
            get_target_property(_LIBUSB_RUNTIME_DLL libusb::libusb IMPORTED_LOCATION)
        endif()
        if(_LIBUSB_RUNTIME_DLL AND NOT _LIBUSB_RUNTIME_DLL MATCHES "NOTFOUND" AND EXISTS "${_LIBUSB_RUNTIME_DLL}")
            install(FILES "${_LIBUSB_RUNTIME_DLL}"
                    DESTINATION ${_DIST_ROOT} COMPONENT LIBRARIES)
        endif()
    endif()
elseif(MINGW)
    find_library(_MCP_LIBUSB_IMPLIB NAMES usb-1.0 libusb-1.0 NO_CMAKE_FIND_ROOT_PATH)
    if(_MCP_LIBUSB_IMPLIB)
        get_filename_component(_libusb_lib_dir "${_MCP_LIBUSB_IMPLIB}" DIRECTORY)
        find_file(_MCP_LIBUSB_RUNTIME_DLL NAMES libusb-1.0.dll
            PATHS "${_libusb_lib_dir}" "${_libusb_lib_dir}/../bin" NO_DEFAULT_PATH)
        if(_MCP_LIBUSB_RUNTIME_DLL)
            install(FILES "${_MCP_LIBUSB_RUNTIME_DLL}"
                    DESTINATION ${_DIST_ROOT} COMPONENT LIBRARIES)
        endif()
    endif()
endif()
