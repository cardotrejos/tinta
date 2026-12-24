#if os(iOS)
import SwiftUI
import TintaKit

struct Mobile: View {
    @Bindable var studio: Studio
    var body: some View {
        TabView(selection: Binding(get: { studio.editor }, set: { studio.select($0) })) {
            ForEach(Editor.allCases) { item in
                NavigationStack {
                    Group {
                        if item == studio.editor { MobilePage(studio: studio) }
                        else { Color.clear }
                    }
                    .navigationTitle(item.title)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button { studio.sheet = .manual } label: {
                                Label("Guía de botones", systemImage: "questionmark.circle")
                            }.accessibilityIdentifier("instructions")
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { studio.export() } label: {
                                Label("Guardar PNG", systemImage: "square.and.arrow.up")
                            }
                            .disabled(!studio.canSend)
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Enviar") { studio.wireless() }
                                .fontWeight(.semibold)
                                .accessibilityIdentifier("send-page")
                                .disabled(!studio.canSend)
                        }
                    }
                }
                .tabItem { Label(item.title, systemImage: item.symbol) }
                .tag(item)
            }
        }
    }
}

private struct MobilePage: View {
    @Bindable var studio: Studio
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= 860 && proxy.size.width >= proxy.size.height && !type.isAccessibilitySize
            if wide {
                HStack(alignment: .top, spacing: 30) {
                    proof.frame(maxWidth: .infinity).padding(.top, 16)
                    ScrollView { editor.padding(.vertical, 16) }
                        .frame(width: min(proxy.size.width * 0.40, 355))
                        .scrollDismissesKeyboard(.interactively)
                }
                .padding(.horizontal, 24)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 21) {
                        proof
                        editor
                    }
                    .frame(maxWidth: 650)
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                                    to: nil, from: nil, for: nil)
                }
            }
        }
    }

    private var proof: some View {
        VStack(spacing: 8) {
            PrintBench(studio: studio)
            ProofLabel(studio: studio)
            PreviewActions(studio: studio)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 22) {
            DeliveryStatus(studio: studio)
            PageTools(studio: studio)
            Button { studio.wireless() } label: {
                Label("Enviar a \(studio.profile.model)", systemImage: "antenna.radiowaves.left.and.right")
                    .frame(maxWidth: .infinity, minHeight: 34)
            }.buttonStyle(.borderedProminent).tint(.tintaAction).foregroundStyle(.white)
                .controlSize(.large)
                .disabled(!studio.canSend)
                .accessibilityIdentifier("send-bluetooth")
        }
    }
}
#endif
