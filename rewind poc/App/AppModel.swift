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

    /// Playhead while scrubbing (the player's own time lags behind seeks); nil once the wheel settles.
    private(set) var scrubPosition: Double?
    /// Transient status line ("Imported 3 songs").
    private(set) var message: String?
    var showingImporter = false
    /// The Apple Music search box (the wheel can't type).
    var showingAppleMusicSearch = false
    var appleMusicSearchText = ""

    /// Haptics Lab: a strip of test detents to spin through.
    static let labDetentCount = 24
    private(set) var labDetent = 0

    /// A/B variant for this launch (Remote Config `variant`). Views switch on it, e.g. `model.variant == "B"`.
    private(set) var variant = Experiment.defaultVariant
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
    /// Fetches this launch's variant; returns the default unless Firebase is configured.
    @ObservationIgnored var fetchVariant: () async -> String = { Experiment.defaultVariant }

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
        player.appleMusic = appleMusic
        tutorial.onFinish = { [unowned self] in settings.tutorialSeen = true }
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
            model.fetchVariant = Experiment.fetchVariant
        }
        return model
    }

    func start() async {
        variant = await fetchVariant()
        #if DEBUG
        // `-variant B` forces a UI variant locally, without Remote Config.
        if let forced = UserDefaults.standard.string(forKey: "variant") { variant = forced }
        #endif
        variantReady = true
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
        await cloud.refresh()
    }

    var menuContext: MenuContext {
        MenuContext(localTracks: library.tracks,
                    cloudTracks: cloud.tracks,
                    cloudState: cloud.state,
                    appleMusicStatus: appleMusic.status,
                    appleMusicSearch: appleMusic.results,
                    appleMusicCollections: appleMusic.collections,
                    hasNowPlaying: player.hasTrack,
                    clickSound: settings.clickSound,
                    haptics: settings.haptics,
                    shuffle: settings.shuffle,
                    repeatMode: settings.repeatMode,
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
            buttonClick(button)
            player.beginFastSeek(forward: button == .next)
        case .holdEnded:
            player.endFastSeek()
        }
    }

    private func tick(_ direction: TickDirection, rate: Double) {
        switch navigator.screen {
        case .nowPlaying:
            scrubTick(direction, rate: rate)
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
        if button != .center { buttonClick(button) }
        switch button {
        case .menu:
            if navigator.screen == .nowPlaying { endScrub() }
            navigator.back()
        case .center:
            centerPressed()
        case .playPause:
            player.togglePlayPause()
        case .next:
            player.nextTrack()
        case .previous:
            player.previousTrack()
        }
    }

    private func centerPressed() {
        switch navigator.screen {
        case .nowPlaying:
            player.togglePlayPause()
        case .hapticsLab:
            break
        default:
            perform(navigator.select())
        }
    }

    // MARK: Usage

    func sceneBecameActive() {
        usage = UsageSession(startedAt: clock())
    }

    func sceneEnteredBackground() {
        guard !usage.isEmpty else { return }
        logEvent("wheel_session", usage.summary(now: clock()))
        usage = UsageSession(startedAt: clock())
    }

    // MARK: Actions

    func perform(_ action: MenuAction) {
        switch action {
        case .push(let screen):
            if screen == .nowPlaying { endScrub() }
        case .play(let tracks, let index):
            player.play(tracks, startAt: index, shuffled: settings.shuffle, repeatMode: settings.repeatMode)
            openNowPlaying()
        case .shuffleAll:
            let all = menuContext.allTracks
            guard !all.isEmpty else {
                haptics.bump()
                usage.record(.bump)
                show("No songs yet. Import some in Settings.")
                return
            }
            player.play(all, startAt: Int.random(in: all.indices), shuffled: true, repeatMode: settings.repeatMode)
            openNowPlaying()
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
            settings.shuffle.toggle()
            player.setShuffle(settings.shuffle)
        case .repeatMode:
            settings.repeatMode = settings.repeatMode.next
            player.setRepeat(settings.repeatMode)
        }
    }

    /// Starts the walkthrough from the main menu, where every step makes sense.
    func startTutorial() {
        navigator.pop(to: .main)
        tutorial.start()
    }

    private func openNowPlaying() {
        endScrub()
        navigator.removeScreens { $0 == .nowPlaying }
        navigator.push(.nowPlaying)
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

    func show(_ text: String) {
        message = text
        messageTask?.cancel()
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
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
