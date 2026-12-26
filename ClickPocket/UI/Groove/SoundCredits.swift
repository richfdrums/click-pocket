import SwiftUI

/// Who recorded the sampled sounds: one section per source library. A library is listed only
/// while samples.json has its sounds, so the list matches what the app ships with.
struct SoundCredit: Identifiable {
    let library: String
    /// The library's name in the links' VoiceOver labels.
    let spoken: String
    let lines: [String]
    let source: URL
    let license: URL
    /// A sound that only this library's recordings provide.
    let marker: SoundID

    var id: String { library }

    static var shipped: [SoundCredit] { all.filter { SoundCatalog.isRecorded($0.marker) } }

    private static let cc0 = URL(string: "https://creativecommons.org/publicdomain/zero/1.0/")!

    /// Which kit takes what from which library is decided by tools/make_samples.py.
    static let all = [
        SoundCredit(library: "Big Rusty Drums", spoken: "Big Rusty Drums",
                    lines: ["By Karoryfer Samples", "Tight, Boom bap, Jazz and Modern rock kits", "CC0 1.0"],
                    source: URL(string: "https://github.com/sfzinstruments/karoryfer.big-rusty-drums")!,
                    license: cc0, marker: SoundID("kit.kick")),
        SoundCredit(library: "Gogodze Phu Vol II", spoken: "Gogodze Phu",
                    lines: ["By Karoryfer Samples", "Tight and Boom bap kits", "CC0 1.0"],
                    source: URL(string: "https://github.com/sfzinstruments/karoryfer.gogodze-phu-vol-ii")!,
                    license: cc0, marker: SoundID("tight.kick")),
        SoundCredit(library: "Virtuosity Drums", spoken: "Virtuosity Drums",
                    lines: ["By Versilian Studios and Karoryfer Samples",
                            "Jazz kit, and parts of Tight, Boom bap and Modern rock", "CC0 1.0"],
                    source: URL(string: "https://github.com/sfzinstruments/virtuosity_drums")!,
                    license: cc0, marker: SoundID("jazz.kick")),
        SoundCredit(library: "MuldjordKit v1.0", spoken: "MuldjordKit",
                    lines: ["By Lars Muldjord", "SFZ port, mapped and converted by kinwie", "Modern rock kit",
                            "Licensed CC BY 4.0",
                            "Changed for ClickPocket: microphones mixed to mono, hits trimmed, faded and "
                                + "leveled, loudest peaks softly clipped, low rumble removed, snare brightened, "
                                + "some hi-hats shortened, retuned or filtered, and the rimshot made from the "
                                + "snare with a Virtuosity Drums cross-stick."],
                    source: URL(string: "https://github.com/sfzinstruments/DrumGizmo.MuldjordKit")!,
                    license: URL(string: "https://creativecommons.org/licenses/by/4.0/")!, marker: SoundID("modern.kick")),
        SoundCredit(library: "VCSL", spoken: "VCSL",
                    lines: ["Versilian Community Sample Library, by Versilian Studios", "Percussion", "CC0 1.0"],
                    source: URL(string: "https://github.com/sgossner/VCSL")!,
                    license: cc0, marker: SoundID("perc.shaker")),
    ]
}

/// The page behind "Sound credits", at the end of every sound list.
struct SoundCredits: View {
    var body: some View {
        List {
            ForEach(SoundCredit.shipped) { credit in
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(credit.lines, id: \.self) { Text($0) }
                    }
                    .font(.ui(.callout))
                    .foregroundStyle(Theme.ivory)
                    link("Source", credit.source, of: credit)
                    link("License", credit.license, of: credit)
                } header: {
                    SectionHeader(credit.library)
                }
                .themedRows()
            }
        }
        .themedList()
        .navigationTitle("Sound credits")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func link(_ title: String, _ url: URL, of credit: SoundCredit) -> some View {
        Link(destination: url) {
            HStack {
                Text(title).foregroundStyle(Theme.ivory)
                Spacer()
                Image(systemName: "arrow.up.right").foregroundStyle(Theme.dim)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(credit.spoken) \(title.lowercased())")
    }
}
