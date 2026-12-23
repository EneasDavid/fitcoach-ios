import Domain
import SwiftUI

/// "First steps" on Today: three things, how many are done, and one button for the next. It leaves when it is complete or dismissed.
public struct FirstStepsCard: View {
    private let steps: FirstSteps
    private let onSelect: (FirstSteps.Step) -> Void
    private let onDismiss: () -> Void
    @MotionAllowed private var motion: Bool

    public init(steps: FirstSteps, onSelect: @escaping (FirstSteps.Step) -> Void, onDismiss: @escaping () -> Void) {
        self.steps = steps
        self.onSelect = onSelect
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "First steps")).font(.headline)
                    Text(String(localized: "\(steps.done.count) of \(FirstSteps.Step.allCases.count) done")).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onDismiss) { Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(.secondary).frame(width: 44, height: 44) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Hide first steps"))
                    .accessibilityIdentifier("first-steps-hide")
            }
            ProgressView(value: steps.progress).tint(Theme.accent).accessibilityHidden(true)
                .animation(motion ? Motion.settle : nil, value: steps.progress)
            ForEach(FirstSteps.Step.allCases) { step in row(step) }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("first-steps")
    }

    @ViewBuilder private func row(_ step: FirstSteps.Step) -> some View {
        let isDone = steps.done.contains(step)
        let isNext = steps.next == step
        Button { onSelect(step) } label: {
            HStack(spacing: 12) {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle").foregroundStyle(isDone || isNext ? Theme.accent : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
                Text(verbatim: step.title).fontWeight(isNext ? .semibold : .regular).foregroundStyle(isDone ? .secondary : .primary)
                Spacer()
                if !isDone { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary) }
            }
            .font(.subheadline)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDone)
        .accessibilityValue(isDone ? String(localized: "Done") : "")
        .accessibilityIdentifier("first-step-\(step.rawValue)")
    }
}

extension FirstSteps.Step {
    var title: String {
        switch self {
        case .finishWorkout: return String(localized: "Finish your first workout")
        case .addSong: return String(localized: "Put a song on a card")
        case .shareCard: return String(localized: "Share a card")
        }
    }
}
