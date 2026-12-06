import Foundation
import Observation

nonisolated struct SpotifyLibraryArtist: Decodable, Equatable, Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let uri: String
}

nonisolated struct SpotifyLibrarySong: Decodable, Equatable, Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let uri: String
    let artists: [SpotifyLibraryArtist]
    let is_playable: Bool?
    let is_local: Bool?

    var canPlay: Bool { is_playable != false && is_local != true && uri.hasPrefix("spotify:track:") }
}

nonisolated struct SpotifyLibraryPlaylist: Decodable, Equatable, Sendable, Identifiable {
    let id: String
    let name: String
    let uri: String
    var owner: SpotifyPlaylistOwner? = nil
}

nonisolated struct SpotifyPlaylistOwner: Decodable, Equatable, Sendable {
    let id: String
}

nonisolated private struct SpotifyCurrentUser: Decodable {
    let id: String
}

nonisolated private struct SpotifyPlaylistAccessDecision: Codable {
    let allowed: Bool
    let checkedAt: Date
}

nonisolated struct SpotifyLibraryAlbum: Decodable, Equatable, Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let uri: String
    let artists: [SpotifyLibraryArtist]
    var songs: [SpotifyLibrarySong] = []

    private enum CodingKeys: String, CodingKey { case id, name, uri, artists }
}

nonisolated enum SpotifySearchKind: String, Equatable, Sendable {
    case songs, artists, albums

    var apiValue: String {
        switch self {
        case .songs: "track"
        case .artists: "artist"
        case .albums: "album"
        }
    }
}

nonisolated struct SpotifySearchResults: Sendable {
    var term = ""
    var songs: [SpotifyLibrarySong] = []
    var artists: [SpotifyLibraryArtist] = []
    var albums: [SpotifyLibraryAlbum] = []
    var songTotal = 0
    var artistTotal = 0
    var albumTotal = 0
    var isLoading = false
    var error: String?
}

nonisolated struct SpotifySearchContents: Sendable {
    var songs: [SpotifyLibrarySong] = []
    var albums: [SpotifyLibraryAlbum] = []
    var total = 0
    var isLoading = false
    var error: String?
}

nonisolated private struct SpotifyArtistSongCursor: Sendable {
    var albums: [SpotifyLibraryAlbum] = []
    var albumOffset = 0
    var albumTotal = Int.max
    var albumIndex = 0
    var trackOffset = 0
    var isComplete = false
}

nonisolated struct SpotifySavedAlbum: Decodable, Sendable {
    let album: SpotifyLibraryAlbum?
}

nonisolated enum SpotifyLibraryState: Equatable, Sendable {
    case disconnected, loading, ready, failed(String)
}

nonisolated struct SpotifyLibrarySnapshot: Sendable {
    var songs: [SpotifyLibrarySong] = []
    var artists: [SpotifyLibraryArtist] = []
    var playlists: [SpotifyLibraryPlaylist] = []
    var albums: [SpotifyLibraryAlbum] = []
    var userID: String? = nil
    var playlistCheckMessage: String? = nil
}

nonisolated enum SpotifyLibraryError: LocalizedError {
    case invalidResponse, badRequest, forbidden, notFound, rateLimited(Int), unavailable, server(Int)

    var errorDescription: String? {
        switch self {
        case .invalidResponse: "Spotify returned an unexpected response."
        case .badRequest: "Spotify couldn't understand that request. Try a different search."
        case .forbidden: "Spotify denied access. Check your app's Spotify access settings."
        case .notFound: "That Spotify item is no longer available."
        case .rateLimited(let seconds): "Spotify is busy. Try again in \(seconds) seconds."
        case .unavailable: "Spotify is temporarily unavailable. Please try again."
        case .server(let status): "Spotify couldn't complete the request (HTTP \(status))."
        }
    }
}

nonisolated struct SpotifyPage<Item: Decodable & Sendable>: Decodable, Sendable {
    let items: [Item?]
    let next: String?
    let total: Int?
}

nonisolated struct SpotifySearchResponse: Decodable, Sendable {
    let tracks: SpotifyPage<SpotifyLibrarySong>?
    let artists: SpotifyPage<SpotifyLibraryArtist>?
    let albums: SpotifyPage<SpotifyLibraryAlbum>?
}

