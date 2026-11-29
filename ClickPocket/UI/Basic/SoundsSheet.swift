import SwiftUI

/// A sound and volume for the accent, the other beats, and the subdivisions.
struct SoundsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                voice("Accent", \.accent)
                voice("Beat", \.beat, footer: "Ghost beats use this sound, quieter.")
                voice("Subdivision", \.subdivisionVoice)
            }
            .themedList()
            .navigationTitle("Sounds")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func voice(_ title: String, _ path: WritableKeyPath<BasicClick, ClickVoice>, footer: String? = nil) -> some View {
        let current = model.click[keyPath: path]
        return Section {
            SoundPicker(selection: Binding(get: { current.sound }, set: { s in model.update { $0[keyPath: path].sound = s } }))
            HStack {
                Image(systemName: "speaker.fill").foregroundStyle(Theme.dim)
                Fader(value: current.volume, range: 0...1) { v in model.update { $0[keyPath: path].volume = v } }
                    .accessibilityLabel("\(title) volume")
                Image(systemName: "speaker.wave.3.fill").foregroundStyle(Theme.dim)
            }
        } header: {
            Text(title).foregroundStyle(Theme.dim)
        } footer: {
            if let footer { Text(footer).foregroundStyle(Theme.dim) }
        }
        .themedRows()
    }
}
