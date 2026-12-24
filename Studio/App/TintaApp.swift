import SwiftUI
import UniformTypeIdentifiers
import TintaKit

@main
struct TintaApp: App {
    #if os(macOS)
    // A single Mac window owns both USB endpoints and the keyboard commands.
    static let workspace = Studio()
    private var studio: Studio { Self.workspace }
    #else
    @State private var studio = Studio()
    #endif
    var body: some SwiftUI.Scene {
        #if os(macOS)
        Window("Tinta", id: "tinta") {
            RootView(studio: studio)
                .frame(minWidth: 975, minHeight: 630)
        }
        .defaultSize(width: 1200, height: 770)
        .commands {
            CommandGroup(replacing: .newItem) {
                ForEach(Array(Editor.allCases.enumerated()), id: \.element) { n, editor in
                    Button(editor.title) { studio.select(editor) }
                        .keyboardShortcut(KeyEquivalent(Character(String(n + 1))))
                        .disabled(studio.busy)
                }
            }
            CommandMenu("Pantalla") {
                Button("Enviar a \(studio.profile.model)") {
                    if studio.devices.usable(studio.profile.model) { studio.sendUSB() }
                    else { studio.wireless() }
                }.keyboardShortcut(.return, modifiers: .command).disabled(!studio.canSend)
                Button("Leer por USB") { studio.inspectUSB() }
                    .keyboardShortcut("r").disabled(studio.busy || !studio.devices.usable(studio.profile.model))
                Divider()
                Button("Exportar PNG…") { studio.export() }.keyboardShortcut("e")
                    .disabled(studio.visibleFrame == nil || studio.busy)
                Button("Cómo usar los botones") { studio.sheet = .manual }
            }
        }
        #else
        WindowGroup {
            RootView(studio: studio)
                #if DEBUG
                .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("--dark-ui-test") ? .dark : nil)
                #endif
        }
        #endif
    }
}

struct PNGFile: FileDocument {
    static var readableContentTypes: [UTType] { [.png] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let d = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = d
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

extension Color {
    // A solid ink for controls with white labels. Inline links keep the
    // brighter system-appearance tint so they stay visible on a dark page.
    static let tintaAction = Color(red: 0.70, green: 0.125, blue: 0.08)
    static let tintaDetail = Color.primary.opacity(0.76)
}

private struct RootView: View {
    @Bindable var studio: Studio
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    private var ink: Color {
        scheme == .dark ? Color(red: 1, green: 0.44, blue: 0.37) : Color(red: 0.73, green: 0.15, blue: 0.1)
    }
    var body: some View {
        let request = studio.draft
        main
            .tint(ink)
            .task(id: request) { await studio.render(request) }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                var ticks = 0
                while !Task.isCancelled {
                    if ticks % 4 == 0 { studio.devices.discover() }
                    studio.clockTick()
                    ticks += 1
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                }
            }
            .sheet(item: $studio.sheet) { item in
                switch item {
                case .manual: Instructions(studio: studio).tint(ink)
                case .wireless(let update): WirelessSheet(studio: studio, update: update).tint(ink)
                }
            }
            .fileExporter(isPresented: Binding(get: { studio.exported != nil }, set: { if !$0 { studio.exported = nil } }),
                          document: studio.exported.map { PNGFile($0.data) }, contentType: .png,
                          defaultFilename: studio.exported?.name ?? "Tinta") { result in
                switch result {
                case .failure(let e): studio.problem = e.localizedDescription
                case .success: studio.message = "PNG guardado."
                }
            }
            .alert("No se completó la operación",
                   isPresented: Binding(get: { studio.problem != nil }, set: { if !$0 { studio.problem = nil } })) {
                Button("Aceptar", role: .cancel) {}
            } message: { Text(studio.problem ?? "") }
    }

    @ViewBuilder private var main: some View {
        #if os(macOS)
        Desktop(studio: studio)
        #else
        Mobile(studio: studio)
        #endif
    }
}
