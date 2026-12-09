import Foundation
import UIKit

/// Wires the pieces together: turns wheel events into navigation, playback and haptics.
@Observable
final class AppModel {
    let settings: AppSettings
    let haptics: HapticsEngine
    let player: PlaybackEngine
    let library: LocalLibrary
    let cloud: any CloudMusicSource
    let appleMusic: AppleMusicService
    let navigator = MenuNavigator()
    let tutorial = Tutorial()
    let spotifyManager = SpotifyManager()

    /// Playhead while scrubbing (the player's own time lags behind seeks); nil once the wheel settles.
    private(set) var scrubPosition: Double?
    private(set) var seekingDirection: TickDirection?
    /// Transient status line ("Imported 3 songs").
    private(set) var message: String?
    private(set) var isPreparingShuffle = false
    private(set) var listeningQueue: ListeningQueue?
    @ObservationIgnored private var selectionTask: Task<Void, Never>?
    var showingImporter = false
    /// The Apple Music search box (the wheel can't type).
    var showingAppleMusicSearch = false
    var appleMusicSearchText = ""
    var showingSpotifySearch = false
    var spotifySearchText = ""

    /// Haptics Lab: a strip of test detents to spin through.
    static let labDetentCount = 24
    private(set) var labDetent = 0

    /// A/B variant for this launch, from the user id and `config/app` `rolloutB`. B sees app-open ads.
    private(set) var variant = Experiment.defaultVariant
    /// Operator flags from the ops dashboard; updated live.
    private(set) var flags = AppFlags.defaults
    /// The UI waits for this so a fresh install never shows one variant and then switches.
    private(set) var variantReady = false

    @ObservationIgnored let clickSound = ClickSound()
    @ObservationIgnored var clock: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    @ObservationIgnored private var scrubSettleTask: Task<Void, Never>?
    @ObservationIgnored private var messageTask: Task<Void, Never>?

    /// Wheel engagement since the app last came to the foreground.
    @ObservationIgnored private(set) var usage = UsageSession(startedAt: ProcessInfo.processInfo.systemUptime)
    /// Analytics sink; a no-op unless Firebase is configured.
    @ObservationIgnored var logEvent: (String, [String: Any]) -> Void = { _, _ in }
    /// Fetches this launch's flags and variant; returns the defaults unless Firebase is configured.
    @ObservationIgnored var fetchConfig: () async -> (flags: AppFlags, variant: String) = {
        (AppFlags.defaults, Experiment.defaultVariant)
    }
    /// Subscribes to live flag changes; a no-op unless Firebase is configured.
    @ObservationIgnored var listenFlags: (@escaping @MainActor (AppFlags) -> Void) -> Void = { _ in }
    /// Reports (active, screen) to the dashboard's live view; a no-op unless Firebase is configured.
    @ObservationIgnored var reportPresence: (Bool, String) -> Void = { _, _ in }
    @ObservationIgnored private var heartbeatTask: Task<Void, Never>?

    init(settings: AppSettings, haptics: HapticsEngine, player: PlaybackEngine,
         library: LocalLibrary, cloud: any CloudMusicSource, appleMusic: AppleMusicService = AppleMusicService()) {
        self.settings = settings
        self.haptics = haptics
        self.player = player
        self.library = library
        self.cloud = cloud
        self.appleMusic = appleMusic

        haptics.isEnabled = settings.haptics
        clickSound.isEnabled = settings.clickSound
        navigator.itemsProvider = { [unowned self] screen in
            MenuBuilder.items(for: screen, context: menuContext)
        }
        player.urlResolver = { [unowned self] track in try await playableURL(for: track) }
        spotifyManager.onManagedTrackEnded = { [weak self] in self?.advanceListeningQueue() }
        spotifyManager.onManagedPlaybackReplaced = { [weak self] in self?.clearListeningQueue() }
        spotifyManager.onError = { [weak self] message in self?.show(message) }
        spotifyManager.library.onChange = { [weak self] in self?.navigator.clampCurrent() }
        tutorial.onFinish = { [unowned self] in
            settings.tutorialSeen = true
            presentDefaultPlayback()
        }
        player.appleMusic = appleMusic
    }

