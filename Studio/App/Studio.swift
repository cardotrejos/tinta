import Foundation
import Observation
import TintaKit

typealias Page = TintaKit.Scene

enum Editor: String, CaseIterable, Identifiable {
    case focus, almanac, note, photo
    var id: String { rawValue }
    var title: String {
        switch self {
        case .focus: "Foco"
        case .almanac: "Almanaque"
        case .note: "Nota"
        case .photo: "Foto"
        }
    }
    var symbol: String {
        switch self {
        case .focus: "timer"
        case .almanac: "sun.max"
        case .note: "text.quote"
        case .photo: "photo"
        }
    }
    var initialProfile: Profile {
        switch self { case .focus: .mono; case .photo: .gray; case .almanac, .note: .color }
    }
}

struct Draft: Equatable, Sendable {
    let page: Page
    let profile: Profile
}

enum StudioSheet: Identifiable {
    case wireless(Update), manual
    var id: String {
        switch self { case .wireless: "wireless"; case .manual: "manual" }
    }
}

struct ExportedPage: Identifiable {
    let id = UUID()
    let data: Data
    let name: String
}

@MainActor @Observable
final class Studio {
    var editor: Editor = .almanac
    var profile: Profile = .color
    var focus: Page = .focus
    var note: Page = .note
    var photo = Page(.photo, dither: true)
    var printPage: Page = .artwork(Almanac.index()) {
        didSet {
            let index = printPage.edition
            if printPage.body != Almanac.entries[index].line { phrases[index] = printPage.body }
            else { phrases[index] = nil }
            if !testing, let data = try? JSONEncoder().encode(phrases) {
                UserDefaults.standard.set(data, forKey: "tinta.phrases")
            }
        }
    }
    @ObservationIgnored private var phrases: [Int:String] = [:]
    var pin = false
    var timer = Focus()
    var sheet: StudioSheet?
    var exported: ExportedPage?
    var message: String?
    var problem: String?
    var previewError: String?
    var frame: Frame?
    var rendered: Draft?
    var live: Frame?
    var isRendering = false
    var loading: String?
    let devices = Devices()
    @ObservationIgnored private var base: Frame?
    @ObservationIgnored private var previousFocus: Page?
    @ObservationIgnored private var tickDate = Date()
    @ObservationIgnored private var lastToday = Almanac.index()
    @ObservationIgnored private var profiles = [Editor:Profile]()
    @ObservationIgnored private let testing = ProcessInfo.processInfo.arguments.contains("--ui-test") ||
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    init() {
        if !testing {
            let defaults = UserDefaults.standard
            if let data = defaults.data(forKey: "tinta.phrases"),
               let custom = try? JSONDecoder().decode([Int:String].self, from: data) {
                phrases = custom
                if let line = custom[printPage.edition] { printPage.body = line }
            }
            if let data = defaults.data(forKey: "tinta.focus"),
               let f = try? JSONDecoder().decode(Page.self, from: data),
               f.kind == .focus, f.tasks.count == 3, (1...90).contains(f.minutes) { focus = f }
            if let data = defaults.data(forKey: "tinta.note"),
               let n = try? JSONDecoder().decode(Page.self, from: data), n.kind == .note { note = n }
            if let key = defaults.string(forKey: "tinta.editor"), let saved = Editor(rawValue: key) {
                select(saved)
            }
        }
        if ProcessInfo.processInfo.arguments.contains("--focus") { select(.focus) }
        timer = Focus(minutes: focus.minutes)
    }

    var page: Page {
        switch editor { case .focus: focus; case .note: note; case .photo: photo; case .almanac: printPage }
    }
    var draft: Draft { Draft(page: page, profile: profile) }
    var busy: Bool { loading != nil }
    var canSend: Bool {
        !busy && previewError == nil && frame != nil && rendered == draft && !isRendering && live == nil
    }
    var visibleFrame: Frame? { live ?? frame }
    var caption: String {
        if live != nil { return "Leída por USB" }
        if isRendering { return "Preparando la página…" }
        return "Vista previa"
    }
    var displayedProfile: Profile {
        if let live, let current = Profile.allCases.first(where: { $0.panel == live.panel }) { return current }
        return profile
    }

