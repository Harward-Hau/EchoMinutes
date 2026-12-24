import SwiftUI

// MARK: - 液态玻璃 Liquid Glass（iOS 17 兼容的折射 / 高光 / 镜面边缘实现）

/// 液态玻璃修饰器：在 `.ultraThinMaterial` 之上叠加镜面高光、折射内边缘与柔和光晕，
/// 模拟 iOS 26 Liquid Glass 的通透质感，同时兼容 iOS 17.6（不依赖系统私有 API）。
struct LiquidGlassModifier: ViewModifier {
    var cornerRadius: CGFloat = 22
    var tint: Color = .white
    var tintOpacity: Double = 0.16
    var specular: Double = 0.55
    var shadowOpacity: Double = 0.10

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    // 折射主体：超薄材质
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    // 液态色散：柔和的冷暖双色渐层
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    tint.opacity(tintOpacity),
                                    Color(red: 0.35, green: 0.45, blue: 0.98).opacity(tintOpacity * 0.35),
                                    Color.white.opacity(0.04)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    // 镜面高光：顶部弧形反光带
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(specular * 0.55),
                                    Color.white.opacity(specular * 0.12),
                                    .clear
                                ],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                        .blendMode(.plusLighter)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                // 双层边缘：外侧高光折射 + 内侧细微描边
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.78),
                                Color.white.opacity(0.14),
                                Color.white.opacity(0.36)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.1
                    )
                RoundedRectangle(cornerRadius: cornerRadius - 1.5, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6)
            }
            .shadow(color: Color.black.opacity(shadowOpacity), radius: 20, x: 0, y: 8)
            .shadow(color: Color(red: 0.20, green: 0.45, blue: 0.85).opacity(shadowOpacity * 0.35), radius: 8, x: 0, y: 2)
    }
}

extension View {
    func liquidGlass(
        cornerRadius: CGFloat = 22,
        tint: Color = .white,
        tintOpacity: Double = 0.16,
        specular: Double = 0.55,
        shadowOpacity: Double = 0.10
    ) -> some View {
        modifier(LiquidGlassModifier(
            cornerRadius: cornerRadius,
            tint: tint,
            tintOpacity: tintOpacity,
            specular: specular,
            shadowOpacity: shadowOpacity
        ))
    }
}

// MARK: - 动态玻璃与光效（iOS 17 兼容，不依赖 iOS 26 Liquid Glass）

struct AuroraBackdrop: View {
    var colors: [Color] = [
        Color(red: 0.20, green: 0.90, blue: 0.82),
        Color(red: 0.35, green: 0.45, blue: 0.98),
        Color(red: 0.55, green: 0.35, blue: 0.95)
    ]

    @State private var animate = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Circle()
                    .fill(colors[0].opacity(0.55))
                    .frame(width: proxy.size.width * 0.72)
                    .blur(radius: 54)
                    .offset(x: animate ? proxy.size.width * 0.28 : -proxy.size.width * 0.20, y: animate ? -proxy.size.height * 0.22 : proxy.size.height * 0.18)
                Circle()
                    .fill(colors[1].opacity(0.50))
                    .frame(width: proxy.size.width * 0.66)
                    .blur(radius: 60)
                    .offset(x: animate ? -proxy.size.width * 0.18 : proxy.size.width * 0.26, y: animate ? proxy.size.height * 0.24 : -proxy.size.height * 0.12)
                if colors.count > 2 {
                    Circle()
                        .fill(colors[2].opacity(0.34))
                        .frame(width: proxy.size.width * 0.48)
                        .blur(radius: 52)
                        .offset(x: animate ? proxy.size.width * 0.08 : -proxy.size.width * 0.10, y: animate ? proxy.size.height * 0.05 : -proxy.size.height * 0.28)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 7.5).repeatForever(autoreverses: true)) {
                animate = true
            }
        }
        .allowsHitTesting(false)
    }
}

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 22

    func body(content: Content) -> some View {
        content
            .liquidGlass(cornerRadius: cornerRadius, tintOpacity: 0.20, specular: 0.55, shadowOpacity: 0.12)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 22) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius))
    }
}