    /// Production wiring. Firebase is only touched if GoogleService-Info.plist is bundled.
    static func live() -> AppModel {
        let firebase = FirebaseCloudSource.configureIfPossible()
        let cloud: any CloudMusicSource = firebase ? FirebaseCloudSource() : UnconfiguredCloudSource()
        let model = AppModel(settings: AppSettings(), haptics: HapticsEngine(), player: PlaybackEngine(),
                             library: LocalLibrary(), cloud: cloud)
        if firebase {
            model.logEvent = { [unowned model] name, parameters in
                Experiment.log(name, parameters)
                Experiment.upload(parameters, variant: model.variant)
            }
            model.fetchConfig = Experiment.loadConfig
            model.listenFlags = Experiment.listenFlags
            model.reportPresence = { [unowned model] active, screen in
                Experiment.setPresence(active: active, screen: screen, variant: model.variant)
            }
        }
        return model
    }

    /// Runs before the UI (and any ad) is shown, so a fresh install never switches variant.
    func applyConfig() async {
        (flags, variant) = await fetchConfig()
        #if DEBUG
        // `-variant B` forces a UI variant locally, without Firestore.
        if let forced = UserDefaults.standard.string(forKey: "variant") { variant = forced }
        #endif
        variantReady = true
        listenFlags { [weak self] in self?.flags = $0 }
        reportPresence(true, screenName)
    }

    /// App-open ads: variant B only, and only while the operator kill switch is on.
    var adsShown: Bool { flags.adsEnabled && variant == VariantBucket.b }

    func start() async {
        await library.reconcile()
        navigator.clampCurrent()
        appleMusic.start()
        if !settings.tutorialSeen { startTutorial() }
        #if DEBUG
        // `-showTutorial YES` replays the walkthrough on every launch.
        if UserDefaults.standard.bool(forKey: "showTutorial") { startTutorial() }
        // Screenshot/debug hook: launch with `-demoNowPlaying YES` to start the first song.
        if UserDefaults.standard.bool(forKey: "demoNowPlaying"), !menuContext.allTracks.isEmpty {
            perform(.play(menuContext.allTracks, index: 0))
        }
        // `-demoHapticsLab YES` opens Settings > Haptics Lab.
        if UserDefaults.standard.bool(forKey: "demoHapticsLab") {
            navigator.push(.settings)
            navigator.push(.hapticsLab)
        }
        #endif
        async let spotifyRefresh: Void = spotifyManager.library.refresh()
        await cloud.refresh()
        await spotifyRefresh
    }

    var hasNowPlaying: Bool {
        player.hasTrack || (usesSpotifyPlayback && spotifyManager.trackURI != nil)
    }

    func presentDefaultPlayback() {
        guard !tutorial.isActive, !showingImporter else { return }
        navigator.presentPlaybackIfPreferred(hasTrack: hasNowPlaying)
    }

    func becameActive() {
        guard !tutorial.isActive, !showingImporter else { return }
        navigator.preferPlayback(hasTrack: hasNowPlaying)
    }

    var menuContext: MenuContext {
        MenuContext(localTracks: library.tracks,
                    cloudTracks: cloud.tracks,
                    cloudState: cloud.state,
                    appleMusicStatus: appleMusic.status,
                    appleMusicSearch: appleMusic.results,
                    appleMusicCollections: appleMusic.collections,
                    spotify: spotifyManager.library.snapshot,
                    spotifyState: spotifyManager.library.state,
                    spotifyLinked: spotifyManager.isLinked,
                    spotifyPlaylistContents: spotifyManager.library.playlistContents,
                    spotifySearch: spotifyManager.library.searchResults,
                    spotifyArtistSongs: spotifyManager.library.artistSongs,
                    spotifyArtistAlbums: spotifyManager.library.artistAlbums,
                    spotifyAlbumSongs: spotifyManager.library.albumSongs,
                    hasNowPlaying: hasNowPlaying,
                    clickSound: settings.clickSound,
                    haptics: settings.haptics,
                    shuffle: usesSpotifyPlayback && listeningQueue == nil ? spotifyManager.isShuffling : settings.shuffle,
                    repeatMode: usesSpotifyPlayback && listeningQueue == nil ? spotifyManager.repeatMode : settings.repeatMode,
                    appearance: settings.appearance,
                    theme: settings.theme,
                    version: Self.version)
    }


