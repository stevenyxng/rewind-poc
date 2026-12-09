import SwiftUI

/// Fixed-height rows, a rounded selection highlight, scroll indicator on the right.
struct MenuListView: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let navigator: MenuNavigator
    let playingID: Track.ID?
    var displayedFrame: MenuNavigator.Frame? = nil
    var displayedItems: [MenuItem]? = nil

    static let minRowHeight: CGFloat = 34
    static let artworkSize: CGFloat = 28

    var body: some View {
        GeometryReader { geo in
            let rows = max(Int(geo.size.height / Self.minRowHeight), 1)
            let rowHeight = geo.size.height / CGFloat(rows)
            let items = displayedItems ?? navigator.items
            let frame = displayedFrame ?? navigator.current
            let visible = Array(items.enumerated().dropFirst(frame.top).prefix(rows))

            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    ForEach(visible, id: \.element.id) { index, item in
                        MenuRowView(item: item, selected: index == frame.selected, playingID: playingID)
                            .frame(height: rowHeight)
                            .phaseAnimator([false, true, false], trigger: navigator.boundaryFeedbackID) { content, emphasized in
                                content
                                    .offset(y: index == frame.selected && emphasized && !reduceMotion
                                            ? CGFloat(navigator.boundaryDirection.sign) * 3 : 0)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: theme.selectionCorner)
                                            .strokeBorder(theme.selectionText.opacity(index == frame.selected && emphasized ? 0.35 : 0),
                                                          lineWidth: 1)
                                            .padding(.vertical, 1)
                                    }
                            } animation: { emphasized in
                                .easeOut(duration: emphasized ? 0.07 : 0.16)
                            }
                            .splashReveal(offset: -8, duration: 0.4, curve: (0.2, 0.7, 0.2, 1),
                                          delay: 0.2 + 0.06 * Double(index - frame.top))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .overlay(alignment: .top) {
                    // Keep this overlay alive while rows scroll in, so the newly visible
                    // selection receives the same pulse as an already visible row.
                    RoundedRectangle(cornerRadius: theme.selectionCorner)
                        .fill(theme.selectionText)
                        .padding(.vertical, 1)
                        .frame(height: rowHeight)
                        .offset(y: CGFloat(frame.selected - frame.top) * rowHeight)
                        .phaseAnimator([false, true, false], trigger: navigator.selectionFeedbackID) { content, emphasized in
                            content.opacity(emphasized && !items.isEmpty ? 0.14 : 0)
                        } animation: { emphasized in
                            .easeOut(duration: emphasized ? 0.05 : 0.16)
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                if items.count > rows {
                    ScrollIndicator(top: frame.top, visible: rows, count: items.count)
                        .frame(width: 4)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 3)
                }
            }
            .onAppear { navigator.visibleRows = rows }
            .onChange(of: rows) { _, new in navigator.visibleRows = new }
        }
    }

}

private struct MenuRowView: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false
    let item: MenuItem
    let selected: Bool
    let playingID: Track.ID?

    var body: some View {
        HStack(spacing: 8) {
            if item.isLoading {
                ProgressView()
                    .controlSize(.small)
                    .tint(selected ? theme.selectionText : theme.accent)
                    .accessibilityLabel("Loading")
            }
            if let url = item.artworkURL {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    theme.track
                }
                .frame(width: MenuListView.artworkSize, height: MenuListView.artworkSize)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 0) {
                MarqueeTitle(title: item.title, active: selected || hovered,
                             font: item.subtitle == nil ? theme.rowFont : .system(size: 15))
                if let subtitle = item.subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(selected ? theme.selectionText.opacity(0.75) : theme.secondary)
                        .lineLimit(1)
                }
            }
            if item.id == playingID {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(selected ? theme.selectionText : theme.accent)
            }
            Spacer(minLength: 4)
            if let detail = item.detail {
                Text(detail)
                    .font(.system(size: 15))
                    .foregroundStyle(selected ? theme.selectionText.opacity(0.75) : theme.secondary)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.15), value: detail)
                    .phaseAnimator([false, true, false], trigger: detail) { content, emphasized in
                        content
                            .scaleEffect(emphasized && !reduceMotion ? 1.06 : 1)
                            .background {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill((selected ? theme.selectionText : theme.accent).opacity(emphasized ? 0.16 : 0))
                                    .padding(-3)
                            }
                    } animation: { emphasized in
                        .easeOut(duration: emphasized ? 0.08 : 0.18)
                    }
            }
            if item.showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? theme.selectionText : theme.secondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(selected ? theme.selectionText : theme.primary)
        .background(selected ? theme.selectionFill : .clear, in: RoundedRectangle(cornerRadius: theme.selectionCorner, style: .continuous))
        .padding(.vertical, 1)
        .onHover { hovered = $0 }
    }
}

private struct ScrollIndicator: View {
    @Environment(\.theme) private var theme
    let top: Int
    let visible: Int
    let count: Int

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let thumb = max(h * CGFloat(visible) / CGFloat(count), 12)
            let maxTop = max(count - visible, 1)
            let offset = (h - thumb) * CGFloat(top) / CGFloat(maxTop)
            ZStack(alignment: .top) {
                Capsule().fill(theme.track)
                Capsule().fill(theme.secondary)
                    .frame(height: thumb)
                    .offset(y: offset)
            }
        }
    }
}

/// Measure the untruncated title separately from its available width. Only focused,
/// overflowing titles animate; a canceled task resets the title without a lingering loop.
private struct MarqueeTitle: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var availableWidth: CGFloat = 0
    @State private var textWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    let title: String
    let active: Bool
    let font: Font

    private struct Configuration: Equatable {
        let title: String
        let availableWidth: CGFloat
        let textWidth: CGFloat
        let active: Bool
        let reduceMotion: Bool
        let layoutDirection: LayoutDirection
    }

    private var canScroll: Bool {
        active && !reduceMotion && availableWidth > 0 && textWidth > availableWidth + 1
    }

    var body: some View {
        Text(verbatim: title)
            .font(font)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(canScroll ? 0 : 1)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { availableWidth = $0 }
            .background(alignment: .leading) {
                Text(verbatim: title)
                    .font(font)
                    .fixedSize(horizontal: true, vertical: false)
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
                    .accessibilityHidden(true)
            }
            .overlay(alignment: .leading) {
                if canScroll {
                    Text(verbatim: title)
                        .font(font)
                        .fixedSize(horizontal: true, vertical: false)
                        .offset(x: offset)
                        .accessibilityHidden(true)
                }
            }
            .clipped()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: title))
            .task(id: Configuration(title: title, availableWidth: availableWidth, textWidth: textWidth,
                                    active: active, reduceMotion: reduceMotion, layoutDirection: layoutDirection)) {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) { offset = 0 }
                guard canScroll else { return }
                let distance = textWidth - availableWidth
                let duration = max(Double(distance) / 42, 0.4)
                do {
                    try await Task.sleep(for: .seconds(1))
                    while !Task.isCancelled {
                        withAnimation(.linear(duration: duration)) {
                            offset = layoutDirection == .rightToLeft ? distance : -distance
                        }
                        try await Task.sleep(for: .seconds(duration + 1.5))
                        withTransaction(transaction) { offset = 0 }
                        try await Task.sleep(for: .seconds(1))
                    }
                } catch {
                    // Selection, title, geometry, or accessibility changes cancel this task.
                }
            }
    }
}
