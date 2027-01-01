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
