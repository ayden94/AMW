import Foundation
import OSLog
import WidgetKit

enum Transport: String {
    case previous = "previous track"
    case toggle = "playpause"
    case next = "next track"
    case shuffle = "shuffle"
    case add = "add to library"
    case remove = "remove from library"
}

// Apple events can block during a track change. Serialize commands and refreshes off the main thread.
final class Music {
    private let queue = DispatchQueue(label: "AMW.Music")
    private let logger = Logger(subsystem: "io.github.ayden94.AMW", category: "Playback")
    private let player = MusicAutomation()
    private var nowPlaying = NowPlaying()
    private var authorizationDenied = false
    private var completedStart: TimeInterval = 0
    private let update: (Snapshot) -> Void
    private let onFailure: (Int, Transport?) -> Void

    init(update: @escaping (Snapshot) -> Void, onFailure: @escaping (Int, Transport?) -> Void) {
        self.update = update
        self.onFailure = onFailure
    }

    func refresh(_ action: Transport? = nil, revision displayed: UUID? = nil) {
        let requested = ProcessInfo.processInfo.systemUptime
        queue.async { [self] in
            guard !authorizationDenied else { return }
            do {
                if let action {
                    if action == .toggle && requested < completedStart { return }
                    guard try perform(action, displayed: displayed) else { return }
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

    private func perform(_ action: Transport, displayed: UUID?) throws -> Bool {
        var shuffled = false
        switch action {
        case .toggle:
            switch try player.togglePlayback() {
            case .empty:
                onFailure(-1728, action)
                return false
            case .library(let confirmed):
                shuffled = confirmed
                completedStart = ProcessInfo.processInfo.systemUptime
            case .playPause: break
            }
        case .shuffle: try player.toggleShuffle()
        case .previous: try player.previousTrack()
        case .next: try player.nextTrack()
        case .add, .remove:
            guard let change = nowPlaying.beginChange(adding: action == .add, displayed: displayed)
            else { return false }
            try changeLibrary(change.track, request: change.request)
        }
        logger.notice("Transport completed: \(action.rawValue, privacy: .public) shuffle=\(shuffled, privacy: .public)")
        return true
    }

    private func publish() throws {
        let previousRevision = nowPlaying.snapshot.revision
        guard let song = try nowPlaying.refresh(from: player, finish: .current) else { return }
        update(song)
        if song.revision != previousRevision { WidgetCenter.shared.reloadTimelines(ofKind: Snapshot.kind) }
        logger.notice("Current state playing=\(song.playing, privacy: .public) cover=\(song.artwork != nil, privacy: .public)")
    }

    private func changeLibrary(_ track: Track, request: LibraryRequest) throws {
        update(nowPlaying.snapshot)
        do {
            guard try player.read().isSameSong(as: track) else {
                cancelChange()
                return
            }
            try player.changeLibrary(track, request: request)
        } catch MusicError.automation(-1712) {
            // Music may commit a cloud-library write after its Apple event times out.
            logger.notice("Waiting for Music to confirm library membership")
        } catch {
            cancelChange()
            throw error
        }
        confirmChange(request, deadline: ProcessInfo.processInfo.systemUptime + 30)
    }

    private func cancelChange() {
        nowPlaying.cancelChange()
        update(nowPlaying.snapshot)
    }

    private func confirmChange(_ request: LibraryRequest, deadline: TimeInterval) {
        let interval = deadline - ProcessInfo.processInfo.systemUptime > 27 ? 0.15 : 0.8
        queue.asyncAfter(deadline: .now() + interval) { [weak self] in
            guard let self, self.nowPlaying.pending == request else { return }
            do { try self.publish() }
            catch { self.logger.error("Library verification failed: \(String(describing: error), privacy: .private)") }
            guard self.nowPlaying.pending == request else { return }
            if ProcessInfo.processInfo.systemUptime < deadline {
                self.confirmChange(request, deadline: deadline)
            } else {
                self.cancelChange()
                self.onFailure(-1712, request.adding ? .add : .remove)
            }
        }
    }
}
