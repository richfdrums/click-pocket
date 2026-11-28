import SwiftUI

/// The themes, each as a small sample of its panel, keys and accent. The choice is this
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
                            HStack(spacing: 14) {
                                Swatch(palette: Palette.of(id))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(id.name).font(.ui(.headline)).foregroundStyle(Theme.ivory)
                                    Text(id.blurb).font(.ui(.caption)).foregroundStyle(Theme.dim)
                                }
                                Spacer()
                                if id == themes.id { Image(systemName: "checkmark").font(.ui(.headline)).foregroundStyle(Theme.brassHi) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(id == themes.id ? .isSelected : [])
                    }
                }
                .themedRows()
            }
            .themedList()
            .navigationTitle("Theme")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// A theme in miniature: its panel, a key, and the accent.
private struct Swatch: View {
    let palette: Palette

    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(LinearGradient(colors: [palette.wood2, palette.wood], startPoint: .top, endPoint: .bottom))
            .frame(width: 64, height: 44)
            .overlay {
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: palette.look == .keys ? 3 : 6)
                        .fill(palette.look == .keys ? palette.keyFace : palette.wood3)
                        .frame(width: 18, height: 18)
                    RoundedRectangle(cornerRadius: palette.look == .keys ? 3 : 6)
                        .fill(palette.brass)
                        .frame(width: 18, height: 18)
                        .shadow(color: palette.look == .glow ? palette.brass : .clear, radius: 5)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.grain, lineWidth: 1))
            .accessibilityHidden(true)
    }
}
