# Instalar Tinta

## Mac

Probado en Apple Silicon con Xcode 27 y XcodeGen 2.49.1. La aplicación requiere macOS 15 o posterior y el destino móvil requiere iOS 17 o posterior. Selecciona una instalación completa de Xcode. Necesitas `git`, `curl`, `xcodegen`, `cmake`, `rustup` y `cargo` en el PATH. El instalador de Rust de [rustup](https://rustup.rs/) incluye Cargo. Si ya usas Homebrew puedes instalar las dos utilidades de proyecto con `brew install xcodegen cmake`.

Desde la raíz del checkout ejecuta lo siguiente.

```sh
./scripts/prepare.sh
./script/build_and_run.sh --verify
```

El primer comando fija las revisiones de ZeroKit y de los componentes ZecTrix, comprueba el SHA-256 del archivo de Blood 0.0.22, prepara Rust 1.99.1 en `vendor/ink-lab/rustup` y compila las bibliotecas para Apple Silicon, dispositivos iOS y simuladores arm64. El puente Rust da soporte a los adaptadores de firmware anterior de la CLI. El segundo comando abre el editor. Menú **Pantalla**, ⌘1 a ⌘4 para elegir página, ⌘E para exportar, ⌘R para leer por USB y ⌘Retorno para enviar.

## iPhone y iPad

1. Tras ejecutar `./scripts/prepare.sh`, abre `Tinta.xcodeproj` y elige el esquema `TintaIOS`.
2. Selecciona un simulador arm64 para probar la edición, la navegación y la exportación. La conexión Bluetooth requiere un dispositivo real.
3. Para instalar en tu dispositivo, selecciona tu equipo de desarrollo en *Signing & Capabilities*, usa un identificador de aplicación disponible y ejecuta el proyecto. No se incluyen perfiles ni claves de firma.

## Pantallas

**Haz una copia antes de instalar.** Las dos placas probadas usan un ESP32-S3 con flash de 16 MiB y PSRAM de 8 MiB. Existen variantes. El instalador comprueba la identidad USB, la protección de la memoria, la tabla y el modelo, y se detiene si encuentra una disposición desconocida. No uses `idf.py flash`, `erase-flash` ni una imagen de otro equipo. No interrumpas la alimentación durante la instalación.

### 1. Construir sin conectar la placa

Usa [ESP-IDF 5.5.5](https://github.com/espressif/esp-idf/releases/tag/v5.5.5) con las herramientas para ESP32-S3 y [uv](https://docs.astral.sh/uv/). Si ya dispones del entorno, apunta `IDF_PATH` a él. Para una instalación nueva, desde la raíz de Tinta puedes ejecutar lo siguiente en una terminal limpia.

```sh
export IDF_PATH="$HOME/esp/esp-idf-v5.5.5"
git clone --recursive --branch v5.5.5 https://github.com/espressif/esp-idf.git "$IDF_PATH"
"$IDF_PATH/install.sh" esp32s3
```

Elige **un modelo** y compílalo. La primera vez se descargan Espressif Clang y la revisión del compilador indicada en `scripts/blood-revision`. Blood 0.0.22 comprueba la forma exacta de su enumeración de sistemas. El script usa [una revisión intermedia](../scripts/blood-bootstrap-revision) para construir el compilador que reconoce `BareMetal` y su biblioteca estándar. La compilación inicial puede tardar varios minutos. Los siguientes usos reutilizan la caché local. El script crea un entorno de Python aislado para ESP-IDF con esptool 4.14.0.

```sh
model=note4   # para el panel de color cambia a note4c
./scripts/firmware.sh "$model"
```

### 2. Obtener dos lecturas idénticas

Conecta únicamente la placa que corresponda. Usa su cable de datos y el puerto de llamada de macOS. Sustituye el valor de `port` por la ruta que te indique el sistema.

```sh
py="$PWD/vendor/ink-lab/idf-venv/bin/python"
"$py" -m serial.tools.list_ports -v
port=/dev/cu.usbmodemXXXX
backup="$HOME/Library/Application Support/Tinta/Respaldo-$(date +%F)"
"$py" scripts/backup.py "$model" "$port" "$backup"
```

Guarda la carpeta privada completa. Las dos imágenes de flash y `manifest.json` pertenecen a **una sola placa** y pueden contener datos personales. Conserva una segunda copia fuera del checkout y no publiques los archivos. Tinta descubre por USB las placas de las carpetas `Respaldo-*` con su manifiesto local. Si ya instalaste Tinta, usa el directorio del respaldo original.

### 3. Verificar e instalar

```sh
"$py" scripts/device.py "$model" "$backup"
"$py" scripts/device.py "$model" "$backup" --port "$port" --action check
```

El primer comando compara las dos copias y la imagen compilada sin abrir el puerto. El segundo reinicia la placa para contrastar sus datos sin escribir la flash. Si los dos pasan, cierra cualquier monitor de serie e instala con el siguiente comando.

```sh
"$py" scripts/device.py "$model" "$backup" --port "$port" --action install
```

El instalador escribe la aplicación en el banco de reserva, la vuelve a leer y selecciona la nueva tabla al final. Conserva el cargador y la aplicación originales. Tinta usa su propia partición NVS dentro del banco. La tabla está en `0x8000`. Espera a que haya terminado el refresco de la pantalla, especialmente en el panel de color.

| Modelo | Proyecto original verificado | Inicio de reserva | App Tinta | NVS Tinta |
| --- | --- | --- | --- | --- |
| NOTE4 | `xiaozhi` | `0x610000` | `0x360000` | `0x90000` |
| NOTE4C | `note4c_starter` | `0x410000` | `0x360000` | `0x90000` |

### 4. Poner el reloj en hora y probar

```sh
(cd Kit && swift run tinta usb "$model" clock)
(cd Kit && swift run tinta usb status)
(cd Kit && swift run tinta usb verify "$model")
```

Cada envío también incluye la hora local del equipo Apple. Si cambias de zona horaria o hay un cambio estacional, vuelve a sincronizar. Repite la secuencia de construcción y respaldo para la segunda placa con su modelo y puerto. El Mac puede usar ambas simultáneamente.

### Regresar a la aplicación de fábrica

Con el modelo correcto, el puerto actual y la ruta **original** de `backup`, puedes volver a seleccionar la tabla del fabricante.

```sh
"$py" scripts/device.py "$model" "$backup" --port "$port" --action restore
```

Esta acción selecciona el arranque original. Conserva los datos de Tinta en el banco de reserva. Una actualización OTA del fabricante puede reutilizarlo. Si la herramienta detecta otra tabla, otra aplicación o un cargador cambiado, detente y conserva ambas lecturas para la recuperación.
