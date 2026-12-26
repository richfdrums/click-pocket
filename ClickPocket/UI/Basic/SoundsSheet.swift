import SwiftUI

/// A sound and volume for the accent, the other beats, and the subdivisions.
struct SoundsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                voice("Accent", \.accent)
                voice("Beat", \.beat, footer: "Ghost beats use this sound, quieter.")
                voice("Subdivision", \.subdivisionVoice)
            }
            .themedList()
            .navigationTitle("Sounds")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { SheetButton("Done") { dismiss() } }
            }
        }
    }

    private func voice(_ title: String, _ path: WritableKeyPath<BasicClick, ClickVoice>, footer: String? = nil) -> some View {
        let current = model.click[keyPath: path]
        return Section {
            SoundPicker(selection: Binding(get: { current.sound }, set: { s in model.update { $0[keyPath: path].sound = s } }),
                        kit: .tight, kitFooter: "In Click, drums always come from the Tight kit.")
            VolumeRow(label: "\(title) volume", volume: current.volume) { v in model.update { $0[keyPath: path].volume = v } }
        } header: {
            SectionHeader(title)
        } footer: {
            if let footer { SectionFooter(footer) }
        }
        .themedRows()
    }
}
