import SwiftUI

/// Дизайн-система VAZ DRIVE v6:
/// - Все карточки, кнопки и плитки — чистый плоский стиль Apple с тонкими границами (адаптируется под светлую и ночную темы).
/// - Нижний док (`LiquidGlassDock`) — настоящий Liquid Glass с живым бликом, рефракцией и плавающей капсулой.
struct FlatCardStyle: ViewModifier {
    var cornerRadius: CGFloat = 20
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let fill = scheme == .dark ? Color(red: 0.11, green: 0.12, blue: 0.15) : Color.white
        let stroke = scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07)
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(stroke, lineWidth: 1)
            )
    }
}

struct LiquidGlassDockSurface: ViewModifier {
    var cornerRadius: CGFloat = 30
    var accent: Color = Color(red: 0.0, green: 0.48, blue: 1.0)
    @Environment(\.colorScheme) private var scheme
    @State private var shimmerPhase: CGFloat = -0.8

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: scheme == .dark
                                    ? [Color.white.opacity(0.14), Color.black.opacity(0.35), accent.opacity(0.10)]
                                    : [Color.white.opacity(0.76), Color.white.opacity(0.45), accent.opacity(0.07)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    GeometryReader { geo in
                        let w = geo.size.width
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .white.opacity(scheme == .dark ? 0.28 : 0.58), location: 0.48),
                                .init(color: accent.opacity(0.20), location: 0.56),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: w * 0.65)
                        .offset(x: shimmerPhase * w)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: scheme == .dark
                                ? [Color.white.opacity(0.35), Color.white.opacity(0.08)]
                                : [Color.white.opacity(0.95), Color.black.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.40 : 0.10), radius: 16, x: 0, y: 6)
            .onAppear {
                withAnimation(.easeInOut(duration: 4.2).repeatForever(autoreverses: true)) {
                    shimmerPhase = 0.85
                }
            }
            .modifier(NativeDockGlassBridge(cornerRadius: cornerRadius, accent: accent))
    }
}

private struct NativeDockGlassBridge: ViewModifier {
    let cornerRadius: CGFloat
    let accent: Color

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(
                .regular.tint(accent.opacity(0.12)).interactive(),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
        } else {
            content
        }
    }
}

extension View {
    func flatCard(cornerRadius: CGFloat = 20) -> some View {
        modifier(FlatCardStyle(cornerRadius: cornerRadius))
    }

    func liquidGlassDock(cornerRadius: CGFloat = 30, accent: Color = Color(red: 0.0, green: 0.48, blue: 1.0)) -> some View {
        modifier(LiquidGlassDockSurface(cornerRadius: cornerRadius, accent: accent))
    }
}
