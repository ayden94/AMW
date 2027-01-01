import AppKit
import WidgetKit

@main
@MainActor
final class AMW: NSObject, NSApplicationDelegate {
    private lazy var hover: Hover = Hover { [weak self] in self?.music.refresh($0) }
    private lazy var music: Music = Music(update: { [weak self] song in
        DispatchQueue.main.async { self?.hover.update(song) }
    }, onFailure: { code in
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "음악 앱을 제어할 수 없습니다."
            alert.informativeText = code == -1743 || code == -1744
                ? "시스템 설정 → 개인정보 보호 및 보안 → 자동화에서 AMW의 음악 앱 접근을 허용한 뒤 AMW를 다시 시작하세요."
                : "음악 앱에서 재생할 곡을 선택해 주세요. (\(code))"
            alert.runModal()
        }
    })
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var pendingConnection = false

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AMW()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status.button?.image = NSImage(systemSymbolName: "opticaldisc", accessibilityDescription: "AMW")
        status.button?.toolTip = "AMW · Apple Music Widget"
        let menu = NSMenu()
        for (index, label) in ["이전 곡", "재생 / 일시정지", "다음 곡"].enumerated() {
            let item = menu.addItem(withTitle: label, action: #selector(transport(_:)), keyEquivalent: "")
            item.tag = index
            item.target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "AMW 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status.menu = menu
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(refresh),
            name: .init("com.apple.Music.playerInfo"), object: nil, suspensionBehavior: .deliverImmediately)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(supplied(_:)),
            name: Snapshot.supplied, object: nil, suspensionBehavior: .deliverImmediately)
        refresh()
        Timer.scheduledTimer(timeInterval: 3, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
        Timer.scheduledTimer(timeInterval: 0.08, target: self, selector: #selector(checkPointer), userInfo: nil, repeats: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.contains(where: { $0.absoluteString == "amw-widget://connect" }) {
            pendingConnection = true
            refresh()
        }
    }

    @objc private func checkPointer() {
        hover.inspect(connecting: pendingConnection)
        pendingConnection = false
    }

    @objc private func refresh() { music.refresh() }
    @objc private func supplied(_ event: Notification) {
        guard let text = event.object as? String, let revision = UUID(uuidString: text) else { return }
        hover.supplied(revision)
    }
    @objc private func transport(_ sender: NSMenuItem) {
        music.refresh(Transport.allCases[sender.tag])
    }
}
