import Domain
import SwiftUI

/// Dress the card and send it, on one screen: what you see is the picture that is sent. WhatsApp and Instagram come first; the rest of the
/// phone's apps are one tap away.
public struct ShareComposerView: View {
    private let post: ActivityPost
    private let isAvailable: (ShareDestination) -> Bool
    private let onShare: (ShareDestination, CardDesign) -> Void
    @State private var design: CardDesign
    @MotionAllowed private var motion: Bool
    @Namespace private var selection
    @Environment(\.dismiss) private var dismiss

    public init(post: ActivityPost, design: CardDesign? = nil, isAvailable: @escaping (ShareDestination) -> Bool,
                onShare: @escaping (ShareDestination, CardDesign) -> Void) {
        self.post = post
        self.isAvailable = isAvailable
        self.onShare = onShare
        _design = State(initialValue: CardDesign.suggested(for: post, remembered: design))
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                preview
                layoutPicker
                HStack(spacing: 12) {
                    tintPicker
                    Spacer(minLength: 0)
                    contentToggles
                }
                destinations
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .adaptiveContentWidth(maxWidth: 520)
            .background(Theme.background)
            .navigationTitle(String(localized: "Share"))
            .shareComposerTitleInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Close")) { dismiss() }.accessibilityIdentifier("share-close") }
                ToolbarItem(placement: .confirmationAction) { formatPicker }
            }
            .sensoryFeedback(.selection, trigger: design)
        }
        .tint(Theme.accent)
        .presentationDetents([.large])
    }

    private func change(_ edit: (inout CardDesign) -> Void) {
        var changed = design
        edit(&changed)
        withAnimation(motion ? Motion.settle : nil) { design = changed }
    }

    // MARK: Preview

    private var preview: some View {
        GeometryReader { proxy in
            let size = design.format.size
            let scale = min(proxy.size.width / size.width, proxy.size.height / size.height)
            ZStack {
                SharePosterView(post: post, design: design)
                    .id(design.layout)                         // a new layout is a new picture: it wipes in over the old one
                    .transition(motion ? .wipe : .identity)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .scaleEffect(scale)
            .frame(width: size.width * scale, height: size.height * scale)
            .shadow(color: .black.opacity(0.22), radius: 14, y: 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, 8)
        .pullBack()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Card preview"))
        .accessibilityIdentifier("share-preview")
    }

    // MARK: Choices

    private var layoutPicker: some View {
        HStack(spacing: 4) {
            ForEach(CardDesign.layouts(for: post)) { layout in
                let isOn = design.layout == layout
                Button { change { $0.layout = layout; if layout == .cover { $0.showsSongs = true } } } label: {
                    Label(layout.title, systemImage: layout.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .labelStyle(.titleAndIcon)
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(isOn ? Theme.onAccent : Color.primary)
                        .background {
                            if isOn {
                                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.accent)
                                    .matchedGeometryEffect(id: "layout", in: selection)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("card-layout-\(layout.rawValue)")
            }
        }
        .padding(4)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var tintPicker: some View {
        HStack(spacing: 0) {
            ForEach(CardDesign.Tint.allCases) { tint in
                let isOn = design.tint == tint
                Button { change { $0.tint = tint } } label: {
                    Circle().fill(tint.ground)
                        .overlay { Circle().stroke(isOn ? Theme.accent : Theme.separator, lineWidth: isOn ? 3 : 1) }
                        .frame(width: 28, height: 28)
                        .glow(Theme.accent, on: isOn)
                        .frame(width: 40, height: 44)          // the circle is small, the target isn't
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tint.title)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("card-tint-\(tint.rawValue)")
            }
        }
        .opacity(design.layout == .ticket ? 0.35 : 1)          // the ticket is always light
        .disabled(design.layout == .ticket)
    }

    private var contentToggles: some View {
        HStack(spacing: 8) {
            if !post.stats.isEmpty, design.layout != .cover {
                toggle(String(localized: "Numbers"), "number", isOn: design.showsStats, id: "card-stats") { change { $0.showsStats.toggle() } }
            }
            if !post.tracks.isEmpty, design.layout != .cover {
                toggle(String(localized: "Songs"), "music.note", isOn: design.showsSongs, id: "card-songs") { change { $0.showsSongs.toggle() } }
            }
        }
    }

    private func toggle(_ title: String, _ icon: String, isOn: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(isOn ? Theme.onAccent : Color.secondary)
                .frame(width: 44, height: 44)
                .background(isOn ? Theme.accent : Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var formatPicker: some View {
        Picker(String(localized: "Format"), selection: Binding(get: { design.format }, set: { format in change { $0.format = format } })) {
            ForEach(CardDesign.Format.allCases) { Text(verbatim: $0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .frame(width: 150)
        .accessibilityIdentifier("card-format")
    }

    // MARK: Where to

    private var destinations: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                destination(.whatsapp, icon: "phone.bubble.fill", primary: true)
                destination(.instagramStories, icon: "camera.circle.fill", primary: true)
            }
            HStack(spacing: 8) {
                destination(.gymrats, icon: "figure.strengthtraining.traditional", primary: false)
                destination(.more, icon: "square.and.arrow.up", primary: false)
            }
        }
    }

    private func destination(_ destination: ShareDestination, icon: String, primary: Bool) -> some View {
        let available = isAvailable(destination)
        return Button { onShare(destination, design) } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: destination.displayName)
                    if !available { Text(String(localized: "Not installed")).font(.caption2) }
                }
            }
            .font(.headline)
            .foregroundStyle(!available ? Color.secondary : primary ? Theme.onAccent : Theme.accent)
            .frame(maxWidth: .infinity, minHeight: primary ? 54 : 46)
            .background(!available ? Theme.field : primary ? Theme.accent : Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .accessibilityIdentifier("share-\(destination.rawValue)")
    }
}

private extension View {
    @ViewBuilder func shareComposerTitleInline() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}
