import SwiftUI
import UniformTypeIdentifiers

/// The saved presets: tap one to switch to it, swipe or hold one to rename, duplicate or
/// delete it. At the top, the preset in use: save changes to it, or save the setup as a new one.
/// At the bottom, in builds with Stem Studio import on (STEM_STUDIO, see Base.xcconfig), imports
/// from Stem Studio: a song from a Stem Studio on the network, or a .stemstudio file.
struct LibrarySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var naming: Naming?
    @State private var name = ""
    @State private var deleting: Preset?
    // A `-sheet setlists` launch argument opens the setlists (for screenshots).
    // (A NavigationPath, because the setlists push their own kinds of value too.)
    @State private var path: NavigationPath = {
        var path = NavigationPath()
        if UserDefaults.standard.string(forKey: "sheet") == "setlists" { path.append(Route.setlists) }
        return path
    }()
    #if STEM_STUDIO
    @State private var pickingFile = false
    @State private var reading = false
    @State private var fileImport: PendingImport?
    @State private var importError: String?

    static let stemStudioFile = UTType(importedAs: "local.stemstudio.song", conformingTo: .data)
    #endif

    private enum Route: Hashable { case setlists }

    private enum Naming: Equatable {
        case new
        case rename(UUID)
    }

    var body: some View {
        let library = model.library
        NavigationStack(path: $path) {
            List {
                if let error = library.loadError {
                    Section { Text(error).foregroundStyle(Theme.danger) }.themedRows()
                }
                Section {
                    NavigationLink(value: Route.setlists) {
                        HStack {
                            Text("Setlists").foregroundStyle(Theme.ivory)
                            Spacer()
                            Text("\(model.setlists.setlists.count)").foregroundStyle(Theme.dim)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Setlists")
                        .accessibilityValue("\(model.setlists.setlists.count)")
                    }
                }
                .themedRows()
                Section {
                    if let current = model.currentPreset {
                        SheetRow {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(current.name).font(.ui(.title2, .semibold)).foregroundStyle(Theme.ivory)
                                Text(model.isEdited ? "Changed since it was saved" : "Saved")
                                    .font(.ui(.caption)).foregroundStyle(Theme.dim)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Button { model.saveChanges() } label: {
                                Text("Save").font(.ui(size: 18, relativeTo: .headline, .bold))
                                    .foregroundStyle(Theme.ivory)
                                    .fixedSize()
                                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.quiet)
                            .disabled(!model.isEdited)
                        }
                    }
                    Button {
                        name = library.freeName(model.currentPreset?.name ?? "\(model.bpm) BPM \(model.meter)")
                        naming = .new
                    } label: {
                        HStack {
                            Text("Save as a new preset…")
                            Spacer()
                            Image(systemName: "plus").accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(Theme.ivory)
                } header: {
                    SectionHeader("In use")
                } footer: {
                    SectionFooter(model.setup.summary)
                }
                .themedRows()

                Section {
                    if library.presets.isEmpty {
                        Text("No presets yet. Save the setup in use to start your library.").foregroundStyle(Theme.dim)
                    }
                    ForEach(library.presets) { preset in
                        row(preset)
                    }
                } header: {
                    SectionHeader("Presets")
                } footer: {
                    if !library.presets.isEmpty { SectionFooter("Hold a preset to rename, duplicate or delete it.") }
                }
                .themedRows()

                #if STEM_STUDIO
                Section {
                    NavigationLink {
                        StemStudioBrowser(onDone: { dismiss() })
                    } label: {
                        Label("From Stem Studio on the network", systemImage: "desktopcomputer").foregroundStyle(Theme.ivory)
                    }
                    Button { pickingFile = true } label: {
                        HStack {
                            Label("From a .stemstudio file", systemImage: "doc").foregroundStyle(Theme.ivory)
                            Spacer()
                            if reading { ProgressView() }
                        }
                    }
                    .disabled(reading)
                } header: {
                    SectionHeader("Import a song")
                } footer: {
                    SectionFooter("A song becomes a preset in its tempo and time signature, and with its drums transcribed, a groove from one of its bars.")
                }
                .themedRows()
                #endif
            }
            .themedList()
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Route.self) { _ in SetlistsView() }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { SheetButton("Done") { dismiss() } }
            }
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
            .navigationDestination(item: $fileImport) { ImportGrooveView(drums: $0.drums, onDone: { dismiss() }) }
            #if DEBUG
            // For screenshots: `-sheet library -importServer localhost:8765 -importSong <id>`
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
            // The stage covers the library, so leaving it comes back to the setlist it was opened from.
            .fullScreenCover(isPresented: Binding(get: { model.stage != nil }, set: { if !$0 { model.closeStage() } })) {
                StageView()
            }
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
        // On the stack, not the library's list: the setlist screens pushed over the list would hide it.
        .alert("Couldn't save", isPresented: Binding(get: { model.setlists.saveFailure.map { !$0.acknowledged } ?? false },
                                                     set: { if !$0 { model.setlists.acknowledgeFailure() } })) {
            Button("OK", role: .cancel) {}
        } message: {
            let failure = model.setlists.saveFailure
            Text("Your changes to \(failure?.name ?? "your setlists") couldn't be saved (\(failure?.reason ?? "")). They're on screen, but not kept.")
        }
    }

    private func row(_ preset: Preset) -> some View {
        let isCurrent = preset.id == model.presetID
        return Button {
            model.load(preset)
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.name).foregroundStyle(Theme.ivory)
                    Text(preset.setup.summary).font(.ui(.caption)).foregroundStyle(Theme.dim)
                }
                Spacer()
                if isCurrent { Image(systemName: "checkmark").foregroundStyle(Theme.ivory) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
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

    private func rename(_ preset: Preset) {
        name = preset.name
        naming = .rename(preset.id)
    }
}
