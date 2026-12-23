import Domain
import Foundation
import SwiftUI
import Testing
@testable import PresentationKit

@Suite("Card designs")
@MainActor
struct CardDesignTests {
    @Test("Every design renders at the size Instagram expects")
    func renders() {
        var post = FeedFx.post("x", kind: .personalRecord)
        post.tracks[0].link = "https://www.deezer.com/track/1"
        for layout in CardDesign.Layout.allCases {
            for format in CardDesign.Format.allCases {
                let renderer = ImageRenderer(content: SharePosterView(post: post, design: CardDesign(layout: layout, tint: .ember, format: format)))
                renderer.scale = 3
                #expect(renderer.cgImage?.width == 1_080 && renderer.cgImage?.height == (format == .story ? 1_920 : 1_350), "\(layout) \(format)")
            }
        }
    }

    @Test("Only designs that have what they need are offered, and the best one comes first")
    func suggestions() {
        var post = FeedFx.post("x")
        #expect(CardDesign.layouts(for: post) == [.plate, .cover, .ticket] && CardDesign.suggested(for: post).layout == .plate)
        post.photo = Data([1])
        #expect(CardDesign.layouts(for: post).contains(.photo) && CardDesign.suggested(for: post).layout == .photo)
        #expect(CardDesign.suggested(for: FeedFx.post("s", kind: .song)).layout == .cover)
        var bare = FeedFx.post("b"); bare.tracks = []
        #expect(CardDesign.suggested(for: bare, remembered: CardDesign(layout: .cover, tint: .plum)) == CardDesign(layout: .plate, tint: .plum))
        #expect(CardDesign.suggested(for: bare, remembered: CardDesign(layout: .ticket)).layout == .ticket)
    }

    @Test("A design survives being remembered")
    func remembered() throws {
        let design = CardDesign(layout: .ticket, tint: .graphite, format: .feed, showsStats: false, showsSongs: false)
        #expect(try JSONDecoder().decode(CardDesign.self, from: JSONEncoder().encode(design)) == design)
        #expect(CardDesign.Layout.allCases.allSatisfy { !$0.title.isEmpty && !$0.systemImage.isEmpty } && CardDesign.Tint.allCases.allSatisfy { !$0.title.isEmpty })
    }

    /// White text must stay readable on every colour the student can pick (WCAG AA, 4.5:1).
    @Test("White text has at least 4.5:1 on every ground", arguments: CardDesign.Tint.allCases)
    func contrast(_ tint: CardDesign.Tint) {
        let c = tint.ground.resolve(in: EnvironmentValues())
        let luminance = 0.2126 * Double(c.linearRed) + 0.7152 * Double(c.linearGreen) + 0.0722 * Double(c.linearBlue)
        #expect(1.05 / (luminance + 0.05) >= 4.5)
    }
}

@Suite("Song links")
@MainActor
struct SongLinkTests {
    struct Resolver: MusicLinkResolving {
        var result: Result<SongDetails, MusicLinkError>
        func resolve(_ text: String) async throws -> SongDetails { try result.get() }
    }
    final class Added { var songs: [SongDetails] = []; var failure: Error? }
    static let song = SongDetails(link: MusicLink(provider: .spotify, trackID: "4uLU6hMCjMI75M1A2tKUQC"), title: "Title", artist: "")

    func make(_ result: Result<SongDetails, MusicLinkError>, _ added: Added = Added()) -> SongLinkViewModel {
        SongLinkViewModel(resolver: Resolver(result: result)) { song in
            if let failure = added.failure { throw failure }
            added.songs.append(song)
        }
    }

    @Test("A link becomes a song the student can correct before adding")
    func adds() async {
        let added = Added()
        let model = make(.success(Self.song), added)
        await model.read()
        #expect(model.phase == .empty && !model.canAdd)
        model.text = "link"
        await model.read()
        #expect(model.phase == .found(Self.song) && model.title == "Title" && model.canAdd)
        model.artist = "Typed by hand"
        await model.read()                                            // the same link again must not undo what was typed
        #expect(model.artist == "Typed by hand")
        await model.save()
        #expect(added.songs.first?.artist == "Typed by hand" && model.isDone && !model.isSaving)
        model.title = " "
        #expect(!model.canAdd)
    }