nonisolated struct SpotifySavedSong: Decodable, Sendable {
    let track: SpotifyLibrarySong?

    private enum CodingKeys: String, CodingKey { case track }
    private enum TrackKeys: String, CodingKey { case id, uri }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard container.contains(.track), try !container.decodeNil(forKey: .track) else {
            track = nil
            return
        }
        let item = try container.nestedContainer(keyedBy: TrackKeys.self, forKey: .track)
        // Removed and Spotify-local files may have no catalog ID and cannot play by track URI.
        guard let id = try item.decodeIfPresent(String.self, forKey: .id), !id.isEmpty,
              let uri = try item.decodeIfPresent(String.self, forKey: .uri), uri.hasPrefix("spotify:track:") else {
            track = nil
            return
        }
        track = try container.decode(SpotifyLibrarySong.self, forKey: .track)
    }
}

nonisolated struct SpotifyPlaylistItem: Decodable, Sendable {
    let song: SpotifyLibrarySong?
    private enum CodingKeys: String, CodingKey { case item, track, is_local }
    private enum ItemKeys: String, CodingKey { case id, uri }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let key: CodingKeys = container.contains(.item) ? .item : .track
        guard try container.decodeIfPresent(Bool.self, forKey: .is_local) != true,
              container.contains(key), try !container.decodeNil(forKey: key) else {
            song = nil
            return
        }
        let item = try container.nestedContainer(keyedBy: ItemKeys.self, forKey: key)
        guard let id = try item.decodeIfPresent(String.self, forKey: .id), !id.isEmpty,
              let uri = try item.decodeIfPresent(String.self, forKey: .uri),
              uri.hasPrefix("spotify:track:") else {
            song = nil
            return
        }
        song = try container.decode(SpotifyLibrarySong.self, forKey: key)
    }
}

nonisolated struct SpotifyPlaylistContents: Sendable {
    var songs: [SpotifyLibrarySong] = []
    var state: SpotifyLibraryState = .loading
}

nonisolated struct SpotifyArtistPage: Decodable, Sendable {
    let artists: SpotifyPage<SpotifyLibraryArtist>
}

/// Injectable transport keeps paging, authorization recovery and rate limiting testable.
@MainActor
final class SpotifyLibraryAPI {
    typealias TokenProvider = @MainActor (Bool) async throws -> String
    typealias Transport = @MainActor (URLRequest) async throws -> (Data, HTTPURLResponse)
    private let token: TokenProvider
    private let transport: Transport
    private var retryAfter: Date?

    init(token: @escaping TokenProvider, transport: Transport? = nil) {
        self.token = token
        if let transport {
            self.transport = transport
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 30
            let session = URLSession(configuration: configuration)
            self.transport = { request in
                let (data, response) = try await session.data(for: request)
                guard let response = response as? HTTPURLResponse else { throw SpotifyLibraryError.invalidResponse }
                return (data, response)
            }
        }
    }