struct ShimmerModifier: ViewModifier {
    @State private var phase: CGFloat = -1.2

    func body(content: Content) -> some View {
        content
            .overlay(
                GeometryReader { proxy in
                    LinearGradient(
                        colors: [.clear, Color.white.opacity(0.42), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: proxy.size.width * 0.55)
                    .offset(x: phase * proxy.size.width * 1.8)
                    .blendMode(.plusLighter)
                }
                .clipped()
                .allowsHitTesting(false)
            )
            .onAppear {
                withAnimation(.linear(duration: 2.8).repeatForever(autoreverses: false)) {
                    phase = 1.2
                }
            }
    }
}

extension View {
    func shimmer() -> some View {
        modifier(ShimmerModifier())
    }
}

struct AnimatedWaveform: View {
    let level: Float
    var active: Bool = true
    var color: Color = .white
    var barCount: Int = 7
    var maxHeight: CGFloat = 28

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 3) {
                ForEach(Array(0..<barCount), id: \.self) { index in
                    let wave = 0.5 + 0.5 * sin(time * 5.2 + Double(index) * 0.92)
                    let energy = active ? (0.22 + Double(level) * 0.95) : 0.12
                    Capsule()
                        .fill(color)
                        .frame(width: 3.5, height: max(4, maxHeight * CGFloat(wave * energy)))
                        .frame(height: maxHeight)
                }
            }
        }
    }
}

struct BreathingOrb: View {
    let level: Float
    var isActive: Bool = true
    var size: CGFloat = 92

    @State private var pulse = false

    var body: some View {
        ZStack {
            ForEach(0..<2, id: \.self) { index in
                Circle()
                    .stroke(Color.white.opacity(0.42), lineWidth: 1.2)
                    .frame(width: size * 1.02, height: size * 1.02)
                    .scaleEffect(pulse ? 1.42 + CGFloat(index) * 0.24 : 0.94)
                    .opacity(pulse ? 0 : 0.55)
                    .animation(
                        .easeOut(duration: 2.4)
                            .repeatForever(autoreverses: false)
                            .delay(Double(index) * 0.8),
                        value: pulse
                    )
            }

            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.24, green: 0.90, blue: 0.82),
                            Color(red: 0.30, green: 0.42, blue: 0.96)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay(
                    Circle().strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1
                    )
                )
                .shadow(color: Color(red: 0.18, green: 0.72, blue: 0.88).opacity(0.55), radius: 24, x: 0, y: 10)

            VStack(spacing: 6) {
                Image(systemName: isActive ? "waveform" : "checkmark")
                    .font(.system(size: size * 0.26, weight: .bold))
                    .foregroundStyle(.white)
                    .symbolEffect(.pulse, options: .repeating, isActive: isActive)
                AnimatedWaveform(level: level, active: isActive, color: .white.opacity(0.92), barCount: 5, maxHeight: size * 0.16)
            }
        }
        .frame(width: size * 1.85, height: size * 1.85)
        .onAppear { pulse = true }
    }
}

struct GlassPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background {
                LinearGradient(
                    colors: [
                        Color(red: 0.05, green: 0.52, blue: 0.48),
                        Color(red: 0.22, green: 0.32, blue: 0.80)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .clipShape(Capsule())
            }
            .overlay(
                Capsule().strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.9
                )
            )
            .shadow(color: Color(red: 0.10, green: 0.35, blue: 0.65).opacity(configuration.isPressed ? 0.22 : 0.38), radius: configuration.isPressed ? 6 : 16, x: 0, y: configuration.isPressed ? 2 : 8)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct GlassSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.7))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct PulseDot: View {
    var color: Color = .red
    @State private var pulsing = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.35))
                .frame(width: 16, height: 16)
                .scaleEffect(pulsing ? 1.35 : 0.8)
                .opacity(pulsing ? 0.15 : 0.8)
                .animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: pulsing)
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
        }
        .onAppear { pulsing = true }
    }
}
