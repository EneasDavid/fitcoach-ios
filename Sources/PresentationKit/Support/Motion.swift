import SwiftUI

/// The app's motion vocabulary. One place, few pieces, and every one of them switches off with *Reduce Motion* or the student's own
/// "Reduce motion & data" — call sites never have to remember that.
public enum Motion {
    /// Things that settle into place: a card, a poster, a selection.
    public static let settle = Animation.spring(response: 0.42, dampingFraction: 0.84)
    /// Answers to a tap. Well under the 400 ms at which an interface starts to feel slow.
    public static let answer = Animation.easeOut(duration: 0.16)
}

/// Whether decorative motion may run here.
@MainActor
@propertyWrapper
struct MotionAllowed: DynamicProperty {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(MediaPolicy.self) private var policy: MediaPolicy?
    var wrappedValue: Bool { !systemReduceMotion && (policy?.animationsEnabled ?? true) }
}

// MARK: - Transitions

/// A directional wipe: the new content is uncovered from the leading edge, slightly blurred while it moves.
private struct WipeModifier: ViewModifier {
    let uncovered: CGFloat
    func body(content: Content) -> some View {
        content
            .blur(radius: (1 - uncovered) * 5)
            .mask(alignment: .leading) {
                GeometryReader { proxy in Rectangle().frame(width: proxy.size.width * uncovered) }
            }
    }
}

/// A matte: the content is revealed through a shape that rises from its base line.
private struct MatteModifier: ViewModifier {
    let uncovered: CGFloat
    func body(content: Content) -> some View {
        content
            .offset(y: (1 - uncovered) * 14)
            .mask(alignment: .bottom) {
                GeometryReader { proxy in
                    Rectangle().frame(height: proxy.size.height * uncovered).frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
    }
}

extension AnyTransition {
    static var wipe: AnyTransition {
        .asymmetric(insertion: .modifier(active: WipeModifier(uncovered: 0), identity: WipeModifier(uncovered: 1)), removal: .opacity)
    }
    static var matte: AnyTransition {
        .asymmetric(insertion: .modifier(active: MatteModifier(uncovered: 0), identity: MatteModifier(uncovered: 1)), removal: .opacity)
    }
}

// MARK: - Modifiers

/// Pull back: starts a little too close and settles, so a preview reads as "here is the whole thing".
private struct PullBack: ViewModifier {
    @MotionAllowed private var allowed: Bool
    @State private var settled = false
    func body(content: Content) -> some View {
        content
            .scaleEffect(settled || !allowed ? 1 : 1.07)
            .onAppear { withAnimation(allowed ? Motion.settle : nil) { settled = true } }
    }
}

/// Depth while scrolling: the picture moves a little slower than its card. Runs on the render server, not in `body`.
private struct ParallaxPhoto: ViewModifier {
    let height: CGFloat
    @MotionAllowed private var allowed: Bool
    func body(content: Content) -> some View {
        let travel: CGFloat = allowed ? 18 : 0
        content
            .frame(maxWidth: .infinity)
            .frame(height: height + travel * 2)
            .visualEffect { view, proxy in
                let position = proxy.frame(in: .scrollView).midY / 800            // about 0…1 while the card is on screen
                return view.offset(y: (0.5 - min(max(position, 0), 1)) * 2 * travel)
            }
            .frame(height: height)
            .clipped()
    }
}

/// Cards ease in at the edges of the list.
private struct FeedEntrance: ViewModifier {
    @MotionAllowed private var allowed: Bool
    func body(content: Content) -> some View {
        let shrink: Double = allowed ? 0.04 : 0
        let fade: Double = allowed ? 0.35 : 0
        content.scrollTransition(.interactive) { view, phase in
            view.scaleEffect(CGFloat(1 - abs(phase.value) * shrink)).opacity(1 - abs(phase.value) * fade)
        }
    }
}

/// A record gets one short colour split when its card appears, on the icon only. Text is never touched.
private struct RecordGlitch: ViewModifier {
    @MotionAllowed private var allowed: Bool
    @State private var split: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .background { content.foregroundStyle(Color.red).opacity(split == 0 ? 0 : 0.7).offset(x: -split) }
            .background { content.foregroundStyle(Color.cyan).opacity(split == 0 ? 0 : 0.7).offset(x: split) }
            .task {
                guard allowed else { return }
                try? await Task.sleep(nanoseconds: 350_000_000)
                for step: CGFloat in [2.5, -1.5, 1, 0] {
                    split = step
                    try? await Task.sleep(nanoseconds: 60_000_000)
                }
                split = 0
            }
    }
}

extension View {
    func pullBack() -> some View { modifier(PullBack()) }
    func parallaxPhoto(height: CGFloat) -> some View { modifier(ParallaxPhoto(height: height)) }
    func feedEntrance() -> some View { modifier(FeedEntrance()) }
    func recordGlitch() -> some View { modifier(RecordGlitch()) }
    /// The soft light around whatever is selected.
    func glow(_ color: Color, on: Bool) -> some View { shadow(color: on ? color.opacity(0.45) : .clear, radius: on ? 10 : 0) }
}

/// Film grain: the same sparse specks every time, drawn once, so a flat colour doesn't band when a story is compressed.
struct Grain: View {
    var amount: Double = 0.07
    var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
            func next() -> Double {
                seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
                return Double(seed % 10_000) / 10_000
            }
            for index in 0..<2_600 {
                let speck = CGRect(x: next() * size.width, y: next() * size.height, width: 0.8, height: 0.8)
                context.fill(Path(speck), with: .color(index.isMultiple(of: 2) ? .white.opacity(amount) : .black.opacity(amount)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
