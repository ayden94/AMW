import AppKit

@main
struct GeometryChecks {
    @MainActor static func main() {
        let widget = CGRect(x: 395, y: 398, width: 180, height: 180)
        let screen = CGRect(x: 0, y: 0, width: 2560, height: 1440)
        func window(_ id: Int, owner: Int, layer: Int, bounds: CGRect, title: String? = nil) -> [String: Any] {
            var row: [String: Any] = ["kCGWindowNumber": id, "kCGWindowOwnerPID": owner,
                "kCGWindowLayer": layer, "kCGWindowBounds": bounds.dictionaryRepresentation]
            row["kCGWindowName"] = title
            return row
        }
        let cover = window(2, owner: 8, layer: -2147483601, bounds: widget, title: "AMW")
        let dock = window(3, owner: 9, layer: 20, bounds: screen)
        let editor = window(4, owner: 10, layer: 0, bounds: screen)
        let partial = window(6, owner: 10, layer: 0, bounds: CGRect(x: 510, y: 398, width: 400, height: 300))
        let unnamed = window(5, owner: 8, layer: -2147483601, bounds: widget)
        let recorder = window(11, owner: 14, layer: 24, bounds: screen)
        let recordingOutline = window(12, owner: 15, layer: 1498, bounds: screen)
        func locate(_ rows: [[String: Any]], linked: Int? = nil, click: Bool = false, hit: Int = 0) -> CGRect? {
            WidgetWindows(windows: rows, screenTop: 1440, owner: 8, panel: 7, connected: linked, connecting: click)
                .locate(at: CGPoint(x: 480, y: 950), hit: hit)?.frame
        }
        let expected = CGRect(x: 403, y: 870, width: 164, height: 164)
        NSApplication.shared.setActivationPolicy(.accessory)
        let panel = Hover.makePanel()
        var cases: [(String, Bool)] = [
            ("Hover: exposed part still opens controls behind overlapping app",
             locate([partial, cover], hit: 2) == expected &&
             panel.level.rawValue > -2147483601 && panel.level < .normal),
            ("Hover: covered part remains with the front window",
             WidgetWindows(windows: [partial, cover], screenTop: 1440, owner: 8, panel: panel.windowNumber,
                           connected: 2, connecting: false).locate(at: CGPoint(x: 540, y: 950), hit: 6) == nil),
            ("Hover: desktop Dock effect -> exact cover frame", locate([dock, cover]) == expected),
            ("Hover: foreground editor -> no panel", locate([editor, cover]) == nil),
            ("Recording: pass-through outline -> show controls", locate([recordingOutline, recorder, dock, cover]) == expected),
            ("Recording: lingering capture layer -> show controls", locate([recorder, dock, cover]) == expected),
            ("Recording: editor still in front -> no panel", locate([recorder, editor, cover]) == nil),
            ("Recording: interactive capture toolbar -> no panel", locate([recorder, cover], hit: 11) == nil),
            ("Launch: AppKit hits widget before linking -> show controls", locate([dock, cover], hit: 2) == expected),
            ("Recording: AppKit hits widget through overlays -> show controls",
             locate([recordingOutline, recorder, dock, cover], hit: 2) == expected),
            ("Launch: redacted title on first click -> connect",
             locate([dock, unnamed], click: true, hit: 5) == expected),
            ("Hover: unknown widget -> no panel", locate([unnamed]) == nil),
            ("Hover: widget clicked without title -> connected", locate([unnamed], click: true) == expected),
            ("Hover: previously connected widget -> controls", locate([unnamed], linked: 5) == expected),
            ("Hover: another widget window -> no controls", locate([unnamed], linked: 9) == nil)
        ]
        func afterExit(_ rows: [[String: Any]], frame: CGRect = expected, linked: Int = 2) -> WidgetWindows.Target {
            let desktop = WidgetWindows(windows: rows, screenTop: 1440, owner: 8, panel: 7,
                                        connected: linked, connecting: false)
            return desktop.target(at: .zero, visibleFrame: frame) { expected.contains($0) ? 2 : 0 }
        }
        cases.append(("Hover: same exposed widget -> allow cover handoff", afterExit([cover]) == .pointerExited))
        cases.append(("Hover: occluded center -> hide immediately", afterExit([editor, cover]) == .unavailable))
        cases.append(("Hover: moved widget -> no floating cover",
                      afterExit([cover], frame: expected.offsetBy(dx: 1, dy: 0)) == .unavailable))
        cases.append(("Hover: different window at same position -> hide",
                      afterExit([cover], linked: 5) == .unavailable))

        let suite = "AMW.WidgetLinkTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else { fatalError("Missing test defaults") }
        defer { defaults.removePersistentDomain(forName: suite) }
        let launched = Date(timeIntervalSince1970: 100)
        var link = WidgetLink(defaults: defaults)
        link.connect(5, launch: launched)
        var restored = WidgetLink(defaults: defaults)
        restored.restore(launch: launched)
        cases.append(("Link: same host launch -> restore redacted window", restored.id == 5))
        restored.restore(launch: launched.addingTimeInterval(1))
        cases.append(("Link: host restarted -> forget reused window number", restored.id == nil))

        var handoff = CoverHandoff()
        let previous = UUID()
        let current = UUID()
        handoff.publish(previous, now: 1)
        handoff.publish(current, now: 1.1)
        handoff.supplied(previous, now: 1.2)
        cases.append(("Handoff: late previous timeline -> keep latest cover", handoff.needsCover(now: 2.4)))
        handoff.supplied(current, now: 2.5)
        cases.append(("Handoff: widget still transitioning -> keep latest cover", handoff.needsCover(now: 2.7)))
        handoff.publish(current, now: 2.8)
        cases.append(("Handoff: pause on same cover -> release after transition", !handoff.needsCover(now: 3.5)))
        handoff.publish(UUID(), now: 4)
        cases.append(("Handoff: widget removed -> never leave a permanent panel", !handoff.needsCover(now: 10)))
        var launch = PlaybackStart()
        func idle(_ time: TimeInterval) -> PlaybackStart.Step {
            launch.step(elapsed: time, stopped: true, playingSelection: false, shuffled: false)
        }
        cases.append(("Launch: Music accepted but still stopped -> wait", idle(0.3) == .wait))
        cases.append(("Launch: first request lost -> replay same selection", idle(1.6) == .replaySelection))
        cases.append(("Launch: slow loading -> do not keep restarting", idle(2.5) == .wait))
        cases.append(("Launch: new queue resets shuffle -> enable on new queue",
                      launch.step(elapsed: 3, stopped: false, playingSelection: true, shuffled: false) == .enableShuffle))
        cases.append(("Launch: selected song playing with shuffle -> finish",
                      launch.step(elapsed: 3.2, stopped: false, playingSelection: true, shuffled: true) == .done))
        var interrupted = PlaybackStart()
        cases.append(("Launch: user paused or chose another track -> leave it alone",
                      interrupted.step(elapsed: 2, stopped: false, playingSelection: false, shuffled: false) == .cancelled))
        cases.append(("Launch: Music remains stopped -> report timeout", idle(10.2) == .timedOut))
        var song = Snapshot(title: "Test", artist: "Test", playing: true, artwork: nil, revision: UUID(), isIdle: false)
        cases.append(("Library: unknown membership -> disabled", !song.canAdd))
        song.inLibrary = false
        cases.append(("Library: verified absent -> enabled", song.canAdd))
        song.libraryPending = true
        cases.append(("Library: cloud write pending -> prevent repeat submission", !song.canAdd))
        song.libraryPending = false
        song.inLibrary = true
        cases.append(("Library: already present -> disabled", !song.canAdd))
        cases.append(("Library: existing song -> allow removal", song.canRemove))
        song.libraryPending = true
        cases.append(("Library: removing -> no duplicate request", !song.canRemove && !song.canAdd))
        let remove = LibraryRequest(revision: current, adding: false)
        cases.append(("Library: stale checkmark -> keep new song", !remove.accepts(displayed: previous, inLibrary: true, busy: false)))
        cases.append(("Library: changed membership -> no inversion", !remove.accepts(displayed: current, inLibrary: false, busy: false)))
        cases.append(("Library: already pending -> reject repeat", !remove.accepts(displayed: current, inLibrary: true, busy: true)))
        cases.append(("Library: checkmark matches current song -> permit removal", remove.accepts(displayed: current, inLibrary: true, busy: false)))
        cases.append(("Library: idle -> disabled", !Snapshot.empty.canAdd))
        for (label, ok) in cases { print(ok ? "PASS" : "FAIL", label) }
        if cases.contains(where: { !$0.1 }) { exit(1) }
    }
}
