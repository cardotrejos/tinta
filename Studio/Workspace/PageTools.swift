import SwiftUI
import TintaKit
import UniformTypeIdentifiers
#if os(iOS)
import PhotosUI
#endif

struct PageTools: View {
    @Bindable var studio: Studio

    var body: some View {
        VStack(alignment: .leading, spacing: 21) {
            switch studio.editor {
            case .focus: Priorities(studio: studio)
            case .almanac: PrintTools(studio: studio)
            case .note: NoteTools(studio: studio)
            case .photo: PhotoTools(studio: studio)
            }
            #if os(macOS)
            if studio.editor != .focus { TargetSelector(studio: studio) }
            #endif
            if studio.profile == .color {
                VStack(alignment: .leading, spacing: 5) {
                    Toggle("Pin on NOTE4C", isOn: $studio.pin)
                        .toggleStyle(.switch)
                        .accessibilityIdentifier("pin-print")
                    Text(studio.pin ? "This page stays until you change it." :
                        "The next print arrives at 6 a.m.")
                        .studioHint()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(studio.busy)
        #if os(macOS)
        .controlSize(.large)
        #endif
    }
}

struct TargetSelector: View {
    @Bindable var studio: Studio
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Destination").font(.headline)
            Picker("Destination", selection: Binding(get: { studio.profile }, set: { studio.chooseProfile($0) })) {
                ForEach(Profile.allCases) { profile in
                    Text("\(profile.model) · \(profile.title)").tag(profile)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("target")
            #if os(iOS)
            .frame(minHeight: 44, alignment: .leading)
            #endif
        }
    }
}

private struct Priorities: View {
    @Bindable var studio: Studio
    @FocusState private var field: Int?
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Heading").font(.headline)
            TextField("Page title", text: $studio.focus.title)
                .textFieldStyle(.roundedBorder).accessibilityIdentifier("focus-title")
                .focused($field, equals: -1).onSubmit { field = 0 }
        }

        VStack(alignment: .leading, spacing: 12) {
            Text("Three priorities").font(.headline)
            ForEach(0..<3, id:\.self) { index in
                HStack(spacing: 8) {
                    Button { studio.check(index) } label: {
                        Image(systemName: studio.timer.checked & (1 << index) != 0 ? "checkmark.square.fill" : "square")
                            .font(.title3).hitTarget()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Preview priority \(index+1)")
                    .accessibilityValue(studio.timer.checked & (1 << index) != 0 ? "Complete" : "Open")
                    .accessibilityIdentifier("check-\(index)")
                    TextField("Priority \(index+1)", text: $studio.focus.tasks[index], axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(1...3)
                        .focused($field, equals: index)
                        .accessibilityIdentifier("priority-\(index)")
                }
            }
        }
        VStack(alignment: .leading, spacing: 8) {
            Text("Block length").font(.headline)
            Stepper(value: $studio.focus.minutes, in: 1...90) {
                Text("\(studio.focus.minutes) min").monospacedDigit()
            }.accessibilityIdentifier("minutes")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { durations }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 6) { durations }
            }
        }
        Text("Try the timer here. When you send new priorities, the NOTE4 starts with the timer paused.")
            .studioHint()
    }

    private var durations: some View {
        ForEach([15, 25, 45], id: \.self) { value in
            let selected = studio.focus.minutes == value
            Button { studio.focus.minutes = value } label: {
                HStack(spacing: 4) {
                    if selected { Image(systemName: "checkmark").imageScale(.small).fontWeight(.bold) }
                    Text("\(value) min").monospacedDigit()
                }
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(minHeight: 28)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(selected ? Color.tintaAction : Color.primary.opacity(0.09), in: Capsule())
                .hitTarget()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(value) minutes")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("minutes-\(value)")
        }
    }
}

private struct PrintTools: View {
    @Bindable var studio: Studio
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Collection").font(.headline)
                    Spacer(minLength: 8)
                    today
                }
                VStack(alignment: .leading) {
                    Text("Collection").font(.headline)
                    today
                }
            }
            PrintStrip(studio: studio)
            HStack {
                Text(studio.printPage.title).font(.title3.weight(.semibold))
                Spacer(minLength: 4)
                if studio.printPage.edition == Almanac.index() {
                    Text("Today").foregroundStyle(Color.tintaDetail).font(.callout)
                }
            }
        }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Caption").font(.headline)
                Spacer(minLength: 8)
                if studio.printPage.body != Almanac.entries[studio.printPage.edition].line {
                    Button("Reset") { studio.restorePhrase() }.hitTarget()
                }
            }
            TextField("A line for this print", text: $studio.printPage.body, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(2...5)
                .accessibilityIdentifier("phrase")
        }
    }

    private var today: some View {
        Group {
            if studio.printPage.edition != Almanac.index() {
                Button("Today") { studio.choosePrint(Almanac.index()) }.hitTarget()
            }
        }
    }
}

