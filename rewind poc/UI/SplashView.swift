import SwiftUI

struct SplashView: View {
    @Environment(\.theme) private var theme
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lettersVisible = false
    @State private var slotWidth: CGFloat = 0
    @State private var topDot = false
    @State private var bottomDot = false

    private let dot: CGFloat = 5
    private let slot: CGFloat = 10
    private let bounce = Animation.spring(response: 0.35, dampingFraction: 0.5)

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("re")
            Color.clear
                .frame(width: slotWidth, height: 1)
                .overlay(colon)
            Text("wind")
        }
        .font(.system(size: 36, weight: .semibold))
        .tracking(-1)
        .foregroundStyle(theme.splashText)
        .opacity(lettersVisible ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.splashBackground.ignoresSafeArea())
        .task { await play() }
    }

    private var colon: some View {
        ZStack {
            Circle().fill(theme.splashDot)
                .frame(width: dot, height: dot)
                .scaleEffect(topDot ? 1 : 0)
                .offset(y: -17)
            Circle().fill(theme.splashDot)
                .frame(width: dot, height: dot)
                .scaleEffect(bottomDot ? 1 : 0)
                .offset(y: -dot / 2)
        }
        .fixedSize()
    }

    private func play() async {
        if reduceMotion {
            lettersVisible = true
            slotWidth = slot
            topDot = true
            bottomDot = true
            try? await Task.sleep(for: .seconds(0.6))
            onFinished()
            return
        }
        withAnimation(.easeOut(duration: 0.35)) { lettersVisible = true }
        try? await Task.sleep(for: .seconds(0.45))
        withAnimation(.timingCurve(0.3, 0, 0, 1, duration: 0.5)) { slotWidth = slot }
        try? await Task.sleep(for: .seconds(0.35))
        withAnimation(bounce) { topDot = true }
        try? await Task.sleep(for: .seconds(0.14))
        withAnimation(bounce) { bottomDot = true }
        try? await Task.sleep(for: .seconds(0.35 + 0.5))
        onFinished()
    }
}

private struct SplashLift: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(active ? 0 : 1)
            .scaleEffect(active && !reduceMotion ? 0.92 : 1)
            .offset(y: active && !reduceMotion ? -36 : 0)
    }
}

extension AnyTransition {
    static var splashLift: AnyTransition {
        .modifier(active: SplashLift(active: true), identity: SplashLift(active: false))
    }
}

private struct SplashRevealedKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var splashRevealed: Bool {
        get { self[SplashRevealedKey.self] }
        set { self[SplashRevealedKey.self] = newValue }
    }
}

extension View {
    func splashReveal(offset: CGFloat, duration: Double, curve: (Double, Double, Double, Double), delay: Double) -> some View {
        modifier(SplashReveal(offset: offset, duration: duration, curve: curve, delay: delay))
    }
}

private struct SplashReveal: ViewModifier {
    let offset: CGFloat
    let duration: Double
    let curve: (Double, Double, Double, Double)
    let delay: Double
    @Environment(\.splashRevealed) private var revealed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(revealed ? 1 : 0)
            .offset(y: revealed || reduceMotion ? 0 : offset)
            .animation(.timingCurve(curve.0, curve.1, curve.2, curve.3, duration: duration).delay(delay), value: revealed)
    }
}
