import AppKit
import OSLog

struct WidgetLink {
    private let defaults: UserDefaults
    private(set) var id: Int?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    mutating func restore(launch: Date?) {
        // Window numbers can be reused after Notification Center restarts.
        guard let launch, defaults.object(forKey: "hostLaunch") as? Date == launch else {
            id = nil
            return
        }
        id = defaults.object(forKey: "widgetWindow") as? Int
    }

    mutating func connect(_ window: Int, launch: Date?) {
        guard id != window else { return }
        id = window
        defaults.set(launch, forKey: "hostLaunch")
        defaults.set(window, forKey: "widgetWindow")
        Logger().notice("AMW widget linked: \(window, privacy: .public)")
    }
}

struct WidgetBounds: Equatable {
    let id: Int
    let frame: CGRect
}

// Both hit tests must use the same front-to-back window list.
struct WidgetWindows {
    enum Target: Equatable {
        case hovered(WidgetBounds)
        case pointerExited
        case unavailable
    }

    let windows: [[String: Any]]
    let screenTop: CGFloat
    let owner: Int
    let panel: Int
    let connected: Int?
    let connecting: Bool

    func target(at point: CGPoint, visibleFrame: CGRect?, hitTest: (CGPoint) -> Int) -> Target {
        if let widget = locate(at: point, hit: hitTest(point)) { return .hovered(widget) }
        guard let frame = visibleFrame, !frame.contains(point) else { return .unavailable }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        guard let underlying = locate(at: center, hit: hitTest(center)),
              underlying.id == connected, underlying.frame == frame else { return .unavailable }
        return .pointerExited
    }

    // WindowServer uses top-left coordinates and includes the widget's 8 pt shadow inset.
    func locate(at point: CGPoint, hit: Int) -> WidgetBounds? {
        let cursor = CGPoint(x: point.x, y: screenTop - point.y)
        for row in windows {
            guard let id = row[kCGWindowNumber as String] as? Int, id != panel,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.contains(cursor), (row[kCGWindowAlpha as String] as? Double ?? 1) > 0
            else { continue }
            let layer = row[kCGWindowLayer as String] as? Int ?? 0
            let pid = row[kCGWindowOwnerPID as String] as? Int
            // Capture and Dock effects can cover the display without receiving clicks.
            // Ordinary windows still occlude the widget when AppKit reports no hit.
            if layer > 0 && pid != owner && id != hit { continue }
            if pid != owner {
                if layer >= 0 { return nil }
                continue
            }
            if layer > 0 && id != connected && !(connecting && id == hit) { continue }
            guard abs(rect.width - rect.height) < 1, (140...260).contains(rect.width) else { return nil }
            let title = row[kCGWindowName as String] as? String
            guard title == "AMW" || (title?.isEmpty != false && (id == connected || connecting)) else { continue }
            let frame = CGRect(x: rect.minX, y: screenTop - rect.maxY, width: rect.width, height: rect.height)
                .insetBy(dx: 8, dy: 8)
            return frame.contains(point) ? WidgetBounds(id: id, frame: frame) : nil
        }
        return nil
    }
}

@MainActor
final class WidgetLocator {
    private var host: NSRunningApplication?
    private var link = WidgetLink()

    func target(at point: CGPoint, panel: NSPanel, connecting: Bool) -> WidgetWindows.Target {
        if host?.isTerminated != false {
            host = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
            link.restore(launch: host?.launchDate)
        }
        guard let host, let screen = NSScreen.screens.first,
              let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
        else { return .unavailable }
        let desktop = WidgetWindows(windows: windows, screenTop: screen.frame.maxY,
                                    owner: Int(host.processIdentifier), panel: panel.windowNumber,
                                    connected: link.id, connecting: connecting)
        let target = desktop.target(at: point, visibleFrame: panel.isVisible ? panel.frame : nil) { position in
            let hit = NSWindow.windowNumber(at: position, belowWindowWithWindowNumber: 0)
            if connecting { Logger().notice("AMW widget click received, hit=\(hit, privacy: .public)") }
            return hit
        }
        if case .hovered(let widget) = target { link.connect(widget.id, launch: host.launchDate) }
        return target
    }
}