    @Test("Every failure has its own words, and trying again asks again")
    func failures() async {
        var messages = Set<String>()
        for error in [MusicLinkError.unsupported, .notASong(.deezer), .notFound(.deezer), .offline, .serviceUnavailable(.spotify)] {
            let model = make(.failure(error))
            model.text = "x"
            await model.read()
            guard case .failed(let message) = model.phase else { Issue.record("expected a failure"); continue }
            messages.insert(message)
            await model.retry()
            #expect(model.phase == .failed(message))
        }
        #expect(messages.count == 5)
        let added = Added(); added.failure = AddSongUseCase.Failure.tooManySongs
        let full = make(.success(Self.song), added)
        full.text = "x"
        await full.read(); await full.save()
        #expect(full.phase == .failed(SongLinkViewModel.message(for: AddSongUseCase.Failure.tooManySongs)) && !full.isDone)
        #expect(!SongLinkViewModel.message(for: URLError(.badURL)).isEmpty)
    }

    @Test("The feed offers songs only when it can read links, and pages its cards")
    func feed() async {
        #expect(FeedViewModel(studentID: PFx.student, posts: FakePosts()).songModel(for: nil) == nil)
        let repo = FakePosts()
        let model = FeedViewModel(studentID: PFx.student, posts: repo, songs: Resolver(result: .success(Self.song)), deviceID: "d")
        #expect(model.canAddSongs && model.songModel(for: nil) != nil)
        let task = Task { await model.run() }
        repo.pipe.send((0..<40).map { FeedFx.post("p\($0)") })
        #expect(await FeedFx.wait { model.posts.count == 40 })
        #expect(model.visiblePosts.count == FeedViewModel.pageSize)
        model.postAppeared(model.visiblePosts[0]); #expect(model.visiblePosts.count == FeedViewModel.pageSize)
        model.postAppeared(model.visiblePosts.last!); #expect(model.visiblePosts.count == FeedViewModel.pageSize * 2)
        await model.removeSong(link: "x", from: model.posts[0])
        #expect(model.errorMessage == nil)
        _ = FeedView(model: model, onShare: { _ in }).body
        task.cancel()
    }

    @Test("Sheets and cards build in every phase")
    func builds() async {
        for result in [Result<SongDetails, MusicLinkError>.success(Self.song), .failure(.offline)] {
            let model = make(result)
            _ = SongLinkSheet(model: model).body
            model.text = "x"; await model.read()
            _ = SongLinkSheet(model: model).body
        }
        _ = SongRow(track: PostTrack(title: "t", artist: "a", plays: 2, provider: .deezer, link: "https://www.deezer.com/track/1"), onRemove: { _ in }).body
        _ = FirstStepsCard(steps: FirstSteps(done: [.finishWorkout]), onSelect: { _ in }, onDismiss: {}).body
    }
}

@Suite("Privacy")
@MainActor
struct PrivacyTests {
    @Test("The copy is prepared once asked; deleting needs the password and says what went wrong")
    func flow() async {
        var failure: Error? = AccountDeletionError.wrongPassword
        var deleted = 0
        let file = URL(fileURLWithPath: "/tmp/data.json")
        let model = PrivacyViewModel(export: { file }, delete: { _ in if let failure { throw failure }; deleted += 1 })
        await model.makeExport()
        #expect(model.exportFile == file && !model.isExporting)
        #expect(!model.canDelete)
        await model.deleteAccount(); #expect(deleted == 0)
        model.password = "x"
        await model.deleteAccount()
        #expect(model.errorMessage != nil && model.password.isEmpty && deleted == 0)
        failure = nil; model.password = "right"
        await model.deleteAccount()
        #expect(deleted == 1 && model.errorMessage == nil)
        for error in [AccountDeletionError.offline, .notConfigured, .failed] { #expect(!PrivacyViewModel.message(for: error).isEmpty) }
        _ = PrivacyView(model: model).body
        let broken = PrivacyViewModel(export: { throw CocoaError(.fileWriteUnknown) }, delete: { _ in })
        await broken.makeExport()
        #expect(broken.errorMessage != nil && broken.exportFile == nil)
    }
}
