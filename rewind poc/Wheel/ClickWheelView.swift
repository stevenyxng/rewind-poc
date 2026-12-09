import SwiftUI

/// Tunables for wheel gesture recognition (not haptics; see HapticsEngine.swift for feel).
enum WheelConfig {
    /// Center button radius as a fraction of the outer radius.
    static let centerFraction: CGFloat = 0.38
    /// Max finger travel (points) that still counts as a tap.
    static let tapSlop: CGFloat = 10
    /// Rotation (radians) needed before a touch counts as a spin rather than a press.
    static let spinSlop: Double = 0.12
    /// How long previous/next must be held to start rewind / fast-forward.
    static let holdDelay: Duration = .milliseconds(450)
    /// Rotation is tracked while the finger stays within this band of the ring
    /// (fractions of the outer radius), so sloppy circles still count.
    static let ringBand: ClosedRange<CGFloat> = 0.30...1.25
}

/// The on-screen click wheel. Reports raw `WheelEvent`s; it has no knowledge of menus or playback.
struct ClickWheelView: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var isTouching = false
    var onEvent: (WheelEvent) -> Void

    @State private var active = false
    @State private var startZone: WheelZone = .outside
    @State private var startPoint: CGPoint = .zero
    @State private var lastAngle: Double = 0
    @State private var totalRotation: Double = 0
    @State private var arcAngle: Double = 0
    @State private var arcDirection: Double = 1
    @State private var spinning = false
    @State private var holding = false
    @State private var tracker = WheelTracker()
    @State private var rateMeter = TickRateMeter()
    @State private var holdTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let outer = size / 2
            let inner = outer * WheelConfig.centerFraction
            let labelRadius = (outer + inner) / 2

            ZStack {
                Circle()
                    .fill(theme.wheelRing)
                    .overlay {
                        ringSection(center: center, inner: inner, outer: outer)
                            .fill(theme.wheelLabelPressed.opacity(0.16))
                            .opacity(pressedZone == nil || pressedZone == .center ? 0 : 1)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: pressedZone)
                            .allowsHitTesting(false)
                    }
                    .overlay {
                        if let bezel = theme.screenBezel {
                            Circle().strokeBorder(bezel, lineWidth: 10)
                            Circle().inset(by: 1).stroke(.black.opacity(0.35), lineWidth: 1)
                        }
                    }
                    .overlay {
                        WheelRotationFeedback(
                            center: center, radius: max(outer - 16, inner + 6),
                            angle: arcAngle, direction: arcDirection,
                            isVisible: active && spinning && !holding)
                    }
                    .shadow(color: .black.opacity(theme.wheelShadow == .soft ? 0.25 : theme.wheelShadow == .hard ? 1 : 0),
                            radius: theme.wheelShadow == .hard ? 0 : 10,
                            x: theme.wheelShadow == .hard ? 5 : 0, y: theme.wheelShadow == .hard ? 5 : 4)
                Circle()
                    .fill(pressed(.center) ? theme.wheelCenterPressed : theme.wheelCenter)
                    .overlay {
                        if theme.wheelShadow == .soft {
                            Circle().fill(LinearGradient(colors: [.white.opacity(0.35), .clear],
                                                         startPoint: .top, endPoint: .bottom))
                        }
                    }
                    .overlay(Circle().strokeBorder(theme.wheelStroke, lineWidth: 1))
                    .frame(width: inner * 2, height: inner * 2)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: pressed(.center))

                Text("MENU")
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(1.5)
                    .foregroundStyle(labelColor(.menu))
                    .position(x: center.x, y: center.y - labelRadius)
                symbol("backward.end.fill", zone: .previous)
                    .position(x: center.x - labelRadius, y: center.y)
                symbol("forward.end.fill", zone: .next)
                    .position(x: center.x + labelRadius, y: center.y)
                symbol("playpause.fill", zone: .playPause)
                    .position(x: center.x, y: center.y + labelRadius)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Circle().size(width: size, height: size)
                .offset(x: (geo.size.width - size) / 2, y: (geo.size.height - size) / 2))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .updating($isTouching) { _, touching, _ in touching = true }
                    .onChanged { changed($0.location, center: center, inner: inner, outer: outer) }
                    .onEnded { ended($0.location) }
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .onChange(of: isTouching) { _, touching in
            if !touching && active { cancelTouch() }
        }
        .onDisappear { cancelTouch() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Click wheel")
        .accessibilityAdjustableAction { direction in
            onEvent(.tick(direction == .increment ? .forward : .backward, rate: 0))
        }
        .accessibilityAction(named: "Select") { onEvent(.press(.center)) }
        .accessibilityAction(named: "Menu") { onEvent(.press(.menu)) }
        .accessibilityAction(named: "Play or pause") { onEvent(.press(.playPause)) }
        .accessibilityAction(named: "Next") { onEvent(.press(.next)) }
        .accessibilityAction(named: "Previous") { onEvent(.press(.previous)) }
    }

    // MARK: Drawing

    private var pressedZone: WheelZone? {
        active && !spinning ? startZone : nil
    }

    /// These arcs match the four hit-test quadrants and leave the center disc untouched.
    private func ringSection(center: CGPoint, inner: CGFloat, outer: CGFloat) -> Path {
        let angle: Double = switch startZone {
        case .menu: -90
        case .next: 0
        case .playPause: 90
        case .previous: 180
        case .center, .outside: 0
        }
        var path = Path()
        path.addArc(center: center, radius: outer, startAngle: .degrees(angle - 45),
                    endAngle: .degrees(angle + 45), clockwise: false)
        path.addArc(center: center, radius: inner, startAngle: .degrees(angle + 45),
                    endAngle: .degrees(angle - 45), clockwise: true)
        path.closeSubpath()
        return path
    }

    private func cancelTouch() {
        if holding, let button = button(for: startZone) { onEvent(.holdEnded(button)) }
        active = false
        spinning = false
        holding = false
        holdTask?.cancel()
        holdTask = nil
    }

    private func pressed(_ zone: WheelZone) -> Bool {
        active && !spinning && startZone == zone
    }

    private func labelColor(_ zone: WheelZone) -> Color {
        pressed(zone) ? theme.wheelLabelPressed : theme.wheelLabel
    }

    private func symbol(_ name: String, zone: WheelZone) -> some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(labelColor(zone))
    }

    // MARK: Gesture handling

    private func button(for zone: WheelZone) -> WheelButton? {
        switch zone {
        case .center: .center
        case .menu: .menu
        case .next: .next
        case .previous: .previous
        case .playPause: .playPause
        case .outside: nil
        }
    }

    private func changed(_ p: CGPoint, center: CGPoint, inner: CGFloat, outer: CGFloat) {
        if !active {
            let zone = WheelGeometry.zone(of: p, center: center, outerRadius: outer, innerRadius: inner)
            guard let button = button(for: zone) else { return }
            active = true
            startZone = zone
            startPoint = p
            lastAngle = WheelGeometry.angle(of: p, around: center)
            totalRotation = 0
            spinning = false
            holding = false
            tracker.reset()
            rateMeter.reset()
            onEvent(.touchDown(button))
            if zone == .next || zone == .previous { scheduleHold(button) }
            return
        }
        // Rotation is ignored for touches that began on the center button, and during a hold.
        guard startZone != .center, !holding else { return }

        let a = WheelGeometry.angle(of: p, around: center)
        let d = WheelGeometry.distance(p, center) / outer
        guard WheelConfig.ringBand.contains(d) else {
            lastAngle = a          // re-anchor so re-entering the ring doesn't jump
            return
        }
        let delta = WheelGeometry.delta(from: lastAngle, to: a)
        lastAngle = a
        totalRotation += delta

        let ticks: [TickDirection]
        if spinning {
            ticks = tracker.add(delta)
        } else {
            let travel = WheelGeometry.distance(p, startPoint)
            guard abs(totalRotation) > WheelConfig.spinSlop, travel > WheelConfig.tapSlop else { return }
            spinning = true
            holdTask?.cancel()
            onEvent(.rotationBegan)
            ticks = tracker.add(totalRotation)    // the slop counts toward the first detent
        }

        // Follow the finger directly rather than interpolating wrapped angles.
        // Keeping the last displayed angle after release lets the arc fade in place.
        arcAngle = a
        if abs(delta) > 0.002 { arcDirection = delta > 0 ? 1 : -1 }

        let now = ProcessInfo.processInfo.systemUptime
        for tick in ticks {
            rateMeter.record(at: now)
            onEvent(.tick(tick, rate: rateMeter.ticksPerSecond))
        }
        onEvent(.rotation(progress: tracker.progress))
    }

    private func ended(_ p: CGPoint) {
        defer {
            active = false
            spinning = false
            holding = false
            holdTask?.cancel()
            holdTask = nil
        }
        guard active, let button = button(for: startZone) else { return }
        if holding {
            onEvent(.holdEnded(button))
        } else if spinning {
            onEvent(.rotationEnded)
        } else if WheelGeometry.distance(p, startPoint) <= WheelConfig.tapSlop * 2 {
            onEvent(.press(button))
        }
    }

    private func scheduleHold(_ button: WheelButton) {
        holdTask?.cancel()
        holdTask = Task {
            try? await Task.sleep(for: WheelConfig.holdDelay)
            guard !Task.isCancelled, active, !spinning, !holding else { return }
            holding = true
            onEvent(.holdBegan(button))
        }
    }
}

/// A short trail ends at the finger's angle and reverses with its direction.
/// Position is gesture driven; only visibility is animated, avoiding lag or a
/// backwards sweep when atan2 crosses from pi to -pi.
private struct WheelRotationFeedback: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let center: CGPoint
    let radius: CGFloat
    let angle: Double
    let direction: Double
    let isVisible: Bool

    var body: some View {
        Path { path in
            if reduceMotion {
                path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                           width: radius * 2, height: radius * 2))
            } else {
                path.addArc(center: center, radius: radius,
                            startAngle: .radians(angle - direction * .pi / 4),
                            endAngle: .radians(angle), clockwise: direction < 0)
            }
        }
        .stroke(theme.wheelLabelPressed.opacity(reduceMotion ? 0.3 : 0.65),
                style: StrokeStyle(lineWidth: 4, lineCap: .round))
        .opacity(isVisible ? 1 : 0)
        .animation(.easeOut(duration: 0.16), value: isVisible)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
