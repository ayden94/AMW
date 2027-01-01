import SwiftUI
import AppKit

struct AlbumMask: Shape {
    func path(in rect: CGRect) -> Path {
        let corner = rect.width * 0.17
        // Compensate for the antialiased edge of the separate desktop window.
        return RoundedRectangle(cornerRadius: corner, style: .continuous)
            .path(in: rect.insetBy(dx: -0.125, dy: -0.125))
    }
}

struct Controls: View {
    let song: Snapshot
    let send: (Transport) -> Void
    var openMusic: () -> Void = {}
    var showsControls = true

    var body: some View {
        GeometryReader { proxy in
            let edge = proxy.size.width
            ZStack {
                let cover = Image(nsImage: song.cover).resizable().scaledToFill()
                cover.overlay(cover.blur(radius: 3.5))
                LinearGradient(colors: [.black.opacity(0.18), .black.opacity(0.41), .black.opacity(0.22)],
                               startPoint: .top, endPoint: .bottom)
                if showsControls {
                    Button(action: openMusic) {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("음악 앱 열기")
                    details(edge: edge)
                }
            }
            .frame(width: edge, height: edge)
            .clipShape(AlbumMask())
            .environment(\.colorScheme, .dark)
        }
    }

    private func details(edge: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 10)
            Text(song.title)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(2).minimumScaleFactor(0.82)
                .multilineTextAlignment(.center)
                .allowsHitTesting(false)
            Text(song.artist)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.94))
                .lineLimit(1).padding(.top, 4)
                .allowsHitTesting(false)
            Spacer(minLength: 9)
            HStack(spacing: 3) {
                button(.previous, "backward.fill", "이전 곡")
                let label = song.isIdle ? "보관함 임의 재생" : (song.playing ? "일시정지" : "재생")
                button(.toggle, song.playing ? "pause.fill" : "play.fill", label)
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
