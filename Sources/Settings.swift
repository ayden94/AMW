import AppKit
import SwiftUI
import Sparkle

@MainActor
final class SettingsWindow: NSObject, ObservableObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    @Published private(set) var finish = IconFinish.current
    @Published private(set) var updateStatus = "업데이트 확인 전"
    @Published private(set) var available: String?
    @Published private(set) var automatic = false
    @Published private(set) var iconError: String?
    let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    private let changed: () -> Void
    private lazy var controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
    private var window: NSWindow?

    init(changed: @escaping () -> Void) {
        self.changed = changed
    }

    func start() {
        controller.startUpdater()
        automatic = controller.updater.automaticallyChecksForUpdates
        if finish != .silver { apply(finish) }
        if automatic && !controller.updater.sessionInProgress {
            updateStatus = "새 버전 확인 중…"
            controller.updater.checkForUpdateInformation()
        }
    }

    func show() {
        if window == nil {
            let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 536, height: 530),
                                 styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            panel.title = "AMW"
            panel.titlebarAppearsTransparent = true
            panel.titleVisibility = .hidden
            panel.isReleasedWhenClosed = false
            panel.contentView = NSHostingView(rootView: SettingsView(model: self))
            panel.center()
            panel.setFrameAutosaveName("AMW Settings")
            window = panel
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func apply(_ choice: IconFinish) {
        guard let icon = choice.icon else { iconError = "아이콘을 불러오지 못했습니다."; return }
        let ok = NSWorkspace.shared.setIcon(choice == .silver ? nil : icon,
                                           forFile: Bundle.main.bundlePath, options: [])
        iconError = ok ? nil : "Finder 아이콘을 변경하지 못했습니다. 앱 폴더의 쓰기 권한을 확인하세요."
        NSApp.applicationIconImage = icon
        finish = choice
        UserDefaults.standard.set(choice.rawValue, forKey: IconFinish.preference)
        changed()
    }

    func check() { controller.checkForUpdates(nil) }

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem,
                                                                         andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    func setAutomatic(_ value: Bool) {
        controller.updater.automaticallyChecksForUpdates = value
        automatic = controller.updater.automaticallyChecksForUpdates
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        available = item.displayVersionString
        updateStatus = "새 버전 \(item.displayVersionString) 사용 가능"
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        available = nil
        updateStatus = "최신 버전입니다"
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor check: SPUUpdateCheck, error: Error?) {
        if let error, (error as NSError).code != Int(SUError.noUpdateError.rawValue) {
            updateStatus = "업데이트를 확인하지 못했습니다"
        } else if available == nil {
            updateStatus = "최신 버전입니다"
        }
    }
}

private struct SettingsView: View {
    @ObservedObject var model: SettingsWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                if let image = model.finish.icon {
                    Image(nsImage: image).resizable().frame(width: 72, height: 72)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("AMW").font(.system(size: 26, weight: .bold, design: .rounded))
                    Text("Apple Music Widget    ·    \(model.installed)").foregroundStyle(.secondary)
                }
                Spacer()
                Button("AMW 종료") { NSApp.terminate(nil) }
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("소프트웨어 업데이트").fontWeight(.semibold)
                            Text(model.updateStatus).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(model.available == nil ? "업데이트 확인" : "업데이트…") { model.check() }
                    }
                    Divider()
                    HStack {
                        Toggle("새 버전 자동 확인", isOn: Binding(get: { model.automatic }, set: model.setAutomatic))
                            .toggleStyle(.switch).controlSize(.small)
                        Spacer()
                        if let releases = URL(string: "https://github.com/ayden94/AMW/releases") {
                            Link("변경 내역 ↗", destination: releases)
                        }
                    }
                }.padding(10)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Text("앱 아이콘").fontWeight(.semibold)
                    HStack(spacing: 10) {
                        ForEach(IconFinish.allCases) { item in
                            Button { model.apply(item) } label: {
                                HStack(spacing: 6) {
                                    if let icon = item.icon {
                                        Image(nsImage: icon).resizable().frame(width: 42, height: 42)
                                    }
                                    Text(item.label)
                                    Spacer()
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Color.accentColor)
                                        .opacity(item == model.finish ? 1 : 0)
                                }
                                .padding(6)
                                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10)
                                    .stroke(item == model.finish ? Color.accentColor : .clear, lineWidth: 1.5))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(item == model.finish ? .isSelected : [])
                        }
                    }
                    if let message = model.iconError { Text(message).foregroundStyle(.red).font(.caption) }
                }.padding(10)
            }

            GroupBox {
                HStack(spacing: 14) {
                    Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                        .font(.system(size: 25)).foregroundStyle(.secondary).frame(width: 44)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("기기 연결").fontWeight(.semibold)
                            Text("준비 중").font(.caption).foregroundStyle(.secondary)
                        }
                        Text("같은 Wi-Fi의 스마트폰에서 QR로 연결하는 기능을 준비하고 있어요.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                }.padding(10)
            }

            Text("바탕화면 우클릭 → 위젯 편집 → AMW 추가 후 커버를 한 번 클릭하세요.\n이 창을 닫아도 위젯은 계속 작동합니다.")
                .foregroundStyle(.secondary).font(.callout).lineSpacing(3)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 22)
        .frame(width: 536)
        .fixedSize(horizontal: false, vertical: true)
    }
}