private struct PrintStrip: View {
    let studio: Studio

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(Almanac.entries.indices, id: \.self) { i in
                        let selected = i == studio.printPage.edition
                        Button { studio.choosePrint(i) } label: {
                            Thumbnail(index: i, profile: studio.profile)
                                .frame(width: 88, height: 66)
                                .clipShape(.rect(cornerRadius: 3))
                                .padding(3)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 5)
                                        .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2)
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Almanac.entries[i].name)
                        .accessibilityValue("\(i+1) of \(Almanac.entries.count)")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("plate-\(i)")
                        .id(i)
                    }
                }
                .padding(.vertical, 3)
            }
            .scrollIndicators(.hidden)
            .frame(height: 84)
            .onChange(of: studio.printPage.edition, initial: true) { _, n in
                proxy.scrollTo(n, anchor: .center)
            }
        }
    }
}

private struct Thumbnail: View {
    let index: Int
    let profile: Profile
    @State private var image: CGImage?
    var body: some View {
        ZStack {
            if let image { Image(decorative: image, scale: 1).resizable().interpolation(.medium) }
            else { Color.secondary.opacity(0.14) }
        }
        .task(id: profile) {
            let (i,p) = (index,profile)
            let result = await Task.detached(priority: .utility) {
                try? Page.artwork(i).render(for: p).image()
            }.value
            if !Task.isCancelled { image = result }
        }
    }
}

private struct NoteTools: View {
    @Bindable var studio: Studio
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Title").font(.headline)
            TextField("Note title", text: $studio.note.title).textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("note-title")
        }
        VStack(alignment: .leading, spacing: 10) {
            Text("Message").font(.headline)
            TextField("What you want to remember", text: $studio.note.body, axis: .vertical)
                .lineLimit(4...9)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("note-body")
            Text("Text adjusts to fit the display as you type.").studioHint()
        }
    }
}

private struct PhotoTools: View {
    @Bindable var studio: Studio
    @State private var showImport = false
    #if os(iOS)
    @State private var selection: PhotosPickerItem?
    #endif
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Image").font(.headline)
            #if os(iOS)
            PhotosPicker(selection: $selection, matching: .images) {
                Label("Choose a photo", systemImage: "photo.on.rectangle").frame(minHeight: 44)
            }
            .task(id: selection) {
                guard let selection else { return }
                do {
                    guard let data = try await selection.loadTransferable(type: Data.self) else {
                        throw InkError.invalid("Choose another image.")
                    }
                    try Task.checkCancellation()
                    guard data.count <= 30_000_000 else { throw InkError.invalid("Choose a photo under 30 MB.") }
                    studio.photo.photo = data
                } catch is CancellationError { return }
                catch { studio.problem = error.localizedDescription }
            }
            #endif
            Button { showImport = true } label: {
                Label("Open file…", systemImage: "folder").hitTarget()
            }.accessibilityIdentifier("photo-file")
            .fileImporter(isPresented: $showImport, allowedContentTypes: [.image]) { result in
                do {
                    let url = try result.get()
                    let scope = url.startAccessingSecurityScopedResource()
                    defer { if scope { url.stopAccessingSecurityScopedResource() } }
                    let n = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                    guard n <= 30_000_000 else { throw InkError.invalid("Choose a photo under 30 MB.") }
                    studio.photo.photo = try Data(contentsOf: url, options: .mappedIfSafe)
                } catch CocoaError.userCancelled { }
                catch { studio.problem = error.localizedDescription }
            }
            if studio.photo.photo != nil {
                Button("Remove photo") {
                    studio.photo.photo = nil
                    #if os(iOS)
                    selection = nil
                    #endif
                }.hitTarget()
            }
        }
        VStack(alignment: .leading, spacing: 11) {
            Text("Print settings").font(.headline)
            Picker("Framing", selection: $studio.photo.fill) {
                Text("Fit").tag(false)
                Text("Fill").tag(true)
            }.pickerStyle(.segmented).tint(.tintaAction)
            Toggle("Dithering", isOn: $studio.photo.dither).toggleStyle(.switch)
            Text("Dithering mixes tiny dots of ink to bring out detail in shadows.").studioHint()
        }
    }
}

extension Text {
    func studioHint() -> some View {
        self.font(.callout).foregroundStyle(Color.tintaDetail)
            .fixedSize(horizontal: false, vertical: true)
    }
}
