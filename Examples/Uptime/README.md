# Call ESP Timer from Blood

[uptime.blood](uptime.blood) exports one function. On the board it reads [ESP Timer](https://docs.espressif.com/projects/esp-idf/en/v5.5.5/esp32s3/api-reference/system/esp_timer.html#obtaining-current-time) and converts microseconds since initialization to whole seconds. On a desktop, the caller supplies the preview value.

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

The `Timer` declaration restricts the call to bare metal. The compiler removes that branch on macOS and WebAssembly. The [manifest](package.blood) declares the exported symbol and the permitted ESP-IDF import.

## Try it without hardware

Use an Apple Silicon Mac running macOS 15 or later with the Apple command line tools, Git and curl. From the Tinta repository root, run the following command.

```sh
./scripts/native.sh --example
```

The script builds the [Blood fork](https://github.com/cardotrejos/blood-esp32), checks the package, runs two host tests and creates `build/uptime/Uptime.h` and `build/uptime/libUptime.a`. It checks that the archive exports `tinta_uptime` and references `esp_timer_get_time`. The build is independent of the app, Rust and ESP-IDF. Leave the displays disconnected if you like.

## Link with ESP-IDF

Copy both generated files into an `uptime` folder inside your ESP-IDF component. Add `esp_timer` to `REQUIRES` in `idf_component_register`, then link the archive.

```cmake
target_include_directories(${COMPONENT_LIB} PRIVATE "${CMAKE_CURRENT_LIST_DIR}/uptime")
target_link_libraries(${COMPONENT_LIB} PUBLIC "${CMAKE_CURRENT_LIST_DIR}/uptime/libUptime.a")
target_link_options(${COMPONENT_LIB} INTERFACE "LINKER:-z,noexecstack")
```

Include `Uptime.h` and call `tinta_uptime(0)` from a task after ESP Timer initialization. The example measures uptime for the current boot. Tinta uses the [board clock](../../Firmware/main/board.c) and [Blood calendar logic](../../Engine/agenda.blood) to select a print by local time.

Use one Blood library per firmware image. To combine the example with Tinta, add the function and its symbol declarations to the `paper` package. Review the [stack and TLS requirements](https://github.com/cardotrejos/blood-esp32/blob/feat/xtensa-esp32s3/docs/targets.md#esp32-s3-static-libraries) before installing a custom build.
