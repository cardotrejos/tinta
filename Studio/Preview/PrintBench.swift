import SwiftUI
import TintaKit

struct PrintBench: View {
    @Bindable var studio: Studio
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    private var zones: [PaperController.Zone] {
        guard studio.live == nil, studio.canSend else { return [] }
        switch studio.editor {
        case .focus:
            return [.init(name: "play", area: CGRect(x: 0, y: 42, width: 400, height: 88),
                          label: studio.timer.isRunning ? "Pausar la prueba" : "Iniciar la prueba")] +
                (0..<3).map { i in
                    .init(name: "task\(i)", area: CGRect(x: 0, y: 133 + i * 43, width: 400, height: 43),
                          label: "Marcar \(studio.focus.tasks[i]) en la vista previa")
                }
        case .almanac:
            return [
                .init(name: "previous", area: CGRect(x: 0, y: 0, width: 200, height: 300), label: "Lámina anterior"),
                .init(name: "next", area: CGRect(x: 200, y: 0, width: 200, height: 300), label: "Lámina siguiente")
            ]
        default: return []
        }
    }

    private func activate(_ id: String) {
        guard studio.canSend else { return }
        switch id {
        case "previous": studio.choosePrint(studio.printPage.edition - 1)
        case "next": studio.choosePrint(studio.printPage.edition + 1)
        case "play": studio.preview(.play)
        default:
            if id.hasPrefix("task"), let i = Int(id.dropFirst(4)) { studio.check(i) }
        }
    }

    private var accessibilityText: String {
        if studio.live != nil { return "Página recuperada por USB de \(studio.profile.model)" }
        let p = studio.page
        switch studio.editor {
        case .photo: return "Fotografía en \(studio.profile.title)"
        case .almanac, .note: return "\(p.title). \(p.body)"
        case .focus: return "\(p.title). \(p.minutes) minutos. \(p.tasks.joined(separator: ". "))"
        }
    }

    var body: some View {
        Color.clear
            .aspectRatio(4.0/3, contentMode: .fit)
            .overlay {
                if let frame = studio.visibleFrame {
                    PaperSurface(frame: frame, zones: zones, action: activate)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityLabel(accessibilityText)
                        .accessibilityIdentifier("paper")
                } else if let reason = studio.previewError {
                    VStack(spacing: 12) {
                        Image(systemName: studio.editor == .photo ? "photo.on.rectangle.angled" : "text.badge.xmark")
                            .font(.largeTitle)
                        Text(reason).font(.body).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.black.opacity(0.78)).padding()
                } else {
                    ProgressView().controlSize(.small).preferredColorScheme(.light)
                }
            }
            .background(.white)
            .clipped()
            .overlay { Rectangle().strokeBorder(.black.opacity(0.12), lineWidth: 0.6).allowsHitTesting(false) }
            .padding(12)
            .background(Color(white: 0.972), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 12, y: 7)
            .animation(reducedMotion ? nil : .easeOut(duration: 0.18), value: studio.live != nil)
            .accessibilityElement(children: .contain)
    }
}

struct ProofLabel: View {
    let studio: Studio

    private var title: some View {
        Label(studio.caption, systemImage: studio.live == nil ? "eye" : "cable.connector")
            .foregroundStyle(Color.tintaDetail)
    }

