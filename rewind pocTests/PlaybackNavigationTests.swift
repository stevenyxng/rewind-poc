import Testing
@testable import rewind_poc

@MainActor
struct PlaybackNavigationTests {
    private func navigator() -> MenuNavigator {
        MenuNavigator { MenuBuilder.items(for: $0, context: MenuContext()) }
    }

    @Test func availableTrackAppearsWithoutSelectingMenuItem() {
        let nav = navigator()
        nav.presentPlaybackIfPreferred(hasTrack: false)
        #expect(nav.screen == .main)
        nav.presentPlaybackIfPreferred(hasTrack: true)
        #expect(nav.screen == .nowPlaying)
        nav.presentPlaybackIfPreferred(hasTrack: true)
        #expect(nav.stack.count == 2)
    }

    @Test func revealingMenuKeepsSelectionAndAllowsScrolling() {
        let nav = navigator()
        nav.push(.music)
        _ = nav.move(.forward)
        _ = nav.move(.forward)
        nav.showNowPlaying()
        nav.revealPreviousMenu()
        #expect(nav.screen == .music)
        #expect(nav.current.selected == 2)
        #expect(nav.move(.forward) == .moved)
        #expect(nav.selectedItem?.title == "Local Files")
    }

    @Test func playbackUpdatesDoNotInterruptBrowsing() {
        let nav = navigator()
        nav.showNowPlaying()
        nav.revealPreviousMenu()
        nav.select()
        #expect(nav.screen == .music)
        nav.presentPlaybackIfPreferred(hasTrack: false)
        nav.presentPlaybackIfPreferred(hasTrack: true)
        #expect(nav.screen == .music)
    }

    @Test func returningToAppPrefersPlaybackAgain() {
        let nav = navigator()
        nav.showNowPlaying()
        nav.revealPreviousMenu()
        nav.push(.settings)
        nav.preferPlayback(hasTrack: true)
        #expect(nav.screen == .nowPlaying)
        nav.revealPreviousMenu()
        #expect(nav.screen == .settings)
        nav.preferPlayback(hasTrack: false)
        #expect(nav.screen == .settings)
        nav.presentPlaybackIfPreferred(hasTrack: true)
        #expect(nav.screen == .nowPlaying)
    }
}