    // MARK: Wheel events

    func handle(_ event: WheelEvent) {
        if tutorial.handle(event) { return }
        switch event {
        case .touchDown(let button):
            haptics.prepare()
            // The center button clicks on press-down (it can't become a spin). Ring buttons
            // click on release, once we know the touch wasn't the start of a spin.
            if button == .center { buttonClick(.center) }
        case .rotationBegan:
            usage.record(.spin)
        case .rotation, .rotationEnded:
            break                       // only whole detents (ticks) matter
        case .tick(let direction, let rate):
            tick(direction, rate: rate)
        case .press(let button):
            press(button)
        case .holdBegan(let button):
            seekingDirection = hasNowPlaying ? (button == .next ? .forward : .backward) : nil
            buttonClick(button)
            if usesSpotifyPlayback {
                spotifyManager.beginFastSeek(forward: button == .next)
            } else {
                player.beginFastSeek(forward: button == .next)
            }
        case .holdEnded:
            seekingDirection = nil
            spotifyManager.endFastSeek()
            player.endFastSeek()
        }
    }

    private func tick(_ direction: TickDirection, rate: Double) {
        switch navigator.screen {
        case .nowPlaying:
            endScrub()
            navigator.revealPreviousMenu()
            haptics.detent()
            clickSound.play()
        case .hapticsLab:
            let target = labDetent + direction.sign
            if (0..<Self.labDetentCount).contains(target) {
                labDetent = target
                haptics.detent()
                clickSound.play()
                usage.record(.detentTick, rate: rate)
            }
        default:
            // At either end of a list the wheel just stops: no haptic, no wrap-around.
            if navigator.move(direction) == .moved {
                haptics.detent()
                clickSound.play()
                usage.record(.detentTick, rate: rate)
            }
        }
    }

    private func scrubTick(_ direction: TickDirection, rate: Double) {
        guard !usesSpotifyPlayback else { return }
        scheduleScrubSettle()
        guard player.hasTrack, player.duration > 0 else { return }
        let from = scrubPosition ?? player.currentTime
        let (position, feedback) = Scrubber.step(from: from, direction, rate: rate,
                                                 duration: player.duration, spacing: haptics.tuning[.scrubSpacing])
        guard position != from else { return }      // already at the start or end
        scrubPosition = position
        player.seek(to: position)
        switch feedback {
        case .none: break
        case .tick: haptics.scrubTick(rate: rate); clickSound.play(); usage.record(.scrubTick, rate: rate)
        case .mark: haptics.scrubMark(); clickSound.play(); usage.record(.scrubMark, rate: rate)
        case .wall: break               // arrived at the start or end
        }
    }

    /// Button feedback: haptic plus the click sound (when it's on).
    private func buttonClick(_ button: WheelButton) {
        haptics.button(button)
        clickSound.play()
        usage.record(.buttonPress)
    }

    private func press(_ button: WheelButton) {
        seekingDirection = nil
        if button != .center { buttonClick(button) }
        switch button {
        case .menu:
            if navigator.screen == .nowPlaying {
                endScrub()
                navigator.revealPreviousMenu()
            } else if navigator.screen == .main, hasNowPlaying {
                openNowPlaying()
            } else {
                navigator.back()
            }
        case .center:
            centerPressed()
        case .playPause:
            if usesSpotifyPlayback { spotifyManager.perform(.togglePlayPause) }
            else { player.togglePlayPause() }
        case .next:
            if listeningQueue != nil { advanceListeningQueue(manual: true); return }
            if usesSpotifyPlayback { spotifyManager.perform(.next) }
            else { player.nextTrack() }
        case .previous:
            if listeningQueue != nil {
                selectionTask?.cancel()
                selectionTask = Task {
                    if case .spotify = listeningQueue?.current {
                        guard await spotifyManager.permitsListNavigation(.previous), !Task.isCancelled else { return }
                    }
                    _ = listeningQueue?.previous()
                    await playListeningTrack()
                }
                return
            }
            if usesSpotifyPlayback { spotifyManager.perform(.previous) }
            else { player.previousTrack() }
        }
    }

