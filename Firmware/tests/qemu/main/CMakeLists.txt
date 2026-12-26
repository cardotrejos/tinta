set(kit "${CMAKE_CURRENT_LIST_DIR}/../../../../build/device")
idf_component_register(SRCS "../../protocol_test.c" "../../../main/protocol.c"
                       INCLUDE_DIRS "../../../main" "${kit}" REQUIRES esp_rom)
target_link_libraries(${COMPONENT_LIB} PUBLIC "${kit}/libTintaPaper.a")
target_compile_definitions(${COMPONENT_LIB} PRIVATE TINTA_SAMPLES=1)
