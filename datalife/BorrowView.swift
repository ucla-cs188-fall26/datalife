import SwiftUI

/// Friction before an emergency override: no wait, but the minutes are borrowed
/// from tomorrow's daily limit, and the screen shows exactly what that costs.
struct BorrowView: View {
    /// How long the override will unblock apps (and how much is borrowed).
    let minutes: Int
    /// Tomorrow's limit before any borrowing, or nil if no daily limit is set.
    let tomorrowLimit: Int?
    /// Called when the user confirms the override.
    var onUnblock: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    private let alreadyBorrowed = Borrowing.borrowedToday

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            Image(systemName: "arrow.uturn.backward.circle.fill")
                .font(.system(size: 64))
                .foregroundColor(.orange)

            Text("Borrow from tomorrow?")
                .font(.largeTitle).bold()
                .multilineTextAlignment(.center)

            Text("Unblock for \(minutes) min now, and tomorrow's limit gets \(minutes) min shorter.")
                .font(.title3)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            if let tomorrowLimit {
                let before = Borrowing.limit(tomorrowLimit, minus: alreadyBorrowed)
                let after = Borrowing.limit(tomorrowLimit, minus: alreadyBorrowed + minutes)
                VStack(spacing: 8) {
                    Text("Tomorrow's limit")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    HStack(spacing: 16) {
                        Text(LimitReachedView.format(minutes: before))
                            .foregroundColor(.secondary)
                        Image(systemName: "arrow.right")
                            .foregroundColor(.secondary)
                        Text(LimitReachedView.format(minutes: after))
                            .foregroundColor(.red)
                    }
                    .font(.title).bold()
                }
                .frame(maxWidth: .infinity)
                .padding(20)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            if alreadyBorrowed > 0 {
                Text("You've already borrowed \(LimitReachedView.format(minutes: alreadyBorrowed)) from tomorrow today.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    Borrowing.borrow(minutes)
                    onUnblock()
                    dismiss()
                } label: {
                    Text("Borrow \(minutes) min")
                        .font(.title3).fontWeight(.semibold)
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .controlSize(.large)

                Button {
                    dismiss()
                } label: {
                    Text("Never mind")
                        .font(.title2).fontWeight(.semibold)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .padding()
    }
}

#Preview {
    BorrowView(minutes: 5, tomorrowLimit: 90)
}
