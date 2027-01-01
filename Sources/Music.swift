import AppKit
import OSLog
import WidgetKit

enum Transport: String, CaseIterable {
    case previous = "previous track"
    case toggle = "playpause"
    case next = "next track"

    static let toggleScript = """
        if player state is not stopped then
            playpause
            return "playpause"
        end if
        if not (exists (first playlist whose special kind is Music)) then return "empty"
        set songList to first playlist whose special kind is Music
        if (count (every track of songList whose enabled is true)) is 0 then return "empty"
        set firstPick to some track of songList whose enabled is true
        play firstPick
        return persistent ID of firstPick as text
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
    static let idle = Track(id: "", title: Snapshot.empty.title, artist: Snapshot.empty.artist, playing: false)
}

// Apple events can block during a track change. Keep them off the window's event loop.
final class Music {
    private let queue = DispatchQueue(label: "AMW.Music")
    private let logger = Logger(subsystem: "io.github.ayden94.AMW", category: "Playback")
    private var previous: Track?
    private var image: Data?
    private var revision = UUID()
    private var artworkAttempts = 0
    private var authorizationDenied = false
    private var completedStart: TimeInterval = 0
    private let update: (Snapshot) -> Void
    private let onFailure: (Int) -> Void

    init(update: @escaping (Snapshot) -> Void, onFailure: @escaping (Int) -> Void) {
        self.update = update
        self.onFailure = onFailure
    }

    func refresh(_ action: Transport? = nil) {
        let requested = ProcessInfo.processInfo.systemUptime
        queue.async { [self] in
            if authorizationDenied { return }
            do {
                if let action {
                    if action == .toggle && requested < completedStart { return }
                    var shuffled = false
                    if action == .toggle {
                        let cold = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty
                        logger.notice("AMW toggle requested cold=\(cold, privacy: .public)")
                        if cold { _ = try query("launch") }
                        guard let reply = try query(Transport.toggleScript).stringValue else { throw MusicError.invalidReply }
                        if reply == "empty" { onFailure(-1728); return }
                        if reply != "playpause" {
                            shuffled = try confirmPlayback(selection: reply)
                            completedStart = ProcessInfo.processInfo.systemUptime
                        }
                    } else {
                        _ = try query(action.rawValue)
                    }
                    logger.notice("Transport completed: \(action.rawValue, privacy: .public) shuffle=\(shuffled, privacy: .public)")
                }
                try publish()
            } catch MusicError.automation(let code) {
                logger.error("Apple event failed: \(code, privacy: .public)")
                if code == -1743 || code == -1744 { authorizationDenied = true }
                if authorizationDenied || action != nil { onFailure(code) }
            } catch {
                logger.error("Playback refresh failed: \(String(describing: error), privacy: .private)")
                if action != nil { onFailure(-1) }
            }
        }
    }

    private func confirmPlayback(selection: String) throws -> Bool {
        guard selection.count == 16, selection.allSatisfy(\.isHexDigit) else { throw MusicError.invalidReply }
        let start = ProcessInfo.processInfo.systemUptime
        var startup = PlaybackStart()
        while !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty {
            let state = try query("""
                if player state is stopped then return {true, false, false}
                if player state is not playing then return {false, false, false}
                return {false, (persistent ID of current track as text) is "\(selection)", (shuffle enabled and shuffle mode is songs)}
                """)
            guard let stopped = state.atIndex(1)?.booleanValue, let selected = state.atIndex(2)?.booleanValue,
                  let shuffled = state.atIndex(3)?.booleanValue else { throw MusicError.invalidReply }
            switch startup.step(elapsed: ProcessInfo.processInfo.systemUptime - start, stopped: stopped,
                                playingSelection: selected, shuffled: shuffled) {
            case .wait:
                Thread.sleep(forTimeInterval: 0.15)
            case .replaySelection:
                logger.notice("AMW startup still stopped; requesting the same track")
                _ = try query("""
                    if player state is stopped then
                        set songList to first playlist whose special kind is Music
                        play (first track of songList whose persistent ID is "\(selection)")
                    end if
                    """)
            case .enableShuffle:
                // Starting a new Music queue can reset the previous queue's shuffle mode.
                _ = try query("""
                    if player state is playing and (persistent ID of current track as text) is "\(selection)" then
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
            if s is stopped then return {"", "", "", false}
            set t to current track
            return {persistent ID of t as text, name of t, artist of t, s is playing}
            """)
        guard let id = fields.atIndex(1)?.stringValue,
              let title = fields.atIndex(2)?.stringValue,
              let playing = fields.atIndex(4)?.booleanValue else { throw MusicError.invalidReply }
        if id.isEmpty && title.isEmpty { return .idle }
        return Track(id: id, title: title, artist: fields.atIndex(3)?.stringValue ?? "", playing: playing)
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
        let changed = track.id != previous?.id || track.title != previous?.title || track.artist != previous?.artist
        if changed { artworkAttempts = 0 }
        let shouldFetch = track != .idle && (changed || image == nil) && artworkAttempts < 4
        guard track != previous || shouldFetch else { return }
        var bytes = changed ? nil : image
        if shouldFetch {
            artworkAttempts += 1
            do { bytes = try cover() }
            catch { logger.notice("Artwork unavailable, attempt \(self.artworkAttempts)") }
            guard try read() == track else { return }
        }
        guard track != previous || bytes != image else { return }
        let redraw = previous == nil || changed || bytes != image
        if redraw { revision = UUID() }
        let snapshot = Snapshot(title: track.title, artist: track.artist, playing: track.playing,
                                artwork: bytes, revision: revision, isIdle: track == .idle)
        let directory = Snapshot.file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try PropertyListEncoder().encode(snapshot).write(to: Snapshot.file, options: .atomic)
        previous = track
        image = bytes
        update(snapshot)
        if redraw { WidgetCenter.shared.reloadTimelines(ofKind: Snapshot.kind) }
        logger.notice("Current state playing=\(track.playing, privacy: .public) cover=\(bytes != nil, privacy: .public)")
    }
}
