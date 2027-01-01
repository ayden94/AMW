import AppKit
import OSLog
import WidgetKit

enum Transport: String, CaseIterable {
    case previous = "previous track"
    case toggle = "playpause"
    case next = "next track"
    case shuffle = "shuffle"
    case add = "add to library"
    case remove = "remove from library"

    static let toggleScript = """
        if player state is not stopped then
            playpause
            return "playpause"
        end if
        if not (exists (first playlist whose special kind is Music)) then return "empty"
        set songList to first playlist whose special kind is Music
        if (count (every track of songList whose enabled is true)) is 0 then return "empty"
        set shuffle mode to songs
        set shuffle enabled to true
        play songList
        return "library"
        """
}

struct PlaybackStart {
    enum Step { case wait, replaySelection, enableShuffle, done, cancelled, timedOut }
    private var repeated = false
    private var configuring = false

    mutating func step(elapsed: TimeInterval, stopped: Bool, playingSelection: Bool, shuffled: Bool) -> Step {
        if !stopped && !playingSelection { return .cancelled }
        if playingSelection && shuffled { return .done }
        if elapsed >= 10 { return .timedOut }
        if playingSelection && !configuring {
            configuring = true
            return .enableShuffle
        }
        if stopped && !configuring && !repeated && elapsed >= 1.5 {
            repeated = true
            return .replaySelection
        }
        return .wait
    }
}

enum MusicError: Error {
    case automation(Int)
    case invalidReply
    case noImage
}

private struct Track: Equatable {
    let id: String
    let title: String
    let artist: String
    let playing: Bool
    let shuffle: Bool
    static let idle = Track(id: "", title: Snapshot.empty.title, artist: Snapshot.empty.artist,
                            playing: false, shuffle: false)
}

// Apple events can block during a track change. Keep them off the window's event loop.
final class Music {
    private let queue = DispatchQueue(label: "AMW.Music")
    private let logger = Logger(subsystem: "io.github.ayden94.AMW", category: "Playback")
    private var previous: Track?
    private var image: Data?
    private var finish: IconFinish?
    private var revision = UUID()
    private var artworkAttempts = 0
    private var authorizationDenied = false
    private var completedStart: TimeInterval = 0
    private var membership: Bool?
    private var libraryChecked = Date.distantPast
    private var pending: LibraryRequest?
    private let update: (Snapshot) -> Void
    private let onFailure: (Int, Transport?) -> Void

    init(update: @escaping (Snapshot) -> Void, onFailure: @escaping (Int, Transport?) -> Void) {
        self.update = update
        self.onFailure = onFailure
    }

    func refresh(_ action: Transport? = nil, revision displayed: UUID? = nil) {
        let requested = ProcessInfo.processInfo.systemUptime
        queue.async { [self] in
            if authorizationDenied { return }
            do {
                if let action {
                    if action == .toggle && requested < completedStart { return }
                    var shuffled = false
                    switch action {
                    case .toggle:
                        let cold = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty
                        logger.notice("AMW toggle requested cold=\(cold, privacy: .public)")
                        if cold { _ = try query("launch") }
                        guard let reply = try query(Transport.toggleScript).stringValue else { throw MusicError.invalidReply }
                        if reply == "empty" { onFailure(-1728, action); return }
                        if reply == "library" {
                            shuffled = try confirmPlayback()
                            completedStart = ProcessInfo.processInfo.systemUptime
                        }
                    case .shuffle:
                        _ = try query("""
                            if shuffle enabled then
                                set shuffle enabled to false
                            else
                                set shuffle mode to songs
                                set shuffle enabled to true
                            end if
                            """)
                    case .add, .remove:
                        let request = LibraryRequest(revision: revision, adding: action == .add)
                        guard request.accepts(displayed: displayed, inLibrary: membership, busy: pending != nil),
                              let track = previous else { return }
                        try changeLibrary(track, request: request)
                    case .previous, .next:
                        _ = try query(action.rawValue)
                    }
                    logger.notice("Transport completed: \(action.rawValue, privacy: .public) shuffle=\(shuffled, privacy: .public)")
                }
                try publish()
            } catch MusicError.automation(let code) {
                logger.error("Apple event failed: \(code, privacy: .public)")
                if code == -1743 || code == -1744 { authorizationDenied = true }
                if authorizationDenied || action != nil { onFailure(code, action) }
            } catch {
                logger.error("Playback refresh failed: \(String(describing: error), privacy: .private)")
                if action != nil { onFailure(-1, action) }
            }
        }
    }

