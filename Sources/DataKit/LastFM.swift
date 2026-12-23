import Domain
import Foundation
import SecurityKit

/// Listening history through Last.fm, which many players (Spotify, Deezer and others) can report plays to.
///
/// `user.getRecentTracks` needs an API key and a user name, no login. The key identifies the app; it is **not** the shared secret, which
/// this app neither needs nor ships. What it reads is whatever the profile already shows publicly, so a hidden profile answers "unauthorized".
public struct LastFMHistoryClient: MusicHistoryProviding {
    public let provider: MusicProvider = .lastfm

    private let apiKey: String
    private let account: LastFMAccount
    private let http: any HTTPRequesting

    public init(apiKey: String, account: LastFMAccount, http: any HTTPRequesting = URLSessionRequester()) {
        self.apiKey = apiKey
        self.account = account
        self.http = http
    }

    public var isConnected: Bool { get async { account.userName != nil } }

    public func recentlyPlayed(after date: Date) async throws -> [TrackPlay] {
        guard let user = account.userName else { throw IntegrationError.unauthorized }
        return try await plays(user: user, after: date)
    }

    /// Checks that the profile exists and is readable, then remembers it.
    public func connect(user raw: String) async throws {
        guard let user = LastFMAccount.normalized(raw) else { throw IntegrationError.unauthorized }
        _ = try await plays(user: user, after: nil, limit: 1)
        try account.save(user)
    }

    private func plays(user: String, after date: Date?, limit: Int = 200) async throws -> [TrackPlay] {
        var components = URLComponents(string: "https://ws.audioscrobbler.com/2.0/")!
        components.queryItems = [URLQueryItem(name: "method", value: "user.getrecenttracks"), URLQueryItem(name: "user", value: user),
                                 URLQueryItem(name: "api_key", value: apiKey), URLQueryItem(name: "format", value: "json"),
                                 URLQueryItem(name: "limit", value: String(limit))]
        if let date { components.queryItems?.append(URLQueryItem(name: "from", value: String(Int(date.timeIntervalSince1970)))) }
        let (data, response) = try await http.send(URLRequest(url: components.url!, timeoutInterval: 20))
        if let failure = try? JSONDecoder().decode(Failure.self, from: data) {
            switch failure.error {
            case 6, 17: throw IntegrationError.unauthorized                        // no such user / the profile hides its recent tracks
            case 29: throw IntegrationError.rateLimited(retryAfter: nil)
            default: throw IntegrationError.server(status: response.statusCode)
            }
        }
        guard (200..<300).contains(response.statusCode) else { throw IntegrationError.server(status: response.statusCode) }
        return try Self.parse(data)
    }

    /// Last.fm gives when a song started but not how long it is. It is taken to last until the next one began, at most
    /// `assumedLength` — enough to say what was playing when a set was completed.
    static let assumedLength = 240

    static func parse(_ data: Data) throws -> [TrackPlay] {
        guard let page = try? JSONDecoder().decode(Page.self, from: data) else { throw IntegrationError.malformedResponse }
        let started = page.recenttracks.track.compactMap { track -> (Date, Track)? in
            // The song playing right now has no date yet: it comes in the next import, once it has been scrobbled.
            guard let stamp = track.date.flatMap({ TimeInterval($0.uts) }) else { return nil }
            return (Date(timeIntervalSince1970: stamp), track)
        }.sorted { $0.0 < $1.0 }
        return started.enumerated().map { index, entry in
            let (start, track) = entry
            let gap = index + 1 < started.count ? Int(started[index + 1].0.timeIntervalSince(start)) : assumedLength
            let artist = track.artist.text
            return TrackPlay(provider: .lastfm, trackID: "\(artist)|\(track.name)".lowercased(), title: track.name, artist: artist,
                             startedAt: start, durationSeconds: min(max(gap, 0), assumedLength))
        }
    }

    private struct Failure: Decodable { let error: Int }
    private struct Page: Decodable { let recenttracks: Recent }
    private struct Recent: Decodable {
        let track: [Track]
        private enum CodingKeys: String, CodingKey { case track }
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            // One track arrives as an object instead of a list.
            if let many = try? container.decode([Track].self, forKey: .track) { track = many } else {
                track = (try? container.decode(Track.self, forKey: .track)).map { [$0] } ?? []
            }
        }
    }
    private struct Track: Decodable { let name: String; let artist: Artist; let date: Stamp? }
    private struct Artist: Decodable {
        let text: String
        private enum CodingKeys: String, CodingKey { case text = "#text", name }
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            text = try container.decodeIfPresent(String.self, forKey: .text) ?? container.decode(String.self, forKey: .name)
        }
    }
    private struct Stamp: Decodable { let uts: String }
}

/// The Last.fm user name the student chose, in the Keychain with the other connections.
public struct LastFMAccount: Sendable {
    static let key = "lastfm.user"
    private let secrets: any SecureStoring

    public init(secrets: any SecureStoring) { self.secrets = secrets }

    public var userName: String? {
        guard let data = try? secrets.data(forKey: Self.key) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func save(_ user: String) throws { try secrets.set(Data(user.utf8), forKey: Self.key) }
    public func disconnect() { try? secrets.remove(forKey: Self.key) }

    /// Accepts "name", "@name" and the profile's address.
    static func normalized(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = text.range(of: "last.fm/", options: .caseInsensitive), let user = text[range.upperBound...].range(of: "user/") {
            text = String(text[user.upperBound...].prefix { $0 != "/" && $0 != "?" })
        }
        if text.hasPrefix("@") { text.removeFirst() }
        guard (2...15).contains(text.count), text.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }) else { return nil }
        return text
    }
}

/// One history out of several possible sources: the first connected one. Never two at once — Spotify can also report to Last.fm, and the
/// same play coming from both would be counted twice.
public struct PreferredMusicHistory: MusicHistoryProviding {
    private let sources: [any MusicHistoryProviding]

    public init(_ sources: [any MusicHistoryProviding]) { self.sources = sources }

    public var provider: MusicProvider { sources.first?.provider ?? .spotify }

    private func connected() async -> (any MusicHistoryProviding)? {
        for source in sources {
            if await source.isConnected { return source }
        }
        return nil
    }

    public var isConnected: Bool { get async { await connected() != nil } }

    public func recentlyPlayed(after date: Date) async throws -> [TrackPlay] {
        guard let source = await connected() else { throw IntegrationError.unauthorized }
        return try await source.recentlyPlayed(after: date)
    }
}
