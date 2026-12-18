cmake_minimum_required(VERSION 3.24)
project(cv_voice VERSION 0.4.6 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

include(FetchContent)
# Das SDK steht unter "all rights reserved" und wird deshalb nicht ins Repo kopiert
FetchContent_Declare(ts3sdk
    GIT_REPOSITORY https://github.com/TeamSpeak-Systems/ts3client-pluginsdk.git
    GIT_TAG 4aa90a53aa150cbf81e13bc97e68c0431b26499f)
FetchContent_Declare(json
    URL https://github.com/nlohmann/json/releases/download/v3.11.3/json.tar.xz)
FetchContent_MakeAvailable(ts3sdk json)

# Versionsangaben in den Dateieigenschaften der DLL (Produktname und -version, auch für die Signatur)
string(REPLACE "." "," CV_VOICE_VERSION_COMMA "${PROJECT_VERSION}")
configure_file(src/version.rc.in ${CMAKE_BINARY_DIR}/version.rc @ONLY)

add_library(cv_voice SHARED
    src/plugin.cpp
    src/ws_server.cpp
    src/audio.cpp
    src/settings.cpp
    ${CMAKE_BINARY_DIR}/version.rc)
target_include_directories(cv_voice PRIVATE ${ts3sdk_SOURCE_DIR}/include)
# Quellen sind UTF-8; ohne /utf-8 liest MSVC sie als Windows-1252 und zerlegt Umlaute in L"..."-Texten
target_compile_options(cv_voice PRIVATE $<$<CXX_COMPILER_ID:MSVC>:/utf-8>)
target_link_libraries(cv_voice PRIVATE nlohmann_json::nlohmann_json ws2_32 bcrypt)
target_compile_definitions(cv_voice PRIVATE WIN32_LEAN_AND_MEAN NOMINMAX _CRT_SECURE_NO_WARNINGS
    CV_VOICE_VERSION="${PROJECT_VERSION}")
set_target_properties(cv_voice PROPERTIES OUTPUT_NAME "cv_voice_win64")

# Installierbares Paket für TeamSpeak (Doppelklick installiert): package.ini + plugins/<dll>
configure_file(package.ini.in ${CMAKE_BINARY_DIR}/package/package.ini @ONLY)
add_custom_command(TARGET cv_voice POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E make_directory ${CMAKE_BINARY_DIR}/package/plugins
    COMMAND ${CMAKE_COMMAND} -E copy $<TARGET_FILE:cv_voice> ${CMAKE_BINARY_DIR}/package/plugins/
    COMMAND ${CMAKE_COMMAND} -E chdir ${CMAKE_BINARY_DIR}/package
        ${CMAKE_COMMAND} -E tar cf ${CMAKE_BINARY_DIR}/cv_voice_${PROJECT_VERSION}.ts3_plugin --format=zip
        package.ini plugins/$<TARGET_FILE_NAME:cv_voice>
    COMMENT "Paket cv_voice_${PROJECT_VERSION}.ts3_plugin")