    func select(_ value: Editor) {
        guard !busy, editor != value else { return }
        profiles[editor] = profile
        editor = value
        profile = profiles[value] ?? value.initialProfile
        message = nil
        live = nil
        if !testing { UserDefaults.standard.set(value.rawValue, forKey: "tinta.editor") }
    }

    func chooseProfile(_ value: Profile) {
        guard !busy, value != profile, editor != .focus || value == .mono else { return }
        profile = value
        profiles[editor] = value
        live = nil
        message = nil
    }

    func choosePrint(_ index: Int) {
        guard !busy else { return }
        live = nil
        var page = Page.artwork(index)
        if let line = phrases[page.edition] { page.body = line }
        printPage = page
        message = nil
    }

    func restorePhrase() {
        printPage.body = Almanac.entries[printPage.edition].line
    }

    func resetClock() {
        timer = Focus(minutes: focus.minutes)
        tickDate = .now
    }

    func preview(_ action: Focus.Action) {
        guard !busy, live == nil, editor == .focus else { return }
        timer.press(action)
        tickDate = .now
        refreshTimer()
    }

    func check(_ index: Int) {
        guard (0..<3).contains(index), !busy, live == nil, editor == .focus else { return }
        for _ in 0..<3 where timer.selected != index { timer.press(.next) }
        preview(.check)
    }

    func clockTick() {
        let now = Date()
        let today = Almanac.index(at: now)
        if lastToday != today, !busy {
            if printPage.edition == lastToday { choosePrint(today) }
            lastToday = today
        }
        guard timer.isRunning else { return }
        let elapsed = max(0, Int(now.timeIntervalSince(tickDate)))
        guard elapsed > 0 else { return }
        tickDate.addTimeInterval(TimeInterval(elapsed))
        if timer.tick(seconds: UInt32(clamping: elapsed)) { refreshTimer() }
    }

    func refreshAfterSend() {
        tickDate = .now
        refreshTimer()
    }

    private func refreshTimer() {
        guard editor == .focus, let base, draft == rendered else { return }
        do { frame = try timer.overlay(base) }
        catch { previewError = error.localizedDescription }
    }

    func render(_ request: Draft) async {
        guard request == draft else { return }
        isRendering = true
        live = nil
        message = nil
        previewError = nil
        if request.page.kind == .focus, request.page != previousFocus {
            // Editing any priority starts a new block on the board. Keep the
            // local simulation in step without resetting it on tab switches.
            previousFocus = request.page
            resetClock()
        }
        if !testing && (request.page.kind == .focus || request.page.kind == .note),
           let data = try? JSONEncoder().encode(request.page) {
            UserDefaults.standard.set(data, forKey: "tinta." + request.page.kind.rawValue)
        }
        do {
            if request.page.kind == .note || request.page.kind == .focus {
                try await Task.sleep(for: .milliseconds(105))
            }
            let image = try await Task.detached(priority: .userInitiated) {
                try request.page.base(for: request.profile)
            }.value
            try Task.checkCancellation()
            guard request == draft else { return }
            base = image
            frame = try request.page.kind == .focus ? timer.overlay(image) : image
            rendered = request
        } catch is CancellationError { return }
        catch {
            guard !Task.isCancelled, request == draft else { return }
            base = nil
            frame = nil
            rendered = nil
            previewError = error.localizedDescription
        }
        isRendering = false
    }

    func makeUpdate() throws -> Update {
        guard canSend, let base else { throw InkError.invalid("Espera a que la página esté lista.") }
        return try Update(frame: base, profile: profile, minutes: editor == .focus ? focus.minutes : 0, pin: pin)
    }

    func wireless() {
        do { sheet = .wireless(try makeUpdate()) }
        catch { problem = error.localizedDescription }
    }

    func export() {
        guard let current = visibleFrame, !busy, live != nil || canSend else { return }
        do {
            let file = ExportedPage(data: try current.png(), name: "Tinta-\(profile.model)-\(editor.title)")
            exported = file
        } catch { problem = error.localizedDescription }
    }
}