    @ViewBuilder private var details: some View {
        #if os(iOS)
        let profile = studio.displayedProfile
        let format = profile == .gray ? "16 grises" : profile == .color ? "4 tintas" : "B/N"
        if studio.editor == .focus {
            Text("\(profile.model) · \(format)").foregroundStyle(Color.tintaDetail)
        } else {
            Menu {
                Picker("Destino", selection: Binding(get: { studio.profile }, set: { studio.chooseProfile($0) })) {
                    ForEach(Profile.allCases) { option in
                        Text("\(option.model) · \(option.title)").tag(option)
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text("\(profile.model) · \(format)")
                    Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                }
                .frame(minHeight: 44)
            }
            .accessibilityLabel("Destino")
            .accessibilityValue("\(profile.model), \(profile.title)")
            .accessibilityIdentifier("target")
        }
        #else
        Text("\(studio.profile.model) · \(studio.displayedProfile.title) · 400 × 300")
            .foregroundStyle(Color.tintaDetail).monospacedDigit()
        #endif
    }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { title; Spacer(minLength: 6); details }
            VStack(spacing: 1) { title; details }
        }
        .font(.callout)
        .accessibilityIdentifier("preview-label")
    }
}

struct PreviewActions: View {
    @Bindable var studio: Studio
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Group {
            #if os(macOS)
            if studio.live != nil {
                LiveControls(studio: studio)
            } else {
                editing
            }
            #else
            editing
            #endif
        }
        .disabled(studio.busy)
    }

    @ViewBuilder private var editing: some View {
        switch studio.editor {
        case .focus:
            let timer = studio.timer
            let time = Text(String(format:"%02d:%02d",timer.remaining/60,timer.remaining%60))
                .monospacedDigit().font(.headline).fixedSize()
            VStack(spacing: 8) {
                if type.isAccessibilitySize { time }
                HStack(spacing: 12) {
                    Button { studio.preview(.reset) } label: {
                        Image(systemName: "arrow.counterclockwise").hitTarget()
                    }.accessibilityLabel("Reiniciar prueba")
                    Button { studio.preview(.play) } label: {
                        Label(timer.isRunning ? "Pausar" : "Probar",
                              systemImage: timer.isRunning ? "pause.fill" : "play.fill")
                            .lineLimit(1)
                            .hitTarget()
                    }.accessibilityIdentifier("play-preview")
                    if !type.isAccessibilitySize { time }
                    Button { studio.preview(.check) } label: {
                        Image(systemName:"checkmark.circle").hitTarget()
                    }.accessibilityLabel("Marcar la prioridad en la prueba")
                }
            }
        case .almanac:
            HStack(spacing: 16) {
                Button { studio.choosePrint(studio.printPage.edition - 1) } label: {
                    Image(systemName: "chevron.left").hitTarget()
                }.accessibilityLabel("Lámina anterior").accessibilityIdentifier("previous-print")
                #if os(macOS)
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                #endif
                Text("\(studio.printPage.edition + 1) de \(Almanac.entries.count)").monospacedDigit()
                    .accessibilityIdentifier("edition")
                Button { studio.choosePrint(studio.printPage.edition + 1) } label: {
                    Image(systemName: "chevron.right").hitTarget()
                }.accessibilityLabel("Lámina siguiente").accessibilityIdentifier("next-print")
                #if os(macOS)
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                #endif
            }
        case .note, .photo:
            EmptyView()
        }
    }
}

extension View {
    @ViewBuilder func hitTarget() -> some View {
        #if os(iOS)
        self.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        #else
        self.frame(minWidth: 20, minHeight: 21).contentShape(Rectangle())
        #endif
    }
}

#if os(macOS)
private struct LiveControls: View {
    let studio: Studio
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button { studio.inspectUSB(.up) } label: { Image(systemName: "chevron.left").hitTarget() }
                    .help("Anterior").accessibilityLabel("Anterior en el equipo")
                Button(studio.profile == .color ? "Hoy" : "Botón central") { studio.inspectUSB(.center) }
                Button { studio.inspectUSB(.down) } label: { Image(systemName: "chevron.right").hitTarget() }
                    .help("Siguiente").accessibilityLabel("Siguiente en el equipo")
                if studio.profile != .color {
                    Button("Hecho") { studio.inspectUSB(.mark) }
                }
            }
            Text("Estos botones actúan en el \(studio.profile.model).").font(.callout).foregroundStyle(Color.tintaDetail)
        }
    }
}
#endif
