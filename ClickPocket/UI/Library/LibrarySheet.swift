import SwiftUI

/// The saved presets: tap one to switch to it, swipe or hold one to rename, duplicate or
/// delete it. At the top, the preset in use: save changes to it, or save the setup as a new one.
struct LibrarySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var naming: Naming?
    @State private var name = ""
    @State private var deleting: Preset?

    private enum Naming: Equatable {
        case new
        case rename(UUID)
    }

    var body: some View {
        let library = model.library
        NavigationStack {
            List {
                if let error = library.loadError {
                    Section { Text(error).foregroundStyle(Theme.danger) }.themedRows()
                }
                Section {
                    if let current = model.currentPreset {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(current.name).font(.ui(.headline))
                                Text(model.isEdited ? "Changed since it was saved" : "Saved")
                                    .font(.ui(.caption)).foregroundStyle(model.isEdited ? Theme.brassHi : Theme.dim)
                            }
                            Spacer()
                            Button("Save") { model.saveChanges() }
                                .buttonStyle(KeyButtonStyle(primary: model.isEdited))
                                .disabled(!model.isEdited)
                        }
                    }
                    Button {
                        name = library.freeName(model.currentPreset?.name ?? "\(model.bpm) BPM \(model.meter)")
                        naming = .new
                    } label: {
                        Label("Save as a new preset…", systemImage: "plus.square.on.square")
                    }
                    .foregroundStyle(Theme.brassHi)
                } header: {
                    Text("In use").foregroundStyle(Theme.dim)
                } footer: {
                    Text(model.setup.summary).foregroundStyle(Theme.dim)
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
                    Text("Presets").foregroundStyle(Theme.dim)
                }
                .themedRows()
            }
            .themedList()
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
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
                if isCurrent { Image(systemName: "checkmark").foregroundStyle(Theme.brassHi) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash") { deleting = preset }.tint(Theme.danger)
            Button("Rename", systemImage: "pencil") { rename(preset) }.tint(Theme.grain)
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
}
