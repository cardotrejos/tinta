# Pruebas con dos pantallas reales

**24 de diciembre de 2026 · Tinta 0.2.0 · ESP32-S3 · ESP-IDF 5.5.5.** Probamos un NOTE4 y un NOTE4C conectados al mismo Mac con Apple Silicon. El firmware ejecuta [el motor Blood](../Engine) compilado a código nativo Xtensa. El [PR de desarrollo](https://github.com/cardotrejos/blood-esp32/pull/1) describe el compilador.

| Comprobación | NOTE4 | NOTE4C |
| --- | --- | --- |
| Arranque y estado | `engine=blood` · Foco, 25 min | `engine=blood` · Almanaque, Cordillera |
| Comparación con el Mac | 100 de 100 | 100 de 100 |
| Envío USB y lectura | 15 000 bytes coincidentes | 30 000 bytes coincidentes |
| Bluetooth LE desde macOS y lectura independiente por USB | 15 000 bytes coincidentes | 30 000 bytes coincidentes |
| CRC32 de la imagen visible | `d2afc341` | `7e352261` |
| Comprobación visual de la tinta | Prioridades y temporizador legibles | Montaña y frase completas, con la orientación correcta |

| Lectura del NOTE4 | Lectura del NOTE4C |
| --- | --- |
| ![Página de prioridades leída por USB](media/note4.png) | ![Cordillera leída por USB](media/note4c.png) |

Las imágenes reconstruyen los píxeles guardados en cada placa. La inspección visual de ambos paneles fue independiente y confirmó el texto y la orientación. Una lectura digital por sí sola no mide el contraste físico, la persistencia de la tinta ni los reflejos.

## El cambio de las seis

En el NOTE4C adelantamos temporalmente el reloj de la placa a las 05:59:51 del día siguiente. Durante el cruce de las 06:00 no se envió ninguna imagen ni pulsación. El contador del panel registró un único refresco de 20,24 segundos. A las 06:00:22 la lectura coincidió en los 30 000 bytes con la segunda entrada de la colección.

| Antes de las 06:00 · Cordillera | Después de las 06:00 · Lado A |
| --- | --- |
| ![Cordillera en el NOTE4C](media/note4c.png) | ![Un disco y la frase «Deja que suene una canción entera»](media/lado-a.png) |
| CRC32 `7e352261` | CRC32 `ac1b9ca0` |

Después restauramos la hora local y verificamos el reloj, la primera edición y los 30 000 bytes originales. La prueba se hizo con alimentación USB y el firmware del dispositivo en modo diario.

## Repetir las comparaciones sin modificar la página

Tras seguir la [guía de instalación](instalacion.md), conecta las placas con sus respaldos originales presentes y cierra otros monitores del puerto serie.

```sh
./scripts/check.sh --usb
cd Kit
swift run tinta usb note4 read ../build/lectura-note4.png
swift run tinta usb note4c read ../build/lectura-note4c.png
```

El diagnóstico `TINTA TEST` ejecuta 100 casos por placa en un búfer temporal monocromo de 400 × 300. El Mac calcula el estado de foco, el índice de edición y el CRC32 de los 15 000 bytes con el mismo [programa](../Engine/packet.blood). El test compara los tres valores con la respuesta por cable. Las 100 pruebas se realizan en memoria. La transferencia de cuatro tintas y la inspección del panel se hicieron por separado.

Los CRC32 de la tabla corresponden a estas páginas y a este momento. Al cambiar la tarea, el reloj o la edición pueden variar. En Foco, la plantilla recibida tenía CRC32 `b843bb29`. Al dibujar el reloj y la selección, la imagen visible pasó a `d2afc341`. El código de [USBBoard.send](../Kit/Sources/TintaKit/USB.swift) comprueba ambos resultados.

## Repetir el recorrido por Bluetooth

Esta prueba **reemplaza la página**. Exporta antes una copia si necesitas conservarla. Un PNG conserva la imagen, pero no el estado interactivo.

1. En el editor elige Foco para NOTE4 o Almanaque para NOTE4C. En el Mac abre la opción de Bluetooth para usar la radio aunque haya un cable conectado.
2. Mantén pulsado el botón de subir dos segundos. Espera a que aparezca el código. La pantalla de color puede tardar unos veinte segundos.
3. Busca la pantalla, elige el modelo e introduce el código solo en el diálogo del sistema. Espera la confirmación de pintura después de la transferencia.
4. Comprueba la imagen física y léela por USB. Con el contenido de ejemplo, compara los píxeles con los del editor. Para dejar el NOTE4C en la edición diaria, vuelve a la colección con sus botones.

En ambos equipos se completaron la detección, conexión, autenticación, escritura, pintura y confirmación. La lectura por cable coincidió después de cada envío. Al terminar, el NOTE4 conservó el foco en pausa y el NOTE4C volvió al almanaque diario. El reloj estaba activo en las dos placas.

## Comprobaciones de desarrollo

- **Motor e interfaz de programación.** `scripts/check.sh` comprueba los paquetes Blood, ejecuta sus 12 pruebas, las 7 de Swift y el adaptador de protocolo C con AddressSanitizer y UndefinedBehaviorSanitizer.
- **Instalador.** Seis [pruebas con memoria simulada](../scripts/test_device.py) verifican el orden de escritura, la reinstalación, el retorno a la tabla original y el rechazo de copias divergentes, modelos o placas distintos, particiones solapadas y errores de lectura. Después de compilar el firmware, ejecuta `vendor/ink-lab/idf-venv/bin/python scripts/test_device.py -v`. Estas pruebas no abren puertos.
- **Compilador.** Se enlazaron los dos firmwares con la biblioteca generada por [2e7a8895](https://github.com/cardotrejos/blood-esp32/commit/2e7a8895) y Espressif Clang 22.1.4. La versión que distingue `.BareMetal` de `.Wasm` produjo la misma cabecera y los mismos 15 objetos ELF32 en el mismo orden. Cuatro nombres de miembro del archivo cambiaron. La comparación se hizo sobre los bytes de cada objeto.
- **Ejemplo de periférico.** [Uptime](../Examples/Uptime) pasó dos pruebas en la Mac. Comprobamos con el enlazador Xtensa que la referencia a `esp_timer_get_time` se resuelve con `libesp_timer.a` de ESP-IDF. El módulo WebAssembly del mismo archivo devolvió los cuatro valores de prueba sin importar símbolos. El ejemplo se comprobó por separado del firmware instalado.
- **Mac.** Se probaron las vistas de Foco, Almanaque, Nota y Foto. Nueve capturas de la ventana se compararon con la página esperada tras cambiar de editor, edición y duración. Se comprobó que Metal actualiza la imagen al cambiar la página. La entrega y la lectura usaron los componentes reales de la app en un ejecutable de prueba.
- **iPhone y iPad.** XCUITest verificó en simuladores la navegación, los toques sobre la página, la selección de 15, 25 y 45 minutos, los tamaños de texto de accesibilidad y las vistas de envío claras y oscuras. El texto de ayuda y el estado seleccionado se revisaron en capturas reales. El envío Bluetooth desde un iPhone físico queda pendiente.
- **Límites.** Dos placas y una sesión de pruebas no establecen la autonomía de batería, el desgaste a largo plazo ni la compatibilidad con otras revisiones. El adaptador Wi-Fi del firmware de fábrica y el retorno completo a la aplicación original quedan sin validación física en esta versión.

## Dos hallazgos en la placa

El primer programa de prueba descubrió que un prólogo Xtensa podía sobrescribir el sexto argumento en el registro A7. El compilador omite el puntero de marco en este destino y conserva las comprobaciones de límites. La integración también requirió reservar más pila para las tareas IPC de ESP-IDF al añadir datos locales por hilo. En esta compilación, con 3072 bytes por tarea IPC, el menor margen observado tras el emparejamiento superó los 1600 bytes. Consulta [la guía del destino](https://github.com/cardotrejos/blood-esp32/blob/feat/xtensa-esp32s3/docs/targets.md#esp32-s3-static-libraries) antes de cambiar la carga o incorporar otra biblioteca.