    func fetchLibrary() async throws -> SpotifyLibrarySnapshot {
        let saved: [SpotifySavedSong] = try await pages(path: "/v1/me/tracks?limit=50") { data in
            try JSONDecoder().decode(SpotifyPage<SpotifySavedSong>.self, from: data)
        }
        let savedAlbums: [SpotifySavedAlbum] = try await pages(path: "/v1/me/albums?limit=50") {
            try JSONDecoder().decode(SpotifyPage<SpotifySavedAlbum>.self, from: $0)
        }
        var albums = unique(savedAlbums.compactMap(\.album))
        for index in albums.indices {
            let id = albums[index].id
            guard !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
                throw SpotifyLibraryError.invalidResponse
            }
            // Fetch every page rather than relying on the album's embedded track preview.
            albums[index].songs = try await pages(path: "/v1/albums/\(id)/tracks?limit=50") {
                try JSONDecoder().decode(SpotifyPage<SpotifyLibrarySong>.self, from: $0)
            }
        }
        let songs = unique(saved.compactMap(\.track) + albums.flatMap(\.songs))
        let artists = songs.flatMap(\.artists) + albums.flatMap(\.artists)
        let playlists: [SpotifyLibraryPlaylist] = try await pages(path: "/v1/me/playlists?limit=50") { data in
            try JSONDecoder().decode(SpotifyPage<SpotifyLibraryPlaylist>.self, from: data)
        }
        return SpotifyLibrarySnapshot(
            songs: songs.sorted { Track.sortKey($0.name) < Track.sortKey($1.name) },
            artists: unique(artists).sorted { Track.sortKey($0.name) < Track.sortKey($1.name) },
            playlists: unique(playlists).sorted { Track.sortKey($0.name) < Track.sortKey($1.name) },
            albums: albums.sorted { Track.sortKey($0.name) < Track.sortKey($1.name) }
        )
    }

    func fetchCurrentUserID() async throws -> String {
        guard let url = URL(string: "https://api.spotify.com/v1/me") else {
            throw SpotifyLibraryError.invalidResponse
        }
        let user = try decode(SpotifyCurrentUser.self, from: try await get(url))
        guard !user.id.isEmpty else { throw SpotifyLibraryError.invalidResponse }
        return user.id
    }

    /// A successful one-item request confirms access even for an empty playlist.
    func checkPlaylistAccess(id: String) async throws -> Bool {
        try validateID(id)
        guard let url = URL(string: "https://api.spotify.com/v1/playlists/\(id)/items?limit=1&fields=total") else {
            throw SpotifyLibraryError.invalidResponse
        }
        do {
            _ = try await get(url)
            return true
        } catch SpotifyLibraryError.forbidden {
            return false
        } catch SpotifyLibraryError.notFound {
            return false
        }
    }

    func fetchPlaylistSongs(id: String) async throws -> [SpotifyLibrarySong] {
        guard !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
            throw SpotifyLibraryError.invalidResponse
        }
        let items: [SpotifyPlaylistItem] = try await pages(path: "/v1/playlists/\(id)/items?limit=50") {
            try JSONDecoder().decode(SpotifyPage<SpotifyPlaylistItem>.self, from: $0)
        }
        // Preserve playlist order and repeated songs.
        return items.compactMap(\.song)
    }

    func search(_ term: String, kinds: [SpotifySearchKind], offset: Int = 0) async throws -> SpotifySearchResponse {
        var components = URLComponents(string: "https://api.spotify.com/v1/search")!
        components.queryItems = [URLQueryItem(name: "q", value: term),
                                 URLQueryItem(name: "type", value: kinds.map(\.apiValue).joined(separator: ",")),
                                 URLQueryItem(name: "limit", value: "10"),
                                 URLQueryItem(name: "offset", value: String(offset))]
        guard let url = components.url else { throw SpotifyLibraryError.invalidResponse }
        return try decode(SpotifySearchResponse.self, from: try await get(url))
    }

    func fetchArtistAlbums(id: String, offset: Int) async throws -> SpotifyPage<SpotifyLibraryAlbum> {
        try validateID(id)
        let url = URL(string: "https://api.spotify.com/v1/artists/\(id)/albums?include_groups=album,single&limit=10&offset=\(offset)")!
        return try decode(SpotifyPage<SpotifyLibraryAlbum>.self, from: try await get(url))
    }

    func fetchAlbumSongs(id: String, offset: Int) async throws -> SpotifyPage<SpotifyLibrarySong> {
        try validateID(id)
        let url = URL(string: "https://api.spotify.com/v1/albums/\(id)/tracks?limit=10&offset=\(offset)")!
        return try decode(SpotifyPage<SpotifyLibrarySong>.self, from: try await get(url))
    }

    private func validateID(_ id: String) throws {
        guard !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { throw SpotifyLibraryError.invalidResponse }
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) }
        catch { throw SpotifyLibraryError.invalidResponse }
    }

    private func unique<T: Identifiable>(_ items: [T]) -> [T] {
        var ids = Set<T.ID>()
        return items.filter { ids.insert($0.id).inserted }
    }

    private func pages<T: Decodable & Sendable>(
        path: String, decode: (Data) throws -> SpotifyPage<T>
    ) async throws -> [T] {
        var next: String? = "https://api.spotify.com" + path
        var visited = Set<String>()
        var results: [T] = []
        let expectedPath = URLComponents(string: path)?.path
        while let address = next {
            try Task.checkCancellation()
            guard visited.insert(address).inserted,
                  let url = URL(string: address),
                  url.scheme == "https", url.host == "api.spotify.com",
                  url.port == nil || url.port == 443,
                  url.user == nil, url.password == nil, url.fragment == nil,
                  url.path == expectedPath else { throw SpotifyLibraryError.invalidResponse }
            let data = try await get(url)
            let page: SpotifyPage<T>
            do { page = try decode(data) }
            catch { throw SpotifyLibraryError.invalidResponse }
            results.append(contentsOf: page.items.compactMap { $0 })
            next = page.next
        }
        return results
    }

    private func get(_ url: URL) async throws -> Data {
        if let retryAfter, retryAfter > Date() {
            throw SpotifyLibraryError.rateLimited(Int(ceil(retryAfter.timeIntervalSinceNow)))
        }
        for attempt in 0...1 {
            var request = URLRequest(url: url)
            request.setValue("Bearer " + (try await token(attempt == 1)), forHTTPHeaderField: "Authorization")
            let (data, response) = try await transport(request)
            switch response.statusCode {
            case 200: return data
            case 400: throw SpotifyLibraryError.badRequest
            case 401:
                if attempt == 1 { throw SpotifyAuthError.signInRequired }
            case 403: throw SpotifyLibraryError.forbidden
            case 404: throw SpotifyLibraryError.notFound
            case 429:
                let delay = max(1, Int(response.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 30)
                retryAfter = Date().addingTimeInterval(Double(delay))
                throw SpotifyLibraryError.rateLimited(delay)
            case 500...599: throw SpotifyLibraryError.unavailable
            default: throw SpotifyLibraryError.server(response.statusCode)
            }
        }
        throw SpotifyAuthError.signInRequired
    }
}

