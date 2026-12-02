import SwiftUI

struct SplashView: View {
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
        ZStack {
            Theme.background.ignoresSafeArea()
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("re")
                Color.clear
                    .frame(width: slotWidth, height: 1)
                    .overlay(colon)
                Text("wind")
            }
            .font(.system(size: 36, weight: .semibold))
            .tracking(-1)
            .foregroundStyle(Theme.primary)
            .opacity(lettersVisible ? 1 : 0)
        }
        .task { await play() }
    }

    private var colon: some View {
        ZStack {
            Circle().fill(Theme.accent)
                .frame(width: dot, height: dot)
                .scaleEffect(topDot ? 1 : 0)
                .offset(y: -17)
            Circle().fill(Theme.accent)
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
