import Foundation

private final class Player: PlaybackSource {
    var track = Track(id: "1", title: "First", artist: "A", playing: true, shuffle: false)
    var artwork: Data? = Data([1])
    var inLibrary: Bool? = false
    var onCover: (() -> Void)?
    var onMembership: (() -> Void)?

    func read() -> Track { track }

    func cover() throws -> Data {
        onCover?()
        guard let artwork else { throw Failure.missingArtwork }
        return artwork
    }

    func membership(of track: Track) -> Bool? {
        onMembership?()
        return inLibrary
    }

    enum Failure: Error { case missingArtwork }
}

@main
struct PlaybackChecks {
    private static let second = Track(id: "2", title: "Second", artist: "B", playing: true, shuffle: false)
    private static let paused = Track(id: "1", title: "First", artist: "A", playing: false, shuffle: true)

    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = SnapshotStore(file: root.appendingPathComponent("current.plist"))
        defer { try? FileManager.default.removeItem(at: root) }

        try rejectStaleReads(store)
        try keepRevisionForControls(store)
        try retryArtworkPerSong(store)
        try reconcilePendingChange(store)
        try preservePublicationOnFailure(store)
    }

    private static func rejectStaleReads(_ store: SnapshotStore) throws {
        for duringCover in [true, false] {
            let player = Player()
            var state = NowPlaying(store: store)
            try store.save(.empty)
            if duringCover { player.onCover = { [unowned player] in player.track = second } }
            else { player.onMembership = { [unowned player] in player.track = paused } }

            let result = try state.refresh(from: player, finish: .silver)

            let stored = try store.load()
            precondition(result == nil && stored.isIdle, "A stale read replaced the displayed song")
        }
        print("PASS: track or playback changes during lookups discard the entire update")
    }

    private static func keepRevisionForControls(_ store: SnapshotStore) throws {
        let player = Player()
        var state = NowPlaying(store: store)
        let start = Date(timeIntervalSince1970: 100)
        let first = try state.refresh(from: player, finish: .silver, now: start)
        player.track = paused
        player.inLibrary = true
        player.artwork = Data([2])

        let controls = try state.refresh(from: player, finish: .blue, now: start.addingTimeInterval(11))

        precondition(first?.revision != nil && controls?.revision == first?.revision)
        precondition(controls?.playing == false && controls?.shuffle == true && controls?.canAdd == true)
        let stored = try store.load()
        precondition(stored.finish == .blue && stored.artwork == Data([1]) && stored.revision == first?.revision)

        let checked = try state.refresh(from: player, finish: .blue, now: start.addingTimeInterval(12))

        precondition(checked?.canRemove == true && checked?.revision == first?.revision)
        print("PASS: playback, finish and periodic membership changes preserve the cached album cover")
    }

    private static func retryArtworkPerSong(_ store: SnapshotStore) throws {
        let player = Player()
        player.artwork = nil
        var state = NowPlaying(store: store)
        for _ in 0..<4 { _ = try state.refresh(from: player, finish: .silver) }
        let oldRevision = state.snapshot.revision
        player.artwork = Data([2])

        let fallback = try state.refresh(from: player, finish: .red)

        precondition(fallback?.artwork == nil && fallback?.revision != oldRevision)
        player.track = second

        let next = try state.refresh(from: player, finish: .red)

        precondition(next?.artwork == Data([2]) && next?.revision != fallback?.revision)
        print("PASS: standby finish redraws after exhausted retries; a new song gets a fresh attempt")
    }

    private static func reconcilePendingChange(_ store: SnapshotStore) throws {
        let player = Player()
        var state = NowPlaying(store: store)
        let initial = try state.refresh(from: player, finish: .silver)
        precondition(state.beginChange(adding: true, displayed: initial?.revision) != nil)
        precondition(state.snapshot.libraryPending == true && !state.snapshot.canAdd)
        player.inLibrary = nil

        let uncertain = try state.refresh(from: player, finish: .silver)

        precondition(uncertain?.libraryPending == true)
        player.inLibrary = true

        let confirmed = try state.refresh(from: player, finish: .silver)

        precondition(confirmed?.canRemove == true && confirmed?.revision == initial?.revision)
        precondition(state.beginChange(adding: false, displayed: confirmed?.revision) != nil)
        player.track = second

        let replacement = try state.refresh(from: player, finish: .silver)

        precondition(replacement?.canRemove == true && replacement?.revision != confirmed?.revision)
        precondition(state.beginChange(adding: false, displayed: confirmed?.revision) == nil)
        print("PASS: pending writes wait for confirmation, then a song change rejects old controls")
    }

    private static func preservePublicationOnFailure(_ store: SnapshotStore) throws {
        let player = Player()
        var state = NowPlaying(store: store)
        let initial = try state.refresh(from: player, finish: .silver)
        player.track = second
        let fm = FileManager.default
        try fm.removeItem(at: store.file)
        try fm.createDirectory(at: store.file, withIntermediateDirectories: false)

        do {
            _ = try state.refresh(from: player, finish: .silver)
            preconditionFailure("A directory cannot be replaced with a snapshot")
        } catch is CocoaError {
            precondition(state.snapshot.revision == initial?.revision && state.snapshot.title == "First")
        }
        try fm.removeItem(at: store.file)
        let retried = try state.refresh(from: player, finish: .silver)
        let saved = try store.load()
        precondition(retried?.title == "Second" && saved.revision == retried?.revision)
        print("PASS: failed file writes keep the displayed revision and the next refresh retries")
    }
}
