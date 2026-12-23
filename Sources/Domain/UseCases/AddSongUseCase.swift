import Foundation

/// Puts a song the student chose on one of their cards, or makes a new card for it.
public struct AddSongUseCase: Sendable {
    public enum Failure: Error, Equatable, Sendable { case tooManySongs }

    public let posts: any PostRepository
    public let composer: PostComposer
    public let now: @Sendable () -> Date

    public init(posts: any PostRepository, composer: PostComposer = PostComposer(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.posts = posts
        self.composer = composer
        self.now = now
    }

    /// - Parameter post: the card to add it to; `nil` creates a card for the song.
    @discardableResult
    public func execute(_ song: SongDetails, to post: ActivityPost?, studentID: UserID, deviceID: String) async throws -> ActivityPost {
        let link = song.link.url.absoluteString
        let track = PostTrack(title: Self.clean(song.title, 120), artist: Self.clean(song.artist, 120), plays: 1,
                              provider: song.link.provider, link: link, artwork: song.artwork)
        guard var target = post else {
            let created = composer.songPost(track, studentID: studentID, deviceID: deviceID, now: now())
            // The same song again on the same day updates its card; the version of the stored one must carry on.
            if var existing = try await posts.posts(studentID: studentID).first(where: { $0.id == created.id }) {
                existing.tracks = created.tracks
                return try await posts.save(existing)
            }
            return try await posts.save(created)
        }
        target.tracks.removeAll { $0.link == link }
        guard target.tracks.filter(\.isAddedByStudent).count < ActivityPost.maxAddedSongs else { throw Failure.tooManySongs }
        target.tracks = Array(([track] + target.tracks).prefix(10))
        return try await posts.save(target)
    }

    public func remove(link: String, from post: ActivityPost) async throws -> ActivityPost {
        var target = post
        target.tracks.removeAll { $0.link == link }
        return try await posts.save(target)
    }

    static func clean(_ text: String, _ limit: Int) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit))
    }
}
