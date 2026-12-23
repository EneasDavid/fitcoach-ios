import Domain
import SwiftUI

/// How a card looks when it leaves the app. Chosen by the student, remembered on the device, never synced.
public struct CardDesign: Codable, Equatable, Sendable {
    public enum Layout: String, Codable, CaseIterable, Sendable, Identifiable {
        /// Weight-plate rings with the number of the day.
        case plate
        /// The student's photo, full bleed.
        case photo
        /// The song's cover first.
        case cover
        /// Printed-ticket look: light, ruled, every stat on its own line.
        case ticket
        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .plate: return String(localized: "Plate")
            case .photo: return String(localized: "Photo")
            case .cover: return String(localized: "Song")
            case .ticket: return String(localized: "Ticket")
            }
        }
        public var systemImage: String {
            switch self {
            case .plate: return "circle.circle"
            case .photo: return "photo"
            case .cover: return "music.note"
            case .ticket: return "ticket"
            }
        }
    }

    public enum Tint: String, Codable, CaseIterable, Sendable, Identifiable {
        case green, blue, ember, plum, graphite
        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .green: return String(localized: "Green")
            case .blue: return String(localized: "Blue")
            case .ember: return String(localized: "Orange")
            case .plum: return String(localized: "Purple")
            case .graphite: return String(localized: "Graphite")
            }
        }
        /// The poster's ground. Dark enough for white text at 4.5:1 or better.
        var ground: Color {
            switch self {
            case .green: return Color(red: 0.00, green: 0.33, blue: 0.27)
            case .blue: return Color(red: 0.10, green: 0.19, blue: 0.52)
            case .ember: return Color(red: 0.55, green: 0.19, blue: 0.06)
            case .plum: return Color(red: 0.34, green: 0.11, blue: 0.38)
            case .graphite: return Color(red: 0.12, green: 0.13, blue: 0.15)
            }
        }
        /// The lighter partner used for the rings and small marks.
        var light: Color {
            switch self {
            case .green: return Color(red: 0.36, green: 0.89, blue: 0.68)
            case .blue: return Color(red: 0.58, green: 0.70, blue: 1.00)
            case .ember: return Color(red: 1.00, green: 0.68, blue: 0.42)
            case .plum: return Color(red: 0.93, green: 0.64, blue: 0.95)
            case .graphite: return Color(red: 0.80, green: 0.83, blue: 0.87)
            }
        }
    }

    public enum Format: String, Codable, CaseIterable, Sendable, Identifiable {
        case story, feed
        public var id: String { rawValue }
        public var title: String { self == .story ? String(localized: "Story") : String(localized: "Post") }
        /// In points; rendered at 3× → 1080 × 1920 and 1080 × 1350.
        public var size: CGSize { self == .story ? CGSize(width: 360, height: 640) : CGSize(width: 360, height: 450) }
    }

    public var layout: Layout
    public var tint: Tint
    public var format: Format
    public var showsStats: Bool
    public var showsSongs: Bool

    public init(layout: Layout = .plate, tint: Tint = .green, format: Format = .story, showsStats: Bool = true, showsSongs: Bool = true) {
        self.layout = layout
        self.tint = tint
        self.format = format
        self.showsStats = showsStats
        self.showsSongs = showsSongs
    }

    /// Only layouts that have what they need: no photo layout without a photo, no cover layout without a song.
    public static func layouts(for post: ActivityPost) -> [Layout] {
        Layout.allCases.filter { layout in
            switch layout {
            case .plate, .ticket: return true
            case .photo: return post.photo != nil
            case .cover: return !post.tracks.isEmpty
            }
        }
    }

    /// The remembered design, with the layout that shows this card at its best.
    public static func suggested(for post: ActivityPost, remembered: CardDesign? = nil) -> CardDesign {
        var design = remembered ?? CardDesign()
        if post.photo != nil { design.layout = .photo } else if post.kind == .song || post.kind == .playlistOfTheDay {
            design.layout = post.tracks.isEmpty ? .plate : .cover
        } else if !layouts(for: post).contains(design.layout) || design.layout == .cover { design.layout = .plate }
        if design.layout == .cover { design.showsSongs = true }
        return design
    }
}

/// The picture that is shared. Fixed size and fixed type sizes on purpose: it is an image, not a screen.
public struct SharePosterView: View {
    private let post: ActivityPost
    private let design: CardDesign

    public init(post: ActivityPost, design: CardDesign) {
        self.post = post
        self.design = design
    }

    private var isTall: Bool { design.format == .story }
    private var isTicket: Bool { design.layout == .ticket }
    private var ink: Color { isTicket ? Color(red: 0.10, green: 0.11, blue: 0.12) : .white }
    private var songs: [PostTrack] { design.showsSongs || design.layout == .cover ? Array(post.tracks.prefix(isTall ? 3 : 2)) : [] }
    private var stats: [PostStat] { design.showsStats ? Array(post.stats.prefix(4)) : [] }

