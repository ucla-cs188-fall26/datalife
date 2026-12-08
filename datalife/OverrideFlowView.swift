import SwiftUI

/// Friction before an emergency override, in three steps:
/// 1. a breathing pause, 2. say why you need in, 3. confirm borrowing the minutes
/// from tomorrow's limit. Cancel / Never mind on any step closes the whole flow.
struct OverrideFlowView: View {
    /// How long the override will unblock apps (and how much is borrowed).
    let minutes: Int
    /// Tomorrow's limit before any borrowing, or nil if no daily limit is set.
    let tomorrowLimit: Int?
    /// Called when the user confirms the override on the last step.
    var onUnblock: () -> Void = {}

    private enum Step { case breathe, intent, borrow }
    @State private var step = Step.breathe
    @State private var reason = ""

    var body: some View {
        Group {
            switch step {
            case .breathe:
                BreathingView(continueTitle: "Continue") { step = .intent }
            case .intent:
                IntentView(minutes: minutes, continueTitle: "Continue") { picked in
                    reason = picked
                    step = .borrow
                }
            case .borrow:
                BorrowView(minutes: minutes, tomorrowLimit: tomorrowLimit) {
                    // Only record the reason once the override actually happens.
                    OverrideReasons.record(reason)
                    onUnblock()
                }
            }
        }
        .transition(.opacity)
        .animation(.easeInOut, value: step)
    }
}

#Preview {
    OverrideFlowView(minutes: 5, tomorrowLimit: 90)
}
