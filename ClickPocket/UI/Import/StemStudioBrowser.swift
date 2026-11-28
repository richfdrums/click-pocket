import SwiftUI

/// Stem Studio servers on the network (or one typed in by address), then a server's songs.
struct StemStudioBrowser: View {
    let onDone: () -> Void
    @State private var finder = StemStudioFinder()
    @AppStorage("stemStudioAddress") private var address = ""
    @State private var connecting: String?
    @State private var server: StemStudioServer?
    @State private var error: String?

    var body: some View {
        List {
            Section {
                if finder.found.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(finder.failed.map { "Can't look on the network: \($0)" } ?? "Looking for Stem Studio…")
                            .foregroundStyle(Theme.dim)
                    }
                }
                ForEach(finder.found) { found in
                    Button { connect(found) } label: {
                        HStack {
                            Label(found.name, systemImage: "desktopcomputer").foregroundStyle(Theme.ivory)
                            Spacer()
                            if connecting == found.name { ProgressView() } else { Image(systemName: "chevron.right").foregroundStyle(Theme.dim) }
                        }
                    }
                    .disabled(connecting != nil)
                }
            } header: {
                Text("On this network").foregroundStyle(Theme.dim)
            } footer: {
                Text("Stem Studio must be running, on the same Wi-Fi network.").foregroundStyle(Theme.dim)
            }
            .themedRows()

            Section {
                TextField("192.168.1.20:8765", text: $address)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit(connectToAddress)
                Button("Connect", action: connectToAddress)
                    .disabled(StemStudioServer(address: address) == nil || connecting != nil)
                    .foregroundStyle(Theme.brassHi)
            } header: {
                Text("Or its address").foregroundStyle(Theme.dim)
            } footer: {
                Text("Stem Studio's Settings show its address.").foregroundStyle(Theme.dim)
            }
            .themedRows()
        }
        .themedList()
        .navigationTitle("Stem Studio")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $server) { StemStudioSongList(server: $0, onDone: onDone) }
        .onAppear { finder.start() }
        .onDisappear { finder.stop() }
        .alert("Couldn't connect", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(error ?? "")
        }
    }

    private func connect(_ found: StemStudioFinder.Found) {
        connecting = found.name
        Task {
            defer { connecting = nil }
            do {
                let s = StemStudioServer(base: try await StemStudioFinder.resolve(found.endpoint))
                try await s.checkIt()
                server = s
            } catch {
                self.error = "\(found.name): \(error.localizedDescription)"
            }
        }
    }

    private func connectToAddress() {
        guard let s = StemStudioServer(address: address) else { return }
        connecting = address
        Task {
            defer { connecting = nil }
            do {
                try await s.checkIt()
                server = s
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// A server's songs, searchable. Those with a drum transcription can become grooves; the
/// rest become a click in the song's tempo and time signature.
struct StemStudioSongList: View {
    let server: StemStudioServer
    let onDone: () -> Void
    @State private var songs: [StemStudioServer.SongSummary]?
    @State private var search = ""
    @State private var loading: String?
    @State private var picked: PendingImport?
    @State private var error: String?

    var body: some View {
        List {
            Section {
                if songs == nil {
                    HStack(spacing: 10) { ProgressView(); Text("Loading songs…").foregroundStyle(Theme.dim) }
                } else if shown.isEmpty {
                    Text(search.isEmpty ? "No songs in this Stem Studio yet." : "No songs match.").foregroundStyle(Theme.dim)
                }
                ForEach(shown) { song in
                    Button { open(song) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.name).foregroundStyle(Theme.ivory).lineLimit(2)
                                Text(detail(song)).font(.ui(.caption)).foregroundStyle(Theme.dim)
                            }
                            Spacer()
                            if loading == song.id {
                                ProgressView()
                            } else if song.hasDrums {
                                Image(systemName: "music.quarternote.3").foregroundStyle(Theme.brassHi)
                                    .accessibilityLabel("Has drums")
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .disabled(!song.isReady || loading != nil)
                }
            } footer: {
                Text("Songs marked ♫ have a drum transcription, so they can become a groove. Transcribe a song's drums in Stem Studio's player.")
                    .foregroundStyle(Theme.dim)
            }
            .themedRows()
        }
        .themedList()
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
        .navigationTitle("Songs")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $picked) { ImportGrooveView(drums: $0.drums, onDone: onDone) }
        .task { await loadSongs() }
        .refreshable { await loadSongs() }
        .alert("Couldn't import", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(error ?? "")
        }
    }

    private var shown: [StemStudioServer.SongSummary] {
        let all = songs ?? []
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? all : all.filter { $0.name.localizedStandardContains(q) }
    }

    private func detail(_ song: StemStudioServer.SongSummary) -> String {
        guard song.isReady else { return "Still being split in Stem Studio" }
        let tempo = song.analysis?.bpm.map { "\(Int($0.rounded())) BPM" }
        return [tempo, song.hasDrums ? "Drums" : "No drum transcription"].compactMap { $0 }.joined(separator: " · ")
    }

    private func loadSongs() async {
        do {
            songs = try await server.songs()
        } catch {
            self.error = error.localizedDescription
            if songs == nil { songs = [] }
        }
    }

    private func open(_ song: StemStudioServer.SongSummary) {
        loading = song.id
        Task {
            defer { loading = nil }
            do {
                let full = try await server.song(song)
                picked = PendingImport(drums: DrumImport(full))
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
