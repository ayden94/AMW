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

@MainActor
final class Hover {
    private let panel = makePanel()
    private let locator = WidgetLocator()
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
        switch locator.target(at: point, panel: panel, connecting: connecting) {
        case .hovered(let widget):
            showControls(in: widget.frame)
        case .pointerExited:
            if handoff.needsCover(now: uptime) {
                if !showingCover && fadeID == nil { displayCover() }
            } else { fadeOut() }
        case .unavailable:
            hide()
        }
    }

    private func showControls(in frame: CGRect) {
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        let entering = !panel.isVisible
        guard entering || showingCover || fadeID != nil else { return }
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
