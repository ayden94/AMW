import AppKit

@main
struct GeometryChecks {
    static func main() {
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
        let unnamed = window(5, owner: 8, layer: -2147483601, bounds: widget)
        func locate(_ rows: [[String: Any]], linked: Int? = nil, click: Bool = false) -> CGRect? {
            WidgetBounds.locate(at: CGPoint(x: 480, y: 950), windows: rows, screenTop: 1440,
                                owner: 8, dock: 9, panel: 7, connected: linked, connecting: click)?.frame
        }
        let expected = CGRect(x: 403, y: 870, width: 164, height: 164)
        var cases: [(String, Bool)] = [
            ("Hover: desktop Dock effect -> exact cover frame", locate([dock, cover]) == expected),
            ("Hover: foreground editor -> no panel", locate([editor, cover]) == nil),
            ("Hover: unknown widget -> no panel", locate([unnamed]) == nil),
            ("Hover: widget clicked without title -> connected", locate([unnamed], click: true) == expected),
            ("Hover: previously connected widget -> controls", locate([unnamed], linked: 5) == expected),
            ("Hover: another widget window -> no controls", locate([unnamed], linked: 9) == nil)
        ]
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
        for (label, ok) in cases { print(ok ? "PASS" : "FAIL", label) }
        if cases.contains(where: { !$0.1 }) { exit(1) }
    }
}
