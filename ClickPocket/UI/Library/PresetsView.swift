import SwiftUI
import UniformTypeIdentifiers

/// The saved presets: tap one to switch to it, swipe or hold one to rename, duplicate or delete it.
/// The one in use is marked, and has Save while the setup differs from it. + saves the setup as a
/// new preset and, in builds with Stem Studio import on (STEM_STUDIO, see Base.xcconfig), imports a
/// song: from a Stem Studio on the network, or a .stemstudio file.
struct PresetsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Binding var tab: LibrarySheet.Tab
    @State private var naming: Naming?
    @State private var name = ""
    @State private var deleting: Preset?
    #if STEM_STUDIO
    @State private var browsing = false
    @State private var pickingFile = false
    @State private var reading = false
    @State private var fileImport: PendingImport?
    @State private var importError: String?

    static let stemStudioFile = UTType(importedAs: "local.stemstudio.song", conformingTo: .data)
    #endif

    private enum Naming: Equatable {
        case new
        case rename(UUID)
    }

    var body: some View {
        let library = model.library
        List {
            if let error = library.loadError {
                Section { Text(error).foregroundStyle(Theme.danger) }.themedRows()
            }
            Section {
                if library.presets.isEmpty {
                    Text("No presets yet. Tap + to save the setup in use.").foregroundStyle(Theme.dim)
                }
                ForEach(library.presets) { preset in
                    row(preset)
                }
            } footer: {
                if !library.presets.isEmpty { SectionFooter("Hold a preset to rename, duplicate or delete it.") }
            }
            .themedRows()
        }
        .themedList()
        .safeAreaInset(edge: .top, spacing: 0) { LibraryHeader(tab: $tab) { add } }
        .alert(naming == .new ? "New preset" : "Rename preset",
               isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button(naming == .new ? "Save" : "Rename") {
                switch naming {
                case .new: model.saveAsNew(named: name)
                case .rename(let id): library.rename(id, to: name)
                case nil: break
                }
            }
        }
        #if STEM_STUDIO
        .navigationDestination(isPresented: $browsing) { StemStudioBrowser(onDone: { dismiss() }) }
        .navigationDestination(item: $fileImport) { ImportGrooveView(drums: $0.drums, onDone: { dismiss() }) }
        #if DEBUG
        // For screenshots: `-sheet library -libraryTab presets -importServer localhost:8765 -importSong <id>`
        // opens that song's import.
        .task {
            let d = UserDefaults.standard
            guard let server = d.string(forKey: "importServer").flatMap(StemStudioServer.init(address:)),
                  let id = d.string(forKey: "importSong"),
                  let summary = try? await server.songs().first(where: { $0.id == id }),
                  let song = try? await server.song(summary) else { return }
            fileImport = PendingImport(drums: DrumImport(song))
        }
        #endif
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [Self.stemStudioFile]) { result in
            guard case .success(let url) = result else { return }
            readFile(url)
        }
        .alert("Couldn't import", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
        #endif
        .confirmationDialog("Delete \(deleting?.name ?? "")?",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let p = deleting { model.deletePreset(p.id) }
            }
        } message: {
            Text("This can't be undone.")
        }
    }

    // MARK: Adding

    @ViewBuilder
    private var add: some View {
        #if STEM_STUDIO
        if reading {
            ProgressView().frame(width: 44, height: 44).accessibilityLabel("Reading the song")
        } else {
            Menu {
                Section(model.setup.summary) {
                    Button("Save as a new preset…", systemImage: "plus", action: saveAsNew)
                }
                Section("Import a song") {
                    Button("From Stem Studio on the network…", systemImage: "desktopcomputer") { browsing = true }
                    Button("From a .stemstudio file…", systemImage: "doc") { pickingFile = true }
                }
            } label: {
                AddIcon()
            }
            .accessibilityLabel("Add a preset")
        }
        #else
        Button(action: saveAsNew) { AddIcon() }
            .buttonStyle(.quiet)
            .accessibilityLabel("Save as a new preset")
        #endif
    }

    private func saveAsNew() {
        name = model.library.freeName(model.currentPreset?.name ?? "\(model.bpm) BPM \(model.meter)")
        naming = .new
    }

    // MARK: Rows

    private func row(_ preset: Preset) -> some View {
        let current = preset.id == model.presetID
        let edited = current && model.isEdited
        let summary = edited ? "Edited: now \(model.setup.summary)" : preset.setup.summary
        return HStack(spacing: 12) {
            Button {
                model.load(preset)
                dismiss()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if current { Image(systemName: "checkmark").font(.ui(.subheadline, .bold)) }
                        Text(preset.name).font(.ui(.body, current ? .bold : .regular)).multilineTextAlignment(.leading)
                    }
                    .foregroundStyle(Theme.ivory)
                    Text(summary).font(.ui(.caption)).foregroundStyle(Theme.dim).multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(preset.name)
            .accessibilityValue(summary)
            .accessibilityAddTraits(current ? [.isButton, .isSelected] : .isButton)
            if edited {
                Button { model.saveChanges() } label: {
                    Text("Save").font(.ui(size: 18, relativeTo: .headline, .bold)).foregroundStyle(Theme.ivory)
                        .fixedSize()
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Save changes to \(preset.name)")
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash") { deleting = preset }.tint(Theme.danger)
            Button("Rename", systemImage: "pencil") { rename(preset) }.tint(Theme.ground.mixed(with: Theme.dim, 0.35))
        }
        .contextMenu {
            Button("Rename", systemImage: "pencil") { rename(preset) }
            Button("Duplicate", systemImage: "plus.square.on.square") { model.library.duplicate(preset.id) }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = preset }
        }
    }

    private func rename(_ preset: Preset) {
        name = preset.name
        naming = .rename(preset.id)
    }

    #if STEM_STUDIO
    /// Reads the file away from the main thread: a .stemstudio file holds the song's audio too,
    /// though only its manifest and drums are read.
    private func readFile(_ url: URL) {
        reading = true
        Task {
            defer { reading = false }
            do {
                let song = try await Task.detached {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    return try StemStudioSong(file: url)
                }.value
                fileImport = PendingImport(drums: DrumImport(song))
            } catch {
                importError = error.localizedDescription
            }
        }
    }
    #endif
}
