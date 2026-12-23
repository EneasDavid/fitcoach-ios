import Domain
import Foundation
import SecurityKit

/// Reads a song's title, artist and cover from the service's own public, key-free endpoints:
///   Spotify        `open.spotify.com/oembed` (title + cover) and the page's `og:description` (artist)
///   Deezer         `api.deezer.com/track/{id}`
///   YouTube Music  `www.youtube.com/oembed`
/// Nothing about the student is sent: no account, no token, no cookie (the session is ephemeral). Only these hosts are ever contacted, and
/// covers are only downloaded from the services' own image hosts.
public struct MusicLinkResolver: MusicLinkResolving {
    static let maxImageBytes = 3_000_000
    /// Image hosts, matched as the host itself or a subdomain of it.
    static let imageHosts = ["scdn.co", "spotifycdn.com", "dzcdn.net", "ytimg.com"]

    private let http: any HTTPRequesting
    /// Shrinks a cover to what a card carries; `nil` drops it.
    private let processArtwork: @Sendable (Data) -> Data?

    public init(http: any HTTPRequesting = URLSessionRequester(), processArtwork: @escaping @Sendable (Data) -> Data? = { $0 }) {
        self.http = http
        self.processArtwork = processArtwork
    }

    public func resolve(_ text: String) async throws -> SongDetails {
        switch MusicLink.parse(text) {
        case .song(let link): return try await details(link)
        case .short(let provider, let url): return try await details(expand(url, provider))
        case .notASong(let provider): throw MusicLinkError.notASong(provider)
        case .unsupported: throw MusicLinkError.unsupported
        }
    }

    /// Follows a short link to the song it stands for.
    private func expand(_ url: URL, _ provider: MusicProvider) async throws -> MusicLink {
        let (data, response) = try await get(url, provider)
        if let final = response.url, case .song(let link) = MusicLink.parse(final.absoluteString), link.provider == provider { return link }
        // Some short links answer with a page that redirects by script: the song's address is in it.
        let page = String(decoding: data.prefix(400_000), as: UTF8.self)
        let pattern = provider == .spotify ? #"open\.spotify\.com/(?:intl-[a-z]+/)?track/[A-Za-z0-9]{22}"# : #"www\.deezer\.com/(?:[a-z]{2}/)?track/[0-9]+"#
        if let range = page.range(of: pattern, options: .regularExpression), case .song(let link) = MusicLink.parse(String(page[range])) { return link }
        throw MusicLinkError.notASong(provider)
    }

    private func details(_ link: MusicLink) async throws -> SongDetails {
        switch link.provider {
        case .spotify: return try await spotify(link)
        case .deezer: return try await deezer(link)
        case .youtubeMusic: return try await youTube(link)
        case .lastfm: throw MusicLinkError.unsupported
        }
    }

    // MARK: Spotify

    private func spotify(_ link: MusicLink) async throws -> SongDetails {
        // The artist is a nicety (the student can type it), so the page may fail without failing the song.
        async let artist = spotifyArtist(link)
        let body: OEmbed = try await json(oEmbed("https://open.spotify.com/oembed", link.url), link.provider)
        let cover = await artwork(body.thumbnail_url)
        return SongDetails(link: link, title: body.title, artist: await artist ?? "", artwork: cover)
    }

    private func spotifyArtist(_ link: MusicLink) async -> String? {
        guard let (data, _) = try? await get(link.url, .spotify) else { return nil }
        return Self.artist(inSpotifyPage: String(decoding: data.prefix(400_000), as: UTF8.self))
    }