@MainActor
@Observable
final class SpotifyLibrary {
    private(set) var playlistContents: [String: SpotifyPlaylistContents] = [:]
    private(set) var snapshot = SpotifyLibrarySnapshot()
    private(set) var state = SpotifyLibraryState.disconnected
    private(set) var searchResults = SpotifySearchResults()
    private(set) var artistSongs: [String: SpotifySearchContents] = [:]
    private(set) var artistAlbums: [String: SpotifySearchContents] = [:]
    private(set) var albumSongs: [String: SpotifySearchContents] = [:]
    @ObservationIgnored private var artistSongCursors: [String: SpotifyArtistSongCursor] = [:]
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let api: SpotifyLibraryAPI

    @ObservationIgnored private var playlistCheckTask: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let pause: (Double) async throws -> Void
    @ObservationIgnored private var accessDecisions: [String: SpotifyPlaylistAccessDecision] = [:]
    @ObservationIgnored private var accessCacheKey: String?

    init(api: SpotifyLibraryAPI, defaults: UserDefaults = .standard,
         now: @escaping () -> Date = Date.init,
         pause: @escaping (Double) async throws -> Void = { seconds in
             try await Task.sleep(for: .seconds(seconds))
         }) {
        self.api = api
        self.defaults = defaults
        self.now = now
        self.pause = pause
    }
    @ObservationIgnored private var generation = UUID()

    func disconnect() {
        generation = UUID()
        playlistCheckTask?.cancel()
        playlistCheckTask = nil
        if let accessCacheKey { defaults.removeObject(forKey: accessCacheKey) }
        accessCacheKey = nil
        accessDecisions = [:]
        snapshot = SpotifyLibrarySnapshot()
        playlistContents = [:]
        searchResults = SpotifySearchResults()
        artistSongs = [:]
        artistAlbums = [:]
        albumSongs = [:]
        artistSongCursors = [:]
        state = .disconnected
        onChange?()
    }

    func search(_ term: String) async {
        let term = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        searchResults = SpotifySearchResults(term: term, isLoading: true)
        defer { onChange?() }
        do {
            let response = try await api.search(term, kinds: [.songs, .artists, .albums])
            searchResults.songs = unique(response.tracks?.items.compactMap { $0 } ?? [])
            searchResults.artists = unique(response.artists?.items.compactMap { $0 } ?? [])
            searchResults.albums = unique(response.albums?.items.compactMap { $0 } ?? [])
            searchResults.songTotal = response.tracks?.total ?? searchResults.songs.count
            searchResults.artistTotal = response.artists?.total ?? searchResults.artists.count
            searchResults.albumTotal = response.albums?.total ?? searchResults.albums.count
            searchResults.isLoading = false
        } catch { searchResults.isLoading = false; searchResults.error = message(for: error) }
    }

