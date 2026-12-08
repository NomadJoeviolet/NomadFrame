cmake_minimum_required(VERSION 3.22)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS ON)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Debug CACHE STRING "Build configuration" FORCE)
endif()

# 板型、启动/链接来源、RTOS 平台与编译工具链均由开发者在根作用域选择，正交解耦。
set(BSP_BOARD dm_mc02_h723 CACHE STRING "Selected BSP board")
set(BSP_STARTUP_LINKER_SOURCE FRAMEWORK CACHE STRING "Selected startup file and linker script source")
set_property(CACHE BSP_STARTUP_LINKER_SOURCE PROPERTY STRINGS FRAMEWORK BOARD)
set(NOMADOS_RTOS freertos CACHE STRING "Selected NomadOS RTOS backend")
set(FIRMWARE_TOOLCHAIN gcc-arm-none-eabi CACHE STRING "Selected compiler toolchain")
set_property(CACHE FIRMWARE_TOOLCHAIN PROPERTY STRINGS gcc-arm-none-eabi armclang iar-arm)

include("${CMAKE_CURRENT_LIST_DIR}/BSP/cmake/select_board.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/BSP/cmake/toolchain/select_toolchain.cmake")

project(NomadFrame LANGUAGES C CXX ASM)

# 三层共同加入这个固件目标，不额外创建框架库。
add_executable(${PROJECT_NAME})
target_include_directories(${PROJECT_NAME} PRIVATE "${PROJECT_SOURCE_DIR}")
add_subdirectory(BSP)
add_subdirectory(NomadOS)
add_subdirectory(App)
