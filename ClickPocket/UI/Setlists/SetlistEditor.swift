import SwiftUI

/// A setlist's songs, in order. Edit reorders and removes them; the add bar under the list adds one,
/// or (tapping a row) changes one. Stage opens the stage on the first song.
struct SetlistEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    let id: UUID

    @State private var name = ""
    @State private var bpmText = ""
    @State private var beats = Song.defaultBeats
    @State private var editing: UUID?
    @State private var taps = TapTempo()
    @FocusState private var focus: Field?

    private enum Field { case name, bpm }

    var body: some View {
        if let setlist = model.setlists.setlist(id) {
            let store = model.setlists
            ScrollViewReader { proxy in
                List {
                    if let failure = store.saveFailure {
                        Section { NotSavedRow(failure: failure) { store.retry() } }.themedRows()
                    }
                    Section {
                        if setlist.songs.isEmpty {
                            Text("No songs yet. Add the first one below.").foregroundStyle(Theme.dim)
                        }
                        ForEach(Array(setlist.songs.enumerated()), id: \.element.id) { i, song in
                            row(song, at: i, of: setlist)
                        }
                        .onMove { store.moveSongs(in: id, from: $0, to: $1) }
                        .onDelete { offsets in
                            if let editing, offsets.contains(where: { setlist.songs[$0].id == editing }) { clearBar() }
                            store.deleteSongs(in: id, at: offsets)
                        }
                    } header: {
                        HStack {
                            SectionHeader(setlist.songs.isEmpty ? "Songs" : SetlistsView.count(setlist.songs.count))
                            Spacer()
                            if !setlist.songs.isEmpty { SectionHeader("BPM") }
                        }
                    }
                    .themedRows()

                    // At the largest sizes the bar is the list's last rows, so the keyboard doesn't fill the screen.
                    if textSize.isAccessibilitySize {
                        Section { addBar(setlist, proxy: proxy) }.themedRows()
                    }
                }
                .themedList()
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !textSize.isAccessibilitySize {
                        addBar(setlist, proxy: proxy)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 4)
                            .background(Theme.ground.ignoresSafeArea())
                            .overlay(alignment: .top) { Rectangle().fill(Theme.dim.opacity(0.45)).frame(height: 1) }
                    }
                }
            }
            .navigationTitle(setlist.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    EditButton()
                    Button { model.openStage(setlist) } label: {
                        Text("Stage").font(.ui(.body, .bold))
                    }
                    .disabled(setlist.songs.isEmpty)
                }
            }
        }
    }

    // MARK: Rows

    private func row(_ song: Song, at i: Int, of setlist: Setlist) -> some View {
        let store = model.setlists
        let selected = editing == song.id
        return Button { load(song) } label: {
            SheetRow {
                Text("\(i + 1)").font(.ui(size: 15, relativeTo: .subheadline, .regular)).monospacedDigit()
                    .foregroundStyle(Theme.dim)
                    .frame(width: 24, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    Text(song.name).font(.ui(.body, selected ? .bold : .regular)).foregroundStyle(Theme.ivory)
                        .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                    if song.beats != Song.defaultBeats {
                        Text("\(song.beats) beats").font(.ui(.caption)).foregroundStyle(Theme.dim)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(song.bpm)").font(.ui(.body, .semibold)).monospacedDigit().foregroundStyle(Theme.ivory)
            }
            .frame(minHeight: song.beats == Song.defaultBeats ? 44 : 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .leading) {
            if selected { Capsule().fill(Theme.ivory).frame(width: 3, height: 24).offset(x: -14) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Song \(i + 1), \(song.name)")
        .accessibilityValue(song.spoken)
        .accessibilityHint("Edits this song")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Move up") { if i > 0 { store.moveSongs(in: id, from: [i], to: i - 1) } }
        .accessibilityAction(named: "Move down") { if i + 1 < setlist.songs.count { store.moveSongs(in: id, from: [i], to: i + 2) } }
        .accessibilityAction(named: "Delete") {
            if editing == song.id { clearBar() }
            store.deleteSongs(in: id, at: [i])
        }
    }

    // MARK: The add bar

    private var bpm: Int? { Int(bpmText) }
    private var bpmValid: Bool { bpm.map { AppModel.tempoRange.contains($0) } ?? false }
    /// A tempo typed, but out of range.
    private var bpmWrong: Bool { bpm != nil && !bpmValid }

    private func addBar(_ setlist: Setlist, proxy: ScrollViewProxy) -> some View {
        let stacked = textSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        return VStack(spacing: 0) {
            field("Song name", text: $name, field: .name)
                .submitLabel(.next)
                .onSubmit { focus = .bpm }
                .accessibilityLabel("Song name")
            layout {
                field("BPM", text: $bpmText, field: .bpm, wrong: bpmWrong)
                    .keyboardType(.numberPad)
                    .frame(width: stacked ? nil : 88)
                    .onChange(of: bpmText) { _, new in
                        let digits = String(new.filter(\.isNumber).prefix(3))
                        if digits != new { bpmText = digits }
                    }
                    .accessibilityLabel("Tempo")
                    .accessibilityValue(bpmWrong ? "\(bpmText), must be \(AppModel.tempoRange.lowerBound) to \(AppModel.tempoRange.upperBound)" : bpmText)
                Button {
                    if let tapped = taps.tap(at: ProcessInfo.processInfo.systemUptime, range: AppModel.tempoRange) { bpmText = "\(tapped)" }
                } label: {
                    Text("Tap").font(.ui(size: 17, relativeTo: .body, .semibold)).foregroundStyle(Theme.ivory)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.quiet)
                .accessibilityLabel("Tap tempo")
                Menu {
                    Picker("Beats counted", selection: $beats) {
                        ForEach(Song.beatRange, id: \.self) { Text("\($0) beats").tag($0) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("\(beats) beats")
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                    }
                    .font(.ui(size: 15, relativeTo: .subheadline, .medium)).foregroundStyle(Theme.dim)
                    .frame(minHeight: 44).padding(.horizontal, 6)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Beats counted")
                .accessibilityValue("\(beats)")
                if !stacked { Spacer(minLength: 0) }
                if editing != nil {
                    Button("Cancel") { clearBar() }
                        .font(.ui(size: 15, relativeTo: .subheadline, .medium)).foregroundStyle(Theme.dim)
                        .frame(minHeight: 44).padding(.horizontal, 6)
                        .buttonStyle(.quiet)
                }
                Button { commit(setlist, proxy: proxy) } label: {
                    Text(editing == nil ? "Add" : "Save").font(.ui(size: 18, relativeTo: .headline, .bold)).foregroundStyle(Theme.ivory)
                        .frame(minWidth: 52, minHeight: 44, alignment: stacked ? .leading : .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.quiet)
                .disabled(!bpmValid)
            }
            .frame(minHeight: 48)
        }
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    /// A field with a line under it, thicker and brighter while it has focus.
    private func field(_ title: String, text: Binding<String>, field: Field, wrong: Bool = false) -> some View {
        TextField(title, text: text)
            .focused($focus, equals: field)
            .font(.ui(.body)).foregroundColor(wrong ? Theme.danger : Theme.ivory)
            .frame(minHeight: 48)
            .overlay(alignment: .bottom) {
                Rectangle().fill(wrong ? Theme.danger : focus == field ? Theme.ivory : Theme.dim.opacity(0.45)).frame(height: focus == field || wrong ? 2 : 1)
            }
    }

    private func load(_ song: Song) {
        name = song.name
        bpmText = "\(song.bpm)"
        beats = song.beats
        editing = song.id
        focus = .name
    }

    private func clearBar() {
        name = ""
        bpmText = ""
        beats = Song.defaultBeats
        editing = nil
    }

    private func commit(_ setlist: Setlist, proxy: ScrollViewProxy) {
        guard let bpm, bpmValid else { return }
        let store = model.setlists
        if let editing, var song = setlist.songs.first(where: { $0.id == editing }) {
            song.name = name
            song.bpm = bpm
            song.beats = beats
            store.updateSong(in: id, song: song)
            clearBar()
        } else if let added = store.addSong(to: id, name: name, bpm: bpm, beats: beats) {
            clearBar()
            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(added.id, anchor: .bottom) }
        }
        // The keyboard stays up for the next song.
        focus = .name
    }
}