    private func confirmPlayback() throws -> Bool {
        let start = ProcessInfo.processInfo.systemUptime
        var startup = PlaybackStart()
        while !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty {
            let state = try query("""
                if player state is stopped then return {true, false, false}
                if player state is not playing then return {false, false, false}
                return {false, (special kind of current playlist is Music), (shuffle enabled and shuffle mode is songs)}
                """)
            guard let stopped = state.atIndex(1)?.booleanValue, let selected = state.atIndex(2)?.booleanValue,
                  let shuffled = state.atIndex(3)?.booleanValue else { throw MusicError.invalidReply }
            switch startup.step(elapsed: ProcessInfo.processInfo.systemUptime - start, stopped: stopped,
                                playingSelection: selected, shuffled: shuffled) {
            case .wait:
                Thread.sleep(forTimeInterval: 0.15)
            case .replaySelection:
                logger.notice("AMW startup still stopped; requesting the same library")
                _ = try query("""
                    if player state is stopped then
                        set songList to first playlist whose special kind is Music
                        play songList
                    end if
                    """)
            case .enableShuffle:
                // Starting a new Music queue can reset the previous queue's shuffle mode.
                _ = try query("""
                    if player state is playing and (special kind of current playlist is Music) then
                        set shuffle mode to songs
                        set shuffle enabled to true
                    end if
                    """)
            case .done: return true
            case .cancelled: return false
            case .timedOut: throw MusicError.automation(-1712)
            }
        }
        return false
    }

    private func query(_ body: String) throws -> NSAppleEventDescriptor {
        guard let script = NSAppleScript(source: """
            with timeout of 4 seconds
                tell application "Music"
                    \(body)
                end tell
            end timeout
            """) else { throw MusicError.invalidReply }
        var failure: NSDictionary?
        let result = script.executeAndReturnError(&failure)
        if let failure { throw MusicError.automation(failure[NSAppleScript.errorNumber] as? Int ?? -1) }
        return result
    }

    private func read() throws -> Track {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty
        else { return .idle }
        let fields = try query("""
            set s to player state
            if s is stopped then return {"", "", "", false, false}
            set t to current track
            return {persistent ID of t as text, name of t, artist of t, s is playing, shuffle enabled}
            """)
        guard let id = fields.atIndex(1)?.stringValue,
              let title = fields.atIndex(2)?.stringValue,
              let playing = fields.atIndex(4)?.booleanValue,
              let shuffle = fields.atIndex(5)?.booleanValue else { throw MusicError.invalidReply }
        if id.isEmpty && title.isEmpty { return .idle }
        return Track(id: id, title: title, artist: fields.atIndex(3)?.stringValue ?? "",
                     playing: playing, shuffle: shuffle)
    }

