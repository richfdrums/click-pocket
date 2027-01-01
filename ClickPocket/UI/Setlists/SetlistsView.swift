import SwiftUI

/// The saved setlists, pushed from the library: tap one for its songs, or Stage to count them in.
/// Swipe or hold a setlist to rename, duplicate or delete it, as with presets.
struct SetlistsView: View {
    @Environment(AppModel.self) private var model
    @State private var naming: Naming?
    @State private var name = ""
    @State private var deleting: Setlist?

    private enum Naming: Equatable {
        case new
        case rename(UUID)
    }

    var body: some View {
        let store = model.setlists
        List {
            if let error = store.loadError {
                Section { Text(error).foregroundStyle(Theme.danger) }.themedRows()
            }
            if let failure = store.saveFailure {
                Section { NotSavedRow(failure: failure) { store.retry() } }.themedRows()
            }
            Section {
                Button {
                    name = store.freeName("Setlist")
                    naming = .new
                } label: {
                    HStack {
                        Text("New setlist…")
                        Spacer()
                        Image(systemName: "plus").accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .foregroundStyle(Theme.ivory)
                .disabled(!store.canEdit)
            }
            .themedRows()

            Section {
                ForEach(store.setlists) { setlist in
                    row(setlist)
                }
            } header: {
                SectionHeader("Setlists")
            } footer: {
                if !store.setlists.isEmpty { SectionFooter("Hold a setlist to rename, duplicate or delete it.") }
            }
            .themedRows()
        }
        .themedList()
        .navigationTitle("Setlists")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: UUID.self) { SetlistEditor(id: $0) }
        .alert(naming == .new ? "New setlist" : "Rename setlist",
               isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button(naming == .new ? "Save" : "Rename") {
                switch naming {
                case .new: model.setlists.add(name)
                case .rename(let id): model.setlists.rename(id, to: name)
                case nil: break
                }
            }
        }
        .confirmationDialog("Delete \(deleting?.name ?? "")?",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let list = deleting { model.setlists.delete(list.id) }
            }
        } message: {
            Text("This can't be undone.")
        }
    }

    private func row(_ setlist: Setlist) -> some View {
        let empty = setlist.songs.isEmpty
        return NavigationLink(value: setlist.id) {
            SheetRow {
                VStack(alignment: .leading, spacing: 2) {
                    Text(setlist.name).foregroundStyle(Theme.ivory)
                    Text(Self.count(setlist.songs.count)).font(.ui(.caption)).foregroundStyle(Theme.dim)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(setlist.name)
                .accessibilityValue(Self.count(setlist.songs.count))
                .accessibilityHint("Opens the songs")
                Button { model.openStage(setlist) } label: {
                    Text("Stage").font(.ui(size: 18, relativeTo: .headline, .bold)).foregroundStyle(Theme.ivory)
                        .fixedSize()
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .opacity(empty ? 0.4 : 1)
                .disabled(empty)
                .accessibilityLabel("Stage \(setlist.name)")
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash") { deleting = setlist }.tint(Theme.danger)
            Button("Rename", systemImage: "pencil") { rename(setlist) }.tint(Theme.ground.mixed(with: Theme.dim, 0.35))
        }
        .contextMenu {
            Button("Rename", systemImage: "pencil") { rename(setlist) }
            Button("Duplicate", systemImage: "plus.square.on.square") { model.setlists.duplicate(setlist.id) }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = setlist }
        }
    }

    private func rename(_ setlist: Setlist) {
        name = setlist.name
        naming = .rename(setlist.id)
    }

    /// "12 songs", "1 song", "No songs".
    static func count(_ songs: Int) -> String {
        switch songs {
        case 0: "No songs"
        case 1: "1 song"
        default: "\(songs) songs"
        }
    }
}

/// What shows while what's on screen isn't in the file: why, and a way to try again.
struct NotSavedRow: View {
    let failure: SaveFailure
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Not saved").font(.ui(.body, .bold)).foregroundStyle(Theme.danger)
            Text("Your last change couldn't be saved (\(failure.reason)). What's on screen is lost if you close the app.")
                .font(.ui(.footnote)).foregroundStyle(Theme.dim)
            Button(action: retry) {
                Text("Try again").font(.ui(.body, .bold)).foregroundStyle(Theme.ivory)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Not saved. \(failure.reason)")
        .accessibilityAction(named: "Try again", retry)
    }
}
