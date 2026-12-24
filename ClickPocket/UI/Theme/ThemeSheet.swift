import SwiftUI

/// The themes, each as a small sample of its page, its numbers and the beat playing. The choice is this
/// device's own, as in Stem Studio.
struct ThemeSheet: View {
    @Environment(ThemeStore.self) private var themes
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ThemeID.allCases) { id in
                        Button { themes.set(id) } label: {
                            HStack {
                                SheetRow(spacing: 14) {
                                    Swatch(palette: Palette.of(id))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(id.name).font(.ui(.headline)).foregroundStyle(Theme.ivory)
                                        Text(id.blurb).font(.ui(.caption)).foregroundStyle(Theme.dim)
                                    }
                                }
                                if id == themes.id { Image(systemName: "checkmark").font(.ui(.headline)).foregroundStyle(Theme.ivory) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.quiet)
                        .accessibilityAddTraits(id == themes.id ? .isSelected : [])
                    }
                }
                .themedRows()
            }
            .themedList()
            .navigationTitle("Theme")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { SheetButton("Done") { dismiss() } }
            }
        }
    }
}

/// A theme in miniature: its page, a tempo on it, and the light of the beat playing.
private struct Swatch: View {
    let palette: Palette

    var body: some View {
        RoundedRectangle(cornerRadius: 8).fill(palette.wood)
            .strokeBorder(palette.dim.opacity(0.45))
            .overlay {
                HStack(spacing: 5) {
                    Text("120").font(.custom("AvenirNext-DemiBold", fixedSize: 20)).foregroundStyle(palette.ivory)
                    Circle().fill(palette.live).frame(width: 8, height: 8)
                }
            }
            .frame(width: 64, height: 44)
            .accessibilityHidden(true)
    }
}
