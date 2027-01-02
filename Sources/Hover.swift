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
                       owner: Int, panel: Int, hit: Int, connected: Int?, connecting: Bool) -> WidgetBounds? {
        let cursor = CGPoint(x: point.x, y: screenTop - point.y)
        for row in windows {
            guard let id = row[kCGWindowNumber as String] as? Int, id != panel,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.contains(cursor), (row[kCGWindowAlpha as String] as? Double ?? 1) > 0
            else { continue }
            let layer = row[kCGWindowLayer as String] as? Int ?? 0
            let pid = row[kCGWindowOwnerPID as String] as? Int
            // Screen capture and Dock effects can cover the display without receiving clicks.
            // Keep ordinary windows as occluders, even when AppKit reports no hit.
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
final class Hover {
    private let panel = makePanel()
    private var connected: Int?
    private var host: NSRunningApplication?
    private var lastPoint: CGPoint?
    private var lastInspection = Date.distantPast
    private var snapshot = Snapshot.empty
    private var handoff = CoverHandoff()
    private var showingCover = false
    private var fadeID: UUID?
    private var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private let send: (Transport, UUID?) -> Void

    init(send: @escaping (Transport, UUID?) -> Void) {
        self.send = send
    }

    static func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        // Keep controls and the cover handoff above the desktop but below app windows.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue - 1)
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
        return panel
    }

    func update(_ song: Snapshot) {
        snapshot = song
        if let id = song.revision { handoff.publish(id, now: uptime) }
        if panel.isVisible && fadeID == nil {
            if showingCover { displayCover() } else { draw() }
        }
    }

    func supplied(_ revision: UUID) {
        handoff.supplied(revision, now: uptime)
        Logger().notice("AMW timeline supplied")
    }

    private func displayCover() {
        fadeID = nil
        showingCover = true
        panel.ignoresMouseEvents = true
        render()
        Logger().notice("AMW cover handoff")
    }

    private func draw() {
        fadeID = nil
        showingCover = false
        panel.ignoresMouseEvents = false
        render()
    }

    private func render() {
        let view = Controls(song: snapshot, send: { [revision = snapshot.revision, send] command in
            send(command, revision)
        }, openMusic: { [weak self] in
            self?.hide()
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") else {
                NSSound.beep()
                return
            }
            NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, error in
                if let error { Logger().error("Music launch failed: \(error.localizedDescription)") }
                else { Logger().notice("AMW opened Music") }
            }
        }, showsControls: !showingCover)
        if let hosting = panel.contentView as? NSHostingView<Controls> {
            hosting.rootView = view
        } else {
            panel.contentView = NSHostingView(rootView: view)
        }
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
            connected = host.flatMap { app in
                guard let launched = app.launchDate,
                      UserDefaults.standard.object(forKey: "hostLaunch") as? Date == launched else { return nil }
                return UserDefaults.standard.object(forKey: "widgetWindow") as? Int
            }
        }
        guard let host, let screen = NSScreen.screens.first,
              let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
        else { hide(); return }
        func locate(_ position: CGPoint) -> WidgetBounds? {
            let hit = NSWindow.windowNumber(at: position, belowWindowWithWindowNumber: 0)
            if connecting { Logger().notice("AMW widget click received, hit=\(hit, privacy: .public)") }
            return WidgetBounds.locate(at: position, windows: windows, screenTop: screen.frame.maxY,
                owner: Int(host.processIdentifier), panel: panel.windowNumber, hit: hit,
                connected: connected, connecting: connecting)
        }
        guard let widget = locate(point) else {
            let center = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
            if panel.isVisible, !panel.frame.contains(point),
               let underlying = locate(center), underlying.id == connected, underlying.frame == panel.frame {
                if handoff.needsCover(now: uptime) {
                    if !showingCover && fadeID == nil { displayCover() }
                } else { fadeOut() }
            } else { hide() }
            return
        }
        if connected != widget.id {
            connected = widget.id
            Logger().notice("AMW widget linked: \(widget.id, privacy: .public)")
            UserDefaults.standard.set(host.launchDate, forKey: "hostLaunch")
            UserDefaults.standard.set(widget.id, forKey: "widgetWindow")
        }
        if panel.frame != widget.frame { panel.setFrame(widget.frame, display: true) }
        if !panel.isVisible || showingCover || fadeID != nil {
            let entering = !panel.isVisible
            draw()
            if entering {
                panel.alphaValue = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1 : 0
                panel.orderFrontRegardless()
            }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                panel.animator().alphaValue = 1
            }
            Logger().notice("AMW controls shown")
        }
    }

    private func fadeOut() {
        guard fadeID == nil else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { hide(); return }
        let id = UUID()
        fadeID = id
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.fadeID == id else { return }
                self.hide()
            }
        }
    }

    private func hide() {
        fadeID = nil
        showingCover = false
        panel.ignoresMouseEvents = false
        if panel.isVisible { panel.orderOut(nil) }
    }
}
