import SwiftUI

/// The area above the wheel: whatever the current menu level shows, plus transient messages.
struct DisplayView: View {
    @Environment(\.theme) private var theme
    let model: AppModel

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.screenBezel == nil ? .clear : theme.display)
            .clipShape(RoundedRectangle(cornerRadius: theme.screenCorner, style: .continuous))
            .overlay(alignment: .top) {
                if theme.screenBezel != nil {
                    LinearGradient(colors: [.black.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 6)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottom) {
                if let message = model.message {
                    Text(message)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.selectionText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(theme.primary))
                        .padding(.bottom, 10)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: model.message)
    }

    @ViewBuilder private var content: some View {
        switch model.navigator.screen {
        case .nowPlaying:
            NowPlayingView(model: model)
        case .hapticsLab:
            HapticsLabView(model: model)
        default:
            MenuListView(navigator: model.navigator, playingID: model.player.currentTrack?.id)
        }
    }
}
