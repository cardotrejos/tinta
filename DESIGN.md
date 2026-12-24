---
name: Tinta
description: Editor nativo de páginas de tinta electrónica para NOTE4 y NOTE4C.
colors:
  tinta-action: "rgb(70% 12.5% 8%)"
  acento-claro: "rgb(73% 15% 10%)"
  acento-oscuro: "rgb(100% 44% 37%)"
  marco: "rgb(97.2% 97.2% 97.2%)"
  papel: "#FFFFFF"
  negro: "#000000"
  amarillo-impreso: "#FFFF00"
  rojo-impreso: "#FF0000"
typography:
  titulo-foco:
    fontFamily: "Helvetica Neue"
    fontSize: "26px"
    fontWeight: 700
  prioridad:
    fontFamily: "Helvetica Neue"
    fontSize: "20px"
    fontWeight: 500
  ficha-lamina:
    fontFamily: "Menlo"
    fontSize: "13px"
    fontWeight: 700
  frase-lamina:
    fontFamily: "Georgia"
    fontSize: "26px"
    fontWeight: 700
  titulo-nota:
    fontFamily: "Helvetica Neue"
    fontSize: "31px"
    fontWeight: 700
  mensaje-nota:
    fontFamily: "Georgia"
    fontSize: "40px"
    fontWeight: 700
rounded:
  miniatura: "3pt"
  seleccion: "5pt"
  marco: "12pt"
spacing:
  borde-miniatura: "3pt"
  etiqueta: "8pt"
  miniaturas: "10pt"
  marco: "12pt"
  margen-movil: "20pt"
  herramientas: "21pt"
  columnas: "30pt"
components:
  marco:
    backgroundColor: "{colors.marco}"
    rounded: "{rounded.marco}"
    padding: "{spacing.marco}"
  pagina:
    backgroundColor: "{colors.papel}"
    textColor: "{colors.negro}"
    width: "400px"
    height: "300px"
  prioridad-activa:
    backgroundColor: "{colors.negro}"
    textColor: "{colors.papel}"
    typography: "{typography.prioridad}"
  ficha-lamina:
    typography: "{typography.ficha-lamina}"
    textColor: "{colors.negro}"
  frase-lamina:
    typography: "{typography.frase-lamina}"
    textColor: "{colors.negro}"
  miniatura:
    width: "88pt"
    height: "66pt"
    rounded: "{rounded.miniatura}"
  miniatura-seleccionada:
    rounded: "{rounded.seleccion}"
    padding: "{spacing.borde-miniatura}"
  duracion-elegida:
    backgroundColor: "{colors.tinta-action}"
    textColor: "{colors.papel}"
  boton-principal:
    backgroundColor: "{colors.tinta-action}"
    textColor: "{colors.papel}"
---
# Design System: Tinta

## Overview

**Creative North Star: "La página de tinta"**

La página ocupa el centro del espacio de trabajo. El marco claro permite reconocer sus límites tanto en una ventana oscura del Mac como en el fondo blanco del teléfono. SwiftUI coloca el destino, las herramientas y el estado de envío fuera de la imagen.

Foco destaca una prioridad al invertir los colores de su fila. En Almanaque, una ilustración de cuatro tintas comparte el papel con el nombre de la obra, el número de lámina y una frase. Al pasar del borrador a una lectura USB, la página conserva su lugar y cambian la etiqueta y los controles.

**Key Characteristics:**

- Página de 400 × 300 píxeles con proporción 4:3.
- Controles nativos con símbolos y etiquetas en español.
- Rojo de acción en los controles y cuatro tintas en el NOTE4C.
- Origen de la imagen y destino visibles junto a la página.

## Colors

### Primary

El **rojo de acción** (`tintaAction`) lleva texto blanco en el botón principal y en la duración elegida. Los botones de texto y los enlaces usan el acento de la apariencia actual, más luminoso en modo oscuro. [TintaApp.swift](Studio/App/TintaApp.swift) define los tres valores.

### Neutral

El papel permanece blanco y el marco es ligeramente más oscuro. El texto de ayuda y los datos del equipo usan el color principal del sistema al 76 % de opacidad. En el Mac, el fondo central añade el color secundario al 7,8 % sobre el fondo de ventana.

### Tintas del panel

[Panel](Kit/Sources/TintaKit/Pixels.swift) define los valores RGB y su orden. El NOTE4 admite blanco y negro a 1 bit o 16 grises a 4 bits, con pasos de 17 por canal. Foco usa 1 bit. El NOTE4C codifica negro, blanco, amarillo y rojo, en ese orden, a 2 bits. Los colores del panel se mantienen al cambiar la apariencia de la app.

## Typography

**Interfaz.** SwiftUI adapta el tamaño a la plataforma y a las preferencias de lectura. Los grupos usan `.headline`, el nombre de la lámina usa `.title3` seminegrita y las ayudas usan `.callout`. El contador, las duraciones y el número de edición usan cifras de ancho fijo.

**Papel.** Los tamaños de la tabla de estilos son los máximos en píxeles del lienzo. [Scene.swift](Kit/Sources/TintaKit/Scene.swift) y [Almanac.swift](Kit/Sources/TintaKit/Almanac.swift) ajustan el texto en pasos de un píxel. En los párrafos, la distancia entre líneas de base equivale al tamaño elegido más 4 px.

