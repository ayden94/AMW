import Foundation
import OSLog

struct Track: Equatable {
    let id: String
    let title: String
    let artist: String
    let playing: Bool
    let shuffle: Bool

    static let idle = Track(id: "", title: Snapshot.empty.title, artist: Snapshot.empty.artist,
                            playing: false, shuffle: false)

    // Pause and shuffle changes invalidate an in-flight read, but not the cached cover.
    func isSameSong(as other: Track?) -> Bool {
        id == other?.id && title == other?.title && artist == other?.artist
    }
}

protocol PlaybackSource {
    func read() throws -> Track
    func cover() throws -> Data
    func membership(of track: Track) throws -> Bool?
}

struct LibraryRequest: Equatable {
    let revision: UUID
    let adding: Bool

    func accepts(displayed: UUID?, inLibrary: Bool?, busy: Bool) -> Bool {
        displayed == revision && !busy && inLibrary == !adding
    }
}

struct NowPlaying {
    private let store: SnapshotStore
    private let logger = Logger(subsystem: "io.github.ayden94.AMW", category: "Playback")
    private var track: Track?
    private var artworkAttempts = 0
    private var libraryChecked = Date.distantPast
    private(set) var snapshot = Snapshot.empty
    private(set) var pending: LibraryRequest?

    init(store: SnapshotStore = .current) {
        self.store = store
    }

    mutating func beginChange(adding: Bool, displayed: UUID?) -> (track: Track, request: LibraryRequest)? {
        guard let track, let revision = snapshot.revision else { return nil }
        let request = LibraryRequest(revision: revision, adding: adding)
        guard request.accepts(displayed: displayed, inLibrary: snapshot.inLibrary, busy: pending != nil)
        else { return nil }
        libraryChecked = .distantPast
        pending = request
        snapshot.libraryPending = true
        return (track, request)
    }

    mutating func cancelChange() {
        pending = nil
        snapshot.libraryPending = false
    }

    mutating func refresh(from source: PlaybackSource, finish: IconFinish, now: Date = .now) throws -> Snapshot? {
        let current = try source.read()
        let changed = !current.isSameSong(as: track)
        let iconChanged = finish != snapshot.finish
        if changed { artworkAttempts = 0 }
        var artwork = changed ? nil : snapshot.artwork
        if current != .idle && artwork == nil && artworkAttempts < 4 {
            artworkAttempts += 1
            do { artwork = try source.cover() }
            catch {
                let attempt = artworkAttempts
                logger.notice("Artwork unavailable, attempt \(attempt)")
            }
            guard try source.read() == current else { return nil }
        }

        var membership = changed ? nil : snapshot.inLibrary
        if current != .idle && (changed || pending != nil || now.timeIntervalSince(libraryChecked) >= 12) {
            do { membership = try source.membership(of: current) }
            catch {
                logger.error("Could not determine membership: \(String(describing: error), privacy: .private)")
                membership = nil
            }
            guard try source.read() == current else { return nil }
            libraryChecked = now
        }

        guard current != track || artwork != snapshot.artwork || membership != snapshot.inLibrary || iconChanged
        else { return nil }
        let redraw = changed || artwork != snapshot.artwork || (iconChanged && artwork == nil)
        let nextPending = changed || pending?.adding == membership ? nil : pending
        let next = Snapshot(title: current.title, artist: current.artist, playing: current.playing,
                            artwork: artwork, revision: redraw ? UUID() : snapshot.revision, isIdle: current == .idle,
                            shuffle: current.shuffle, inLibrary: membership, libraryPending: nextPending != nil,
                            finish: finish)
        // Failed writes must not advance the revision that the controls and widget share.
        try store.save(next)
        track = current
        pending = nextPending
        snapshot = next
        return next
    }
}
