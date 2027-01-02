import AppKit

enum IconFinish: String, CaseIterable, Identifiable, Codable {
    case silver, red, blue
    var id: String { rawValue }
    var label: String {
        switch self {
        case .silver: return "흑백"
        case .red: return "흑빨"
        case .blue: return "흑청"
        }
    }
    static let preference = "iconFinish"
    static var current: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: preference) ?? "") ?? .silver
    }
    var icon: NSImage? { Bundle.main.image(forResource: "Icon-\(rawValue)") }
}

struct SnapshotStore {
    let file: URL

    // Foundation returns the extension's sandbox home. Resolve the account home for
    // the single read-only directory declared in Widget.entitlements.
    static let current: SnapshotStore = {
        let home = getpwuid(getuid())?.pointee.pw_dir.map { URL(fileURLWithPath: String(cString: $0)) }
            ?? FileManager.default.homeDirectoryForCurrentUser
        return SnapshotStore(file: home.appendingPathComponent("Library/Application Support/AMW/current.plist"))
    }()

    func load() throws -> Snapshot {
        try PropertyListDecoder().decode(Snapshot.self, from: Data(contentsOf: file))
    }

    func save(_ snapshot: Snapshot) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                               withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        try PropertyListEncoder().encode(snapshot).write(to: file, options: .atomic)
    }
}

struct Snapshot: Codable {
    static let kind = "AMW"
    static let supplied = Notification.Name("io.github.ayden94.AMW.timelineSupplied")
    let title: String
    let artist: String
    let playing: Bool
    let artwork: Data?
    var revision: UUID?
    var isIdle: Bool
    var shuffle: Bool?
    var inLibrary: Bool?
    var libraryPending: Bool? = nil
    var canChangeLibrary: Bool { !isIdle && libraryPending != true && inLibrary != nil && revision != nil }
    var canAdd: Bool { canChangeLibrary && inLibrary == false }
    var canRemove: Bool { canChangeLibrary && inLibrary == true }
    static let empty = Snapshot(title: "Apple Music", artist: "보관함 임의 재생", playing: false,
                                artwork: nil, isIdle: true)
    var finish: IconFinish?
    var cover: NSImage {
        if let artwork, let image = NSImage(data: artwork) { return image }
        return Bundle.main.image(forResource: "Standby-\((finish ?? .silver).rawValue)")
            ?? NSImage(systemSymbolName: "opticaldisc.fill", accessibilityDescription: "AMW")
            ?? NSImage(size: .init(width: 1, height: 1))
    }
}