| Página | Elemento | Familia y peso | Intervalo |
| --- | --- | --- | --- |
| Foco | Encabezado y prioridades | Helvetica Neue Bold y Medium | 18–26 px y 14–20 px |
| Almanaque | Nombre en mayúsculas y número | Menlo Bold | 10–13 px y 13 px fijo |
| Almanaque | Frase | Georgia Bold | 16–26 px |
| Nota | Título y mensaje | Helvetica Neue Bold y Georgia Bold | 16–31 px y 18–40 px |

## Layout

Las medidas de la interfaz se expresan en puntos y las de la página en píxeles. [PaperSurface](Studio/Preview/PaperSurface.swift) dibuja una sola textura con ZeroKit y Metal y escala las zonas de interacción junto con la página.

- **Mac.** [Desktop](Studio/Workspace/Desktop.swift) sitúa la navegación a la izquierda (175–244 pt, ideal de 197 pt), la página en el centro (hasta 660 pt con marco) y el inspector a la derecha (307 pt). El inspector mantiene el estado y la acción al pie mientras se desplazan las herramientas.
- **iPhone y iPad.** [Mobile](Studio/Workspace/Mobile.swift) apila la página, su etiqueta, las acciones y el editor en una columna de hasta 650 pt con márgenes laterales de 20 pt. Si el ancho alcanza 860 pt, es al menos igual a la altura y el texto está fuera de los tamaños de accesibilidad, aparecen dos columnas separadas por 30 pt. El editor ocupa el 40 % del ancho hasta un máximo de 355 pt.
- **Almanaque.** La ilustración ocupa los primeros 183 px. Una línea negra de 2 px separa el dibujo de la ficha. La frase se centra verticalmente en un espacio de 368 × 82 px.

## Elevation & Depth

[PrintBench](Studio/Preview/PrintBench.swift) separa el marco del fondo con una sombra negra al 12 %, radio de 12 pt y desplazamiento vertical de 7 pt. La textura queda plana. Al entrar o salir de la lectura USB, el cambio se anima con `easeOut` durante 0,18 s. Reducir movimiento desactiva esa animación.

## Shapes

La página tiene esquinas rectas y un borde interior negro de 0,6 pt al 12 %. El marco deja 12 pt alrededor de la imagen y redondea sus esquinas con una curva continua de 12 pt. Los campos de texto usan el borde redondeado de SwiftUI. Las duraciones rápidas usan cápsulas.

## Components

**Navegación.** Foco, Almanaque, Nota y Foto conservan el mismo orden en las pestañas de iOS y en la barra lateral del Mac. En el Mac, «Cada día» agrupa los dos primeros y «Crear» reúne los otros dos. El estado de los equipos conectados queda al pie de la barra lateral.

**Página y origen.** Un ojo acompaña «Vista previa» y un cable acompaña «Leída por USB». La etiqueta queda encima de la página en el Mac y debajo en iOS. Si falta espacio, el destino pasa a una segunda línea. Durante la preparación aparece «Preparando la página…». Si el contenido excede el espacio disponible, la página muestra cómo corregirlo y el envío queda desactivado.

**Foco.** Las tres filas se suceden cada 43 px. [Blood](Engine/paint.blood) invierte la fila seleccionada y dibuja cada casilla según su estado. «Probar» inicia el contador local. El selector admite de 1 a 90 minutos. Los accesos de 15, 25 y 45 minutos muestran una marca junto a la opción elegida y se apilan cuando falta espacio.

**Colección.** [PrintStrip](Studio/Workspace/PageTools.swift) centra la lámina elegida en una tira horizontal. Las miniaturas de 88 × 66 pt se separan 10 pt. Un contorno de acento de 2 pt rodea la selección con 3 pt de margen. Cada botón anuncia el nombre y la posición de la obra.

**Texto y foto.** Los campos crecen de 1 a 3 líneas por prioridad, de 2 a 5 por frase y de 4 a 9 para el mensaje de Nota. En Foto, «Ajustar» conserva la imagen completa y «Llenar» recorta desde el centro. El interruptor «Tramado» permite recuperar detalle con puntos de tinta.

**Lectura del Mac.** Tras comprobar la imagen por USB, el inspector sustituye los campos por datos del equipo. Los controles bajo la página actúan en el dispositivo. «Actualizar lectura» recupera otra imagen y «Volver al borrador» devuelve las herramientas de edición.

**Envío.** El botón principal usa el estilo prominente grande de SwiftUI. [Studio](Studio/App/Studio.swift) lo habilita en edición cuando el borrador actual se ha dibujado sin errores y la app está libre. [Bluetooth](Studio/Transport/Delivery.swift) muestra el modelo y el formato antes de buscar. El porcentaje indica la transferencia. Después aparecen «Actualizando la tinta…» y, al recibir la confirmación, «Página confirmada». Si falla, «Envío sin confirmar» conserva el motivo y ofrece «Intentar de nuevo».

## Do's and Don'ts

### Do:

- **Do** · Conserva el papel claro y la proporción 4:3 en ambas apariencias.
- **Do** · Muestra el modelo y el formato junto al origen de la imagen.
- **Do** · Mantén las áreas de interacción de `hitTarget()` en al menos 44 × 44 pt en iOS y 20 × 21 pt en el Mac.

### Don't:

- **Don't** · No presentes una prueba local como una lectura del equipo.
- **Don't** · No uses el rojo de los botones como tinta del NOTE4C.
- **Don't** · No anuncies la confirmación al terminar la transferencia.
