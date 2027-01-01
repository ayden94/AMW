import SwiftUI
import AppKit

struct Controls: View {
    let song: Snapshot
    let send: (Transport) -> Void

    var body: some View {
        GeometryReader { proxy in
            let edge = proxy.size.width
            let shape = RoundedRectangle(cornerRadius: edge * 0.17, style: .continuous)
            ZStack {
                if let bytes = song.artwork, let image = NSImage(data: bytes) {
                    let cover = Image(nsImage: image).resizable().scaledToFill()
                    cover.overlay(cover.blur(radius: 3.5))
                } else {
                    LinearGradient(colors: [.pink, .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                LinearGradient(colors: [.black.opacity(0.18), .black.opacity(0.41), .black.opacity(0.22)],
                               startPoint: .top, endPoint: .bottom)
                VStack(spacing: 0) {
                    Spacer(minLength: 10)
                    Text(song.title)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(2).minimumScaleFactor(0.82)
                        .multilineTextAlignment(.center)
                    Text(song.artist)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.94))
                        .lineLimit(1).padding(.top, 4)
                    Spacer(minLength: 9)
                    HStack(spacing: 3) {
                        button(.previous, "backward.fill", "이전 곡")
                        button(.toggle, song.playing ? "pause.fill" : "play.fill", song.playing ? "일시정지" : "재생")
                        button(.next, "forward.fill", "다음 곡")
                    }
                    .padding(.bottom, edge * 0.12)
                }
                .foregroundStyle(.white)
                .compositingGroup()
                .shadow(color: .black.opacity(0.55), radius: 3, y: 1)
                .padding(.horizontal, 10)
                .frame(width: edge, height: edge)
            }
            .frame(width: edge, height: edge)
            .clipShape(shape)
            .overlay(shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.62), .white.opacity(0.12), .white.opacity(0.36)],
                               startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                .allowsHitTesting(false))
            .environment(\.colorScheme, .dark)
        }
    }

    private func button(_ command: Transport, _ symbol: String, _ label: String) -> some View {
        let primary = command == .toggle
        let size: CGFloat = primary ? 44 : 36
        return Button {
            send(command)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: primary ? 20 : 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .modifier(PlaybackGlass(primary: primary))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct PlaybackGlass: ViewModifier {
    let primary: Bool

    @ViewBuilder func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            content.glassEffect(.clear.tint(.white.opacity(primary ? 0.20 : 0.035)).interactive(), in: Circle())
        } else {
            frosted(content)
        }
        #else
        frosted(content)
        #endif
    }

    private func frosted(_ content: Content) -> some View {
        content.background(Circle().fill(.ultraThinMaterial).opacity(primary ? 0.64 : 0.38))
            .overlay(Circle().strokeBorder(.white.opacity(0.38), lineWidth: 1))
    }
}
