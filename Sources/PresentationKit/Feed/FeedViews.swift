import Domain
import PhotosUI
import SwiftUI

/// One card. `.list` is the version in the feed; `.share` is the poster that becomes a picture (see `SharePosterView` for its designs).
public struct PostCardView: View {
    public enum Style { case list, share }

    private let post: ActivityPost
    private let style: Style
    private let footer: AnyView?
    private let onRemoveSong: ((String) -> Void)?

    /// - Parameters:
    ///   - footer: actions shown at the bottom of a list card (song, photo, share). Never part of the shared picture.
    ///   - onRemoveSong: takes a song the student added off the card, by its link.
    public init(post: ActivityPost, style: Style = .list, footer: AnyView? = nil, onRemoveSong: ((String) -> Void)? = nil) {
        self.post = post
        self.style = style
        self.footer = footer
        self.onRemoveSong = onRemoveSong
    }

    @ViewBuilder public var body: some View {
        switch style {
        case .share: SharePosterView(post: post, design: .suggested(for: post))
        case .list: listCard
        }
    }

    private var listCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            // What the card says is one element for VoiceOver; the songs and the actions below it stay separate, so each can be used.
            VStack(alignment: .leading, spacing: 12) {
                if let photoImage = post.photo.flatMap(Avatar.image(from:)) {
                    photoImage.resizable().scaledToFill()
                        .parallaxPhoto(height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(alignment: .bottomLeading) {
                            // The photo is mirrored to the student's trainer; say so right where it is, so nobody is surprised.
                            Label(String(localized: "Your trainer can see this photo"), systemImage: "person.2.fill")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(.ultraThinMaterial, in: Capsule())
                                .padding(8)
                        }
                        .accessibilityLabel(String(localized: "Photo"))
                        .accessibilityIdentifier("post-photo-\(post.id)")
                }

                // The title already says what this is ("New PR · Bench", "Workout C"): the kind is just a small icon beside it, not a second label.
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    kindIcon.foregroundStyle(Theme.accent)
                    Text(verbatim: post.title).font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
                }
                if let subtitle = post.subtitle { Text(verbatim: subtitle).font(.headline) }
                if !post.stats.isEmpty {
                    HStack(alignment: .top, spacing: 20) {
                        ForEach(Array(post.stats.prefix(4).enumerated()), id: \.offset) { _, stat in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: stat.value).font(.headline)
                                Text(verbatim: stat.label).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("post-card-\(post.id)")

            ForEach(Array(post.tracks.prefix(4).enumerated()), id: \.offset) { _, track in SongRow(track: track, onRemove: onRemoveSong) }
            if let footer { footer.padding(.top, 2) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous).fill(Theme.card)
                .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
        }
        .overlay { RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous).strokeBorder(Theme.separator.opacity(0.5), lineWidth: 0.5) }
    }

    @ViewBuilder private var kindIcon: some View {
        let icon = Image(systemName: post.kind.systemImage).font(.subheadline.weight(.semibold))
        if post.kind == .personalRecord { icon.recordGlitch() } else { icon }
    }
}

/// A song on a card. Tapping it offers to open it at the service it came from, or to look for it at the others.
struct SongRow: View {
    let track: PostTrack
    let onRemove: ((String) -> Void)?
    @Environment(\.openURL) private var openURL

    var body: some View {
        Menu {
            if let provider = track.provider, let url = MusicSearch.url(for: track) {
                Button(String(localized: "Open in \(provider.displayName)")) { openURL(url) }
            }
            ForEach(MusicSearch.services.filter { $0 != track.provider }, id: \.self) { service in
                if let url = MusicSearch.url(title: track.title, artist: track.artist, at: service) {
                    Button(String(localized: "Search in \(service.displayName)")) { openURL(url) }
                }
            }
            if let link = track.link, let onRemove {
                Divider()
                Button(String(localized: "Remove song"), role: .destructive) { onRemove(link) }
            }
        } label: {
            HStack(spacing: 12) {
                Cover(track: track).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: track.plays > 1 ? "\(track.title)  ×\(track.plays)" : track.title).font(.subheadline.weight(.semibold))
                    if !track.credit.isEmpty { Text(verbatim: track.credit).font(.caption).foregroundStyle(.secondary) }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "ellipsis").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
        .accessibilityHint(String(localized: "Opens the song in a music app."))
    }
}

/// A quiet round icon button (accent on a faint tint) for secondary actions on a card.
struct SoftCircleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(Theme.accent)
            .frame(width: 44, height: 44)
            .background(Theme.accent.opacity(configuration.isPressed ? 0.22 : 0.12), in: Circle())
    }
}

