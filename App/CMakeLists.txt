file(GLOB_RECURSE APP_SOURCES CONFIGURE_DEPENDS
    RELATIVE "${CMAKE_CURRENT_SOURCE_DIR}"
    "${CMAKE_CURRENT_SOURCE_DIR}/*.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/*.cpp")
list(FILTER APP_SOURCES EXCLUDE REGEX "^board/")

if(APP_SOURCES)
    target_sources(${CMAKE_PROJECT_NAME} PRIVATE ${APP_SOURCES})
endif()
target_include_directories(${CMAKE_PROJECT_NAME} PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")
target_link_libraries(${CMAKE_PROJECT_NAME} units::units etl::etl eigen)
# 板级生成的外设默认全部开放托管（未调用 init() 的端口零静态开销）；
# 如需单独收敛或关闭某外设，可通过 target_compile_definitions 覆盖 NOMADOS_*_RUNTIME_MASK。
