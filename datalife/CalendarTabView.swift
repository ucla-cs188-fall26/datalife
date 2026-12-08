import SwiftUI
import UIKit
import Combine
import EventKit

/// Calendar tab: a month calendar, the chosen day's events from the phone's calendars,
/// how busy that day is and the limit it gets. Each event says whether it counts as busy.
/// The settings button (top right) opens the busy-time settings (BusyTimeSections).
struct CalendarTabView: View {
    @EnvironmentObject private var busyTime: BusyTimeModel
    @Environment(\.openURL) private var openURL
    @StateObject private var agenda = DayAgenda()
    @State private var day = Date.now
    @State private var dayResult: BusyDay?
    @State private var dayAllowance = 0

    /// Anything that changes what this screen shows.
    private struct ReloadKey: Equatable {
        var day: Date
        var settings: BusyTimeSettings
        var access: CalendarAccess
        var calendars: [CalendarInfo]
    }

    private var reloadKey: ReloadKey {
        ReloadKey(day: Calendar.current.startOfDay(for: day), settings: busyTime.settings,
                  access: busyTime.access, calendars: busyTime.availableCalendars)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    DatePicker("Day", selection: $day, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                }

                Section {
                    summary
                } header: {
                    Text(day.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                } footer: {
                    if !Calendar.current.isDateInToday(day) {
                        Text("Based on your calendar as it is now. It can change before that day.")
                    }
                }

                Section("Events") {
                    eventRows
                }

                let manual = manualPeriods
                if !manual.isEmpty {
                    Section("Busy times you added") {
                        ForEach(manual, id: \.self) { interval in
                            HStack {
                                Text(BusyTimeSections.timeRange(interval.start, interval.end))
                                Spacer()
                                busyBadge
                            }
                        }
                    }
                }

                Section {
                    Button {
                        let seconds = Int(Calendar.current.startOfDay(for: day).timeIntervalSinceReferenceDate)
                        if let url = URL(string: "calshow:\(seconds)") { openURL(url) }
                    } label: {
                        Label("Open in Calendar App", systemImage: "arrow.up.forward.app")
                    }
                }
            }
            .navigationTitle("Calendar")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Today") { day = .now }
                        .disabled(Calendar.current.isDateInToday(day))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        List { BusyTimeSections() }
                            .listStyle(.insetGrouped)
                            .navigationTitle("Busy Time")
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Busy time settings")
                }
            }
            .task(id: reloadKey) { reload() }
            .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged).receive(on: RunLoop.main)) { _ in
                reload()
            }
        }
    }

    // MARK: Summary

    private var summary: some View {
        HStack(spacing: 12) {
            stat(title: "Busy", value: LimitReachedView.format(minutes: Int((dayResult?.busyMinutes ?? 0).rounded())),
                 color: .orange)
            stat(title: "Screen time limit", value: LimitReachedView.format(minutes: dayAllowance),
                 color: .teal)
        }
        .padding(.vertical, 4)
    }

    private func stat(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.weight(.bold))
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Events

    @ViewBuilder
    private var eventRows: some View {
        switch busyTime.access {
        case .notDetermined:
            Text("Connect your calendar so DataLife can see how busy your days are. It only uses when events start and end, and nothing leaves your phone.")
                .foregroundStyle(.secondary)
            Button("Connect Calendar") {
                Task { await busyTime.requestCalendarAccess() }
            }
        case .denied, .restricted, .writeOnly:
            Text("Calendar access is off. You can still add busy times by hand with the settings button above.")
                .foregroundStyle(.secondary)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        case .fullAccess:
            if agenda.items.isEmpty {
                Text("No events")
                    .foregroundStyle(.secondary)
            }
            ForEach(agenda.items) { item in
                HStack(spacing: 12) {
                    Circle()
                        .fill(item.color)
                        .frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .fontWeight(.medium)
                        Text(item.timeText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let note = item.note {
                            Text(note)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if item.countsAsBusy { busyBadge }
                }
                .opacity(item.countsAsBusy ? 1 : 0.6)
            }
        }
    }

    private var busyBadge: some View {
        Text("Busy")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.orange)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.orange.opacity(0.15), in: Capsule())
    }

    /// Manual busy times on the chosen day, clipped to the busy hours.
    private var manualPeriods: [BusyInterval] {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: day)
        let window = busyTime.settings.planningWindow.interval(onDayContaining: day, calendar: cal)
        let intervals = busyTime.settings.manualPeriods.flatMap { $0.intervals(onDayStarting: dayStart, calendar: cal) }
        return BusyIntervals.merged(intervals, clippedTo: window)
    }

    private func reload() {
        let result = busyTime.calculate(for: day)
        dayResult = result.day
        dayAllowance = result.allowanceMinutes
        agenda.load(day: day, settings: busyTime.settings, canRead: busyTime.access.canRead)
    }
}