    func clearSearch() {
        searchResults = SpotifySearchResults()
        artistSongs = [:]
        artistAlbums = [:]
        albumSongs = [:]
        artistSongCursors = [:]
        onChange?()
    }

    func loadMoreSearch(_ kind: SpotifySearchKind) async {
        guard !searchResults.isLoading, !searchResults.term.isEmpty else { return }
        searchResults.isLoading = true
        defer { searchResults.isLoading = false; onChange?() }
        do {
            let offset = kind == .songs ? searchResults.songs.count : kind == .artists ? searchResults.artists.count : searchResults.albums.count
            let response = try await api.search(searchResults.term, kinds: [kind], offset: offset)
            switch kind {
            case .songs: searchResults.songs = unique(searchResults.songs + (response.tracks?.items.compactMap { $0 } ?? []))
            case .artists: searchResults.artists = unique(searchResults.artists + (response.artists?.items.compactMap { $0 } ?? []))
            case .albums: searchResults.albums = unique(searchResults.albums + (response.albums?.items.compactMap { $0 } ?? []))
            }
        } catch { searchResults.error = message(for: error) }
    }

    func loadArtistSongs(id: String, more: Bool = false) async {
        var contents = more ? (artistSongs[id] ?? SpotifySearchContents()) : SpotifySearchContents()
        guard !contents.isLoading else { return }
        contents.isLoading = true
        artistSongs[id] = contents
        var cursor = more ? (artistSongCursors[id] ?? SpotifyArtistSongCursor()) : SpotifyArtistSongCursor()
        let targetCount = contents.songs.count + 10
        defer { onChange?() }
        do {
            while contents.songs.count < targetCount, !cursor.isComplete {
                if cursor.albumIndex >= cursor.albums.count {
                    guard cursor.albumOffset < cursor.albumTotal else {
                        cursor.isComplete = true
                        break
                    }
                    let page = try await api.fetchArtistAlbums(id: id, offset: cursor.albumOffset)
                    let albums = page.items.compactMap { $0 }
                    cursor.albumOffset += albums.count
                    cursor.albumTotal = page.total ?? cursor.albumOffset
                    guard !albums.isEmpty else {
                        cursor.isComplete = true
                        break
                    }
                    cursor.albums.append(contentsOf: albums)
                }

                let album = cursor.albums[cursor.albumIndex]
                let page = try await api.fetchAlbumSongs(id: album.id, offset: cursor.trackOffset)
                let tracks = page.items.compactMap { $0 }
                cursor.trackOffset += tracks.count
                let matching = tracks.filter { $0.artists.contains(where: { $0.id == id }) }
                contents.songs = unique(contents.songs + matching)

                if tracks.isEmpty || cursor.trackOffset >= (page.total ?? cursor.trackOffset) {
                    cursor.albumIndex += 1
                    cursor.trackOffset = 0
                }
            }
            if cursor.albumIndex >= cursor.albums.count && cursor.albumOffset >= cursor.albumTotal {
                cursor.isComplete = true
            }
            contents.total = contents.songs.count + (cursor.isComplete ? 0 : 1)
            contents.isLoading = false
            artistSongs[id] = contents
            artistSongCursors[id] = cursor
        } catch {
            contents.isLoading = false
            contents.error = message(for: error)
            artistSongs[id] = contents
            artistSongCursors[id] = cursor
        }
    }

    func loadArtistAlbums(id: String, more: Bool = false) async {
        var contents = more ? (artistAlbums[id] ?? SpotifySearchContents()) : SpotifySearchContents()
        guard !contents.isLoading else { return }
        contents.isLoading = true; artistAlbums[id] = contents
        defer { onChange?() }
        do { let page = try await api.fetchArtistAlbums(id: id, offset: more ? contents.albums.count : 0); contents.albums = unique(contents.albums + page.items.compactMap { $0 }); contents.total = page.total ?? contents.albums.count; contents.isLoading = false; artistAlbums[id] = contents }
        catch { contents.isLoading = false; contents.error = message(for: error); artistAlbums[id] = contents }
    }

