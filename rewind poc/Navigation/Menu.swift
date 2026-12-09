import Foundation

/// Every screen the display can show.
nonisolated enum Screen: Hashable, Sendable {
    case main
    case music, songs, artists, albums
    case spotify, spotifySongs, spotifyArtists, spotifyAlbums, spotifyPlaylists
    case spotifySearch, spotifySearchSongs, spotifySearchArtists, spotifySearchAlbums
    case spotifySearchArtist(String), spotifySearchArtistSongs(String), spotifySearchArtistAlbums(String)
    case spotifySearchAlbum(String)
    case spotifyArtist(String)
    case spotifyPlaylist(String)
    case spotifyAlbum(String)
    case artist(String)
    case artistSongs(String)
    case album(String)
    case localFiles
    case localTrack(Track.ID)
    case confirmDelete(Track.ID)
    case cloud
    case appleMusic, appleMusicSongs, appleMusicArtists, appleMusicAlbums
    case appleMusicCollection(AppleMusicCollection)
    case settings, hapticsLab, about
    case nowPlaying
}

nonisolated enum SettingToggle: Equatable, Sendable {
    case appearance, theme, clickSound, haptics, shuffle, repeatMode
}

/// What selecting a row does. `push` is handled by the navigator; everything else by `AppModel`.
nonisolated enum MenuAction: Equatable, Sendable {
    case push(Screen)
    case play([Track], index: Int)
    case shuffleAll
    case toggle(SettingToggle)
    case importFiles
    case delete(Track.ID)
    case back
    case refreshCloud
    case startTutorial
    case connectAppleMusic
    case searchAppleMusic
    case openAppleMusicSettings
    case openAppleMusicCollection(AppleMusicCollection)
    case connectSpotify
    case disconnectSpotify
    case refreshSpotify
    case refreshSpotifyPlaylist(String)
    case searchSpotify
    case loadMoreSpotifySearch(SpotifySearchKind)
    case openSpotifyArtistSongs(String)
    case loadMoreSpotifyArtistSongs(String)
    case openSpotifyArtistAlbums(String)
    case loadMoreSpotifyArtistAlbums(String)
    case openSpotifySearchAlbum(String)
    case loadMoreSpotifyAlbumSongs(String)
    case playSpotify(String)
    case none
}

nonisolated struct MenuItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    var detail: String?
    let action: MenuAction
    /// Second line under the title (Apple Music rows: artist).
    var subtitle: String? = nil
    /// Small cover art at the start of the row (Apple Music rows).
    var artworkURL: URL? = nil
    var isLoading = false

    var showsChevron: Bool {
        switch action {
        case .push, .openAppleMusicCollection, .openSpotifyArtistSongs, .openSpotifyArtistAlbums, .openSpotifySearchAlbum: true
        default: false
        }
    }
}

/// Everything the menus need to know about the rest of the app, as a plain snapshot.
nonisolated struct MenuContext: Sendable {
    var localTracks: [Track] = []
    var cloudTracks: [Track] = []
    var cloudState: CloudState = .notConfigured
    var appleMusicStatus: AppleMusicStatus = .notDetermined
    var appleMusicSearch = AppleMusicSearch()
    var appleMusicCollections: [String: AppleMusicLoad] = [:]
    var spotify = SpotifyLibrarySnapshot()
    var spotifyState = SpotifyLibraryState.disconnected
    var spotifyLinked = false
    var spotifyPlaylistContents: [String: SpotifyPlaylistContents] = [:]
    var spotifySearch = SpotifySearchResults()
    var spotifyArtistSongs: [String: SpotifySearchContents] = [:]
    var spotifyArtistAlbums: [String: SpotifySearchContents] = [:]
    var spotifyAlbumSongs: [String: SpotifySearchContents] = [:]
    var hasNowPlaying = false
    var clickSound = true
    var haptics = true
    var shuffle = false
    var repeatMode = RepeatMode.off
    var appearance = Appearance.system
    var theme = ThemeID.minimal
    var version = ""

    var allTracks: [Track] {
        (localTracks + cloudTracks).sorted { Track.sortKey($0.title) < Track.sortKey($1.title) }
    }
}

