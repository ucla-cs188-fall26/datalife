import SwiftUI

/// A settings row for a length of time. Tapping it shows the standard iOS wheel
/// picker inline (hours and minutes for long ranges, like the Clock app's timer);
/// tapping it again hides the wheel.
struct DurationPicker: View {
    enum Unit { case seconds, minutes }

    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var unit: Unit = .minutes
    /// Shown in place of zero, e.g. "Off".
    var zeroLabel: String? = nil

    @State private var expanded = false

    var body: some View {
        Button {
            withAnimation { expanded.toggle() }
        } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                Text(text(for: clamped(value)))
                    .foregroundStyle(expanded ? Color.accentColor : .secondary)
            }
        }
        if expanded {
            wheels
        }
    }

    @ViewBuilder private var wheels: some View {
        if unit == .minutes && range.upperBound > 60 {
            HStack(spacing: 0) {
                wheel(hoursBinding, values: Array(range.lowerBound / 60 ... range.upperBound / 60)) { "\($0) hr" }
                wheel(minutesBinding, values: Array(0...59)) { "\($0) min" }
            }
        } else {
            wheel(clampedBinding, values: Array(range)) { text(for: $0) }
        }
    }

    private func wheel(_ selection: Binding<Int>, values: [Int], label: @escaping (Int) -> String) -> some View {
        Picker(title, selection: selection) {
            ForEach(values, id: \.self) { Text(label($0)).tag($0) }
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        .frame(maxWidth: .infinity)
        .clipped()
    }

    private func text(for v: Int) -> String {
        if v == 0, let zeroLabel { return zeroLabel }
        return unit == .seconds ? LimitReachedView.format(seconds: v) : LimitReachedView.format(minutes: v)
    }

    private func clamped(_ v: Int) -> Int {
        min(max(v, range.lowerBound), range.upperBound)
    }

    private var clampedBinding: Binding<Int> {
        Binding(get: { clamped(value) }, set: { value = clamped($0) })
    }

    private var hoursBinding: Binding<Int> {
        Binding(get: { clamped(value) / 60 },
                set: { value = clamped($0 * 60 + clamped(value) % 60) })
    }

    private var minutesBinding: Binding<Int> {
        Binding(get: { clamped(value) % 60 },
                set: { value = clamped(clamped(value) / 60 * 60 + $0) })
    }
}
