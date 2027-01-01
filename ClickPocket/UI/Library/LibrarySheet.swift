import SwiftUI

/// The library, in two tabs: the saved presets, and the setlists. It opens on the tab used last.
struct LibrarySheet: View {
    @Environment(AppModel.self) private var model
    @State private var tab = Tab.opening()

    enum Tab: String, CaseIterable {
        case presets, setlists

        var title: String { self == .presets ? "Presets" : "Setlists" }

        static let key = "libraryTab"

        /// The tab used last. A `-sheet setlists` launch argument opens the setlists (for screenshots),
        /// and `-libraryTab presets` the presets.
        static func opening(_ defaults: UserDefaults = .standard) -> Tab {
            if defaults.string(forKey: "sheet") == "setlists" { return .setlists }
            return defaults.string(forKey: key).flatMap(Tab.init) ?? .presets
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                switch tab {
                case .presets: PresetsView(tab: $tab)
                case .setlists: SetlistsView(tab: $tab)
                }
            }
            // The tabs are the title. What's pushed has its own bar, with this tab's name on Back.
            .navigationTitle(tab.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            // The stage covers the library, so leaving it comes back to the setlist it was opened from.
            .fullScreenCover(isPresented: Binding(get: { model.stage != nil }, set: { if !$0 { model.closeStage() } })) {
                StageView()
            }
        }
        .onChange(of: tab) { UserDefaults.standard.set(tab.rawValue, forKey: Tab.key) }
        // On the stack, not a tab's list: the setlist screens pushed over the list would hide it.
        .alert("Couldn't save", isPresented: Binding(get: { model.setlists.saveFailure.map { !$0.acknowledged } ?? false },
                                                     set: { if !$0 { model.setlists.acknowledgeFailure() } })) {
            Button("OK", role: .cancel) {}
        } message: {
            let failure = model.setlists.saveFailure
            Text("Your changes to \(failure?.name ?? "your setlists") couldn't be saved (\(failure?.reason ?? "")). They're on screen, but not kept.")
        }
    }
}

/// The top of both tabs: Presets or Setlists, what adds to the one showing, and Done. With larger
/// text, where that's too wide, the tabs go under the other two.
struct LibraryHeader<Add: View>: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var tab: LibrarySheet.Tab
    @ViewBuilder let add: Add

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                tabs
                Spacer(minLength: 0)
                add
                done
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Spacer(minLength: 0)
                    add
                    done
                }
                tabs
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .background(Theme.ground.ignoresSafeArea())
    }

    private var tabs: some View {
        WordChoice(selection: $tab, options: LibrarySheet.Tab.allCases, label: \.title, size: 24, style: .title)
    }

    private var done: some View {
        Button { dismiss() } label: {
            Text("Done").font(.ui(size: 18, relativeTo: .headline, .bold)).foregroundStyle(Theme.ivory)
                .lineLimit(1)
                .frame(minWidth: 52, minHeight: 44, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.quiet)
    }
}

/// The + in the library's header.
struct AddIcon: View {
    var body: some View {
        Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundStyle(Theme.ivory)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}
