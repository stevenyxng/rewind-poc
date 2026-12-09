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
                        row(item, selected: index == frame.selected)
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

    private func row(_ item: MenuItem, selected: Bool) -> some View {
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
                .frame(width: Self.artworkSize, height: Self.artworkSize)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title)
                    .font(item.subtitle == nil ? theme.rowFont : .system(size: 15))
                    .lineLimit(1)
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
