import AppKit
import OSLog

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

struct MusicAutomation: PlaybackSource {
    private let logger = Logger(subsystem: "io.github.ayden94.AMW", category: "Playback")
    private var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty
    }

    enum ToggleResult { case playPause, empty, library(shuffled: Bool) }

    func togglePlayback() throws -> ToggleResult {
        let cold = !isRunning
        logger.notice("AMW toggle requested cold=\(cold, privacy: .public)")
        if cold { _ = try query("launch") }
        let response = try query("""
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
            """)
        switch response.stringValue {
        case "empty": return .empty
        case "library": return .library(shuffled: try confirmPlayback())
        case "playpause": return .playPause
        default: throw MusicError.invalidReply
        }
    }

    func previousTrack() throws { _ = try query("previous track") }
    func nextTrack() throws { _ = try query("next track") }

    func toggleShuffle() throws {
        _ = try query("""
            if shuffle enabled then
                set shuffle enabled to false
            else
                set shuffle mode to songs
                set shuffle enabled to true
            end if
            """)
    }

    private func confirmPlayback() throws -> Bool {
        let start = ProcessInfo.processInfo.systemUptime
        var startup = PlaybackStart()
        while isRunning {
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

    func read() throws -> Track {
        guard isRunning else { return .idle }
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

    func cover() throws -> Data {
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

    func membership(of track: Track) throws -> Bool? {
        try libraryState(track, request: nil)
    }

    func changeLibrary(_ track: Track, request: LibraryRequest) throws {
        _ = try libraryState(track, request: request)
    }

    private func libraryState(_ track: Track, request: LibraryRequest?) throws -> Bool? {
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
}
