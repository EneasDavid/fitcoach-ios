import Foundation

/// "First steps" on the Today screen: three small things that make the app click, and how far the student got. Pure.
public struct FirstSteps: Equatable, Sendable {
    public enum Step: String, CaseIterable, Sendable, Identifiable {
        case finishWorkout, addSong, shareCard
        public var id: String { rawValue }
    }

    public let done: Set<Step>

    public init(done: Set<Step>) { self.done = done }

    public init(logs: [WorkoutLog], posts: [ActivityPost], hasShared: Bool) {
        var done = Set<Step>()
        if logs.contains(where: { $0.status == .completed }) { done.insert(.finishWorkout) }
        if posts.contains(where: { $0.tracks.contains(where: \.isAddedByStudent) }) { done.insert(.addSong) }
        if hasShared { done.insert(.shareCard) }
        self.done = done
    }

    public var isComplete: Bool { done.count == Step.allCases.count }
    public var progress: Double { Double(done.count) / Double(Step.allCases.count) }
    /// The one to suggest now.
    public var next: Step? { Step.allCases.first { !done.contains($0) } }
}
