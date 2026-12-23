import Foundation

/// A link to **one song** at Spotify, Deezer or YouTube Music, understood without a network call.
///
/// Liberal in what it accepts (Postel): the whole text a "Share" button produces ("Listen to X … https://…"), regional paths, tracking
/// parameters, `spotify:` URIs. Strict in what it returns: a canonical https URL on the service's own host, so nothing else can be opened.
public struct MusicLink: Equatable, Hashable, Sendable {
    public let provider: MusicProvider
    public let trackID: String

    public init(provider: MusicProvider, trackID: String) {
        self.provider = provider
        self.trackID = trackID
    }

    public var url: URL {
        switch provider {
        case .spotify: return URL(string: "https://open.spotify.com/track/\(trackID)")!
        case .deezer: return URL(string: "https://www.deezer.com/track/\(trackID)")!
        case .youtubeMusic, .lastfm: return URL(string: "https://music.youtube.com/watch?v=\(trackID)")!
        }
    }

    public enum Parsed: Equatable, Sendable {
        case song(MusicLink)
        /// A short link (`spotify.link`, `link.deezer.com`): only the service can say which song it is.
        case short(MusicProvider, URL)
        /// A real link to an album, playlist, artist… of a supported service.
        case notASong(MusicProvider)
        case unsupported
    }

    /// Reads the first link of a supported service found in `text`.
    public static func parse(_ text: String) -> Parsed {
        var fallback = Parsed.unsupported
        for token in text.split(whereSeparator: { $0.isWhitespace || $0 == "<" || $0 == ">" || $0 == "\"" }) {
            switch parse(token: String(token)) {
            case .unsupported: continue
            case .notASong(let provider): fallback = .notASong(provider)
            case let found: return found
            }
        }
        return fallback
    }

    private static func parse(token: String) -> Parsed {
        if token.lowercased().hasPrefix("spotify:") {
            let parts = token.split(separator: ":").map(String.init)
            guard parts.count == 3, parts[1] == "track", isSpotifyID(parts[2]) else { return .notASong(.spotify) }
            return .song(MusicLink(provider: .spotify, trackID: parts[2]))
        }
        // "open.spotify.com/track/…" typed without the scheme is understood too.
        let lowered = token.lowercased()
        let absolute = lowered.hasPrefix("https://") || lowered.hasPrefix("http://") ? token : "https://" + token
        guard var components = URLComponents(string: absolute), let host = components.host?.lowercased(),
              components.user == nil, components.password == nil, components.port == nil else { return .unsupported }
        components.scheme = "https"
        let path = components.path.split(separator: "/").map(String.init)

        switch host {
        case "open.spotify.com", "play.spotify.com":
            guard let id = value(after: "track", in: path), isSpotifyID(id) else { return .notASong(.spotify) }
            return .song(MusicLink(provider: .spotify, trackID: id))
        case "spotify.link", "spotify.app.link":
            return short(.spotify, components, path)
        case "deezer.com", "www.deezer.com":
            guard let id = value(after: "track", in: path), isNumeric(id) else { return .notASong(.deezer) }
            return .song(MusicLink(provider: .deezer, trackID: id))
        case "link.deezer.com", "deezer.page.link", "dzr.page.link":
            return short(.deezer, components, path)
        case "music.youtube.com", "www.youtube.com", "youtube.com", "m.youtube.com":
            guard path.first == "watch", let id = components.queryItems?.first(where: { $0.name == "v" })?.value, isYouTubeID(id) else {
                return .notASong(.youtubeMusic)
            }
            return .song(MusicLink(provider: .youtubeMusic, trackID: id))
        case "youtu.be":
            guard let id = path.first, isYouTubeID(id) else { return .notASong(.youtubeMusic) }
            return .song(MusicLink(provider: .youtubeMusic, trackID: id))
        default:
            return .unsupported
        }
    }

    private static func short(_ provider: MusicProvider, _ components: URLComponents, _ path: [String]) -> Parsed {
        guard !path.isEmpty, let url = components.url else { return .unsupported }
        return .short(provider, url)
    }

    private static func value(after key: String, in path: [String]) -> String? {
        guard let index = path.firstIndex(of: key), path.indices.contains(index + 1) else { return nil }
        return path[index + 1]
    }

    private static func isASCIIAlphanumeric(_ character: Character) -> Bool { character.isASCII && (character.isLetter || character.isNumber) }
    private static func isSpotifyID(_ id: String) -> Bool { id.count == 22 && id.allSatisfy(isASCIIAlphanumeric) }
    private static func isNumeric(_ id: String) -> Bool { (1...20).contains(id.count) && id.allSatisfy { $0.isASCII && $0.isNumber } }
    private static func isYouTubeID(_ id: String) -> Bool { id.count == 11 && id.allSatisfy { isASCIIAlphanumeric($0) || $0 == "-" || $0 == "_" } }
}

/// What a service says about a song. `artist` may be empty: Spotify's public endpoint gives the title and the cover only.
public struct SongDetails: Equatable, Sendable {
    public var link: MusicLink
    public var title: String
    public var artist: String
    /// The cover as the service sent it (the app shrinks it before keeping it).
    public var artwork: Data?

    public init(link: MusicLink, title: String, artist: String, artwork: Data? = nil) {
        self.link = link
        self.title = title
        self.artist = artist
        self.artwork = artwork
    }
}

public enum MusicLinkError: Error, Equatable, Sendable {
    case unsupported
    case notASong(MusicProvider)
    /// The service doesn't know this song (removed, private or not available).
    case notFound(MusicProvider)
    case offline
    case serviceUnavailable(MusicProvider)
}

/// Turns whatever the student pasted into a song.
public protocol MusicLinkResolving: Sendable {
    func resolve(_ text: String) async throws -> SongDetails
}

/// The same song at another service: a search page, because no public API maps one catalogue onto another.
public enum MusicSearch {
    public static let services: [MusicProvider] = [.spotify, .deezer, .youtubeMusic]

    public static func url(title: String, artist: String, at provider: MusicProvider) -> URL? {
        let query = [title, artist].filter { !$0.isEmpty }.joined(separator: " ")
        guard !query.isEmpty else { return nil }
        // `/` and `?` would split the path, so only unreserved characters stay as they are.
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        switch provider {
        case .spotify: return URL(string: "https://open.spotify.com/search/\(encoded)")
        case .deezer: return URL(string: "https://www.deezer.com/search/\(encoded)")
        case .youtubeMusic: return URL(string: "https://music.youtube.com/search?q=\(encoded)")
        case .lastfm: return nil
        }
    }

    /// Where tapping a song goes: its own page when the student added it, a Spotify search otherwise.
    public static func url(for track: PostTrack) -> URL? {
        // Parsed again on purpose: a stored string never decides on its own what gets opened.
        if let link = track.link, case .song(let song) = MusicLink.parse(link) { return song.url }
        return url(title: track.title, artist: track.artist, at: .spotify)
    }
}
