/// Which kit the engine plays. It follows the kit chosen, but only once that one's sounds are
/// loaded, so a playing groove carries on in the old kit meanwhile.
@MainActor
final class KitSwitch {
    private(set) var sounding: DrumKit
    private var task: Task<Void, Never>?
    /// What `task` is loading for.
    private var loading: (kit: DrumKit, sounds: Set<SoundID>)?

    init(_ kit: DrumKit) { sounding = kit }

    /// Moves to `kit`. With no `load` (nothing to decode) it's there at once. Otherwise `load`
    /// runs first, then `switched`; a later call takes this one's place, unless it's for the same
    /// kit and `sounds` as the load running, which then carries on.
    func follow(_ kit: DrumKit, sounds: Set<SoundID> = [], load: (() async -> Void)?,
                switched: @escaping () -> Void) {
        // Starting again on every edit would hold the switch back for as long as they go on.
        if load != nil, kit != sounding, task != nil, let loading, loading == (kit, sounds) { return }
        task?.cancel()
        task = nil
        guard kit != sounding else { return }
        guard let load else {
            sounding = kit
            return
        }
        loading = (kit, sounds)
        task = Task { [weak self] in
            await load()
            guard !Task.isCancelled, let self else { return }
            self.sounding = kit
            self.task = nil
            switched()
        }
    }

    /// Returns once no kit is loading: after the last one asked for is sounding.
    func settle() async {
        while let task { await task.value }
    }
}
