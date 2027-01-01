import Foundation

struct Snapshot: Codable {
    static let kind = "AMW"
    static let supplied = Notification.Name("io.github.ayden94.AMW.timelineSupplied")
    // Foundation returns the extension's sandbox home. Resolve the account home for
    // the single read-only directory declared in Widget.entitlements.
    static let file: URL = {
        guard let home = getpwuid(getuid())?.pointee.pw_dir else {
            return FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/AMW/current.plist")
        }
        return URL(fileURLWithPath: String(cString: home))
            .appendingPathComponent("Library/Application Support/AMW/current.plist")
    }()
    let title: String
    let artist: String
    let playing: Bool
    let artwork: Data?
    var revision: UUID?
    static let empty = Snapshot(title: "Apple Music", artist: "AMW", playing: false, artwork: nil)
}
