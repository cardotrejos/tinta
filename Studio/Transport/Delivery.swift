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
            .navigationTitle("Send via Bluetooth")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(radio.phase == .finished ? "Done" : "Close") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(width: 430, height: 379)
        #endif
        .onDisappear { radio.cancel() }
        .onChange(of: radio.phase) { _, phase in
            if phase == .finished { studio.message = "\(update.profile.model) confirmed the page over Bluetooth." }
        }
    }

    @ViewBuilder private var details: some View {
        switch radio.phase {
        case .idle:
            Text("Hold the up button for two seconds. When you see six digits, search for the display here.")
            if update.profile == .color {
                Text("The NOTE4C takes about 20 seconds to show the code.").studioHint()
            }
            Button("Find display") { radio.search(update) }
                .buttonStyle(.borderedProminent).tint(.tintaAction).foregroundStyle(.white).controlSize(.large)
                .accessibilityIdentifier("search")
        case .scanning:
            HStack(spacing: 12) {
                ProgressView().controlSize(.small)
                Text("Looking for \(update.profile.model)…")
            }
            ForEach(radio.choices) { item in
                Button { radio.choose(item) } label: {
                    Label("Connect to \(item.title)", systemImage: "antenna.radiowaves.left.and.right")
                }.buttonStyle(.bordered).controlSize(.large)
            }
            Text("Choose the display showing the code. Tinta disconnects after the transfer.").studioHint()
        case .connecting: ProgressView("Checking the model…")
        case .pairing:
            Text("Enter the six digits from the display in the system pairing dialog.")
            ProgressView("Waiting for pairing…")
        case .writing:
            ProgressView(value: radio.fraction) {
                Text("Sending \(radio.fraction.formatted(.percent.precision(.fractionLength(0))))")
            }
            Text("Keep Tinta open and the display nearby.").studioHint()
        case .painting:
            ProgressView("Refreshing the display…")
            Text("Transfer complete. Wait for the display to confirm the page.").studioHint()
        case .finished:
            Label("Page confirmed", systemImage: "checkmark.circle").font(.title2)
            if let receipt = radio.receipt {
                Text("\(receipt.bytes) bytes · CRC32 \(String(format: "%08X", receipt.crc))")
                    .monospacedDigit().font(.callout).foregroundStyle(Color.tintaDetail)
            }
        case .failed(let reason):
            Label("Delivery unconfirmed", systemImage: "exclamationmark.triangle").font(.headline)
            Text(reason)
            Button("Try again") { radio.search(update) }.buttonStyle(.borderedProminent).tint(.tintaAction).foregroundStyle(.white).controlSize(.large)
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
                    guide("NOTE4 · Focus", "timer", [
                        "Use up and down to select one of your three priorities.",
                        "Press the center button to start or pause the timer. Hold it for one second to check off a task.",
                        "When a block ends, the timer waits for you to start the next one."
                    ])
                    guide("NOTE4C · Almanac", "sun.max", [
                        "Use the side buttons to browse prints. Press the center button to return to today’s print.",
                        "The print changes at 6 a.m. on the display’s clock. Pinned images stay in place.",
                        "The color panel takes about 20 seconds to refresh."
                    ])
                    guide("Both models", "antenna.radiowaves.left.and.right", [
                        "Hold up for two seconds to see the Bluetooth code. Press the center button to disconnect.",
                        "Hold down for two seconds to recall the last image. With no saved image, this resets the focus timer on NOTE4."
                    ])
                    #if os(macOS)
                    guide("On your Mac", "cable.connector", [
                        "USB requires a local backup and Tinta firmware.",
                        "Press ⌘R to read the display. Press ⌘Return to send your draft."
                    ])
                    #endif
                }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
            }
            .navigationTitle("Button guide")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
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
