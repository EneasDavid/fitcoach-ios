import Domain
import Observation
import SwiftUI

/// Paste a link → see the song → add it. The link is read as soon as it makes sense; there is no "search" button to find.
@MainActor
@Observable
public final class SongLinkViewModel: Identifiable {
    public enum Phase: Equatable, Sendable { case empty, looking, found(SongDetails), failed(String) }

    public var text = ""
    /// Editable: Spotify doesn't always say who the artist is, and video titles can be messy.
    public var title = ""
    public var artist = ""
    public private(set) var phase: Phase = .empty
    public private(set) var isSaving = false
    public private(set) var isDone = false

    @ObservationIgnored private let resolver: any MusicLinkResolving
    @ObservationIgnored private let add: (SongDetails) async throws -> Void
    @ObservationIgnored private var lastRead = ""

    public init(resolver: any MusicLinkResolving, add: @escaping (SongDetails) async throws -> Void) {
        self.resolver = resolver
        self.add = add
    }

    public var canAdd: Bool {
        if case .found = phase { return !title.trimmingCharacters(in: .whitespaces).isEmpty && !isSaving }
        return false
    }

    /// Called whenever the text changes (the view waits for a pause in typing first). Reading the same link twice asks nobody.
    public func read() async {
        let wanted = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else { phase = .empty; lastRead = ""; return }
        if case .found = phase, wanted == lastRead { return }
        lastRead = wanted
        phase = .looking
        do {
            let song = try await resolver.resolve(wanted)
            guard wanted == lastRead else { return }                 // a newer link took over while this one was loading
            title = song.title
            artist = song.artist
            phase = .found(song)
        } catch is CancellationError {
            if wanted == lastRead { lastRead = ""; phase = .empty }
        } catch {
            if wanted == lastRead { phase = .failed(Self.message(for: error)) }
        }
    }

    public func retry() async {
        lastRead = ""
        await read()
    }

    public func save() async {
        guard case .found(var song) = phase, canAdd else { return }
        song.title = title
        song.artist = artist
        isSaving = true
        defer { isSaving = false }
        do {
            try await add(song)
            isDone = true
        } catch {
            phase = .failed(Self.message(for: error))
        }
    }

    static func message(for error: Error) -> String {
        if error as? AddSongUseCase.Failure == .tooManySongs { return String(localized: "This card already has \(ActivityPost.maxAddedSongs) songs. Remove one to add another.") }
        switch error as? MusicLinkError {
        case .unsupported: return String(localized: "Paste a link from Spotify, Deezer or YouTube Music.")
        case .notASong: return String(localized: "That link isn't for a single song. Open the song and copy its link.")
        case .notFound(let service): return String(localized: "\(service.displayName) didn't find that song. It may be private or removed.")
        case .offline: return String(localized: "No connection. Try again.")
        case .serviceUnavailable(let service): return String(localized: "\(service.displayName) didn't answer. Try again in a moment.")
        case nil: return String(localized: "Something went wrong. Please try again.")
        }
    }
}

public struct SongLinkSheet: View {
    @Bindable private var model: SongLinkViewModel
    @MotionAllowed private var motion: Bool
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editingLink: Bool

    public init(model: SongLinkViewModel) { self.model = model }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    linkField
                    result.animation(motion ? Motion.settle : nil, value: model.phase)
                }
                .padding(16)
                .adaptiveContentWidth(maxWidth: 520)
            }
            .background(Theme.background)
            .navigationTitle(String(localized: "Add song"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel")) { dismiss() } } }
            .task(id: model.text) {
                try? await Task.sleep(nanoseconds: 350_000_000)          // wait for a pause in typing
                if !Task.isCancelled { await model.read() }
            }
            .onChange(of: model.isDone) { _, done in if done { dismiss() } }
            .sensoryFeedback(.success, trigger: model.isDone)
        }
        .tint(Theme.accent)
        .presentationDetents([.medium, .large])
    }

    private var linkField: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                TextField(String(localized: "Song link"), text: $model.text)
                    .focused($editingLink)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    #endif
                    .submitLabel(.done)
                    .accessibilityIdentifier("song-link")
                    .padding(.leading, 14).padding(.trailing, model.text.isEmpty ? 14 : 44).frame(minHeight: 50)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .trailing) {
                        if !model.text.isEmpty {
                            Button { model.text = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(width: 44, height: 50).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(String(localized: "Clear link"))
                            .accessibilityIdentifier("song-link-clear")
                        }
                    }
                // The system's own paste button: it reads the clipboard because the student tapped it, so iOS doesn't ask for permission.
                PasteButton(payloadType: String.self) { strings in
                    guard let first = strings.first else { return }
                    Task { @MainActor in model.text = first; editingLink = false }
                }
                .labelStyle(.titleAndIcon)
                .buttonBorderShape(.roundedRectangle(radius: 14))
                .accessibilityIdentifier("song-paste")
            }
            Text(String(localized: "In Spotify, Deezer or YouTube Music, open the song, tap Share and copy the link."))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var result: some View {
        switch model.phase {
        case .empty: EmptyView()
        case .looking:
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 8).fill(Theme.field).frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 8) {
                    Capsule().fill(Theme.field).frame(width: 170, height: 14)
                    Capsule().fill(Theme.field).frame(width: 110, height: 12)
                }
                Spacer(minLength: 0)
                ProgressView()
            }
            .card()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Looking for the song"))
        case .failed(let message):
            VStack(alignment: .leading, spacing: 12) {
                Label(message, systemImage: "exclamationmark.triangle.fill").font(.subheadline).accessibilityIdentifier("song-error")
                Button(String(localized: "Try again")) { Task { await model.retry() } }.buttonStyle(SoftButtonStyle())
            }
            .card()
        case .found(let song):
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    Cover(track: PostTrack(title: song.title, artist: song.artist, plays: 1, artwork: song.artwork)).frame(width: 72, height: 72)
                    VStack(alignment: .leading, spacing: 8) {
                        TextField(String(localized: "Song title"), text: $model.title).font(.headline).accessibilityIdentifier("song-title")
                        Divider()
                        TextField(String(localized: "Artist"), text: $model.artist).font(.subheadline).accessibilityIdentifier("song-artist")
                        Text(verbatim: song.link.provider.displayName).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Button { Task { await model.save() } } label: { Text(String(localized: "Add to card")) }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!model.canAdd)
                    .accessibilityIdentifier("song-add")
            }
            .card()
            .transition(motion ? .matte : .opacity)
        }
    }
}
