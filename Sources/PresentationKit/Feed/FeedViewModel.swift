import Domain
import Foundation
import Observation

/// The student's feed: automatic cards (workout, PR with the song that was playing, playlist of the day, Strava activity).
@MainActor
@Observable
public final class FeedViewModel {
    public private(set) var posts: [ActivityPost] = []
    public private(set) var isLoaded = false

    public private(set) var errorMessage: String?

    @ObservationIgnored private let studentID: UserID
    @ObservationIgnored private let repository: any PostRepository
    /// Shrinks a picked photo to something a feed card (and a Firestore document) can carry; `nil` = unusable image.
    @ObservationIgnored private let processPhoto: (Data) -> Data?

    /// Mirrors a photo to where the student's trainer can see it. `nil` keeps photos on the card only.
    @ObservationIgnored private let attach: AttachPostPhotoUseCase?

    /// Reads song links. `nil` hides everything about adding songs.
    @ObservationIgnored private let songs: (any MusicLinkResolving)?
    @ObservationIgnored private let deviceID: String

    /// Cards are drawn a page at a time: a year of training must not decode every photo at once.
    public static let pageSize = 15
    public private(set) var visibleCount = FeedViewModel.pageSize

    public init(studentID: UserID, posts: any PostRepository, photos: (any SharedPhotoRepository)? = nil,
                songs: (any MusicLinkResolving)? = nil, deviceID: String = "",
                processPhoto: @escaping (Data) -> Data? = { $0 }) {
        self.songs = songs
        self.deviceID = deviceID
        self.studentID = studentID
        self.repository = posts
        self.attach = photos.map { AttachPostPhotoUseCase(posts: posts, photos: $0) }
        self.processPhoto = processPhoto
    }

    /// Attaches (or, with `nil`, removes) a photo on one of the student's own cards.
    public func setPhoto(_ data: Data?, on post: ActivityPost) async {
        var processed: Data?
        if let data {
            guard let usable = processPhoto(data) else { errorMessage = String(localized: "Couldn't use that photo."); return }
            processed = usable
        }
        do {
            if let attach {
                try await attach.execute(post: post, photo: processed)
            } else {
                var updated = post
                updated.photo = processed
                _ = try await repository.save(updated)
            }
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Couldn't save the photo.")
        }
    }

    public func dismissError() { errorMessage = nil }

    // MARK: Pages

    public var visiblePosts: [ActivityPost] { Array(posts.prefix(visibleCount)) }

    /// Loads the next page when the last visible card shows up.
    public func postAppeared(_ post: ActivityPost) {
        if visibleCount < posts.count, post.id == visiblePosts.last?.id { visibleCount += Self.pageSize }
    }

    // MARK: Songs

    public var canAddSongs: Bool { songs != nil }

    /// The "paste a link" sheet, for a card or (with `nil`) for a new one.
    public func songModel(for post: ActivityPost?) -> SongLinkViewModel? {
        guard let songs else { return nil }
        return SongLinkViewModel(resolver: songs) { [repository, studentID, deviceID] song in
            _ = try await AddSongUseCase(posts: repository).execute(song, to: post, studentID: studentID, deviceID: deviceID)
        }
    }

    public func removeSong(link: String, from post: ActivityPost) async {
        do {
            _ = try await AddSongUseCase(posts: repository).remove(link: link, from: post)
            errorMessage = nil
        } catch { errorMessage = String(localized: "Couldn't remove the song.") }
    }

    public var isEmpty: Bool { isLoaded && posts.isEmpty }

    public func run() async {
        for await items in repository.observePosts(studentID: studentID) {
            posts = items
            isLoaded = true
        }
    }
}

public extension PostKind {
    var systemImage: String {
        switch self {
        case .personalRecord: return "trophy.fill"
        case .workout: return "figure.strengthtraining.traditional"
        case .playlistOfTheDay: return "headphones"
        case .externalActivity: return "figure.run"
        case .song: return "music.note"
        }
    }

    var displayName: String {
        switch self {
        case .personalRecord: return String(localized: "Personal record")
        case .workout: return String(localized: "Workout")
        case .playlistOfTheDay: return String(localized: "Playlist of the day")
        case .externalActivity: return String(localized: "Activity")
        case .song: return String(localized: "Song")
        }
    }
}
