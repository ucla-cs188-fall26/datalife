import SwiftUI

/// Reasons given for today's emergency overrides. Stored on-device only and
/// dropped when a new day starts.
enum OverrideReasons {
    struct Entry: Codable {
        let date: Date
        let reason: String
    }

    private static let key = "override.reasonsToday"

    static var today: [Entry] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return entries.filter { Calendar.current.isDateInToday($0.date) }
    }

    static func record(_ reason: String) {
        let entries = today + [Entry(date: .now, reason: reason)]
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

/// Friction before an emergency override: say why you need in, then confirm.
/// Naming the reason (and seeing today's earlier ones) is meant to make an
/// impulsive override feel like a choice.
struct IntentView: View {
    /// How long the override will unblock apps.
    let minutes: Int
    /// Label for the confirm button. Defaults to "Unblock for N min".
    var continueTitle: String? = nil
    /// Called with the reason when the user confirms. The caller decides what comes next
    /// (this view doesn't close itself, so it can be one step of a flow).
    var onContinue: (String) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @State private var otherText = ""
    @State private var reason: String?

    static let avoidingReason = "I'm bored or putting something off"
    static let presets = [
        "Message someone back",
        "Something for class or work",
        "Look something up",
        avoidingReason,
    ]
    /// A typed reason has to be at least this long, so it takes a moment of thought.
    static let minOtherLength = 10

    private var trimmedOther: String { otherText.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 24) {
            if let reason {
                confirmStep(reason)
            } else {
                reasonStep
            }
        }
        .padding()
        .animation(.easeInOut, value: reason)
    }

    // MARK: Step 1: pick or type a reason

    private var reasonStep: some View {
        VStack(spacing: 16) {
            Text("Why do you need in?")
                .font(.largeTitle).bold()
                .padding(.top, 32)

            ScrollView {
                VStack(spacing: 12) {
                    ForEach(Self.presets, id: \.self) { preset in
                        Button {
                            reason = preset
                        } label: {
                            Text(preset)
                                .font(.title3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                                .background(Color(.secondarySystemBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Something else…", text: $otherText, axis: .vertical)
                            .font(.title3)
                            .padding(16)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        if !trimmedOther.isEmpty {
                            Button("Continue") { reason = trimmedOther }
                                .font(.title3)
                                .disabled(trimmedOther.count < Self.minOtherLength)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                }
            }

            Button("Cancel") { dismiss() }
                .font(.title3)
                .foregroundColor(.secondary)
        }
    }

    // MARK: Step 2: see it written down, then decide

    private func confirmStep(_ reason: String) -> some View {
        VStack(spacing: 24) {
            Spacer()

            Text("You said")
                .font(.title2)
                .foregroundColor(.secondary)
            Text("“\(reason)”")
                .font(.largeTitle).bold()
                .multilineTextAlignment(.center)

            Text(reason == Self.avoidingReason
                 ? "Your apps will still be here later. Is there one small thing you could start first?"
                 : "Is that worth \(minutes) min right now?")
                .font(.title3)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            let earlier = OverrideReasons.today
            if !earlier.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Earlier today you said:")
                        .font(.headline)
                    ForEach(earlier.indices, id: \.self) { i in
                        Text("\(earlier[i].date.formatted(date: .omitted, time: .shortened))  \(earlier[i].reason)")
                            .font(.body)
                            .foregroundColor(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    onContinue(reason)
                } label: {
                    Text(continueTitle ?? "Unblock for \(minutes) min")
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

                Button("Change reason") { self.reason = nil }
                    .font(.body)
                    .foregroundColor(.secondary)
            }
        }
    }
}

#Preview {
    IntentView(minutes: 5)
}