    /// `<meta property="og:description" content="Artist · Album · Song · 1987"/>`
    static func artist(inSpotifyPage html: String) -> String? {
        guard let tag = html.range(of: #"<meta property="og:description" content="[^"]*""#, options: .regularExpression) else { return nil }
        let content = html[tag].components(separatedBy: "content=\"").last?.dropLast() ?? ""
        let parts = unescaped(String(content)).components(separatedBy: " · ")
        guard parts.count >= 3, let artist = parts.first, !artist.isEmpty else { return nil }
        return artist
    }

    static func unescaped(_ text: String) -> String {
        [("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    // MARK: Deezer

    private struct DeezerTrack: Decodable {
        struct Artist: Decodable { let name: String }
        struct Album: Decodable { let cover_medium: String? }
        let title: String?
        let artist: Artist?
        let album: Album?
    }

    private func deezer(_ link: MusicLink) async throws -> SongDetails {
        let track: DeezerTrack = try await json(URL(string: "https://api.deezer.com/track/\(link.trackID)")!, link.provider)
        // Deezer answers 200 with an `error` object for a song it doesn't have.
        guard let title = track.title, !title.isEmpty else { throw MusicLinkError.notFound(.deezer) }
        return SongDetails(link: link, title: title, artist: track.artist?.name ?? "", artwork: await artwork(track.album?.cover_medium))
    }

    // MARK: YouTube Music

    private func youTube(_ link: MusicLink) async throws -> SongDetails {
        // The oEmbed endpoint knows the video by its youtube.com address.
        let video = URL(string: "https://www.youtube.com/watch?v=\(link.trackID)")!
        let body: OEmbed = try await json(oEmbed("https://www.youtube.com/oembed", video), link.provider)
        let (title, artist) = Self.song(fromVideo: body.title, channel: body.author_name ?? "")
        return SongDetails(link: link, title: title, artist: artist, artwork: await artwork(body.thumbnail_url))
    }

    /// "Survivor - Eye Of The Tiger (Official HD Video)" by "SurvivorVEVO" → ("Eye Of The Tiger", "Survivor"). Songs published by the
    /// label ("Survivor - Topic") already have a clean title.
    static func song(fromVideo title: String, channel: String) -> (title: String, artist: String) {
        let topic = " - Topic"
        if channel.hasSuffix(topic) { return (title, String(channel.dropLast(topic.count))) }
        let clean = title.replacingOccurrences(of: #"\s*[\(\[][^\)\]]*(official|oficial|video|vídeo|clipe|audio|áudio|lyric|letra|visualizer|remaster|4k|hd)[^\)\]]*[\)\]]"#,
                                               with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
        for separator in [" - ", " – ", " — "] {
            guard let range = clean.range(of: separator) else { continue }
            let artist = clean[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
            let song = clean[range.upperBound...].trimmingCharacters(in: .whitespaces)
            if !artist.isEmpty, !song.isEmpty { return (song, artist) }
        }
        return (clean.isEmpty ? title : clean, channel.replacingOccurrences(of: "VEVO", with: ""))
    }

    // MARK: Requests

    private struct OEmbed: Decodable { let title: String; let author_name: String?; let thumbnail_url: String? }

    private func oEmbed(_ endpoint: String, _ page: URL) -> URL {
        var components = URLComponents(string: endpoint)!
        components.queryItems = [URLQueryItem(name: "url", value: page.absoluteString), URLQueryItem(name: "format", value: "json")]
        return components.url!
    }

    private func json<T: Decodable>(_ url: URL, _ provider: MusicProvider) async throws -> T {
        let (data, _) = try await get(url, provider)
        guard let value = try? JSONDecoder().decode(T.self, from: data) else { throw MusicLinkError.serviceUnavailable(provider) }
        return value
    }

    private func get(_ url: URL, _ provider: MusicProvider) async throws -> (Data, HTTPURLResponse) {
        let request = URLRequest(url: url, timeoutInterval: 12)
        let data: Data, response: HTTPURLResponse
        do { (data, response) = try await http.send(request) } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw MusicLinkError.offline
        }
        switch response.statusCode {
        case 200..<300: return (data, response)
        case 400, 401, 403, 404: throw MusicLinkError.notFound(provider)          // private and removed videos answer 401/403/404
        default: throw MusicLinkError.serviceUnavailable(provider)
        }
    }

    /// The cover, or `nil`: a card without a cover is fine, a card that failed because of one isn't.
    private func artwork(_ address: String?) async -> Data? {
        guard let address, let url = URL(string: address), Self.isAllowedImage(url),
              let (data, response) = try? await http.send(URLRequest(url: url, timeoutInterval: 12)),
              (200..<300).contains(response.statusCode), data.count <= Self.maxImageBytes else { return nil }
        return processArtwork(data)
    }

    static func isAllowedImage(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return imageHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}
