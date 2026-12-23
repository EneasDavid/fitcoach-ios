import Domain
import Foundation
import SecurityKit
import Testing
@testable import DataKit

/// Answers by address, because a song takes several requests at once.
actor RoutedHTTP: HTTPRequesting {
    struct Answer: Sendable { var status = 200; var body = Data(); var finalURL: String? }
    private let routes: [(prefix: String, answer: Answer)]
    private let failure: URLError?
    private(set) var asked: [String] = []

    init(_ routes: [(String, Answer)], failure: URLError? = nil) { self.routes = routes.map { ($0.0, $0.1) }; self.failure = failure }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        asked.append(url.absoluteString)
        if let failure { throw failure }
        let answer = routes.first { url.absoluteString.hasPrefix($0.prefix) }?.answer ?? Answer(status: 404)
        return (answer.body, HTTPURLResponse(url: answer.finalURL.flatMap(URL.init(string:)) ?? url, statusCode: answer.status, httpVersion: nil, headerFields: nil)!)
    }

    static func text(_ body: String, status: Int = 200) -> Answer { Answer(status: status, body: Data(body.utf8)) }
}

@Suite("MusicLinkResolver")
struct MusicLinkResolverTests {
    static let spotifyLink = "https://open.spotify.com/track/2KH16WveTQWT6KOG9Rg6e2"

