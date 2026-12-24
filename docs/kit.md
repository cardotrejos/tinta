# Crear una página con TintaKit

Después de [preparar el checkout](instalacion.md#mac), añade la carpeta local [Kit](../Kit) como dependencia Swift Package en Xcode y elige el producto `TintaKit`. Requiere Apple Silicon, macOS 15 o iOS 17 y los XCFrameworks generados por `scripts/prepare.sh`.

## De una idea a un archivo

```swift
import Foundation
import TintaKit

func prioridades(en destino: URL) throws -> Update {
    let pagina = Scene(.focus, title: "Esta mañana", tasks: [
        "Dibujar la primera idea",
        "Hacer una pausa",
        "Revisar la prueba en papel"
    ], minutes: 25)
    let vista = try pagina.render(for: .mono)
    try vista.png().write(to: destino, options: .atomic)
    return try Update(scene: pagina, profile: .mono)
}
```

`render` incluye el reloj y el estado de las tareas. `Update` prepara la página base para que la placa pueda dibujar esos elementos al pulsar los botones. Una vista previa se puede generar sin hardware.

Para probar una lámina, usa `Scene.artwork(0)` y el perfil `.color`. Dale una frase propia con `body`. Con `pin: true` la página permanece hasta que vuelvas a la colección. Las fotos aceptan datos de imagen en `Scene(.photo, photo: datos, fill: true, dither: true)`. El editor usa [estas mismas escenas](../Kit/Sources/TintaKit/Scene.swift).

## Enviar de forma explícita

El siguiente ejemplo es para macOS y reemplaza la página del NOTE4 elegido. El descubrimiento USB se limita a las placas con [respaldo local verificado](instalacion.md#pantallas).

```swift
#if os(macOS)
func enviar(_ pagina: Update, a placa: USBBoard) async throws -> Frame {
    let recibo = try await placa.send(pagina)
    print(recibo.model, recibo.bytes, recibo.crc)
    return try await placa.snapshot()
}

let pantallas = USBBoard.connected()
#endif
```

Muestra las placas de `pantallas` y deja elegir el destino antes de llamar a `enviar`. El kit comprueba el modelo, recibe el CRC32 de la base y lee la página completa. En Foco aplica a la base el estado que devuelve la placa antes de comparar. Una pulsación o el reloj pueden cambiar esa segunda imagen. Usa `status()` para consultar el estado sin enviar otra página.

En macOS y iOS puedes conservar una instancia de [NearbyPrinter](../Kit/Sources/TintaKit/NearbyPrinter.swift) en el hilo principal. Añade `NSBluetoothAlwaysUsageDescription` a la app. Inicia `search(pagina)` con una acción del usuario, muestra `choices` y llama a `choose(_:)` con su selección. El sistema pide el código al emparejar. Observa `phase`, `fraction` y `receipt`. Un progreso de 100 % indica que llegaron los datos. Espera `.finished` para anunciar que terminó el refresco. `cancel()` cierra la sesión local. Si el refresco ya comenzó, puede terminar en la placa.

## Píxeles y paneles nuevos

[Core](../Core/pixels.blood) recorre cada fila de izquierda a derecha, desde la esquina superior izquierda. El primer píxel ocupa los bits altos del primer byte. Cada fila empieza en un byte nuevo y mide `(ancho × bits + 7) / 8` bytes con división entera.

| Perfil | Bits | Códigos en orden | Bytes a 400 × 300 |
| --- | ---: | --- | ---: |
| `.mono` | 1 | negro, blanco | 15 000 |
| `.color` | 2 | negro, blanco, amarillo, rojo | 30 000 |
| `.gray` | 4 | negro a blanco en 16 pasos | 60 000 |

Puedes usar otro tamaño sin tocar el compilador.

```swift
func miniatura(_ rgba: [UInt8]) throws -> Frame {
    let panel = try Panel(width: 296, height: 128, bits: 2,
                          palette: [0,0,0, 255,255,255, 255,255,0, 255,0,0])
    return try Frame(panel: panel, rgba: rgba, dither: true)
}
```

Pasa cuatro bytes RGBA por píxel y una terna RGB por código de tinta. `Frame.damage(from:)` localiza el rectángulo que cambió. Para conectar un tercer modelo debes añadir su perfil, adaptar las dimensiones y la validación de [Engine](../Engine), y proporcionar un controlador de [panel](../Firmware/main) con los pines, la secuencia de encendido y las formas de onda de esa placa. El protocolo actual asume 400 × 300. Las direcciones de flash de la guía solo corresponden a los dos modelos probados.

## Protocolo Tinta v1

La [cabecera](../Kit/Sources/TintaKit/Transfer.swift) de 16 bytes precede a la imagen sin comprimir. El mismo [validador Blood](../Engine/packet.blood) se ejecuta en Apple y en las dos placas.

| Bytes | Contenido |
| --- | --- |
| 0–2 | `54 49 01` en hexadecimal |
| 3 | 0 para imagen, 1 para foco interactivo |
| 4 | 1 o 4 para NOTE4, 2 para NOTE4C |
| 5 | 1 a 90 minutos para foco de 1 bit, 0 para imagen |
| 6 | 1 fija la imagen en NOTE4C, 0 permite la siguiente edición |
| 7 | Reservado en 0 |
| 8–11 | Segundos Unix más el desplazamiento local en ese instante, UInt32 little-endian. Desde 2024 hasta antes de 2100 |
| 12–15 | CRC32 de los bytes de la página base, UInt32 little-endian |

El reloj conserva la hora de pared. Vuelve a sincronizarlo si viajas o cambia el horario de verano. La suma comprueba la integridad de la transferencia. La identidad del interlocutor Bluetooth se gestiona durante el emparejamiento.

### USB

En [el puerto serie](../Firmware/main/wire.c) a 115200, cada comando termina en LF. Una sesión de envío sigue esta secuencia.

1. Consulta `TINTA?` y verifica el modelo.
2. Escribe `TINTA SEND`, LF y los 16 bytes de cabecera.
3. Espera `READY` antes de escribir la imagen binaria completa.
4. Verifica `SHOWN` seguido de un espacio y el CRC32 de la base en ocho dígitos hexadecimales.
5. Con `TINTA READ` se obtiene `FRAME bits tamaño crc`, LF y exactamente ese número de bytes de la imagen visible. Comprueba el CRC32 de esa lectura.

`TINTA TEST semilla` calcula una prueba en memoria sin repintar. `TINTA CLOCK segundos` ajusta el reloj. `TINTA KEY acción` reproduce las [pulsaciones disponibles](../Kit/Sources/TintaKit/Device.swift). Mientras Bluetooth esté activo, cierra la sesión con el botón central antes de enviar por USB.

### Bluetooth LE

Los servicios de NOTE4 y NOTE4C terminan en `31` y `32`, respectivamente. La característica compartida termina en `33`. Los identificadores completos están en [RadioTransfer](../Kit/Sources/TintaKit/RadioTransfer.swift).

1. Activa la radio en la placa y conecta al servicio del modelo elegido. Lee ocho bytes de estado. Los primeros cuatro son versión 1, modelo 1 o 2, fase y un cero reservado. Los cuatro restantes contienen el CRC32 little-endian al finalizar.
2. Con fase 0, escribe la cabecera de una sola vez. Espera la confirmación de cada escritura antes de continuar con bloques de hasta 240 bytes, respetando el máximo negociado.
3. Después del último bloque, la fase 2 indica que el panel sigue trabajando. La fase 3 confirma la página con su CRC32. La fase 4 indica un fallo. La [prueba de hardware](pruebas.md) incluye una lectura independiente por USB.

El adaptador [TintaZectrix](../Kit/Sources/TintaZectrix) queda separado para explorar el SDK de fábrica. El firmware Tinta usa USB y Bluetooth LE.