/// "Add photo" / "Change photo" on a card, plus a way to take it off again.
struct PostPhotoButton: View {
    let post: ActivityPost
    let onChange: (Data?) -> Void
    @State private var item: PhotosPickerItem?

    var body: some View {
        Group {
            if post.photo == nil {
                PhotosPicker(selection: $item, matching: .images) { Label(String(localized: "Add photo"), systemImage: "photo.badge.plus").labelStyle(.iconOnly) }
                    .accessibilityLabel(String(localized: "Add photo"))
                    .accessibilityHint(String(localized: "Your trainer can see photos you add."))
                    .accessibilityIdentifier("add-photo-\(post.id)")
            } else {
                Menu {
                    PhotosPicker(selection: $item, matching: .images) { Label(String(localized: "Change photo"), systemImage: "photo") }
                    Button(String(localized: "Remove photo"), role: .destructive) { onChange(nil) }
                } label: { Label(String(localized: "Photo"), systemImage: "photo").labelStyle(.iconOnly) }
                    .accessibilityLabel(String(localized: "Photo"))
                    .accessibilityIdentifier("photo-menu-\(post.id)")
            }
        }
        .buttonStyle(SoftCircleButtonStyle())
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task {
                if let data = try? await picked.loadTransferable(type: Data.self) { onChange(data) }
                item = nil
            }
        }
    }
}

/// The feed tab. Sharing is delegated (`onShare`): the app target owns WhatsApp / Instagram / the system share sheet.
public struct FeedView: View {
    private let model: FeedViewModel
    private let profileButton: AnyView?
    private let onShare: (ActivityPost) -> Void
    @State private var songModel: SongLinkViewModel?

    /// - Parameter profileButton: the avatar shown at the top-left of every main screen (opens settings).
    public init(model: FeedViewModel, profileButton: AnyView? = nil, onShare: @escaping (ActivityPost) -> Void) {
        self.model = model
        self.profileButton = profileButton
        self.onShare = onShare
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if let message = model.errorMessage {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("feed-error")
                    }
                    ForEach(model.visiblePosts) { post in
                        PostCardView(post: post, footer: AnyView(actions(for: post)), onRemoveSong: { link in Task { await model.removeSong(link: link, from: post) } })
                            .feedEntrance()
                            .onAppear { model.postAppeared(post) }
                    }
                    if model.isEmpty { emptyState }
                    if !model.isLoaded { ProgressView().padding(.top, 60) }
                }
                .padding(16)
                .adaptiveContentWidth()
            }
            .background(Theme.background)
            .navigationTitle(String(localized: "Feed"))
            .toolbar {
                ProfileToolbarSlot(profileButton ?? AnyView(EmptyView()))
                if model.canAddSongs {
                    ToolbarItem(placement: .primaryAction) {
                        Button { songModel = model.songModel(for: nil) } label: { Label(String(localized: "Song card"), systemImage: "music.note.list") }
                            .accessibilityIdentifier("new-song-card")
                    }
                }
            }
            .task { await model.run() }
            .sheet(item: $songModel) { song in SongLinkSheet(model: song) }
        }
    }

    /// Adding is quiet, sharing is the point: it is the one filled button on the card.
    private func actions(for post: ActivityPost) -> some View {
        HStack(spacing: 10) {
            if model.canAddSongs {
                Button { songModel = model.songModel(for: post) } label: { Label(String(localized: "Add song"), systemImage: "music.note").labelStyle(.iconOnly) }
                    .buttonStyle(SoftCircleButtonStyle())
                    .accessibilityIdentifier("add-song-\(post.id)")
            }
            PostPhotoButton(post: post) { data in Task { await model.setPhoto(data, on: post) } }
            Spacer(minLength: 0)
            Button { onShare(post) } label: {
                Label(String(localized: "Share"), systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 18).frame(minHeight: 44)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("share-post-\(post.id)")
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(String(localized: "Nothing here yet"), systemImage: "figure.strengthtraining.traditional")
        } description: {
            Text(String(localized: "Finish a workout and your first card shows up here."))
        } actions: {
            if model.canAddSongs {
                Button(String(localized: "Make a card from a song")) { songModel = model.songModel(for: nil) }
                    .buttonStyle(SoftButtonStyle())
                    .accessibilityIdentifier("empty-song-card")
            }
        }
        .padding(.top, 60)
    }
}
