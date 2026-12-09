import SwiftUI

/// Now Playing: large artwork, title and artist, then a progress bar that becomes a
/// scrubber while the wheel is turning.
struct NowPlayingView: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: AppModel

    private var player: PlaybackEngine { model.player }
    private var spotify: SpotifyManager { model.spotifyManager }
    private var usesSpotify: Bool { model.usesSpotifyPlayback }
    private var title: String {
        usesSpotify ? (spotify.title.isEmpty ? "Waiting for Spotify…" : spotify.title)
            : (player.currentTrack?.title ?? "Not Playing")
    }
    private var artist: String {
        usesSpotify ? spotify.artist : (player.currentTrack?.artist ?? "")
    }
    private var playbackError: String? {
        usesSpotify || !player.hasTrack ? spotify.errorMessage : player.errorMessage
    }

    private var trackIdentity: String? {
        usesSpotify ? spotify.trackURI : player.currentTrack?.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Takes whatever height is left over, so the artwork is as large as fits.
            ZStack {
                Artwork(image: usesSpotify ? spotify.artwork : player.artwork)
                    .id(trackIdentity)
                    .transition(.opacity)
            }
            .accessibilityLabel("Cover art")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeOut(duration: reduceMotion ? 0.1 : 0.2), value: trackIdentity)

            PlaybackMetadata(
                title: title, artist: artist,
                isPlaying: usesSpotify ? !spotify.isPaused : player.isPlaying,
                shuffled: model.listeningQueue != nil ? model.settings.shuffle
                    : (usesSpotify ? spotify.isShuffling : player.queue.isShuffled),
                repeatMode: model.listeningQueue != nil ? model.settings.repeatMode
                    : (usesSpotify ? spotify.repeatMode : player.queue.repeatMode))


            VStack(alignment: .leading, spacing: 6) {
                if let error = playbackError {
                    Text(error)
                        .font(.system(size: 13))
                        .foregroundStyle(theme.secondary)
                }
                if usesSpotify {
                    Text("Spotify")
                        .font(.caption)
                        .foregroundStyle(theme.secondary)
                } else if !player.hasTrack {
                    Text("Connect to Spotify in Settings or choose a song from Music.")
                        .font(.caption)
                        .foregroundStyle(theme.secondary)
                }
                bottomBar
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var bottomBar: some View {
        if usesSpotify {
            SpotifyTimeBar(spotify: spotify, isSeeking: model.seekingDirection != nil)
        } else if let scrub = model.scrubPosition {
            TimeBar(position: scrub, duration: player.duration, scrubbing: true)
        } else {
            TimeBar(position: player.currentTime, duration: player.duration, scrubbing: model.seekingDirection != nil)
        }
    }
}

// Keep frequent progress updates separate from the artwork and metadata.
private struct SpotifyTimeBar: View {
    let spotify: SpotifyManager
    let isSeeking: Bool

    var body: some View {
        TimeBar(position: spotify.currentTime, duration: spotify.duration, scrubbing: isSeeking)
    }
}

/// Square cover art, sized to fit the space it's given and centered in it.
private struct Artwork: View {
    @Environment(\.theme) private var theme
    let image: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 64, weight: .light))
                        .foregroundStyle(theme.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(theme.track)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Progress bar, or a scrubber with a round playhead while scrubbing.
private struct TimeBar: View {
    @Environment(\.theme) private var theme
    let position: Double
    let duration: Double
    let scrubbing: Bool

    var body: some View {
        let fraction = duration > 0 ? min(max(position / duration, 0), 1) : 0
        VStack(spacing: 6) {
            GeometryReader { geo in
                let x = geo.size.width * fraction
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.track).frame(height: 4)
                    Capsule().fill(scrubbing ? theme.secondary : theme.accent).frame(width: x, height: 4)
                    if scrubbing {
                        Circle()
                            .fill(theme.accent)
                            .frame(width: 12, height: 12)
                            .position(x: x, y: geo.size.height / 2)
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 14)
            HStack {
                Text(Self.format(position))
                Spacer()
                if scrubbing {
                    Text("SCRUB").tracking(1).foregroundStyle(theme.accent)
                    Spacer()
                }
                Text("-" + Self.format(max(duration - position, 0)))
            }
            .font(theme.monoFont)
            .foregroundStyle(theme.secondary)
        }
    }

    static func format(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let s = Int(seconds.rounded(.down))
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }
}

private struct PlaybackMetadata: View {
    @Environment(\.theme) private var theme
    let title: String
    let artist: String
    let isPlaying: Bool
    let shuffled: Bool
    let repeatMode: RepeatMode

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(theme.primary)
                Text(verbatim: artist)
                    .font(.system(size: 15))
                    .foregroundStyle(theme.secondary)
            }
            .lineLimit(1)
            .contentTransition(.opacity)
            .animation(.easeOut(duration: 0.18), value: title)
            .animation(.easeOut(duration: 0.18), value: artist)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                if shuffled {
                    Image(systemName: "shuffle").accessibilityLabel("Shuffle on")
                }
                if repeatMode != .off {
                    Image(systemName: repeatMode == .one ? "repeat.1" : "repeat")
                        .accessibilityLabel(repeatMode == .one ? "Repeat one" : "Repeat all")
                }
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .accessibilityLabel(isPlaying ? "Playing" : "Paused")
                    .contentTransition(.opacity)
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(theme.accent)
            .animation(.easeOut(duration: 0.15), value: isPlaying)
            .animation(.easeOut(duration: 0.15), value: shuffled)
            .animation(.easeOut(duration: 0.15), value: repeatMode)
        }
    }
}