    func loadAlbumSongs(id: String, more: Bool = false) async {
        var contents = more ? (albumSongs[id] ?? SpotifySearchContents()) : SpotifySearchContents()
        guard !contents.isLoading else { return }
        contents.isLoading = true; albumSongs[id] = contents
        defer { onChange?() }
        do { let page = try await api.fetchAlbumSongs(id: id, offset: more ? contents.songs.count : 0); contents.songs = unique(contents.songs + page.items.compactMap { $0 }); contents.total = page.total ?? contents.songs.count; contents.isLoading = false; albumSongs[id] = contents }
        catch { contents.isLoading = false; contents.error = message(for: error); albumSongs[id] = contents }
    }

    private func unique<T: Identifiable>(_ items: [T]) -> [T] where T.ID: Hashable { var ids = Set<T.ID>(); return items.filter { ids.insert($0.id).inserted } }

    private func message(for error: Error) -> String {
        if let error = error as? LocalizedError, let message = error.errorDescription { return message }
        return "Couldn't reach Spotify. Check your connection and try again."
    }

    /// Loads playlist tracks even if their song lists have never been opened.
    /// A playlist denied by Spotify is excluded; network/auth failures abort rather than bias the pool.
    func songsForShuffle() async throws -> (songs: [SpotifyLibrarySong], skippedPlaylists: Int) {
        guard state != .loading else { throw SpotifyAuthError.busy }
        if state == .disconnected { return ([], 0) }
        if case .failed = state { throw SpotifyLibraryError.invalidResponse }
        let generation = generation
        var songs = snapshot.songs
        var skipped = 0
        for playlist in snapshot.playlists {
            try Task.checkCancellation()
            do {
                let tracks = try await api.fetchPlaylistSongs(id: playlist.id)
                guard generation == self.generation else { throw CancellationError() }
                playlistContents[playlist.id] = SpotifyPlaylistContents(songs: tracks, state: .ready)
                songs += tracks
            } catch SpotifyLibraryError.forbidden {
                skipped += 1
            }
        }
        guard generation == self.generation else { throw CancellationError() }
        onChange?()
        return (songs, skipped)
    }

    func loadPlaylist(id: String) async {
        let generation = generation
        guard playlistContents[id]?.state != .loading else { return }
        var contents = playlistContents[id] ?? SpotifyPlaylistContents()
        contents.state = .loading
        playlistContents[id] = contents
        defer { onChange?() }
        do {
            contents.songs = try await api.fetchPlaylistSongs(id: id)
            contents.state = .ready
        } catch SpotifyAuthError.signInRequired {
            contents = SpotifyPlaylistContents(state: .disconnected)
        } catch let error as SpotifyLibraryError {
            contents.state = .failed(error.localizedDescription)
        } catch {
            contents.state = .failed("Couldn't load playlist. Please try again.")
        }
        guard generation == self.generation else { return }
        playlistContents[id] = contents
    }


    /// Cache permissions separately for each Spotify account. Expired decisions stay hidden
    /// until checked again; a playlist version is not a permissions version.
    private func preparePlaylists(in updated: inout SpotifyLibrarySnapshot, userID: String) -> [SpotifyLibraryPlaylist] {
        let key = "spotify.playlistAccess." + Data(userID.utf8).base64EncodedString()
        accessCacheKey = key
        accessDecisions = defaults.data(forKey: key).flatMap {
            try? JSONDecoder().decode([String: SpotifyPlaylistAccessDecision].self, from: $0)
        } ?? [:]
        let ids = Set(updated.playlists.map(\.id))
        accessDecisions = accessDecisions.filter {
            let age = now().timeIntervalSince($0.value.checkedAt)
            return ids.contains($0.key) && age >= 0 && age < 24 * 60 * 60
        }
        var pending: [SpotifyLibraryPlaylist] = []
        updated.playlists = updated.playlists.filter { playlist in
            if playlist.owner?.id == userID { return true }
            if let cached = accessDecisions[playlist.id] { return cached.allowed }
            pending.append(playlist)
            return false
        }
        // Drop contents from playlists that disappeared or whose permission needs rechecking.
        let visibleIDs = Set(updated.playlists.map(\.id))
        playlistContents = playlistContents.filter { visibleIDs.contains($0.key) }
        saveAccessDecisions()
        updated.playlistCheckMessage = pending.isEmpty ? nil : "Checking shared playlists…"
        return pending
    }

