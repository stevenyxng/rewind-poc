import AVFAudio
import SwiftUI

/// Screen transitions and feedback stay inside the display's clipped bounds.
struct DisplayView: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: AppModel

    var body: some View {
        ZStack {
            DisplayScreen(model: model, frame: model.navigator.current, items: model.navigator.items)
                .id(model.navigator.screen)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .move(edge: model.navigator.isNavigatingBack ? .leading : .trailing),
                    removal: .move(edge: model.navigator.isNavigatingBack ? .trailing : .leading)))
        }
        .animation(.easeOut(duration: reduceMotion ? 0.1 : 0.22), value: model.navigator.screen)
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
        .overlay(alignment: .top) {
            VStack(spacing: 6) {
                DisplayStatusFeedback(model: model)
                VolumeFeedbackView()
            }
            .padding(.top, 8)
            .padding(.horizontal, 8)
            .allowsHitTesting(false)
        }
        .overlay(alignment: .bottom) {
            if let message = model.message {
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.selectionText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(theme.primary))
                    .padding(.horizontal, 8)
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.message)
    }
}

/// Capture menu values so an outgoing screen retains its own rows during a transition.
private struct DisplayScreen: View {
    let model: AppModel
    let frame: MenuNavigator.Frame
    let items: [MenuItem]

    var body: some View {
        switch frame.screen {
        case .nowPlaying:
            NowPlayingView(model: model)
        case .hapticsLab:
            HapticsLabView(model: model)
        default:
            MenuListView(navigator: model.navigator, playingID: model.player.currentTrack?.id,
                         displayedFrame: frame, displayedItems: items)
        }
    }
}

private struct DisplayOperation: Equatable {
    let key: String
    let loading: Bool
    let message: String
    var error: String? = nil

    static func library(_ state: SpotifyLibraryState, key: String, name: String) -> Self? {
        switch state {
        case .loading: Self(key: key, loading: true, message: "Loading " + name + "…")
        case .ready: Self(key: key, loading: false, message: name + " updated")
        case .failed(let error): Self(key: key, loading: false, message: "", error: error)
        case .disconnected: nil
        }
    }

    static func contents(_ contents: SpotifySearchContents?, key: String) -> Self {
        Self(key: key, loading: contents?.isLoading ?? true,
             message: contents?.isLoading ?? true ? "Loading songs…" : "Songs loaded",
             error: contents?.error)
    }
}

private struct PlaybackFeedbackState: Equatable {
    let trackID: String?
    let playing: Bool
    let error: String?
}

private struct DisplayStatusFeedback: View {
    @Environment(\.theme) private var theme
    let model: AppModel

    private var playback: PlaybackFeedbackState {
        if model.usesSpotifyPlayback {
            return PlaybackFeedbackState(trackID: model.spotifyManager.trackURI,
                                         playing: !model.spotifyManager.isPaused,
                                         error: model.spotifyManager.errorMessage)
        }
        return PlaybackFeedbackState(trackID: model.player.currentTrack?.id,
                                     playing: model.player.isPlaying, error: model.player.errorMessage)
    }

