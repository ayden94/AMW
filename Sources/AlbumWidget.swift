import AppKit
import WidgetKit
import SwiftUI
import OSLog

struct AlbumEntry: TimelineEntry {
    let date = Date()
    let snapshot: Snapshot
}

struct AlbumProvider: TimelineProvider {
    func placeholder(in context: Context) -> AlbumEntry { .init(snapshot: .empty) }

    func load() -> AlbumEntry {
        do {
            let bytes = try Data(contentsOf: Snapshot.file)
            let song = try PropertyListDecoder().decode(Snapshot.self, from: bytes)
            Logger().notice("AMW snapshot loaded, artwork=\(song.artwork != nil, privacy: .public)")
            return AlbumEntry(snapshot: song)
        } catch {
            Logger().error("AMW snapshot unavailable: \((error as NSError).code, privacy: .public)")
            return .init(snapshot: .empty)
        }
    }

    func getSnapshot(in context: Context, completion: @escaping (AlbumEntry) -> Void) {
        completion(load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AlbumEntry>) -> Void) {
        let entry = load()
        completion(Timeline(entries: [entry], policy: .never))
        if let revision = entry.snapshot.revision {
            DistributedNotificationCenter.default().postNotificationName(
                Snapshot.supplied, object: revision.uuidString, userInfo: nil, deliverImmediately: true)
        }
    }
}

@main
struct AlbumWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Snapshot.kind, provider: AlbumProvider()) { entry in
            let song = entry.snapshot
            ZStack {
                if let bytes = song.artwork, let cover = NSImage(data: bytes) {
                    Image(nsImage: cover).resizable()
                        .widgetAccentedRenderingMode(.fullColor)
                        .scaledToFill()
                        .contentTransition(.identity)
                } else {
                    LinearGradient(colors: [.pink, .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "opticaldisc.fill").font(.system(size: 62)).foregroundStyle(.white)
                }
            }
            .accessibilityElement(children: .ignore)
            .transaction { $0.animation = nil }
            .accessibilityLabel("\(song.title), \(song.artist)")
            .accessibilityHint("클릭하면 AMW를 시작하고 재생 컨트롤을 연결합니다.")
            .widgetURL(URL(string: "amw-widget://connect"))
            .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("AMW")
        .description("Apple Music 앨범 커버. 처음에는 커버를 한 번 클릭해 주세요.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}
