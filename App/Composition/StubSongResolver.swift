import Domain
import Foundation

/// Song links without a network, for UI tests: reads the link for real, answers with a fixed song.
struct StubSongResolver: MusicLinkResolving {
    func resolve(_ text: String) async throws -> SongDetails {
        switch MusicLink.parse(text) {
        case .song(let link): return SongDetails(link: link, title: "Harder, Better, Faster, Stronger", artist: "Daft Punk")
        case .short(let provider, _), .notASong(let provider): throw MusicLinkError.notASong(provider)
        case .unsupported: throw MusicLinkError.unsupported
        }
    }
}
