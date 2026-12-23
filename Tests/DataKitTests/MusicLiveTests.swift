import Domain
import Foundation
import SecurityKit
import Testing
@testable import DataKit

private let live = ProcessInfo.processInfo.environment["FITCOACH_LIVE_MUSIC"] == "1"
private let lastfmKey = ProcessInfo.processInfo.environment["LASTFM_API_KEY"].flatMap { $0.isEmpty ? nil : $0 }

/// The real services, over the network, with the code the app ships. Off unless `FITCOACH_LIVE_MUSIC=1` (see .github/workflows/music-live.yml).
@Suite("MusicLiveTests", .enabled(if: live), .serialized)
struct MusicLiveTests {
    @Test("Each service answers with the right song and a cover", arguments: [
        ("https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC", "Never Gonna Give You Up", "Rick Astley"),
        ("https://www.deezer.com/track/3135556", "Harder, Better, Faster, Stronger", "Daft Punk"),
        ("https://music.youtube.com/watch?v=dQw4w9WgXcQ", "Never Gonna Give You Up", "Rick Astley"),
    ])
    func song(_ link: String, _ title: String, _ artist: String) async throws {
        let song = try await MusicLinkResolver().resolve(link)
        print("LIVE \(song.link.provider.displayName): \(song.title) — \(song.artist), cover \(song.artwork?.count ?? 0) bytes")
        #expect(song.title.localizedCaseInsensitiveContains(title))
        #expect(song.artist.localizedCaseInsensitiveContains(artist))
        #expect((song.artwork?.count ?? 0) > 1_000)
    }

    @Test("A song that doesn't exist is reported as missing, not as an outage")
    func missing() async {
        await #expect(throws: MusicLinkError.notFound(.deezer)) { try await MusicLinkResolver().resolve("https://www.deezer.com/track/99999999999999") }
    }

    @Test("Last.fm answers for its own documentation's user", .enabled(if: lastfmKey != nil))
    func lastfm() async throws {
        let account = LastFMAccount(secrets: InMemorySecureStore())
        try await LastFMHistoryClient(apiKey: lastfmKey ?? "", account: account).connect(user: "rj")
        #expect(account.userName == "rj")
    }
}