    @Test("Spotify: title and cover from oEmbed, artist from the page")
    func spotify() async throws {
        let http = RoutedHTTP([
            ("https://open.spotify.com/oembed", RoutedHTTP.text(#"{"title":"Eye of the Tiger","thumbnail_url":"https://image-cdn-ak.spotifycdn.com/image/x","type":"rich"}"#)),
            (Self.spotifyLink, RoutedHTTP.text(#"<html><meta property="og:description" content="Survivor &amp; Friends · Eye Of The Tiger · Song · 1982"/></html>"#)),
            ("https://image-cdn-ak.spotifycdn.com/", RoutedHTTP.text("cover")),
        ])
        let song = try await MusicLinkResolver(http: http, processArtwork: { $0 + Data([0]) }).resolve(Self.spotifyLink + "?si=tracking")
        #expect(song.title == "Eye of the Tiger" && song.artist == "Survivor & Friends" && song.artwork == Data("cover".utf8) + Data([0]))
        #expect(await http.asked.allSatisfy { !$0.contains("tracking") })              // the student's sharing id never travels
    }

    @Test("Without the artist or the cover the song still comes, for the student to complete")
    func spotifyPartial() async throws {
        let http = RoutedHTTP([("https://open.spotify.com/oembed", RoutedHTTP.text(#"{"title":"Song","thumbnail_url":"https://evil.com/x.jpg"}"#))])
        let song = try await MusicLinkResolver(http: http).resolve(Self.spotifyLink)
        #expect(song.title == "Song" && song.artist.isEmpty && song.artwork == nil)
        #expect(await !http.asked.contains { $0.contains("evil.com") })
    }

    @Test("Deezer: one public request, and its 200-with-an-error means the song isn't there")
    func deezer() async throws {
        let good = RoutedHTTP([("https://api.deezer.com/track/3135556", RoutedHTTP.text(#"{"id":3135556,"title":"Harder, Better, Faster, Stronger","artist":{"name":"Daft Punk"},"album":{"cover_medium":"https://cdn-images.dzcdn.net/a.jpg"}}"#)),
                               ("https://cdn-images.dzcdn.net/", RoutedHTTP.text("cover"))])
        let song = try await MusicLinkResolver(http: good).resolve("https://www.deezer.com/br/track/3135556")
        #expect(song.title == "Harder, Better, Faster, Stronger" && song.artist == "Daft Punk" && song.artwork != nil)
        let missing = RoutedHTTP([("https://api.deezer.com/", RoutedHTTP.text(#"{"error":{"type":"DataException","code":800}}"#))])
        await #expect(throws: MusicLinkError.notFound(.deezer)) { try await MusicLinkResolver(http: missing).resolve("https://www.deezer.com/track/1") }
    }

    @Test("YouTube Music: the artist comes out of the video's title or its channel", arguments: [
        ("Survivor - Eye Of The Tiger (Official HD Video)", "SurvivorVEVO", "Eye Of The Tiger", "Survivor"),
        ("Eye of the Tiger", "Survivor - Topic", "Eye of the Tiger", "Survivor"),
        ("Alceu Valença – Anunciação [Clipe Oficial]", "Canal", "Anunciação", "Alceu Valença"),
        ("Some Song", "BandVEVO", "Some Song", "Band"),
    ])
    func youTube(_ video: String, _ channel: String, _ title: String, _ artist: String) {
        let song = MusicLinkResolver.song(fromVideo: video, channel: channel)
        #expect(song.title == title && song.artist == artist)
    }

    @Test("Short links are followed, by redirect or through the page they answer with")
    func short() async throws {
        let track = ("https://api.deezer.com/track/77", RoutedHTTP.text(#"{"title":"T","artist":{"name":"A"}}"#))
        let redirect = RoutedHTTP([("https://link.deezer.com/s/x", .init(finalURL: "https://www.deezer.com/br/track/77?host=0")), track])
        #expect(try await MusicLinkResolver(http: redirect).resolve("https://link.deezer.com/s/x").link.trackID == "77")
        let page = RoutedHTTP([("https://link.deezer.com/s/x", RoutedHTTP.text(#"<a href="https://www.deezer.com/en/track/77">"#)), track])
        #expect(try await MusicLinkResolver(http: page).resolve("https://link.deezer.com/s/x").link.trackID == "77")
        let elsewhere = RoutedHTTP([("https://link.deezer.com/s/x", .init(finalURL: "https://evil.com/track/77"))])
        await #expect(throws: MusicLinkError.notASong(.deezer)) { try await MusicLinkResolver(http: elsewhere).resolve("https://link.deezer.com/s/x") }
    }

    @Test("Each failure is told apart")
    func failures() async {
        let link = "https://music.youtube.com/watch?v=btPJPFnesV4"
        await #expect(throws: MusicLinkError.unsupported) { try await MusicLinkResolver(http: RoutedHTTP([])).resolve("hello") }
        await #expect(throws: MusicLinkError.notASong(.spotify)) { try await MusicLinkResolver(http: RoutedHTTP([])).resolve("https://open.spotify.com/album/x") }
        await #expect(throws: MusicLinkError.offline) { try await MusicLinkResolver(http: RoutedHTTP([], failure: URLError(.notConnectedToInternet))).resolve(link) }
        await #expect(throws: CancellationError.self) { try await MusicLinkResolver(http: RoutedHTTP([], failure: URLError(.cancelled))).resolve(link) }
        for (status, expected) in [(401, MusicLinkError.notFound(.youtubeMusic)), (404, .notFound(.youtubeMusic)), (500, .serviceUnavailable(.youtubeMusic)), (429, .serviceUnavailable(.youtubeMusic))] {
            await #expect(throws: expected) { try await MusicLinkResolver(http: RoutedHTTP([("https://", RoutedHTTP.text("", status: status))])).resolve(link) }
        }
        await #expect(throws: MusicLinkError.serviceUnavailable(.youtubeMusic)) { try await MusicLinkResolver(http: RoutedHTTP([("https://", RoutedHTTP.text("<html>"))])).resolve(link) }
    }

    @Test("Covers come only from the services' own image hosts, over https")
    func imageHosts() {
        for (address, allowed) in [("https://i.scdn.co/x", true), ("https://i.ytimg.com/x", true), ("https://scdn.co.evil.com/x", false), ("https://notscdn.co/x", false), ("http://i.scdn.co/x", false)] {
            #expect(MusicLinkResolver.isAllowedImage(URL(string: address)!) == allowed, "\(address)")
        }
    }
}

@Suite("Last.fm")
struct LastFMTests {
    static let page = """
    {"recenttracks":{"track":[
      {"artist":{"#text":"Daft Punk"},"name":"Aerodynamic","@attr":{"nowplaying":"true"}},
      {"artist":{"#text":"Survivor"},"name":"Eye of the Tiger","date":{"uts":"1704132300","#text":"x"}},
      {"artist":{"#text":"Queen"},"name":"Don't Stop Me Now","date":{"uts":"1704132200","#text":"x"}}],"@attr":{"user":"ana"}}}
    """

    func client(_ body: String, status: Int = 200, user: String? = "ana") throws -> (LastFMHistoryClient, RoutedHTTP, LastFMAccount) {
        let http = RoutedHTTP([("https://ws.audioscrobbler.com/", RoutedHTTP.text(body, status: status))])
        let account = LastFMAccount(secrets: InMemorySecureStore())
        if let user { try account.save(user) }
        return (LastFMHistoryClient(apiKey: "key", account: account, http: http), http, account)
    }

    @Test("Reads what was played, oldest first, without the one still playing; lengths are bounded guesses")
    func reads() async throws {
        let (client, http, _) = try client(Self.page)
        let plays = try await client.recentlyPlayed(after: Date(timeIntervalSince1970: 1_704_000_000))
        #expect(plays.map(\.title) == ["Don't Stop Me Now", "Eye of the Tiger"] && plays.map(\.artist) == ["Queen", "Survivor"])
        #expect(plays[0].durationSeconds == 100 && plays[1].durationSeconds == LastFMHistoryClient.assumedLength)
        #expect(plays.allSatisfy { $0.provider == .lastfm })
        let asked = await http.asked.first ?? ""
        #expect(asked.contains("method=user.getrecenttracks") && asked.contains("user=ana") && asked.contains("from=1704000000"))
    }

    @Test("A single track arrives as an object, and an empty day as nothing")
    func shapes() throws {
        let one = #"{"recenttracks":{"track":{"artist":{"name":"A"},"name":"T","date":{"uts":"1704132300"}}}}"#
        #expect(try LastFMHistoryClient.parse(Data(one.utf8)).map(\.artist) == ["A"])
        #expect(try LastFMHistoryClient.parse(Data(#"{"recenttracks":{"track":[]}}"#.utf8)).isEmpty)
        #expect(throws: IntegrationError.malformedResponse) { try LastFMHistoryClient.parse(Data("<html>".utf8)) }
    }

    @Test("Connecting checks the profile before remembering it; unknown and hidden profiles are refused")
    func connects() async throws {
        let (good, _, account) = try client(Self.page, user: nil)
        #expect(await !good.isConnected)
        try await good.connect(user: " https://www.last.fm/user/ana ")
        #expect(account.userName == "ana")
        #expect(await good.isConnected)
        account.disconnect()
        #expect(account.userName == nil)
        await #expect(throws: IntegrationError.unauthorized) { try await good.recentlyPlayed(after: Date()) }

        for code in [6, 17] {
            let (bad, _, empty) = try client(#"{"error":\#(code),"message":"no"}"#, status: 404, user: nil)
            await #expect(throws: IntegrationError.unauthorized) { try await bad.connect(user: "ghost") }
            #expect(empty.userName == nil)
        }
        await #expect(throws: IntegrationError.unauthorized) { try await good.connect(user: "a b&c") }
    }

    @Test("Limits and outages are not mistaken for a bad profile")
    func errors() async throws {
        let (busy, _, _) = try client(#"{"error":29,"message":"slow down"}"#)
        await #expect(throws: IntegrationError.rateLimited(retryAfter: nil)) { try await busy.recentlyPlayed(after: Date()) }
        let (down, _, _) = try client("", status: 503)
        await #expect(throws: IntegrationError.server(status: 503)) { try await down.recentlyPlayed(after: Date()) }
        let (odd, _, _) = try client(#"{"error":8}"#, status: 500)
        await #expect(throws: IntegrationError.server(status: 500)) { try await odd.recentlyPlayed(after: Date()) }
    }

    struct Source: MusicHistoryProviding {
        let provider: MusicProvider
        let on: Bool
        var isConnected: Bool { get async { on } }
        func recentlyPlayed(after date: Date) async throws -> [TrackPlay] { [TrackPlay(provider: provider, trackID: "1", title: "t", artist: "a", startedAt: date, durationSeconds: 1)] }
    }

    @Test("Only the first connected source is read, so a play reported to both is counted once")
    func preferred() async throws {
        let both = PreferredMusicHistory([Source(provider: .spotify, on: true), Source(provider: .lastfm, on: true)])
        #expect(try await both.recentlyPlayed(after: Date()).map(\.provider) == [.spotify])
        let second = PreferredMusicHistory([Source(provider: .spotify, on: false), Source(provider: .lastfm, on: true)])
        #expect(try await second.recentlyPlayed(after: Date()).map(\.provider) == [.lastfm])
        let none = PreferredMusicHistory([Source(provider: .spotify, on: false)])
        #expect(await !none.isConnected && none.provider == .spotify)
        await #expect(throws: IntegrationError.unauthorized) { try await none.recentlyPlayed(after: Date()) }
    }
}

@Suite("Account deletion")
struct AccountDeletionTests {
    func delete(_ http: RoutedHTTP) async throws {
        try await AccountDeletionClient(baseURL: URL(string: "https://api.example.com")!, credentials: FixedHeaders(), http: http).deleteAccount()
    }

    @Test("Asks the server, and tells a stale sign-in, no network and a failure apart")
    func outcomes() async throws {
        let ok = RoutedHTTP([("https://api.example.com/deleteAccount", RoutedHTTP.text(#"{"ok":true}"#))])
        try await delete(ok)
        #expect(await ok.asked == ["https://api.example.com/deleteAccount"])
        await #expect(throws: AccountDeletionError.wrongPassword) { try await delete(RoutedHTTP([("https://", RoutedHTTP.text("", status: 401))])) }
        await #expect(throws: AccountDeletionError.failed) { try await delete(RoutedHTTP([("https://", RoutedHTTP.text("", status: 500))])) }
        await #expect(throws: AccountDeletionError.offline) { try await delete(RoutedHTTP([], failure: URLError(.notConnectedToInternet))) }
    }

    @Test("The demo directory erases a student only with the right password, and the CPF is free again")
    func directory() async throws {
        let directory = RegistrationDirectory()
        try await directory.seedActive(cpf: "390.533.447-05", fullName: "Aluno Demo", trainerID: "t", studentID: "s", email: "a@b.co", age: 29, gender: .male,
                                       heightCm: 178, weightKg: 82, password: "demo123")
        #expect(await directory.removeStudent("s", password: "wrong") == false)
        #expect(await directory.removeStudent("s", password: "demo123"))
        #expect(await directory.registration(forStudent: "s") == nil)
        _ = try await directory.register(cpf: "390.533.447-05", fullName: "Aluno Demo", trainerID: "t")
    }
}
