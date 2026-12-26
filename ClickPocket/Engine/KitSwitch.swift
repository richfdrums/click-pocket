/// Which kit the engine plays. It follows the kit chosen, but only once that one's sounds are
/// loaded, so a playing groove carries on in the old kit meanwhile.
@MainActor
final class KitSwitch {
    private(set) var sounding: DrumKit
    private var task: Task<Void, Never>?

    init(_ kit: DrumKit) { sounding = kit }

    /// Moves to `kit`. With no `load` (nothing to decode) it's there at once. Otherwise `load`
    /// runs first, then `switched`; a later call takes this one's place.
    func follow(_ kit: DrumKit, load: (() async -> Void)?, switched: @escaping () -> Void) {
        task?.cancel()
        task = nil
        guard kit != sounding else { return }
        guard let load else {
            sounding = kit
            return
        }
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
