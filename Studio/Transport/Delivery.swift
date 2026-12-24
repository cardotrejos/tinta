import SwiftUI
import TintaKit

struct DeliveryStatus: View {
    let studio: Studio
    var body: some View {
        if let status = studio.loading {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(status).font(.callout)
            }.accessibilityIdentifier("sending")
        } else if let result = studio.message {
            Label(result, systemImage: "checkmark.circle").font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("receipt")
        }
    }
}

struct WirelessSheet: View {
    let studio: Studio
    let update: Update
    @Environment(\.dismiss) private var dismiss
    @State private var radio = NearbyPrinter()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Label("\(update.profile.model) · \(update.profile.title)", systemImage: "rectangle")
                        .font(.headline)
                    details
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .navigationTitle("Enviar por Bluetooth")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(radio.phase == .finished ? "Listo" : "Cerrar") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(width: 430, height: 379)
        #endif
        .onDisappear { radio.cancel() }
        .onChange(of: radio.phase) { _, phase in
            if phase == .finished { studio.message = "\(update.profile.model) confirmó la página por Bluetooth." }
        }
    }

    @ViewBuilder private var details: some View {
        switch radio.phase {
        case .idle:
            Text("Mantén pulsado el botón de subir dos segundos. Cuando aparezcan seis cifras, busca la pantalla aquí.")
            if update.profile == .color {
                Text("El NOTE4C tarda unos 20 segundos en mostrar el código.").studioHint()
            }
            Button("Buscar pantalla") { radio.search(update) }
                .buttonStyle(.borderedProminent).tint(.tintaAction).foregroundStyle(.white).controlSize(.large)
                .accessibilityIdentifier("search")
        case .scanning:
            HStack(spacing: 12) {
                ProgressView().controlSize(.small)
                Text("Buscando \(update.profile.model)…")
            }
            ForEach(radio.choices) { item in
                Button { radio.choose(item) } label: {
                    Label("Conectar con \(item.title)", systemImage: "antenna.radiowaves.left.and.right")
                }.buttonStyle(.bordered).controlSize(.large)
            }
            Text("Elige el equipo que muestra el código. La conexión se cierra después del envío.").studioHint()
        case .connecting: ProgressView("Comprobando el modelo…")
        case .pairing:
            Text("Introduce las seis cifras de la pantalla en el diálogo del sistema.")
            ProgressView("Esperando el emparejamiento…")
        case .writing:
            ProgressView(value: radio.fraction) {
                Text("Enviando \(radio.fraction.formatted(.percent.precision(.fractionLength(0))))")
            }
            Text("Deja Tinta abierta y mantén la pantalla cerca.").studioHint()
        case .painting:
            ProgressView("Actualizando la tinta…")
            Text("Se enviaron los datos. Espera la confirmación del dispositivo.").studioHint()
        case .finished:
            Label("Página confirmada", systemImage: "checkmark.circle").font(.title2)
            if let receipt = radio.receipt {
                Text("\(receipt.bytes) bytes · CRC32 \(String(format: "%08X", receipt.crc))")
                    .monospacedDigit().font(.callout).foregroundStyle(Color.tintaDetail)
            }
        case .failed(let reason):
            Label("Envío sin confirmar", systemImage: "exclamationmark.triangle").font(.headline)
            Text(reason)
            Button("Intentar de nuevo") { radio.search(update) }.buttonStyle(.borderedProminent).tint(.tintaAction).foregroundStyle(.white).controlSize(.large)
        }
    }
}

struct Instructions: View {
    let studio: Studio
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    guide("NOTE4 · Foco", "timer", [
                        "Subir y bajar seleccionan una de tus tres prioridades.",
                        "Pulsa el botón central para iniciar o pausar el contador. Mantenlo un segundo para marcar una tarea.",
                        "Al terminar un bloque, el contador espera a que tú empieces el siguiente."
                    ])
                    guide("NOTE4C · Almanaque", "sun.max", [
                        "Usa los botones laterales para explorar las láminas. Pulsa el central para volver a la de hoy.",
                        "La lámina cambia a las 6 de la mañana según el reloj de la pantalla. Una imagen fija se conserva.",
                        "El cambio de tinta de color tarda unos 20 segundos."
                    ])
                    guide("En ambos modelos", "antenna.radiowaves.left.and.right", [
                        "Mantén pulsado subir dos segundos para mostrar el código Bluetooth. Pulsa el centro para cerrar la conexión.",
                        "Mantén pulsado bajar dos segundos para recuperar la última imagen enviada. Sin imagen, reinicia el bloque de foco en el NOTE4."
                    ])
                    #if os(macOS)
                    guide("Desde el Mac", "cable.connector", [
                        "La conexión por cable requiere el respaldo local y el firmware de Tinta.",
                        "Pulsa ⌘R para leer la página del equipo. Pulsa ⌘Retorno para enviar tu borrador."
                    ])
                    #endif
                }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
            }
            .navigationTitle("Guía de botones")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
        }
        #if os(macOS)
        .frame(width: 470, height: 525)
        #endif
    }

    private func guide(_ heading: String, _ symbol: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(heading, systemImage: symbol).font(.headline)
            ForEach(lines, id: \.self) { line in Text(line).fixedSize(horizontal: false, vertical: true) }
        }
    }
}