    public var body: some View {
        ZStack {
            ground
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: post.kind.systemImage).font(.system(size: 17, weight: .semibold))
                    Text(post.createdAt, format: .dateTime.day().month(.abbreviated)).font(.system(size: 14, weight: .medium))
                    Spacer()
                }
                .opacity(0.85)
                Spacer(minLength: 16)
                content
                HStack {
                    Text(verbatim: "FitCoach").font(.system(size: 15, weight: .heavy, design: .rounded))
                    Spacer()
                }
                .opacity(0.85)
                .padding(.top, 22)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 30)
            .padding(.vertical, isTall ? 52 : 28)              // Instagram covers the top and bottom of a story with its own controls
        }
        .frame(width: design.format.size.width, height: design.format.size.height)
        .clipped()
        .environment(\.colorScheme, isTicket ? .light : .dark)
        .environment(\.dynamicTypeSize, .large)
        .accessibilityElement(children: .combine)
    }

    // MARK: Ground

    @ViewBuilder private var ground: some View {
        let size = design.format.size
        switch design.layout {
        case .photo:
            ZStack {
                design.tint.ground
                if let image = post.photo.flatMap(Avatar.image(from:)) {
                    image.resizable().scaledToFill().frame(width: size.width, height: size.height).clipped()
                }
                LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .black.opacity(0.05), location: 0.3),
                                       .init(color: .black.opacity(0.82), location: 1)], startPoint: .top, endPoint: .bottom)
            }
        case .plate:
            ZStack {
                design.tint.ground
                rings.position(x: size.width * 0.92, y: size.height * 0.2)
                Grain()
            }
        case .cover:
            ZStack { design.tint.ground; Grain() }
        case .ticket:
            ZStack { Color(red: 0.95, green: 0.95, blue: 0.93); Grain(amount: 0.05) }
        }
    }

    /// A weight plate seen from the front, running off the corner.
    private var rings: some View {
        ZStack {
            Circle().fill(design.tint.light.opacity(0.16)).frame(width: 380)
            Circle().stroke(design.tint.light.opacity(0.40), lineWidth: 3).frame(width: 330)
            Circle().stroke(design.tint.light.opacity(0.30), lineWidth: 26).frame(width: 220)
            Circle().fill(design.tint.ground).frame(width: 74)
            Circle().stroke(design.tint.light, lineWidth: 4).frame(width: 74)
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        switch design.layout {
        case .plate, .photo:
            VStack(alignment: .leading, spacing: isTall ? 20 : 14) {
                headline
                if !stats.isEmpty { statRow }
                if !songs.isEmpty { songList }
            }
        case .cover:
            VStack(alignment: .leading, spacing: isTall ? 20 : 12) {
                if let first = songs.first {
                    Cover(track: first, tint: design.tint).frame(width: isTall ? 300 : 170, height: isTall ? 300 : 170)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: first.title).font(.system(size: 30, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7)
                        if !first.artist.isEmpty { Text(verbatim: first.artist).font(.system(size: 18, weight: .medium)).opacity(0.85).lineLimit(1) }
                        if let provider = first.provider { Text(verbatim: provider.displayName).font(.system(size: 13)).opacity(0.75) }
                    }
                }
                if post.kind != .song {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: post.title).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                        if let subtitle = post.subtitle { Text(verbatim: subtitle).font(.system(size: 15)).opacity(0.85) }
                    }
                }
            }
        case .ticket:
            VStack(alignment: .leading, spacing: isTall ? 18 : 12) {
                headline
                VStack(spacing: 0) {
                    ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                        VStack(spacing: 0) {
                            Rectangle().frame(height: 1).opacity(0.25)
                            HStack {
                                Text(verbatim: stat.label).opacity(0.75)
                                Spacer()
                                Text(verbatim: stat.value).fontWeight(.bold).monospacedDigit()
                            }
                            .font(.system(size: 17))
                            .padding(.vertical, isTall ? 11 : 7)
                        }
                    }
                    Rectangle().frame(height: 1).opacity(0.25)
                }
                if !songs.isEmpty { songList }
            }
        }
    }

    /// The number is the headline when there is one ("85 kg × 5"); the name of the record or workout sits above it.
    private var headline: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let subtitle = post.subtitle {
                Text(verbatim: post.title).font(.system(size: 20, weight: .semibold)).lineLimit(2).opacity(0.9)
                Text(verbatim: subtitle).font(.system(size: 58, weight: .heavy, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            } else {
                Text(verbatim: post.title).font(.system(size: 42, weight: .heavy, design: .rounded)).lineLimit(3).minimumScaleFactor(0.6)
            }
        }
    }

    private var statRow: some View {
        HStack(alignment: .top, spacing: 22) {
            ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: stat.value).font(.system(size: 20, weight: .bold)).monospacedDigit()
                    Text(verbatim: stat.label).font(.system(size: 12, weight: .medium)).opacity(0.8)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    private var songList: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(songs.enumerated()), id: \.offset) { _, track in
                HStack(spacing: 11) {
                    Cover(track: track, tint: design.tint).frame(width: 42, height: 42)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: track.plays > 1 ? "\(track.title)  ×\(track.plays)" : track.title).font(.system(size: 16, weight: .semibold))
                        Text(verbatim: track.credit).font(.system(size: 12)).opacity(0.8)
                    }
                    .lineLimit(1)
                }
            }
        }
    }
}

extension PostTrack {
    /// "Survivor · Playing when you hit it"
    var credit: String { [artist, note ?? ""].filter { !$0.isEmpty }.joined(separator: " · ") }
}

/// A song's cover, or a quiet stand-in when there is none.
struct Cover: View {
    let track: PostTrack
    var tint: CardDesign.Tint = .green

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            Group {
                if let image = track.artwork.flatMap(Avatar.image(from:)) {
                    image.resizable().scaledToFill()
                } else {
                    ZStack {
                        tint.ground
                        Circle().stroke(tint.light.opacity(0.5), lineWidth: side * 0.03).padding(side * 0.14)
                        Image(systemName: "music.note").font(.system(size: side * 0.34, weight: .semibold)).foregroundStyle(tint.light)
                    }
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: max(side * 0.05, 6), style: .continuous))
        }
        .accessibilityHidden(true)
    }
}
