import SwiftUI

/// The voices to count with, a checkmark on the one in use. Tapping one chooses it: with the click stopped,
/// it says "one two three four" at the song's tempo. Sound credits are one row away.
struct VoiceSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.voices.available) { voice in
                        let chosen = voice.id == model.countVoice?.id
                        Button { model.chooseVoice(voice) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(voice.name).font(.ui(.headline)).foregroundStyle(Theme.ivory)
                                    Text(detail(voice)).font(.ui(.caption)).foregroundStyle(Theme.dim)
                                }
                                Spacer(minLength: 8)
                                if chosen { Image(systemName: "checkmark").font(.ui(.headline)).foregroundStyle(Theme.ivory) }
                            }
                            .frame(minHeight: FrameMetrics.rowHeight)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.quiet)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(voice.name)
                        .accessibilityValue(detail(voice))
                        .accessibilityHint("Counts with this voice")
                        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
                    }
                } footer: {
                    SectionFooter("The voice says the song's count in tempo. Until its words are ready the click plays.")
                }
                .themedRows()
                Section {
                    NavigationLink("Sound credits") { SoundCredits() }
                        .foregroundStyle(Theme.ivory)
                }
                .themedRows()
            }
            .themedList()
            .navigationTitle("Voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { SheetButton("Done") { dismiss() } }
            }
            .onAppear { model.voices.refresh() }
        }
    }

    /// Under the name: what it is, or how it's going.
    private func detail(_ voice: CountVoice) -> String {
        switch model.voices.status(of: voice) {
        case .ready: return voice.detail
        case .making: return "Getting ready…"
        case .failed: return "Couldn't be made. The click plays."
        case .missing: return voice.detail
        }
    }
}
