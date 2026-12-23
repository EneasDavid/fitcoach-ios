import Foundation
import Testing
@testable import Domain

@Suite("MusicLink")
struct MusicLinkTests {
    let spotify = MusicLink(provider: .spotify, trackID: "2KH16WveTQWT6KOG9Rg6e2")
    let deezer = MusicLink(provider: .deezer, trackID: "3135556")
    let youTube = MusicLink(provider: .youtubeMusic, trackID: "btPJPFnesV4")

    @Test("Every way a player writes a song's address is the same song")
    func songs() {
        for text in ["https://open.spotify.com/track/2KH16WveTQWT6KOG9Rg6e2?si=abc", "https://open.spotify.com/intl-pt/track/2KH16WveTQWT6KOG9Rg6e2",
                     "spotify:track:2KH16WveTQWT6KOG9Rg6e2", "open.spotify.com/track/2KH16WveTQWT6KOG9Rg6e2",
                     "Ouça Eye of the Tiger de Survivor no Spotify:\nhttps://open.spotify.com/track/2KH16WveTQWT6KOG9Rg6e2"] {
            #expect(MusicLink.parse(text) == .song(spotify), "\(text)")
        }
        for text in ["https://www.deezer.com/track/3135556", "http://www.deezer.com/br/track/3135556?utm=x", "https://deezer.com/en/track/3135556"] {
            #expect(MusicLink.parse(text) == .song(deezer), "\(text)")
        }
        for text in ["https://music.youtube.com/watch?v=btPJPFnesV4&si=x", "https://www.youtube.com/watch?list=1&v=btPJPFnesV4", "https://youtu.be/btPJPFnesV4?t=3"] {
            #expect(MusicLink.parse(text) == .song(youTube), "\(text)")
        }
    }

    @Test("Short links wait for the service; albums and playlists say what is wrong")
    func others() {
        #expect(MusicLink.parse("https://spotify.link/AbC") == .short(.spotify, URL(string: "https://spotify.link/AbC")!))
        #expect(MusicLink.parse("http://link.deezer.com/s/30x") == .short(.deezer, URL(string: "https://link.deezer.com/s/30x")!))      // always https
        #expect(MusicLink.parse("https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M") == .notASong(.spotify))
        #expect(MusicLink.parse("https://www.deezer.com/br/album/302127") == .notASong(.deezer))
        #expect(MusicLink.parse("https://music.youtube.com/playlist?list=x") == .notASong(.youtubeMusic))
        #expect(MusicLink.parse("spotify:album:x") == .notASong(.spotify) && MusicLink.parse("https://youtu.be/short") == .notASong(.youtubeMusic))
    }

    @Test("Look-alikes and junk are refused")
    func refused() {
        for text in ["", "eye of the tiger", "https://open.spotify.com.evil.com/track/2KH16WveTQWT6KOG9Rg6e2", "https://evil.com/open.spotify.com/track/2KH16WveTQWT6KOG9Rg6e2",
                     "https://user:pw@open.spotify.com/track/2KH16WveTQWT6KOG9Rg6e2", "https://open.spotify.com:8443/track/2KH16WveTQWT6KOG9Rg6e2",
                     "javascript:alert(1)", "https://spotify.link/"] {
            #expect(MusicLink.parse(text) == .unsupported, "\(text)")
        }
        #expect(MusicLink.parse("https://open.spotify.com/track/../../x") == .notASong(.spotify))
    }

    @Test("A link and its canonical address are the same song, so what is stored can always be read back")
    func roundTrip() {
        for link in [spotify, deezer, youTube] { #expect(MusicLink.parse(link.url.absoluteString) == .song(link)) }
    }

    @Test("Looking a song up elsewhere escapes the title; a stored link is checked again before it is opened")
    func search() {
        #expect(MusicSearch.url(title: "AC/DC?", artist: "", at: .deezer)?.absoluteString == "https://www.deezer.com/search/AC%2FDC%3F")
        #expect(MusicSearch.url(title: "Tiger", artist: "Survivor", at: .youtubeMusic)?.absoluteString == "https://music.youtube.com/search?q=Tiger%20Survivor")
        #expect(MusicSearch.url(title: "", artist: "", at: .spotify) == nil && MusicSearch.url(title: "x", artist: "", at: .lastfm) == nil)
        #expect(MusicSearch.url(for: PostTrack(title: "x", artist: "y", plays: 1, link: deezer.url.absoluteString)) == deezer.url)
        #expect(MusicSearch.url(for: PostTrack(title: "x", artist: "", plays: 1, link: "https://evil.com"))?.host == "open.spotify.com")
        #expect(MusicProvider.allCases.allSatisfy { !$0.displayName.isEmpty })
    }
}

@Suite("Songs on cards")
struct AddSongTests {
    let now = Fx.date(day: 3, hour: 18)
    func song(_ id: String = "1", title: String = "  One  ") -> SongDetails {
        SongDetails(link: MusicLink(provider: .deezer, trackID: id), title: title, artist: "Artist", artwork: Data([1]))
    }
    func useCase(_ posts: MemoryPosts) -> AddSongUseCase { AddSongUseCase(posts: posts, composer: PostComposer(analytics: ListeningAnalytics(calendar: Fx.calendar)), now: { [now] in now }) }
    func card(_ tracks: [PostTrack] = []) -> ActivityPost {
        ActivityPost(id: "workout-1", studentID: Fx.student, kind: .workout, createdAt: now, title: "Workout", tracks: tracks, meta: Fx.meta())
    }

