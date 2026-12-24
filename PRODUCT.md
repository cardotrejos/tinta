# Tinta

## Platform

ios

También hay una app nativa de macOS para Apple Silicon, una CLI y dos superficies de tinta electrónica de 400 × 300 píxeles.

## Stack

SwiftUI estructura el editor. ZeroKit compone la página con Metal. TintaKit prepara el contenido y verifica la entrega. El mismo código Blood dibuja el temporizador en Apple Silicon y en el ESP32-S3. ESP-IDF conecta botones, reloj, memoria, USB, Bluetooth y panel.

## Users

Personas que quieren tener una prioridad a la vista al trabajar y encontrar una ilustración distinta al empezar el día. Quienes construyen sus propias pantallas pueden usar el motor y el protocolo por separado.

## Product Purpose

Preparar tres prioridades y una sesión de foco en el NOTE4. Elegir una lámina o dejar que el NOTE4C cambie de obra y frase por la mañana. Después de enviar la página, ambos deben poder seguir funcionando sin abrir la app.

## Operating Context

En el escritorio, el Mac dispone de USB y puede recuperar la imagen guardada. Desde el teléfono, la conexión Bluetooth se abre expresamente en la pantalla. La escritura y el refresco de tinta son pasos distintos. La tinta de color tarda unos veinte segundos en cambiar.

## Capabilities and Constraints

La página del NOTE4 usa uno o cuatro bits por píxel. El foco interactivo usa uno. El NOTE4C dispone de negro, blanco, rojo y amarillo. Nunca se debe presentar una previsualización como una lectura de la pantalla. Un dibujo demasiado grande debe poder corregirse antes del envío.

## Brand Commitments

Preservar el contraste de la página de prioridades y las ilustraciones en cuatro tintas. Usar español directo, símbolos nativos y una jerarquía que deje el protagonismo a la página. El rojo de la impresión identifica la acción principal.

## Evidence on Hand

Las [prioridades](docs/media/note4.png) y la [lámina del día](docs/media/note4c.png) son lecturas USB reales, comprobadas visualmente en las dos pantallas.

## Product Principles

- La edición se queda en el dispositivo Apple hasta que se decida enviar.
- Mostrar el destino antes de tocar el panel.
- Distinguir entre elegir, transferir, pintar y confirmar.
- Compartir el código y los ejemplos sin compartir los datos personales de la placa.