    private func cover() throws -> Data {
        let bytes = try query("return raw data of artwork 1 of current track").data
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 480,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary),
              let jpeg = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.9])
        else { throw MusicError.noImage }
        return jpeg
    }

    private func publish() throws {
        let track = try read()
        let selected = IconFinish.current
        let iconChanged = selected != finish
        let changed = track.id != previous?.id || track.title != previous?.title || track.artist != previous?.artist
        if changed { artworkAttempts = 0 }
        let shouldFetch = track != .idle && (changed || image == nil) && artworkAttempts < 4
        let checkLibrary = track != .idle && (changed || pending != nil || -libraryChecked.timeIntervalSinceNow >= 12)
        guard track != previous || shouldFetch || checkLibrary || iconChanged else { return }
        var bytes = changed ? nil : image
        if shouldFetch {
            artworkAttempts += 1
            do { bytes = try cover() }
            catch { logger.notice("Artwork unavailable, attempt \(self.artworkAttempts)") }
            guard try read() == track else { return }
        }
        var inLibrary = changed ? nil : membership
        if checkLibrary {
            do { inLibrary = try libraryState(track) }
            catch {
                logger.error("Could not determine membership: \(String(describing: error), privacy: .private)")
                inLibrary = nil
            }
            guard try read() == track else { return }
            libraryChecked = .now
        }
        guard track != previous || bytes != image || membership != inLibrary || iconChanged else { return }
        let redraw = previous == nil || changed || bytes != image || (iconChanged && bytes == nil)
        if redraw { revision = UUID() }
        if changed || pending?.adding == inLibrary { pending = nil }
        let snapshot = Snapshot(title: track.title, artist: track.artist, playing: track.playing,
                                artwork: bytes, revision: revision, isIdle: track == .idle,
                                shuffle: track.shuffle, inLibrary: inLibrary, libraryPending: pending != nil, finish: selected)
        let directory = Snapshot.file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try PropertyListEncoder().encode(snapshot).write(to: Snapshot.file, options: .atomic)
        previous = track
        finish = selected
        membership = inLibrary
        image = bytes
        update(snapshot)
        if redraw { WidgetCenter.shared.reloadTimelines(ofKind: Snapshot.kind) }
        logger.notice("Current state playing=\(track.playing, privacy: .public) cover=\(bytes != nil, privacy: .public)")
    }

    private func libraryState(_ track: Track, request: LibraryRequest? = nil) throws -> Bool? {
        guard track.id.count == 16, track.id.allSatisfy(\.isHexDigit),
              track.id != "0000000000000000" else { return nil }
        let response = try query("""
            if player state is stopped then return "changed"
            set t to current track
            set pid to persistent ID of t
            if pid is not "\(track.id)" then return "changed"
            set songList to library playlist 1
            set n to name of t
            set a to artist of t
            set b to album of t
            set hits to (every track of songList whose persistent ID is pid)
            if (count hits) is 0 then set hits to (every track of songList whose name is n and artist is a and album is b)
            if (count hits) > 1 then return "ambiguous"
            if (count hits) is 1 then
                if \(request?.adding == false ? "true" : "false") then
                    set libTrack to item 1 of hits
                    if cloud status of libTrack is not subscription then return "protected"
                    if (persistent ID of libTrack is not pid) then
                        set durationGap to (duration of libTrack) - (duration of t)
                        if durationGap < -2 or durationGap > 2 then return "ambiguous"
                    end if
                    if (persistent ID of current track) is not pid then return "changed"
                    delete libTrack
                end if
                return "present"
            end if
            if class of t is not URL track and class of t is not shared track then return "unknown"
            if \(request?.adding == true ? "true" : "false") then
                if (persistent ID of current track) is not pid then return "changed"
                set musicLibrary to first source whose kind is library
                duplicate t to musicLibrary
            end if
            return "absent"
            """)
        switch response.stringValue {
        case "present": return true
        case "absent": return false
        case "protected": throw MusicError.automation(-10006)
        case "ambiguous":
            if request != nil { throw MusicError.automation(-10006) }
            return nil
        case "changed", "unknown": return nil
        default: throw MusicError.invalidReply
        }
    }

    private func changeLibrary(_ track: Track, request: LibraryRequest) throws {
        libraryChecked = .distantPast
        pending = request
        updateLibraryProgress(track, busy: true)
        do {
            let current = try read()
            guard current.id == track.id, current.title == track.title, current.artist == track.artist else {
                pending = nil
                updateLibraryProgress(track, busy: false)
                return
            }
            _ = try libraryState(track, request: request)
        } catch MusicError.automation(-1712) {
            // Music may commit a cloud-library write after its Apple event times out.
            logger.notice("Waiting for Music to confirm library membership")
        } catch {
            pending = nil
            updateLibraryProgress(track, busy: false)
            throw error
        }
        confirmChange(request, deadline: ProcessInfo.processInfo.systemUptime + 30)
    }

    private func confirmChange(_ request: LibraryRequest, deadline: TimeInterval) {
        let interval = deadline - ProcessInfo.processInfo.systemUptime > 27 ? 0.15 : 0.8
        queue.asyncAfter(deadline: .now() + interval) { [weak self] in
            guard let self, self.pending == request else { return }
            do { try self.publish() }
            catch { self.logger.error("Library verification failed: \(String(describing: error), privacy: .private)") }
            guard self.pending == request else { return }
            if ProcessInfo.processInfo.systemUptime < deadline {
                self.confirmChange(request, deadline: deadline)
            } else {
                self.pending = nil
                if let track = self.previous { self.updateLibraryProgress(track, busy: false) }
                self.onFailure(-1712, request.adding ? .add : .remove)
            }
        }
    }

    private func updateLibraryProgress(_ track: Track, busy: Bool) {
        update(Snapshot(title: track.title, artist: track.artist, playing: track.playing, artwork: image,
                        revision: revision, isIdle: false, shuffle: track.shuffle, inLibrary: membership,
                        libraryPending: busy, finish: finish))
    }
}

struct LibraryRequest: Equatable {
    let revision: UUID
    let adding: Bool

    func accepts(displayed: UUID?, inLibrary: Bool?, busy: Bool) -> Bool {
        displayed == revision && !busy && inLibrary == !adding
    }
}