    @Test("Without a card it makes one; the same song on the same day updates it instead of adding another")
    func newCard() async throws {
        let posts = MemoryPosts()
        let first = try await useCase(posts).execute(song(), to: nil, studentID: Fx.student, deviceID: "d")
        #expect(first.kind == .song && first.tracks.first?.title == "One" && first.tracks.first?.provider == .deezer && first.tracks.first?.artwork == Data([1]))
        _ = try await useCase(posts).execute(song(title: "Renamed"), to: nil, studentID: Fx.student, deviceID: "d")
        let stored = await posts.all
        #expect(stored.count == 1 && stored.first?.tracks.first?.title == "Renamed")
    }

    @Test("On a card it goes first, replaces itself, stops at the limit, and can be taken off")
    func onACard() async throws {
        let posts = MemoryPosts()
        var post = card([PostTrack(title: "Auto", artist: "A", plays: 2)])
        for id in ["1", "2", "3"] { post = try await useCase(posts).execute(song(id), to: post, studentID: Fx.student, deviceID: "d") }
        #expect(post.tracks.count == 4 && post.tracks.last?.title == "Auto" && post.tracks.first?.link == "https://www.deezer.com/track/3")
        post = try await useCase(posts).execute(song("3", title: "Again"), to: post, studentID: Fx.student, deviceID: "d")
        #expect(post.tracks.count == 4 && post.tracks.first?.title == "Again")
        let full = post
        await #expect(throws: AddSongUseCase.Failure.tooManySongs) { try await useCase(posts).execute(song("4"), to: full, studentID: Fx.student, deviceID: "d") }
        let less = try await useCase(posts).remove(link: "https://www.deezer.com/track/3", from: post)
        #expect(less.tracks.count == 3)
    }

    @Test("A regenerated card keeps the photo and the songs the student added, without repeating them")
    func keeps() {
        var old = card([PostTrack(title: "Mine", artist: "M", plays: 1, link: "https://www.deezer.com/track/1"), PostTrack(title: "Old auto", artist: "A", plays: 1)])
        old.photo = Data([9])
        let new = card([PostTrack(title: "Mine", artist: "M", plays: 3), PostTrack(title: "New auto", artist: "A", plays: 1)]).keepingStudentContent(of: old)
        #expect(new.photo == Data([9]) && new.tracks.map(\.title) == ["Mine", "New auto"] && new.tracks.first?.link != nil)
        #expect(card().keepingStudentContent(of: nil) == card())
    }

    @Test("Cards saved before songs had links still open")
    func oldCards() throws {
        let track = try JSONDecoder().decode(PostTrack.self, from: Data(#"{"title":"t","artist":"a","plays":2}"#.utf8))
        #expect(!track.isAddedByStudent && track.artwork == nil && track.provider == nil)
    }

    @Test("The caption carries the song's link, so whoever receives the card can listen")
    func caption() {
        let post = card([PostTrack(title: "One", artist: "", plays: 1, link: "https://www.deezer.com/track/1")])
        #expect(ShareTextComposer.text(for: post) == "Workout\nOne\nhttps://www.deezer.com/track/1\n#FitCoach")
    }
}

actor MemoryPosts: PostRepository {
    private(set) var all: [ActivityPost] = []
    func save(_ post: ActivityPost) async throws -> ActivityPost { all.removeAll { $0.id == post.id }; all.append(post); return post }
    func posts(studentID: UserID) async throws -> [ActivityPost] { all.filter { $0.studentID == studentID } }
    nonisolated func observePosts(studentID: UserID) -> AsyncStream<[ActivityPost]> { AsyncStream { $0.finish() } }
}

@Suite("First steps and data export")
struct FirstStepsTests {
    @Test("Each step is ticked by what the student really did")
    func steps() {
        #expect(FirstSteps(logs: [], posts: [], hasShared: false).next == .finishWorkout)
        let post = ActivityPost(id: "p", studentID: Fx.student, kind: .song, createdAt: Fx.date(day: 1, hour: 1), title: "s",
                                tracks: [PostTrack(title: "t", artist: "a", plays: 1, link: "https://www.deezer.com/track/1")], meta: Fx.meta())
        let some = FirstSteps(logs: [], posts: [post], hasShared: true)
        #expect(some.done == [.addSong, .shareCard] && some.next == .finishWorkout && !some.isComplete && abs(some.progress - 2.0 / 3.0) < 0.001)
        #expect(FirstSteps(done: Set(FirstSteps.Step.allCases)).isComplete && FirstSteps(done: Set(FirstSteps.Step.allCases)).next == nil)
    }

    @Test("The export is readable JSON that opens again")
    func export() throws {
        let export = PersonalDataExport(exportedAt: Date(timeIntervalSince1970: 0), name: "Ana", plans: [Fx.plan()])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let again = try decoder.decode(PersonalDataExport.self, from: export.json())
        #expect(again.name == "Ana" && again.plans.count == 1 && again.workouts.isEmpty)
    }
}
