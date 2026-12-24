# Atribuciones

El código, las frases y las ilustraciones originales de Tinta se distribuyen bajo [MIT](LICENSE). Este proyecto independiente utiliza componentes de terceros con sus respectivas licencias. Los nombres de los modelos identifican las placas probadas.

## Aplicación y motor

- [Blood 0.0.22](https://github.com/anomalyco/blood/tree/v0.0.22), © 2026 Anomaly. [Licencia MIT](Studio/Resources/Notices/Blood.txt), [avisos de terceros](Studio/Resources/Notices/Blood-Third-Party.txt) y [Unicode](Studio/Resources/Notices/Unicode.txt). Para ESP32-S3 se usa el [fork de desarrollo](https://github.com/cardotrejos/blood-esp32) fijado en [scripts/blood-revision](scripts/blood-revision).
- [ZeroKit](https://github.com/OskarGroth/ZeroKit/tree/0214052b68086297b876bdde1e4df96e17275bcb), © 2026 Oskar Groth / Cindori. [Licencia MIT](Studio/Resources/Notices/ZeroKit.txt). La vista Metal se inspira en la [descripción técnica de su autor](https://oskargroth.com/blog/zerokit-metal-ui).
- El adaptador opcional para el protocolo de fábrica enlaza [zectrix-local-push-sdk](https://github.com/itopinion/zectrix-local-push-sdk/tree/0dc44c31ba70ec0c2a558ec53de902663e45d3d3), © 2025 Shenzhen Xinzhi Future Technology Co., Ltd. y colaboradores. [Licencia MIT](Bridge/Notices/Zectrix.txt) y [aviso de Opus](Bridge/Notices/Opus-COPYING.txt). [Cargo.lock](Bridge/Cargo.lock) registra las versiones de sus dependencias.

## Firmware

- El soporte del panel monocromo utiliza [zectrix-note4-epd-demo](https://github.com/itopinion/zectrix-note4-epd-demo/tree/ca285c98ed0641f86780edb1f5ec77b0335fe649), © 2026 Zectrix Lab. [Licencia MIT](Firmware/Notices/zectrix-epd.txt).
- El controlador de cuatro tintas adapta la [secuencia de inicialización de youn-ink-fourcolor-firmware](https://github.com/LazyYoun/youn-ink-fourcolor-firmware/blob/2bp/firmware/main/boards/zectrix-s3-epaper-4.2/custom_lcd_display.cc), © 2026 macheng2017. [Licencia MIT](Firmware/Notices/youn-ink.txt).
- [ESP-IDF 5.5.5](https://github.com/espressif/esp-idf/tree/v5.5.5) y [Espressif LLVM](https://github.com/espressif/llvm-project/releases/tag/esp-22.1.4_20260825) se instalan por separado. Conserva los avisos de las bibliotecas que enlaces al redistribuir binarios.

## Material publicado

El icono se dibuja con [Core Graphics](scripts/icon.swift). Las páginas se generan a partir de [las escenas](Kit/Sources/TintaKit) y [el motor Blood](Engine). Las capturas de la app usan los ejemplos incluidos. Las imágenes de los dos paneles son lecturas de su memoria gráfica. Las copias de fábrica y los datos de emparejamiento permanecen fuera del repositorio.
