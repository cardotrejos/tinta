# El mismo archivo de Blood en el Mac y el ESP32-S3

[uptime.blood](uptime.blood) exporta una sola función. En la placa lee [ESP Timer](https://docs.espressif.com/projects/esp-idf/en/v5.5.5/esp32s3/api-reference/system/esp_timer.html#obtaining-current-time) y convierte los microsegundos transcurridos desde la inicialización en segundos enteros. Para probar en el escritorio, el llamador proporciona un valor de vista previa.

```blood
@target(os: "baremetal")
priv extern service Timer {
    fn now() -> i64 = "esp_timer_get_time";
}

@export("tinta_uptime")
pub fn elapsed(preview: u32) -> u32 {
    if std.os.target() is .BareMetal {
        let now = provide { Timer } { Timer.now() }
        return seconds(now)
    }
    preview
}
```

La declaración de `Timer` restringe la llamada a la placa. El compilador descarta esa rama al compilar para el Mac o WebAssembly. El [manifiesto](package.blood) enumera el símbolo exportado y el de ESP-IDF al que se permite llamar.

## Probar sin hardware

Prepara [las herramientas del Mac](../../docs/instalacion.md#mac). En la raíz de Tinta ejecuta este comando.

```sh
./scripts/native.sh --example
```

El script compila el [fork de Blood](https://github.com/cardotrejos/blood-esp32), verifica el paquete, ejecuta dos pruebas en el Mac y genera `build/uptime/Uptime.h` y `build/uptime/libUptime.a`. Comprueba que la biblioteca Xtensa exporta `tinta_uptime` y requiere `esp_timer_get_time`. Puedes desconectar las placas para hacerlo.

## Usarlo en una aplicación de ESP-IDF

Copia los dos archivos generados a una carpeta `uptime` bajo tu componente de ESP-IDF. Añade `esp_timer` a `REQUIRES` de `idf_component_register` y después registra la biblioteca.

```cmake
target_include_directories(${COMPONENT_LIB} PRIVATE "${CMAKE_CURRENT_LIST_DIR}/uptime")
target_link_libraries(${COMPONENT_LIB} PUBLIC "${CMAKE_CURRENT_LIST_DIR}/uptime/libUptime.a")
target_link_options(${COMPONENT_LIB} INTERFACE "LINKER:-z,noexecstack")
```

Incluye `Uptime.h` y llama a `tinta_uptime(0)` desde una tarea con ESP Timer inicializado. El ejemplo mide el tiempo del arranque actual. Para cambiar de lámina según la hora del día, Tinta usa [el reloj de la placa](../../Firmware/main/board.c) y el cálculo de [Engine](../../Engine/agenda.blood).

Usa una sola biblioteca Blood por firmware. Para combinar este ejemplo con Tinta, incorpora la función al paquete `paper` y declara los símbolos allí. Revisa [las necesidades de pila y TLS](https://github.com/cardotrejos/blood-esp32/blob/feat/xtensa-esp32s3/docs/targets.md#esp32-s3-static-libraries) antes de instalar tu propia compilación.
