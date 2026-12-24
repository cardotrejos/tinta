# Tinta

**Tres prioridades en el NOTE4. Una lámina nueva cada mañana en el NOTE4C.** Prepara las páginas en el Mac o el iPhone. Los botones, el reloj y la colección funcionan en la pantalla aunque cierres la app.

[Guía de instalación](docs/instalacion.md) · [Kit y protocolo](docs/kit.md) · [Pruebas con hardware](docs/pruebas.md) · [Diseño](DESIGN.md) · [Blood para ESP32-S3](https://github.com/cardotrejos/blood-esp32/pull/1)

| NOTE4 · Foco | NOTE4C · Almanaque |
| --- | --- |
| ![Tres prioridades y un bloque de 25 minutos](docs/media/note4.png) | ![Cordillera con la frase «Hoy basta con llegar hasta la próxima curva»](docs/media/note4c.png) |
| Pulsa el botón central para iniciar o pausar. Mantenlo un segundo para marcar la tarea. | La lámina cambia a las 06:00 del reloj local. Los botones laterales recorren la colección. |

Las dos imágenes son lecturas por USB de las páginas que confirmamos en los paneles físicos de 400 × 300 píxeles. Mira cómo [Cordillera da paso a Lado A a las seis](docs/pruebas.md#el-cambio-de-las-seis).

## El mismo motor en la mesa y en el bolsillo

[Engine](Engine) se compila con Blood para Apple Silicon, iOS y el Xtensa LX7. Decide cuándo cambiar de lámina, ejecuta el temporizador, dibuja los dígitos y comprueba cada cabecera antes de aceptar la página. [Core](Core) convierte la imagen en píxeles de 1, 2 o 4 bits en el dispositivo Apple. [ZeroKit](https://github.com/OskarGroth/ZeroKit) y Metal presentan esos píxeles y reconocen los toques sobre la página. Los formularios y menús son nativos de SwiftUI.

En el ESP32-S3 usamos [ESP-IDF](Firmware) para el arranque, los periféricos, el almacenamiento, el transporte y los controladores de tinta. El [fork experimental de Blood](https://github.com/cardotrejos/blood-esp32) genera objetos ELF32 nativos que se enlazan con el firmware.

![Editor Tinta en macOS con los dos dispositivos conectados por USB](docs/media/mac.png)

## Probar el editor sin una placa

En un Mac con Apple Silicon, instala las [herramientas de desarrollo](docs/instalacion.md#mac). La primera ejecución descarga las dependencias en este checkout, crea los XCFrameworks y genera el proyecto de Xcode.

```sh
git clone https://github.com/cardotrejos/tinta.git
cd tinta
./script/build_and_run.sh --verify
```

También puedes generar páginas desde la terminal sin abrir el editor.

```sh
./scripts/prepare.sh
cd Kit
swift run tinta assets ../build/assets
swift run tinta render ../build/assets/focus.json note4 ../build/prioridades
swift run tinta render ../build/assets/print.json note4c ../build/cordillera
```

Elige **Foco**, **Almanaque**, **Nota** o **Foto**. Toca la mitad derecha de la ilustración para avanzar. En Foco, prueba el reloj y marca tareas en la vista previa. **Enviar** lleva la página al panel. El botón de exportar guarda un PNG sin modificar el dispositivo.

<p align="center">
  <img src="docs/media/iphone.png" alt="Editor de foco en iPhone" width="233">
  <img src="docs/media/ipad.png" alt="Editor de almanaque en iPad" width="413">
</p>

## Conectar las pantallas

- **Mac por USB**. La app comprueba el modelo con el respaldo local, envía la página y lee la imagen para verificarla. Con ⌘R puedes ver lo que conserva el dispositivo y manejar sus botones desde el Mac.
- **Mac o iOS por Bluetooth**. Mantén pulsado subir dos segundos. Busca el equipo desde Tinta y escribe el código en el diálogo del sistema. El panel confirma el CRC32 después de guardar y pintar.
- **Sin conexión**. El NOTE4 conserva tres prioridades y bloques de 1 a 90 minutos. El NOTE4C lleva 32 láminas con frases originales sobre ocho motivos. Puedes fijar una página o volver a la edición del día.

Este firmware es experimental e independiente de ZecTrix. Probamos USB y Bluetooth desde un Mac con dos dispositivos físicos. Probamos la app de iPhone y iPad en simuladores. La radio de un iPhone físico sigue pendiente de validación. Para instalar, usa la [guía con doble respaldo y retorno al firmware de fábrica](docs/instalacion.md#pantallas). La compilación por sí sola nunca escribe en una placa.

## Desarrollar con Tinta

```sh
./scripts/check.sh          # Blood, Swift y el adaptador C sin dispositivos
./scripts/check.sh --usb    # añade 100 comparaciones por placa, sin repintar
./scripts/native.sh         # compila la biblioteca para ESP32-S3
./scripts/native.sh --example  # prueba un ejemplo corto de Blood con ESP Timer
```

Para empezar en Blood, abre [el ejemplo de ESP Timer](Examples/Uptime). Muestra cómo reservar una llamada a ESP-IDF para la placa y probar la misma función en el Mac.

[TintaKit](Kit/Sources/TintaKit) se puede usar sin el editor. Empieza por [un ejemplo de Swift y el formato por cable](docs/kit.md). Para añadir un panel, define su paleta y empaquetado, y proporciona un controlador compatible con su electrónica.

**English.** Tinta is an offline e-paper kit for two ESP32-S3 displays. The same Blood engine runs on Apple devices and on the Xtensa chip. Try the editor with `./script/build_and_run.sh`. See the [hardware report](docs/pruebas.md) and the [English compiler guide](https://github.com/cardotrejos/blood-esp32/blob/feat/xtensa-esp32s3/docs/targets.md#esp32-s3-static-libraries).

## Licencia

El código propio se distribuye bajo [MIT](LICENSE). Consulta las [atribuciones y dependencias](NOTICE.md). El desarrollo contó con asistencia de Codex.