/// Pure functions from (screen, context) to rows.
nonisolated enum MenuBuilder {
    static func items(for screen: Screen, context c: MenuContext) -> [MenuItem] {
        switch screen {
        case .main:
            var items = [MenuItem(id: "music", title: "Music", action: .push(.music))]
            items.append(MenuItem(id: "shuffle", title: "Shuffle Songs", action: .shuffleAll))
            items.append(MenuItem(id: "settings", title: "Settings", action: .push(.settings)))
            if c.hasNowPlaying {
                items.append(MenuItem(id: "nowPlaying", title: "Now Playing", action: .push(.nowPlaying)))
            }
            return items

        case .music:
            return [
                MenuItem(id: "songs", title: "Songs", action: .push(.songs)),
                MenuItem(id: "artists", title: "Artists", action: .push(.artists)),
                MenuItem(id: "albums", title: "Albums", action: .push(.albums)),
                MenuItem(id: "local", title: "Local Files", action: .push(.localFiles)),
                MenuItem(id: "cloud", title: "Cloud", action: .push(.cloud)),
                MenuItem(id: "appleMusic", title: "Apple Music", action: .push(.appleMusic)),
                MenuItem(id: "spotify", title: "Spotify", action: .push(.spotify)),
            ]

        case .songs:
            let rows = songRows(c.allTracks)
            return rows.isEmpty ? [placeholder("No songs yet")] : rows

        case .artists:
            let artists = Set(c.allTracks.map(\.artist)).sorted { Track.sortKey($0) < Track.sortKey($1) }
            guard !artists.isEmpty else { return [placeholder("No artists")] }
            return artists.map { MenuItem(id: "artist:" + $0, title: $0, action: .push(.artist($0))) }

        case .spotify:
            return spotifyRows(c)

        case .spotifySearch:
            let s = c.spotifySearch
            var rows: [MenuItem] = []
            if s.isLoading { rows.append(loading("Searching…")) }
            else if let error = s.error { rows.append(placeholder(error)) }
            else if !s.term.isEmpty && s.songs.isEmpty && s.artists.isEmpty && s.albums.isEmpty { rows.append(placeholder("No results")) }
            if !s.songs.isEmpty { rows.append(MenuItem(id: "songs", title: "Songs", detail: "\(s.songTotal)", action: .push(.spotifySearchSongs))) }
            if !s.artists.isEmpty { rows.append(MenuItem(id: "artists", title: "Artists", detail: "\(s.artistTotal)", action: .push(.spotifySearchArtists))) }
            if !s.albums.isEmpty { rows.append(MenuItem(id: "albums", title: "Albums", detail: "\(s.albumTotal)", action: .push(.spotifySearchAlbums))) }
            return rows.isEmpty ? [placeholder("Enter a Spotify search")] : rows

        case .spotifySearchSongs:
            return spotifySongRows(c.spotifySearch.songs) + moreRow(kind: .songs, count: c.spotifySearch.songs.count, total: c.spotifySearch.songTotal)

        case .spotifySearchArtists:
            return c.spotifySearch.artists.map { MenuItem(id: $0.uri, title: $0.name, action: .push(.spotifySearchArtist($0.id))) }
                + moreRow(kind: .artists, count: c.spotifySearch.artists.count, total: c.spotifySearch.artistTotal)

        case .spotifySearchAlbums:
            return albumRows(c.spotifySearch.albums) + moreRow(kind: .albums, count: c.spotifySearch.albums.count, total: c.spotifySearch.albumTotal)

        case .spotifySearchArtist(let id):
            return [MenuItem(id: "songs", title: "Songs", action: .openSpotifyArtistSongs(id)),
                    MenuItem(id: "albums", title: "Albums", action: .openSpotifyArtistAlbums(id))]

        case .spotifySearchArtistSongs(let id):
            let contents = c.spotifyArtistSongs[id] ?? SpotifySearchContents(isLoading: true)
            var rows = contentSongRows(contents, empty: "No songs")
            if !contents.isLoading, contents.error == nil, contents.songs.count < contents.total {
                rows.append(MenuItem(id: "more", title: "Show more songs", action: .loadMoreSpotifyArtistSongs(id)))
            }
            return rows

        case .spotifySearchArtistAlbums(let id):
            let contents = c.spotifyArtistAlbums[id] ?? SpotifySearchContents(isLoading: true)
            var rows = albumRows(contents.albums)
            if contents.isLoading { rows.append(loading("Loading…")) }
            else if let error = contents.error { rows.append(placeholder(error)) }
            else if contents.albums.count < contents.total { rows.append(MenuItem(id: "more", title: "Show more albums", action: .loadMoreSpotifyArtistAlbums(id))) }
            return rows.isEmpty ? [placeholder("No albums")] : rows

        case .spotifySearchAlbum(let id):
            let contents = c.spotifyAlbumSongs[id] ?? SpotifySearchContents(isLoading: true)
            var rows = spotifySongRows(contents.songs)
            if contents.isLoading { rows.append(loading("Loading…")) }
            else if let error = contents.error { rows.append(placeholder(error)) }
            else if contents.songs.count < contents.total { rows.append(MenuItem(id: "more", title: "Show more songs", action: .loadMoreSpotifyAlbumSongs(id))) }
            return rows.isEmpty ? [placeholder("No songs")] : rows

        case .spotifySongs:
            let rows = spotifySongRows(c.spotify.songs)
            return rows.isEmpty ? [placeholder("No Spotify songs")] : rows

        case .spotifyArtists:
            let rows = c.spotify.artists.map {
                MenuItem(id: $0.uri, title: $0.name, action: .push(.spotifyArtist($0.id)))
            }
            return rows.isEmpty ? [placeholder("No Spotify artists")] : rows

        case .spotifyPlaylists:
            var rows = c.spotify.playlists.map {
                MenuItem(id: $0.uri, title: $0.name, action: .push(.spotifyPlaylist($0.id)))
            }
            if let message = c.spotify.playlistCheckMessage {
                rows.append(placeholder(message))
            }
            if rows.isEmpty { rows.append(placeholder("No Spotify playlists")) }
            rows.append(MenuItem(id: "refreshPlaylists", title: "Refresh Playlists", action: .refreshSpotify))
            return rows

        case .spotifyPlaylist(let id):
            guard let playlist = c.spotify.playlists.first(where: { $0.id == id }) else {
                return [placeholder("Playlist no longer in library")]
            }
            let contents = c.spotifyPlaylistContents[id] ?? SpotifyPlaylistContents()
            var rows = [MenuItem(id: "playAll", title: "Play All", action: .playSpotify(playlist.uri))]
            rows += contents.songs.enumerated().map { index, song in
                MenuItem(id: "playlist:\(id):\(index)", title: song.name,
                         detail: song.canPlay ? song.artists.map(\.name).joined(separator: ", ") : "Unavailable",
                         action: song.canPlay ? .playSpotify(song.uri) : .none)
            }
            switch contents.state {
            case .loading: rows.append(loading("Loading playlist…"))
            case .ready:
                if contents.songs.isEmpty { rows.append(placeholder("No supported songs in playlist")) }
                rows.append(MenuItem(id: "refresh", title: "Refresh Playlist", action: .refreshSpotifyPlaylist(id)))
            case .disconnected:
                rows.append(MenuItem(id: "connect", title: "Connect to Spotify", action: .connectSpotify))
            case .failed(let message):
                rows.append(placeholder(message))
                rows.append(MenuItem(id: "retry", title: "Retry Playlist", action: .refreshSpotifyPlaylist(id)))
            }
            return rows

        case .spotifyArtist(let id):
            let albumSongIDs = Set(c.spotify.albums
                .filter { $0.artists.contains(where: { $0.id == id }) }
                .flatMap(\.songs).map(\.id))
            let songs = c.spotify.songs.filter {
                albumSongIDs.contains($0.id) || $0.artists.contains(where: { $0.id == id })
            }
            return songs.isEmpty ? [placeholder("No songs by this artist")] : spotifySongRows(songs)

        case .artist(let artist):
            let tracks = c.allTracks.filter { $0.artist == artist }
            let albums = Set(tracks.map(\.album)).sorted { Track.sortKey($0) < Track.sortKey($1) }
            return [MenuItem(id: "all", title: "All Songs", action: .push(.artistSongs(artist)))]
                + albums.map { MenuItem(id: "album:" + $0, title: $0, action: .push(.album($0))) }

        case .artistSongs(let artist):
            return songRows(c.allTracks.filter { $0.artist == artist })

        case .albums:
            let albums = Set(c.allTracks.map(\.album)).sorted { Track.sortKey($0) < Track.sortKey($1) }
            guard !albums.isEmpty else { return [placeholder("No albums")] }
            return albums.map { MenuItem(id: "album:" + $0, title: $0, action: .push(.album($0))) }

        case .spotifyAlbums:
            let rows = c.spotify.albums.map {
                MenuItem(id: $0.uri, title: $0.name, action: .push(.spotifyAlbum($0.id)))
            }
            return rows.isEmpty ? [placeholder("No Spotify albums")] : rows

        case .spotifyAlbum(let id):
            guard let album = c.spotify.albums.first(where: { $0.id == id }) else {
                return [placeholder("Album no longer in library")]
            }
            return [MenuItem(id: "playAll", title: "Play All", action: .playSpotify(album.uri))]
                + spotifySongRows(album.songs)

        case .album(let album):
            // Album order isn't in our metadata, so keep title order.
            return songRows(c.allTracks.filter { $0.album == album })

        case .localFiles:
            let tracks = c.localTracks.sorted { Track.sortKey($0.title) < Track.sortKey($1.title) }
            guard !tracks.isEmpty else {
                return [MenuItem(id: "import", title: "Import Files…", action: .importFiles)]
            }
            return tracks.map { MenuItem(id: $0.id, title: $0.title, detail: nil, action: .push(.localTrack($0.id))) }

        case .localTrack(let id):
            guard let track = c.localTracks.first(where: { $0.id == id }) else { return [] }
            let siblings = c.localTracks.sorted { Track.sortKey($0.title) < Track.sortKey($1.title) }
            let index = siblings.firstIndex(of: track) ?? 0
            return [
                MenuItem(id: "play", title: "Play", action: .play(siblings, index: index)),
                MenuItem(id: "artist", title: track.artist, action: .none),
                MenuItem(id: "album", title: track.album, action: .none),
                MenuItem(id: "delete", title: "Delete", action: .push(.confirmDelete(id))),
            ]

        case .confirmDelete(let id):
            return [
                MenuItem(id: "cancel", title: "Cancel", action: .back),
                MenuItem(id: "delete", title: "Delete Song", action: .delete(id)),
            ]

        case .cloud:
            switch c.cloudState {
            case .notConfigured:
                return [placeholder("Cloud not configured")]
            case .idle, .loading:
                return [loading("Loading…")]
            case .failed(let message):
                return [placeholder("Couldn't load: \(message)"),
                        MenuItem(id: "retry", title: "Try Again", action: .refreshCloud)]
            case .ready:
                let tracks = c.cloudTracks
                let refresh = MenuItem(id: "refresh", title: "Refresh", action: .refreshCloud)
                guard !tracks.isEmpty else { return [placeholder("No songs in music/"), refresh] }
                return songRows(tracks) + [refresh]
            }

        case .appleMusic:
            return appleMusicRows(c)

        case .appleMusicSongs:
            return appleMusicSongRows(c.appleMusicSearch.songs)

        case .appleMusicArtists:
            return c.appleMusicSearch.artists.map(collectionRow)

        case .appleMusicAlbums:
            return c.appleMusicSearch.albums.map(collectionRow)

        case .appleMusicCollection(let collection):
            switch c.appleMusicCollections[collection.id] {
            case .loaded(let tracks)?:
                guard !tracks.isEmpty else { return [placeholder("No songs")] }
                return appleMusicSongRows(tracks)
            case .failed(let message)?:
                return [placeholder("Couldn't load: \(message)"),
                        MenuItem(id: "retry", title: "Try Again", action: .openAppleMusicCollection(collection))]
            case .loading?, nil:
                return [loading("Loading…")]
            }

        case .settings:
            return [
                MenuItem(id: "appearance", title: "Appearance", detail: c.appearance.label, action: .toggle(.appearance)),
                MenuItem(id: "theme", title: "Theme", detail: c.theme.label, action: .toggle(.theme)),
                MenuItem(id: "click", title: "Click Sound", detail: onOff(c.clickSound), action: .toggle(.clickSound)),
                MenuItem(id: "haptics", title: "Haptics", detail: onOff(c.haptics), action: .toggle(.haptics)),
                MenuItem(id: "lab", title: "Haptics Lab", action: .push(.hapticsLab)),
                MenuItem(id: "shuffle", title: "Shuffle", detail: onOff(c.shuffle), action: .toggle(.shuffle)),
                MenuItem(id: "repeat", title: "Repeat", detail: c.repeatMode.label, action: .toggle(.repeatMode)),
                MenuItem(id: "import", title: "Import Files", action: .importFiles),
                MenuItem(id: "tutorial", title: "Tutorial", action: .startTutorial),
                MenuItem(id: "about", title: "About", action: .push(.about)),
            ]

        case .about:
            let cloud: String = switch c.cloudState {
            case .notConfigured: "Not configured"
            case .ready: "\(c.cloudTracks.count) songs"
            case .failed: "Error"
            case .idle, .loading: "Loading"
            }
            return [
                MenuItem(id: "version", title: "Version", detail: c.version, action: .none),
                MenuItem(id: "local", title: "Local Songs", detail: "\(c.localTracks.count)", action: .none),
                MenuItem(id: "cloud", title: "Cloud", detail: cloud, action: .none),
            ]

        case .hapticsLab, .nowPlaying:
            return []        // custom screens
        }
    }

    private static func spotifyRows(_ c: MenuContext) -> [MenuItem] {
        guard c.spotifyLinked else {
            return [MenuItem(id: "connect", title: "Connect to Spotify", action: .connectSpotify)]
        }

        switch c.spotifyState {
        case .disconnected:
            return [
                MenuItem(id: "connect", title: "Reconnect to Spotify", action: .connectSpotify),
                MenuItem(id: "disconnect", title: "Disconnect from Spotify", action: .disconnectSpotify),
            ]
        case .loading:
            return [
                loading("Loading Spotify…"),
                MenuItem(id: "disconnect", title: "Disconnect from Spotify", action: .disconnectSpotify),
            ]
        case .failed(let message):
            return [
                placeholder(message),
                MenuItem(id: "retry", title: "Try Again", action: .refreshSpotify),
                MenuItem(id: "disconnect", title: "Disconnect from Spotify", action: .disconnectSpotify),
            ]
        case .ready:
            return [
                MenuItem(id: "search", title: "Search…", detail: c.spotifySearch.term.isEmpty ? nil : c.spotifySearch.term, action: .searchSpotify),
                MenuItem(id: "songs", title: "Songs", action: .push(.spotifySongs)),
                MenuItem(id: "artists", title: "Artists", action: .push(.spotifyArtists)),
                MenuItem(id: "albums", title: "Albums", action: .push(.spotifyAlbums)),
                MenuItem(id: "playlists", title: "Playlists", action: .push(.spotifyPlaylists)),
                MenuItem(id: "refresh", title: "Refresh Spotify Library", action: .refreshSpotify),
                MenuItem(id: "disconnect", title: "Disconnect from Spotify", action: .disconnectSpotify),
            ]
        }
    }

    private static func moreRow(kind: SpotifySearchKind, count: Int, total: Int) -> [MenuItem] {
        guard count < total else { return [] }
        return [MenuItem(id: "more", title: "Show more \(kind.rawValue)", action: .loadMoreSpotifySearch(kind))]
    }

    private static func albumRows(_ albums: [SpotifyLibraryAlbum]) -> [MenuItem] {
        albums.map { MenuItem(id: $0.uri, title: $0.name, detail: $0.artists.map(\.name).joined(separator: ", "), action: .openSpotifySearchAlbum($0.id)) }
    }

    private static func contentSongRows(_ contents: SpotifySearchContents?, empty: String) -> [MenuItem] {
        guard let contents else { return [loading("Loading…")] }
        var rows = spotifySongRows(contents.songs)
        if contents.isLoading { rows.append(loading("Loading…")) }
        else if let error = contents.error { rows.append(placeholder(error)) }
        return rows.isEmpty ? [placeholder(empty)] : rows
    }

    private static func appleMusicRows(_ c: MenuContext) -> [MenuItem] {
        switch c.appleMusicStatus {
        case .notDetermined:
            return [MenuItem(id: "connect", title: "Connect Apple Music", action: .connectAppleMusic)]
        case .checking:
            return [loading("Connecting…")]
        case .denied:
            return [placeholder("Apple Music access is off"),
                    MenuItem(id: "openSettings", title: "Open Settings", action: .openAppleMusicSettings)]
        case .restricted:
            return [placeholder("Apple Music is restricted")]
        case .noSubscription:
            return [placeholder("No Apple Music subscription"),
                    MenuItem(id: "retry", title: "Check Again", action: .connectAppleMusic)]
        case .failed(let message):
            return [placeholder("Couldn't connect: \(message)"),
                    MenuItem(id: "retry", title: "Try Again", action: .connectAppleMusic)]
        case .ready:
            let s = c.appleMusicSearch
            var items = [MenuItem(id: "search", title: "Search…", detail: s.term.isEmpty ? nil : s.term,
                                  action: .searchAppleMusic)]
            if s.isLoading {
                items.append(loading("Searching…"))
            } else if let error = s.error {
                items.append(placeholder(error))
            } else if !s.term.isEmpty, s.isEmpty {
                items.append(placeholder("No results"))
            } else {
                if !s.songs.isEmpty {
                    items.append(MenuItem(id: "songs", title: "Songs", detail: "\(s.songs.count)",
                                          action: .push(.appleMusicSongs)))
                }
                if !s.artists.isEmpty {
                    items.append(MenuItem(id: "artists", title: "Artists", detail: "\(s.artists.count)",
                                          action: .push(.appleMusicArtists)))
                }
                if !s.albums.isEmpty {
                    items.append(MenuItem(id: "albums", title: "Albums", detail: "\(s.albums.count)",
                                          action: .push(.appleMusicAlbums)))
                }
            }
            return items
        }
    }

    private static func appleMusicSongRows(_ tracks: [Track]) -> [MenuItem] {
        tracks.enumerated().map { i, t in
            MenuItem(id: t.id, title: t.title, detail: t.artist, action: .play(tracks, index: i),
                     subtitle: duration(t.duration), artworkURL: t.artworkURL)
        }
    }

    private static func collectionRow(_ collection: AppleMusicCollection) -> MenuItem {
        MenuItem(id: collection.id, title: collection.title, action: .openAppleMusicCollection(collection),
                 subtitle: collection.subtitle, artworkURL: collection.artworkURL)
    }

    /// "3:07"; nil when unknown.
    static func duration(_ seconds: Double) -> String? {
        guard seconds.isFinite, seconds > 0 else { return nil }
        let s = Int(seconds.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    /// Resolve playable rows in their displayed order, including duplicate playlist entries.
    static func playbackRows(for screen: Screen, context: MenuContext) -> [(row: Int, song: ShuffleSong)] {
        let spotify = context.spotify.songs + context.spotify.albums.flatMap(\.songs)
            + context.spotifyPlaylistContents.values.flatMap(\.songs)
            + context.spotifySearch.songs
            + context.spotifyArtistSongs.values.flatMap(\.songs)
            + context.spotifyAlbumSongs.values.flatMap(\.songs)
        return items(for: screen, context: context).enumerated().compactMap { row, item in
            switch item.action {
            case .play(let tracks, let index):
                guard tracks.indices.contains(index) else { return nil }
                return (row, .local(tracks[index]))
            case .playSpotify(let uri):
                guard let song = spotify.first(where: { $0.uri == uri && $0.canPlay }) else { return nil }
                return (row, .spotify(song))
            default: return nil
            }
        }
    }

    private static func spotifySongRows(_ songs: [SpotifyLibrarySong]) -> [MenuItem] {
        songs.map {
            MenuItem(id: $0.uri, title: $0.name, detail: $0.canPlay ? $0.artists.map(\.name).joined(separator: ", ") : "Unavailable",
                     action: $0.canPlay ? .playSpotify($0.uri) : .none)
        }
    }

    private static func spotifyFooter(_ state: SpotifyLibraryState, hasRows: Bool, empty: String) -> [MenuItem] {
        switch state {
        case .disconnected:
            return hasRows ? [] : [placeholder(empty),
                MenuItem(id: "spotifyConnect", title: "Connect to Spotify", action: .connectSpotify)]
        case .loading:
            return [loading("Loading Spotify…")]
        case .failed(let message):
            return [placeholder(message),
                    MenuItem(id: "spotifyRetry", title: "Retry Spotify Library", action: .refreshSpotify),
                    MenuItem(id: "spotifyConnect", title: "Connect to Spotify", action: .connectSpotify)]
        case .ready:
            return (hasRows ? [] : [placeholder(empty)])
                + [MenuItem(id: "spotifyRefresh", title: "Refresh Spotify Library", action: .refreshSpotify)]
        }
    }

    private static func songRows(_ tracks: [Track]) -> [MenuItem] {
        tracks.enumerated().map { i, t in
            MenuItem(id: t.id, title: t.title, detail: t.artist, action: .play(tracks, index: i))
        }
    }

    private static func loading(_ text: String) -> MenuItem {
        MenuItem(id: "loading:" + text, title: text, action: .none, isLoading: true)
    }

    private static func placeholder(_ text: String) -> MenuItem {
        MenuItem(id: "placeholder:" + text, title: text, action: .none)
    }

    private static func onOff(_ on: Bool) -> String { on ? "On" : "Off" }
}
