import AppKit
import SwiftUI
import OSLog

struct CoverHandoff {
    private var revision: UUID?
    private var releaseAt: TimeInterval = 0
    private var received = false

    mutating func publish(_ id: UUID, now: TimeInterval) {
        guard revision != id else { return }
        revision = id
        received = false
        // Never leave a panel on the desktop indefinitely if WidgetKit defers a reload.
        releaseAt = now + 5
    }

    mutating func supplied(_ id: UUID, now: TimeInterval) {
        guard revision == id, !received else { return }
        received = true
        // Timeline delivery precedes the system's view assignment and crossfade.
        releaseAt = now + 0.8
    }

    func needsCover(now: TimeInterval) -> Bool { now < releaseAt }
}

struct WidgetBounds {
    let id: Int
    let frame: CGRect

    // WindowServer uses top-left coordinates and includes the widget's 8 pt shadow inset.
    static func locate(at point: CGPoint, windows: [[String: Any]], screenTop: CGFloat,
                       owner: Int, dock: Int?, panel: Int, connected: Int?, connecting: Bool) -> WidgetBounds? {
        let cursor = CGPoint(x: point.x, y: screenTop - point.y)
        for row in windows {
            guard let id = row[kCGWindowNumber as String] as? Int, id != panel,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.contains(cursor), (row[kCGWindowAlpha as String] as? Double ?? 1) > 0
            else { continue }
            let layer = row[kCGWindowLayer as String] as? Int ?? 0
            let pid = row[kCGWindowOwnerPID as String] as? Int
            // The Dock can own a screen-sized transparent surface above desktop widgets.
            if let dock, pid == dock && layer > 0 { continue }
            if pid != owner {
                if layer >= 0 { return nil }
                continue
            }
            if layer > 0 { continue }
            guard abs(rect.width - rect.height) < 1, (140...260).contains(rect.width) else { return nil }
            let title = row[kCGWindowName as String] as? String
            guard title == "AMW" || (title?.isEmpty != false && (id == connected || connecting)) else { return nil }
            let frame = CGRect(x: rect.minX, y: screenTop - rect.maxY, width: rect.width, height: rect.height)
                .insetBy(dx: 8, dy: 8)
            return frame.contains(point) ? WidgetBounds(id: id, frame: frame) : nil
        }
        return nil
    }
}

@MainActor
final class Hover {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    private var connected: Int?
    private var host: NSRunningApplication?
    private var dock: NSRunningApplication?
    private var lastPoint: CGPoint?
    private var lastInspection = Date.distantPast
    private var snapshot = Snapshot.empty
    private var handoff = CoverHandoff()
    private var showingCover = false
    private var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private let send: (Transport) -> Void

    init(send: @escaping (Transport) -> Void) {
        self.send = send
        panel.title = "AMW Controls"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .transient]
        panel.isExcludedFromWindowsMenu = true
        panel.isMovable = false
        panel.animationBehavior = .none
    }

    func update(_ song: Snapshot) {
        snapshot = song
        if let id = song.revision { handoff.publish(id, now: uptime) }
        if panel.isVisible {
            if showingCover { displayCover() } else { draw() }
        }
    }

    func supplied(_ revision: UUID) {
        handoff.supplied(revision, now: uptime)
        Logger().notice("AMW timeline supplied")
    }

    private func displayCover() {
        guard let bytes = snapshot.artwork, let image = NSImage(data: bytes) else { hide(); return }
        showingCover = true
        panel.ignoresMouseEvents = true
        panel.alphaValue = 1
        let cover = Image(nsImage: image).resizable().scaledToFill()
            .frame(width: panel.frame.width, height: panel.frame.height)
            .clipShape(RoundedRectangle(cornerRadius: panel.frame.width * 0.17, style: .continuous))
        panel.contentView = NSHostingView(rootView: cover)
        Logger().notice("AMW cover handoff")
    }

    private func draw() {
        showingCover = false
        panel.ignoresMouseEvents = false
        panel.contentView = NSHostingView(rootView: Controls(song: snapshot, send: send))
    }

    func inspect(connecting: Bool = false) {
        let point = NSEvent.mouseLocation
        if !connecting && (NSEvent.modifierFlags.contains(.option) || NSEvent.pressedMouseButtons != 0) {
            if NSEvent.modifierFlags.contains(.option) { hide() }
            return
        }
        if !connecting && lastPoint == point && Date().timeIntervalSince(lastInspection) < (panel.isVisible ? 0.2 : 1) {
            return
        }
        lastInspection = Date()
        lastPoint = point
        if host?.isTerminated != false {
            host = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
            connected = nil
        }
        if dock?.isTerminated != false {
            dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        }
        guard let host, let screen = NSScreen.screens.first,
              let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
        else { hide(); return }
        func locate(_ position: CGPoint) -> WidgetBounds? {
            WidgetBounds.locate(at: position, windows: windows, screenTop: screen.frame.maxY,
                owner: Int(host.processIdentifier), dock: dock.map { Int($0.processIdentifier) },
                panel: panel.windowNumber, connected: connected, connecting: connecting)
        }
        guard let widget = locate(point) else {
            let center = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
            if panel.isVisible, !panel.frame.contains(point), handoff.needsCover(now: uptime),
               let underlying = locate(center), underlying.id == connected, underlying.frame == panel.frame {
                if !showingCover { displayCover() }
            } else { hide() }
            return
        }
        connected = widget.id
        if panel.frame != widget.frame { panel.setFrame(widget.frame, display: true) }
        if panel.isVisible && showingCover { draw() }
        if !panel.isVisible {
            draw()
            panel.alphaValue = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1 : 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                panel.animator().alphaValue = 1
            }
            Logger().notice("AMW controls shown")
        }
    }

    private func hide() {
        showingCover = false
        panel.ignoresMouseEvents = false
        if panel.isVisible { panel.orderOut(nil) }
    }
}