    private func centerPressed() {
        switch navigator.screen {
        case .nowPlaying:
            if usesSpotifyPlayback { spotifyManager.perform(.togglePlayPause) }
            else { player.togglePlayPause() }
        case .hapticsLab:
            break
        default:
            perform(navigator.select())
        }
    }

    // MARK: Usage

    func sceneBecameActive() {
        usage = UsageSession(startedAt: clock())
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                reportPresence(true, screenName)
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    func sceneEnteredBackground() {
        heartbeatTask?.cancel()
        reportPresence(false, screenName)
        guard !usage.isEmpty else { return }
        logEvent("wheel_session", usage.summary(now: clock()))
        usage = UsageSession(startedAt: clock())
    }

    /// Screen case name without its payload (no artist or playlist names leave the device).
    private var screenName: String {
        String(String(describing: navigator.screen).prefix { $0 != "(" })
    }

    // MARK: Actions

    func perform(_ action: MenuAction) {
        switch action {
        case .push(let screen):
            if screen == .nowPlaying { endScrub() }
            if case .spotifyPlaylist(let id) = screen {
                Task { await spotifyManager.library.loadPlaylist(id: id) }
            }
        case .play:
            selectListeningList(action)
        case .shuffleAll:
            guard !isPreparingShuffle else { return }
            selectionTask?.cancel()
            selectionTask = Task { await shuffleFromAllSources() }
        case .toggle(let toggle):
            apply(toggle)
        case .importFiles:
            showingImporter = true
        case .delete(let id):
            delete(id)
        case .back:
            navigator.back()
        case .refreshCloud:
            Task { await cloud.refresh() }
        case .playSpotify:
            selectListeningList(action)
        case .refreshSpotifyPlaylist(let id):
            Task { await spotifyManager.library.loadPlaylist(id: id) }
        case .refreshSpotify:
            Task { await spotifyManager.library.refresh() }
        case .searchSpotify:
            spotifyManager.library.clearSearch()
            spotifySearchText = ""
            showingSpotifySearch = true
        case .loadMoreSpotifySearch(let kind):
            Task { await spotifyManager.library.loadMoreSearch(kind) }
        case .openSpotifyArtistSongs(let id):
            navigator.push(.spotifySearchArtistSongs(id))
            Task { await spotifyManager.library.loadArtistSongs(id: id) }
        case .loadMoreSpotifyArtistSongs(let id):
            Task { await spotifyManager.library.loadArtistSongs(id: id, more: true) }
        case .openSpotifyArtistAlbums(let id):
            navigator.push(.spotifySearchArtistAlbums(id))
            Task { await spotifyManager.library.loadArtistAlbums(id: id) }
        case .loadMoreSpotifyArtistAlbums(let id):
            Task { await spotifyManager.library.loadArtistAlbums(id: id, more: true) }
        case .openSpotifySearchAlbum(let id):
            navigator.push(.spotifySearchAlbum(id))
            Task { await spotifyManager.library.loadAlbumSongs(id: id) }
        case .loadMoreSpotifyAlbumSongs(let id):
            Task { await spotifyManager.library.loadAlbumSongs(id: id, more: true) }
        case .disconnectSpotify:
            selectionTask?.cancel()
            clearListeningQueue()
            if spotifyManager.disconnect() {
                navigator.removeScreens {
                    switch $0 {
                    case .spotifyArtist, .spotifyAlbum, .spotifyPlaylist: return true
                    case .nowPlaying: return !player.hasTrack
                    default: return false
                    }
                }
                navigator.clampCurrent()
                show("Disconnected from Spotify")
            }
        case .connectSpotify:
            Task {
                await spotifyManager.connectLibraryAndPlayback()
            }
        case .startTutorial:
            startTutorial()
        case .connectAppleMusic:
            Task {
                await appleMusic.connect()
                navigator.clampCurrent()
            }
        case .searchAppleMusic:
            showingAppleMusicSearch = true
        case .openAppleMusicSettings:
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        case .openAppleMusicCollection(let collection):
            appleMusic.loadCollection(collection)
            if navigator.screen != .appleMusicCollection(collection) {
                navigator.push(.appleMusicCollection(collection))
            }
        case .none:
            break
        }
    }

    /// Runs the search typed into the search box; results replace the rows under "Search…".
    func searchAppleMusic() {
        appleMusic.search(appleMusicSearchText)
        navigator.clampCurrent()
    }

    func searchSpotify() {
        let term = spotifySearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        if navigator.screen != .spotifySearch { navigator.push(.spotifySearch) }
        Task { await spotifyManager.library.search(term) }
    }

    private func apply(_ toggle: SettingToggle) {
        switch toggle {
        case .appearance:
            settings.appearance = settings.appearance.next
        case .theme:
            settings.theme = settings.theme.next
        case .clickSound:
            settings.clickSound.toggle()
            clickSound.isEnabled = settings.clickSound
        case .haptics:
            settings.haptics.toggle()
            haptics.isEnabled = settings.haptics
        case .shuffle:
            if listeningQueue != nil { settings.shuffle.toggle(); return }
            if usesSpotifyPlayback {
                spotifyManager.perform(.shuffle)
            } else {
                settings.shuffle.toggle()
                player.setShuffle(settings.shuffle)
            }
        case .repeatMode:
            if listeningQueue != nil { settings.repeatMode = settings.repeatMode.next; return }
            if usesSpotifyPlayback {
                spotifyManager.perform(.repeatMode)
            } else {
                settings.repeatMode = settings.repeatMode.next
                player.setRepeat(settings.repeatMode)
            }
        }
    }

    /// Starts the walkthrough from the main menu, where every step makes sense.
    func startTutorial() {
        navigator.pop(to: .main)
        tutorial.start()
    }

    private func openNowPlaying() {
        endScrub()
        navigator.showNowPlaying()
    }

    private func endScrub() {
        scrubPosition = nil
        scrubSettleTask?.cancel()
    }

    private func delete(_ id: Track.ID) {
        if player.currentTrack?.id == id {
            player.stop()
            navigator.removeScreens { $0 == .nowPlaying }
        }
        do {
            try library.delete(id)
            show("Deleted")
        } catch {
            show("Couldn't delete: \(error.localizedDescription)")
        }
        navigator.removeScreens { $0 == .localTrack(id) || $0 == .confirmDelete(id) }
    }

    func handleImport(_ result: Result<[URL], any Error>) {
        switch result {
        case .success(let urls):
            Task {
                let r = await library.importFiles(urls)
                navigator.clampCurrent()
                var text = "Imported \(r.imported) song\(r.imported == 1 ? "" : "s")"
                if !r.failed.isEmpty { text += ", \(r.failed.count) failed" }
                show(text)
            }
        case .failure(let error):
            show("Import failed: \(error.localizedDescription)")
        }
    }

    private func shuffleFromAllSources() async {
        isPreparingShuffle = true
        defer { isPreparingShuffle = false }
        var spotifySongs: [SpotifyLibrarySong] = []
        do {
            let result = try await spotifyManager.library.songsForShuffle()
            spotifySongs = result.songs
            if result.skippedPlaylists > 0 { show("Some Spotify playlists couldn't be loaded.") }
        } catch is CancellationError {
            return
        } catch {
            show("Couldn't load Spotify songs for shuffle.")
        }
        guard !Task.isCancelled else { return }
        let songs = ShufflePool.songs(local: menuContext.allTracks, spotify: spotifySongs)
        guard !songs.isEmpty else {
            haptics.bump()
            usage.record(.bump)
            show("No songs available to shuffle.")
            return
        }
        settings.shuffle = true
        listeningQueue = ListeningQueue(songs: songs, index: Int.random(in: songs.indices))
        await playListeningTrack()
        if !Task.isCancelled { openNowPlaying() }
    }

    var usesSpotifyPlayback: Bool {
        if case .local = listeningQueue?.current { return false }
        if case .spotify = listeningQueue?.current { return true }
        return !player.hasTrack && spotifyManager.isConnected
    }

    private func clearListeningQueue() {
        listeningQueue = nil
        player.onTrackEnded = nil
        spotifyManager.endManagedPlayback()
    }

    private func selectListeningList(_ action: MenuAction) {
        let screen = navigator.screen
        let row = navigator.current.selected
        player.onTrackEnded = nil
        selectionTask?.cancel()
        spotifyManager.endManagedPlayback()
        selectionTask = Task {
            if case .spotifyPlaylist(let id) = screen,
               spotifyManager.library.playlistContents[id]?.state != .ready {
                await spotifyManager.library.loadPlaylist(id: id)
            }
            guard !Task.isCancelled else { return }
            let rows = MenuBuilder.playbackRows(for: screen, context: menuContext)
            var songs = rows.map(\.song)
            var index = rows.firstIndex(where: { $0.row == row }) ?? 0
            if songs.isEmpty, case .play(let tracks, let selected) = action {
                songs = tracks.map(ShuffleSong.local)
                index = selected
            }
            guard songs.indices.contains(index) else {
                show("No playable songs in this list.")
                return
            }
            listeningQueue = ListeningQueue(songs: songs, index: index)
            await playListeningTrack()
            if !Task.isCancelled { openNowPlaying() }
        }
    }

    private func playListeningTrack(spotifyAlreadyPlaying: Bool = false) async {
        guard !Task.isCancelled, let song = listeningQueue?.current else { return }
        spotifyManager.endManagedPlayback()
        switch song {
        case .local(let track):
            guard await spotifyManager.yieldToLocalPlayback(), !Task.isCancelled else { return }
            player.stop()
            player.onTrackEnded = { [weak self] in self?.advanceListeningQueue() }
            player.play([track], startAt: 0, shuffled: false, repeatMode: .off)
        case .spotify(let track):
            player.onTrackEnded = nil
            player.stop()
            guard await spotifyManager.playListTrack(uri: track.uri, alreadyPlaying: spotifyAlreadyPlaying), !Task.isCancelled else {
                if !Task.isCancelled { clearListeningQueue() }
                return
            }
        }
    }

    private func advanceListeningQueue(manual: Bool = false) {
        guard listeningQueue != nil else { return }
        selectionTask?.cancel()
        selectionTask = Task {
            if manual, case .spotify = listeningQueue?.current {
                guard await spotifyManager.permitsListNavigation(.next), !Task.isCancelled else { return }
            }
            var repeatAllowed = true
            if !manual, settings.repeatMode == .one,
               case .spotify = listeningQueue?.current {
                let capability = await spotifyManager.canPlayOnDemand()
                guard !Task.isCancelled else { return }
                repeatAllowed = capability == true
                if capability == false {
                    show("Repeating this song is unavailable. This action requires a Spotify Premium account.", duration: 6)
                } else if capability == nil {
                    show("Couldn’t check Spotify playback controls. Please try again.", duration: 6)
                }
            }
            var rng = SystemRandomNumberGenerator()
            let next = listeningQueue?.advance(shuffle: settings.shuffle, repeatMode: settings.repeatMode,
                                              repeatAllowed: repeatAllowed, manual: manual, using: &rng)
            if next == nil {
                player.pause()
                await spotifyManager.pauseForListEnd()
                return
            }
            await playListeningTrack()
        }
    }

    // MARK: Helpers

    private func playableURL(for track: Track) async throws -> URL {
        switch track.source {
        case .local:
            guard let url = library.fileURL(for: track), FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
                throw URLError(.fileDoesNotExist)
            }
            return url
        case .cloud:
            return try await cloud.playableURL(for: track)
        case .appleMusic:
            throw URLError(.unsupportedURL)       // played by ApplicationMusicPlayer, never AVPlayer
        }
    }

    private func scheduleScrubSettle() {
        scrubSettleTask?.cancel()
        scrubSettleTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Scrubber.settleDelay))
            guard !Task.isCancelled else { return }
            self?.scrubPosition = nil
        }
    }

    func show(_ text: String, duration: Double = 2.5) {
        message = text
        messageTask?.cancel()
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }

    static let version: String = {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }()
}
