import AppKit
import WidgetKit

@main
@MainActor
final class AMW: NSObject, NSApplicationDelegate {
    private lazy var hover: Hover = Hover { [weak self] in self?.music.refresh($0, revision: $1) }
    private lazy var music: Music = Music(update: { [weak self] song in
        DispatchQueue.main.async { self?.hover.update(song) }
    }, onFailure: { code, action in
        DispatchQueue.main.async {
            let alert = NSAlert()
            if code == -1743 || code == -1744 {
                alert.messageText = "음악 앱을 제어할 수 없습니다."
                alert.informativeText = "시스템 설정 → 개인정보 보호 및 보안 → 자동화에서 AMW의 음악 앱 접근을 허용한 뒤 AMW를 다시 시작하세요."
            } else if action == .add || action == .remove {
                alert.messageText = "보관함 변경을 확인할 수 없습니다."
                alert.informativeText = code == -10006
                    ? "같은 곡을 하나로 특정할 수 없거나 보호된 로컬 파일입니다. 음악 앱에서 직접 확인하세요."
                    : "음악 앱에서 이 곡의 보관함 상태를 확인해 주세요. (\(code))"
            } else {
                alert.messageText = code == -1728 ? "재생할 노래가 없습니다." : "음악 앱을 제어할 수 없습니다."
                alert.informativeText = "음악 앱에서 재생할 곡을 선택해 주세요. (\(code))"
            }
            alert.runModal()
        }
    })
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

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
        if urls.contains(where: { $0.scheme == "amw-widget" && $0.host == "connect" }) {
            hover.inspect(connecting: true)
            refresh()
        }
    }

    @objc private func checkPointer() {
        hover.inspect()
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