    private func saveAccessDecisions() {
        guard let accessCacheKey, let data = try? JSONEncoder().encode(accessDecisions) else { return }
        defaults.set(data, forKey: accessCacheKey)
    }

    private func startPlaylistChecks(_ playlists: [SpotifyLibraryPlaylist], generation: UUID) {
        guard !playlists.isEmpty else { return }
        playlistCheckTask = Task { [weak self] in
            await self?.checkPlaylists(playlists, generation: generation)
        }
    }

    private func checkPlaylists(_ playlists: [SpotifyLibraryPlaylist], generation: UUID) async {
        var pending = ArraySlice(playlists)
        var failures = 0
        while !pending.isEmpty {
            guard generation == self.generation, !Task.isCancelled else { return }
            let playlist = pending.removeFirst()
            do {
                // Pace background checks to leave room for browsing and playback requests.
                try await pause(1)
                try Task.checkCancellation()
                guard generation == self.generation else { return }
                let allowed = try await api.checkPlaylistAccess(id: playlist.id)
                guard generation == self.generation, !Task.isCancelled else { return }
                accessDecisions[playlist.id] = SpotifyPlaylistAccessDecision(allowed: allowed, checkedAt: now())
                saveAccessDecisions()
                if allowed {
                    snapshot.playlists.append(playlist)
                    snapshot.playlists.sort { Track.sortKey($0.name) < Track.sortKey($1.name) }
                }
                failures = 0
                snapshot.playlistCheckMessage = pending.isEmpty ? nil : "Checking shared playlists…"
                onChange?()
            } catch is CancellationError {
                return
            } catch {
                guard generation == self.generation, !Task.isCancelled else { return }
                pending.insert(playlist, at: pending.startIndex)
                let delay: Double
                if case SpotifyLibraryError.rateLimited(let seconds) = error {
                    delay = Double(seconds)
                    snapshot.playlistCheckMessage = "Spotify is busy. Shared playlist checks will resume…"
                } else if error is SpotifyAuthError {
                    snapshot.playlistCheckMessage = "Reconnect to check shared playlists."
                    onChange?()
                    return
                } else {
                    failures += 1
                    guard failures <= 3 else {
                        snapshot.playlistCheckMessage = "Shared playlist checks paused."
                        onChange?()
                        return
                    }
                    delay = Double(failures * 10)
                    snapshot.playlistCheckMessage = "Shared playlist checks will retry…"
                }
                onChange?()
                do { try await pause(delay) } catch { return }
            }
        }
    }

    func refresh() async {
        guard state != .loading else { return }
        playlistCheckTask?.cancel()
        playlistCheckTask = nil
        generation = UUID()
        let generation = generation
        snapshot.playlistCheckMessage = nil
        state = .loading
        defer { onChange?() }
        do {
            let userID = try await api.fetchCurrentUserID()
            var updated = try await api.fetchLibrary()
            updated.userID = userID
            try Task.checkCancellation()
            guard generation == self.generation else { return }
            let pending = preparePlaylists(in: &updated, userID: userID)
            snapshot = updated
            state = .ready
            startPlaylistChecks(pending, generation: generation)
        } catch SpotifyAuthError.signInRequired {
            guard generation == self.generation else { return }
            playlistContents = [:]
            snapshot = SpotifyLibrarySnapshot()
            state = .disconnected
        } catch SpotifyAuthError.missingPermissions {
            guard generation == self.generation else { return }
            playlistContents = [:]
            snapshot = SpotifyLibrarySnapshot()
            state = .disconnected
        } catch is CancellationError {
            guard generation == self.generation else { return }
            state = .failed("Spotify library refresh was cancelled.")
        } catch let error as SpotifyLibraryError {
            guard generation == self.generation else { return }
            state = .failed(error.localizedDescription)
        } catch {
            guard generation == self.generation else { return }
            state = .failed("Couldn't load Spotify. Check your connection and try again.")
        }
    }
}
