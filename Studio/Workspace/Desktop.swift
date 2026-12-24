#if os(macOS)
import SwiftUI
import TintaKit

struct Desktop: View {
    @Bindable var studio: Studio
    @State private var visibility = NavigationSplitViewVisibility.all

    var body: some View {
        NavigationSplitView(columnVisibility: $visibility) {
            List(selection: Binding<Editor?>(get: { studio.editor }, set: { value in
                if let value { studio.select(value) }
            })) {
                Section {
                    choice(.focus)
                    choice(.almanac)
                } header: {
                    Text("Cada día").foregroundStyle(Color.tintaDetail)
                }
                Section {
                    choice(.note)
                    choice(.photo)
                } header: {
                    Text("Crear").foregroundStyle(Color.tintaDetail)
                }
            }
            .listStyle(.sidebar)
            .disabled(studio.busy)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(alignment: .leading, spacing: 16) {
                    Equipment(studio: studio, profile: .mono)
                    Equipment(studio: studio, profile: .color)
                    Divider()
                    Button { studio.sheet = .manual } label: {
                        Label("Guía de botones", systemImage: "questionmark.circle")
                    }.buttonStyle(.plain)
                }
                .padding(18)
            }
            .navigationSplitViewColumnWidth(min: 175, ideal: 197, max: 244)
            .navigationTitle("Tinta")
        } detail: {
            HStack(spacing: 0) {
                desktopBench
                Divider()
                inspector.frame(width: 307)
            }
            .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
            .navigationTitle(studio.editor.title)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { studio.export() } label: {
                        Label("Exportar PNG", systemImage: "square.and.arrow.up")
                    }
                    .help("Exportar PNG")
                    .disabled(studio.visibleFrame == nil || studio.busy || (studio.live == nil && !studio.canSend))
                    Button {
                        if studio.live != nil { studio.live = nil }
                        else { studio.inspectUSB() }
                    } label: {
                        Label(studio.live != nil ? "Editar" : "Leer por USB",
                              systemImage: studio.live != nil ? "pencil" : "cable.connector")
                    }
                    .labelStyle(.titleAndIcon)
                    .help(studio.live != nil ? "Volver al borrador" : "Leer la página del \(studio.profile.model)")
                    .disabled(studio.busy || (studio.live == nil && !studio.devices.usable(studio.profile.model)))
                    .accessibilityIdentifier("read-device")
                    Menu {
                        Button("Enviar por Bluetooth…") { studio.wireless() }.disabled(!studio.canSend)
                        Divider()
                        Group {
                            Button("Sincronizar reloj") { studio.setClock() }
                            Button("Probar Blood en el dispositivo") { studio.verifyUSB() }
                        }.disabled(studio.busy || !studio.devices.usable(studio.profile.model))
                        Button("Guía de botones") { studio.sheet = .manual }
                    } label: {
                        Label("Opciones de la pantalla", systemImage: "ellipsis.circle")
                    }.accessibilityIdentifier("device-menu")
                }
            }
        }
    }

    private func choice(_ editor: Editor) -> some View {
        Label(editor.title, systemImage: editor.symbol).tag(editor)
            .padding(.vertical, 4).accessibilityIdentifier("editor-\(editor.rawValue)")
    }

    private var desktopBench: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            VStack(spacing: 16) {
                ProofLabel(studio: studio)
                PrintBench(studio: studio)
            }
            .frame(maxWidth: 660)
            PreviewActions(studio: studio)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 38)
        .padding(.vertical, 24)
        .background(Color.secondary.opacity(0.078))
    }

    private var inspector: some View {
        VStack(spacing: 0) {
            ScrollView {
                Group {
                    if studio.live != nil { Readout(studio: studio) }
                    else { PageTools(studio: studio) }
                }.padding(.horizontal, 21).padding(.vertical, 23)
            }
            Divider()
            VStack(spacing: 12) {
                DeliveryStatus(studio: studio)
                if studio.live != nil {
                    Button("Volver al borrador") { studio.live = nil }
                        .controlSize(.large).disabled(studio.busy)
                        .accessibilityIdentifier("return-draft")
                } else {
                    let cable = studio.devices.usable(studio.profile.model)
                    Button {
                        if cable { studio.sendUSB() }
                        else { studio.wireless() }
                    } label: {
                        Label(cable ? "Enviar a \(studio.profile.model)" : "Enviar por Bluetooth",
                              systemImage: cable ? "arrow.up.forward" : "antenna.radiowaves.left.and.right")
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large).buttonStyle(.borderedProminent).tint(.tintaAction).foregroundStyle(.white)
                    .disabled(!studio.canSend)
                    .accessibilityIdentifier("send-page")
                }
            }
            .padding(19)
        }
    }
}

private struct Equipment: View {
    let studio: Studio
    let profile: Profile
    var body: some View {
        Button {
            studio.select(profile == .color ? .almanac : .focus)
            studio.chooseProfile(profile)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "rectangle")
                    .font(.title2)
                    .symbolRenderingMode(.hierarchical)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.model).font(.headline)
                    Text(studio.devices.label(profile.model)).font(.caption).foregroundStyle(Color.tintaDetail)
                }
                Spacer(minLength: 0)
                if studio.devices.usable(profile.model) {
                    Image(systemName: "checkmark.circle").foregroundStyle(Color.tintaDetail)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(studio.busy)
        .accessibilityIdentifier("model-\(profile.rawValue)")
    }
}

private struct Readout: View {
    let studio: Studio
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(studio.profile.model).font(.title.bold())
            if let status = studio.devices.statuses[studio.profile.model] {
                Grid(alignment: .leading, horizontalSpacing: 23, verticalSpacing: 13) {
                    row("Motor", status.fields["engine"] == "blood" ? "Blood" : "Sin identificar")
                    row("Firmware", status.fields["v"] ?? "—")
                    row("Reloj", status.clockValid ? "Sincronizado" : "Revisar")
                    if let index = status.index, status.mode == "daily" || status.mode == "browse" {
                        row("Lámina", "\(index + 1) de 32")
                    }
                    if let f = status.focus, status.mode == "focus" {
                        row("Restante", String(format:"%02d:%02d",f.remaining/60,f.remaining%60))
                        row("Bloques", "\(f.sessions)")
                    }
                    if let crc = status.crc { row("CRC32", String(format: "%08X", crc)) }
                }
                Text("Imagen leída del equipo. Vuelve a leerla si cambias de página con los botones físicos.").studioHint()
            }
            Button("Actualizar lectura") { studio.inspectUSB() }
            Button("Volver a la página principal") { studio.inspectUSB(.home) }
        }.disabled(studio.busy)
            .frame(maxWidth:.infinity, alignment:.leading)
    }

    private func row(_ key: String,_ value: String) -> some View {
        GridRow { Text(key).foregroundStyle(Color.tintaDetail); Text(value).monospacedDigit() }
    }
}
#endif