    private var operation: DisplayOperation? {
        let library = model.spotifyManager.library
        if model.spotifyManager.isAuthorizingLibrary {
            return DisplayOperation(key: "spotify", loading: true, message: "Connecting to Spotify…")
        }
        if library.state == .loading {
            return DisplayOperation.library(library.state, key: "spotify", name: "Spotify library")
        }
        if model.isPreparingShuffle {
            return DisplayOperation(key: "shuffle", loading: true, message: "Preparing shuffle…")
        }
        switch model.navigator.screen {
        case .spotify, .spotifyPlaylists:
            return DisplayOperation.library(library.state, key: "spotify", name: "Spotify library")
        case .spotifyPlaylist(let id):
            return DisplayOperation.library(library.playlistContents[id]?.state ?? .loading,
                                            key: "playlist:" + id, name: "Playlist")
        case .spotifySearch, .spotifySearchSongs, .spotifySearchArtists, .spotifySearchAlbums:
            let results = library.searchResults
            guard !results.term.isEmpty else { return nil }
            return DisplayOperation(key: "spotifySearch:" + results.term, loading: results.isLoading,
                                    message: results.isLoading ? "Searching Spotify…" : "Search complete",
                                    error: results.error)
        case .spotifySearchArtistSongs(let id):
            return DisplayOperation.contents(library.artistSongs[id], key: "artistSongs:" + id)
        case .spotifySearchArtistAlbums(let id):
            return DisplayOperation.contents(library.artistAlbums[id], key: "artistAlbums:" + id)
        case .spotifySearchAlbum(let id):
            return DisplayOperation.contents(library.albumSongs[id], key: "album:" + id)
        case .cloud:
            switch model.cloud.state {
            case .loading, .idle:
                return DisplayOperation(key: "cloud", loading: true, message: "Refreshing cloud library…")
            case .ready:
                return DisplayOperation(key: "cloud", loading: false, message: "Cloud library updated")
            case .failed(let error):
                return DisplayOperation(key: "cloud", loading: false, message: "", error: error)
            case .notConfigured: return nil
            }
        case .appleMusic, .appleMusicSongs, .appleMusicArtists, .appleMusicAlbums:
            switch model.appleMusic.status {
            case .checking:
                return DisplayOperation(key: "appleMusic", loading: true, message: "Connecting to Apple Music…")
            case .ready:
                let results = model.appleMusic.results
                return DisplayOperation(key: results.term.isEmpty ? "appleMusic" : "appleSearch:" + results.term,
                                        loading: results.isLoading,
                                        message: results.isLoading ? "Searching Apple Music…" : (results.term.isEmpty ? "Connected to Apple Music" : "Search complete"),
                                        error: results.error)
            case .denied, .restricted:
                return DisplayOperation(key: "appleMusic", loading: false, message: "",
                                        error: "Allow Apple Music access in Settings to try again.")
            case .noSubscription:
                return DisplayOperation(key: "appleMusic", loading: false, message: "", error: "An Apple Music subscription is required.")
            case .failed(let error):
                return DisplayOperation(key: "appleMusic", loading: false, message: "", error: error)
            case .notDetermined: return nil
            }
        case .appleMusicCollection(let collection):
            switch model.appleMusic.collections[collection.id] {
            case .loading?, nil:
                return DisplayOperation(key: collection.id, loading: true, message: "Loading songs…")
            case .loaded?:
                return DisplayOperation(key: collection.id, loading: false, message: "Songs loaded")
            case .failed(let error)?:
                return DisplayOperation(key: collection.id, loading: false, message: "", error: error)
            }
        default: return nil
        }
    }

    var body: some View {
        VStack {
            if let direction = model.seekingDirection {
                Label(direction == .forward ? "Fast-forwarding" : "Rewinding",
                      systemImage: direction == .forward ? "forward.fill" : "backward.fill")
            } else if let operation, operation.loading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(theme.selectionText)
                    Text(operation.message)
                }
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(theme.selectionText)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background {
            if model.seekingDirection != nil || operation?.loading == true {
                Capsule().fill(theme.primary)
            }
        }
        .onChange(of: playback) { old, new in
            guard new.trackID != nil, new.error == nil, old.playing != new.playing else { return }
            if new.playing { model.show("Playing", duration: 1) }
            else if old.trackID == new.trackID { model.show("Paused", duration: 1) }
        }
        .onChange(of: operation) { old, new in
            guard let old, let new, old.key == new.key, old.loading, !new.loading else { return }
            let error = new.error ?? (new.key == "spotify" ? model.spotifyManager.errorMessage : nil)
            model.show(error ?? new.message, duration: error == nil ? 1.5 : 4)
        }
    }
}

/// KVO is the documented way to observe system volume; the observation is scoped to
/// the visible display and does not activate or reconfigure the audio session.
private struct VolumeFeedbackView: View {
    @Environment(\.theme) private var theme
    @State private var volume: Float = 0
    @State private var visible = false
    @State private var revision = 0
    @State private var observation: NSKeyValueObservation?
    @State private var active = false

    var body: some View {
        VStack {
            if visible {
                HStack(spacing: 8) {
                    Image(systemName: volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    ProgressView(value: Double(volume))
                        .frame(width: 80)
                        .tint(theme.selectionText)
                    Text("\(Int((volume * 100).rounded()))%")
                        .monospacedDigit()
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(theme.selectionText)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(theme.primary))
                .transition(.opacity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Volume")
                .accessibilityValue("\(Int((volume * 100).rounded())) percent")
            }
        }
        .animation(.easeOut(duration: 0.15), value: visible)
        .onAppear {
            active = true
            let session = AVAudioSession.sharedInstance()
            volume = session.outputVolume
            observation = session.observe(\.outputVolume, options: [.new]) { _, change in
                guard let value = change.newValue else { return }
                Task { @MainActor in
                    guard active, volume != value else { return }
                    volume = value
                    visible = true
                    revision &+= 1
                }
            }
        }
        .onDisappear {
            active = false
            observation?.invalidate()
            observation = nil
            visible = false
        }
        .task(id: revision) {
            guard visible else { return }
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            visible = false
        }
    }
}