/// Reads one day's events from the phone's calendars for display. Titles are shown, never saved.
@MainActor
final class DayAgenda: ObservableObject {
    struct Item: Identifiable {
        let id: String
        let title: String
        let timeText: String
        let color: Color
        let countsAsBusy: Bool
        /// Why an event doesn't count as busy, if it doesn't.
        let note: String?
    }

    @Published private(set) var items: [Item] = []
    private let store = EKEventStore()

    func load(day: Date, settings: BusyTimeSettings, canRead: Bool) {
        guard canRead else {
            items = []
            return
        }
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        guard let end = cal.date(byAdding: .day, value: 1, to: start) else {
            items = []
            return
        }
        let window = settings.planningWindow.interval(onDayContaining: day, calendar: cal)
        let timeFormat = Date.FormatStyle(date: .omitted, time: .shortened)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)

        items = store.events(matching: predicate)
            .sorted { a, b in
                // All-day events first, then by start time.
                if a.isAllDay != b.isAllDay { return a.isAllDay }
                return (a.startDate ?? .distantPast) < (b.startDate ?? .distantPast)
            }
            .map { event in
                let eventStart = event.startDate ?? start
                let eventEnd = event.endDate ?? start
                let note = Self.reasonNotBusy(event: event, settings: settings, window: window)
                return Item(
                    id: "\(event.eventIdentifier ?? UUID().uuidString)-\(eventStart.timeIntervalSince1970)",
                    title: event.title ?? "Untitled",
                    timeText: event.isAllDay
                        ? "All day"
                        : "\(eventStart.formatted(timeFormat)) – \(eventEnd.formatted(timeFormat))",
                    color: event.calendar.map { Color(cgColor: $0.cgColor) } ?? .gray,
                    countsAsBusy: note == nil,
                    note: note
                )
            }
    }

    /// Nil when the event counts as busy; otherwise a short reason it doesn't.
    /// Mirrors BusyRules and the calendar selection.
    private static func reasonNotBusy(event: EKEvent, settings: BusyTimeSettings, window: BusyInterval) -> String? {
        guard settings.useCalendars else { return "Calendars are turned off" }
        guard let id = event.calendar?.calendarIdentifier, settings.selectedCalendarIDs.contains(id) else {
            return "Not one of your own calendars"
        }
        guard let snapshot = EventKitCalendarProvider.snapshot(of: event) else { return "Not counted" }
        if snapshot.status == .canceled { return "Cancelled" }
        if snapshot.userDeclined { return "You declined" }
        if snapshot.availability == .free { return "Marked as free" }
        if snapshot.isAllDay {
            return settings.rules.allDayPolicy == .ignore ? "All-day events aren't counted" : nil
        }
        if !settings.rules.countTentative && (snapshot.status == .tentative || snapshot.availability == .tentative) {
            return "Tentative"
        }
        if snapshot.end <= window.start || snapshot.start >= window.end {
            return "Outside your busy hours"
        }
        return nil
    }
}

#Preview {
    CalendarTabView()
        .environmentObject(BusyTimeModel())
}
