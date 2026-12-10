import SwiftUI
import UIKit
import Combine
import EventKit
import FamilyControls
import ManagedSettings
import DeviceActivity

/// The app's tabs.
enum AppTab: Hashable {
    case today, calendar, limits
}

/// First launch asks for permissions; after that the app has three tabs:
/// Today (limit, status, what's next), Calendar (the phone's calendar and busy time)
/// and Limits (blocked apps, daily limit, emergency override).
/// The blocking logic lives here and is shared by the tabs.
struct ContentView: View {
    @State private var tab: AppTab = .today
    @StateObject private var upcoming = TodayCalendar()
    @State private var selection = ContentView.loadSelection()
    @State private var isPickerPresented = false
    @State private var authStatus = AuthorizationCenter.shared.authorizationStatus
    @State private var statusMessage = ""
    @State private var showLimitScreen = false
    @State private var showBreathing = false
    @State private var showBreathingSettings = false
    @State private var limitReachedAt: Date? = TimeLimit.reachedToday
    @State private var shownLimitFor: Date?

    // Daily time limit: a fixed number of minutes for now (no allowance algorithm yet).
    @AppStorage(TimeLimit.enabledKey, store: TimeLimit.shared) private var timeLimitOn = false
    @AppStorage(TimeLimit.limitMinutesKey, store: TimeLimit.shared) private var limitMinutes = TimeLimit.defaultMinutes
    // When on, the daily limit follows today's schedule-based allowance instead of the stepper.
    @AppStorage(TimeLimit.useScheduleKey, store: TimeLimit.shared) private var useSchedule = false

    @EnvironmentObject private var busyTime: BusyTimeModel

    @AppStorage(OverrideSettings.minutesKey) private var overrideMinutesSetting = OverrideSettings.defaultMinutes
    @AppStorage(OverrideSettings.maxPerDayKey) private var overrideMaxPerDay = OverrideSettings.defaultMaxPerDay

    @State private var overrideUntil: Date? = UserDefaults.standard.object(forKey: ContentView.overrideKey) as? Date

    @Environment(\.scenePhase) private var scenePhase

    private let store = ManagedSettingsStore()
    private static let selectionKey = "blockedSelection"
    private static let overrideKey = "overrideUntil"
    /// Placeholder daily limit for the limit screen until the allowance formula is built.
    static let demoLimitMinutes = 120

    private var overrideActive: Bool {
        if let overrideUntil { return overrideUntil > .now }
        return false
    }

    /// Today's daily limit after taking off minutes borrowed yesterday.
    /// Note: this is applied when DataLife restarts monitoring (e.g. when it's opened),
    /// so if the app isn't opened tomorrow, yesterday's threshold stays in place.
    private var todaysLimit: Int {
        Borrowing.limit(limitMinutes, minus: Borrowing.owedToday)
    }

    /// Tomorrow's daily limit before borrowing, or nil if the daily limit is off.
    private var tomorrowLimit: Int? {
        guard timeLimitOn else { return nil }
        guard useSchedule else { return limitMinutes }
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
        return min(240, max(1, busyTime.calculate(for: tomorrow).allowanceMinutes))
    }

    /// True when the block should be on right now.
    private var shouldBlockNow: Bool {
        !timeLimitOn || limitReachedAt != nil
    }

    private var hasSelection: Bool {
        !selection.applicationTokens.isEmpty
            || !selection.categoryTokens.isEmpty
            || !selection.webDomainTokens.isEmpty
    }

    /// Shown until Screen Time is approved and calendar access has been asked for (e.g. first launch).
    private var needsPermissions: Bool {
        authStatus != .approved || busyTime.access == .notDetermined
    }

    var body: some View {
        Group {
            if needsPermissions {
                permissionsScreen
            } else {
                tabs
            }
        }
        .familyActivityPicker(isPresented: $isPickerPresented, selection: $selection)
        .onChange(of: selection) { _, newSelection in
            ContentView.saveSelection(newSelection)
            updateBlocking()
        }
        .onChange(of: timeLimitOn) { _, isOn in
            if !isOn { TimeLimit.stopMonitoring() }
            applyScheduleLimit()
            updateBlocking()
        }
        .onChange(of: useSchedule) { _, _ in applyScheduleLimit() }
        .onChange(of: busyTime.allowanceMinutes) { _, _ in applyScheduleLimit() }
        .onChange(of: todaysLimit) { _, _ in
            updateBlocking()
        }
        .onChange(of: busyTime.availableCalendars) { _, _ in useOwnCalendars() }
        .onAppear {
            useOwnCalendars()
            applyScheduleLimit()
            checkLimitReached()
            endOverrideIfExpired()
        }
        .onReceive(AuthorizationCenter.shared.$authorizationStatus) { status in
            authStatus = status
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                authStatus = AuthorizationCenter.shared.authorizationStatus
                checkLimitReached()
                endOverrideIfExpired()
                loadUpcoming()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged).receive(on: RunLoop.main)) { _ in
            loadUpcoming()
        }
        .task(id: busyTime.access) { loadUpcoming() }
        .fullScreenCover(isPresented: $showLimitScreen) {
            LimitReachedView(
                limitMinutes: timeLimitOn ? todaysLimit : ContentView.demoLimitMinutes,
                limitReachedAt: limitReachedAt ?? .now,
                tomorrowLimit: tomorrowLimit,
                onEmergencyOverride: startOverride
            )
        }
        .fullScreenCover(isPresented: $showBreathing) {
            BreathingView()
        }
        .sheet(isPresented: $showBreathingSettings) {
            BreathingSettingsView()
        }
    }

    // MARK: Permissions (first launch)

    private var permissionsScreen: some View {
        VStack(spacing: 20) {
            Spacer()
            Text("Welcome to DataLife")
                .font(.largeTitle)
                .bold()
                .multilineTextAlignment(.center)
            Text("DataLife needs two permissions to set your daily limit and block apps.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            permissionRow(
                icon: "hourglass",
                title: "Screen Time",
                detail: "Lets DataLife block the apps you choose.",
                granted: authStatus == .approved,
                action: requestScreenTime
            )
            permissionRow(
                icon: "calendar",
                title: "Calendar",
                detail: "Sets your limit from how busy your day is. Only event times are read.",
                granted: busyTime.access != .notDetermined,
                action: { Task { await busyTime.requestCalendarAccess() } }
            )

            if !statusMessage.isEmpty {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    private func permissionRow(icon: String, title: String, detail: String,
                               granted: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
            } else {
                Button("Allow", action: action)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private func requestScreenTime() {
        Task {
            do {
                try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                statusMessage = ""
            } catch {
                statusMessage = "Error: \(error.localizedDescription)"
            }
            authStatus = AuthorizationCenter.shared.authorizationStatus
        }
    }

    // MARK: Tabs

    private var tabs: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "sun.max.fill", value: AppTab.today) {
                todayTab
            }
            Tab("Calendar", systemImage: "calendar", value: AppTab.calendar) {
                CalendarTabView()
            }
            Tab("Limits", systemImage: "hourglass", value: AppTab.limits) {
                limitsTab
            }
        }
    }

    // MARK: Today tab

    private var todayTab: some View {
        NavigationStack {
            List {
                Section { summary }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                statusSection

                upNextSection

                Section {
                    // Preview of the screen shown when the daily limit is reached.
                    Button("Show Limit Reached Screen") { showLimitScreen = true }
                    Button("Take a Breather") { showBreathing = true }
                }

                if !statusMessage.isEmpty {
                    Section {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Today")
        }
    }

    /// Whether apps are blocked right now, with the override controls when one is running.
    private var statusSection: some View {
        Section {
            if !hasSelection {
                Text("No apps chosen yet")
                    .foregroundStyle(.secondary)
                Button {
                    isPickerPresented = true
                } label: {
                    Label("Select Apps to Block", systemImage: "apps.iphone")
                }
            } else if overrideActive, let overrideUntil {
                Label("Override on until \(overrideUntil.formatted(date: .omitted, time: .shortened))",
                      systemImage: "lock.open.fill")
                    .foregroundStyle(.orange)
                // During an emergency override: end it early and block the apps again right away.
                Button {
                    endOverrideNow()
                } label: {
                    Label("Re-block Apps Now", systemImage: "lock.fill")
                }
                .foregroundStyle(.red)
            } else if shouldBlockNow {
                Label(timeLimitOn ? "Daily limit reached: apps blocked" : "Apps blocked",
                      systemImage: "lock.fill")
                    .foregroundStyle(.red)
            } else {
                Label("Apps blocked after \(LimitReachedView.format(minutes: todaysLimit)) of use today",
                      systemImage: "hourglass")
                    .foregroundStyle(.green)
            }
        } header: {
            Text("Right now")
        }
    }

    /// The rest of today's events, from the phone's calendars.
    private var upNextSection: some View {
        Section {
            if !busyTime.access.canRead {
                Text("Calendar access is off, so DataLife can't show what's next.")
                    .foregroundStyle(.secondary)
            } else {
                switch upcoming.state {
                case .loading:
                    ProgressView()
                case .noAccess:
                    Text("Calendar access is off.")
                        .foregroundStyle(.secondary)
                case .loaded(let events) where events.isEmpty:
                    Text("Nothing else on your calendar today.")
                        .foregroundStyle(.secondary)
                case .loaded(let events):
                    ForEach(events.prefix(3)) { event in
                        HStack(spacing: 12) {
                            Circle()
                                .fill(event.color)
                                .frame(width: 10, height: 10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.title)
                                    .fontWeight(.medium)
                                Text(event.timeText)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            Button("Open Calendar") { tab = .calendar }
        } header: {
            Text("Up next")
        }
    }

    /// Loads the rest of today's events for "Up next", once calendar access is granted.
    private func loadUpcoming() {
        guard busyTime.access.canRead else { return }
        Task { await upcoming.load() }
    }

    // MARK: Limits tab

    private var limitsTab: some View {
        NavigationStack {
            List {
                blockingSection

                dailyLimitSection

                overrideSection

                Section {
                    Button("Breathing Timer Settings") { showBreathingSettings = true }
                }

                if !statusMessage.isEmpty {
                    Section {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Limits")
        }
    }

    /// Today's limit and busy time: the biggest numbers on the screen.
    private var summary: some View {
        HStack(spacing: 12) {
            summaryTile(
                title: "Today's limit",
                value: LimitReachedView.format(minutes: timeLimitOn ? todaysLimit : busyTime.allowanceMinutes),
                caption: !timeLimitOn ? "Allowance · limit off"
                    : Borrowing.owedToday > 0 ? "\(Borrowing.owedToday) min borrowed yesterday"
                    : (useSchedule ? "From your schedule" : "Set manually")
            )
            summaryTile(
                title: "Busy today",
                value: LimitReachedView.format(minutes: Int((busyTime.today?.busyMinutes ?? 0).rounded())),
                caption: "Calendar + manual"
            )
        }
        .padding(.vertical, 8)
    }

    private func summaryTile(title: String, value: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var blockingSection: some View {
        Section {
            Button {
                isPickerPresented = true
            } label: {
                Label(hasSelection ? "Change Blocked Apps" : "Select Apps to Block", systemImage: "apps.iphone")
            }

            if !hasSelection {
                Text("No app selected")
                    .foregroundStyle(.secondary)
            } else if !shouldBlockNow {
                Text("Selected apps will be blocked after \(todaysLimit) min of use today")
                    .foregroundStyle(.orange)
                    .fontWeight(.bold)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(overrideActive ? "Emergency override: apps unblocked for now"
                         : timeLimitOn ? "Daily limit reached: apps blocked" : "Shield active on selected app(s)")
                        .foregroundStyle(overrideActive ? .orange : .red)
                        .fontWeight(.bold)
                    // Read back what iOS actually saved, as proof the block was applied.
                    Text(savedShieldSummary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if hasSelection {
                Button("Unblock", role: .destructive) {
                    selection = FamilyActivitySelection()
                    clearShield()
                }
            }
        } header: {
            Text("Blocked apps")
        }
    }

    /// "Max per day" with an Unlimited button next to the − / + buttons.
    /// Unlimited is stored as 0; − / + (or tapping Unlimited again) go back to the default of 3.
    private var maxPerDayRow: some View {
        let isUnlimited = overrideMaxPerDay == OverrideSettings.unlimited
        return HStack {
            // When Unlimited is on, the highlighted button already says so.
            Text(isUnlimited ? "Max per day" : "Max per day: \(overrideMaxPerDay)")
                .lineLimit(1)
            Spacer()
            Button("Unlimited") {
                overrideMaxPerDay = isUnlimited ? OverrideSettings.defaultMaxPerDay : OverrideSettings.unlimited
            }
            .buttonStyle(.bordered)
            .tint(isUnlimited ? .accentColor : .secondary)
            .fontWeight(isUnlimited ? .semibold : .regular)
            Stepper("Max per day") {
                overrideMaxPerDay = isUnlimited ? OverrideSettings.defaultMaxPerDay
                    : OverrideSettings.step(overrideMaxPerDay, in: OverrideSettings.maxPerDaySteps, up: true)
            } onDecrement: {
                overrideMaxPerDay = isUnlimited ? OverrideSettings.defaultMaxPerDay
                    : OverrideSettings.step(overrideMaxPerDay, in: OverrideSettings.maxPerDaySteps, up: false)
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private var overrideSection: some View {
        Section {
            DurationPicker(title: "Unblocks for", value: $overrideMinutesSetting, range: OverrideSettings.minutesRange)
            maxPerDayRow
            if overrideMaxPerDay > 0 {
                Text("Used today: \(min(OverrideSettings.usedToday, overrideMaxPerDay)) of \(overrideMaxPerDay)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Emergency override")
        } footer: {
            Text("An override needs a breathing pause and a reason, and borrows its minutes from tomorrow's daily limit. Fewer overrides means more friction.")
        }
    }

    private var dailyLimitSection: some View {
        Section {
            Toggle("Block only after a daily time limit", isOn: $timeLimitOn)
            if timeLimitOn {
                Toggle("Set limit from my schedule", isOn: $useSchedule)
                if useSchedule {
                    LabeledContent("Today's limit", value: LimitReachedView.format(minutes: todaysLimit))
                    Button("See busy time on the calendar") { tab = .calendar }
                } else {
                    DurationPicker(title: "Daily limit", value: $limitMinutes, range: 1...240)
                }
                if Borrowing.owedToday > 0 {
                    Text("Today: \(LimitReachedView.format(minutes: todaysLimit)), after \(Borrowing.owedToday) min borrowed yesterday")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                if let limitReachedAt {
                    Text("Limit reached at \(limitReachedAt.formatted(date: .omitted, time: .shortened))")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                #if DEBUG
                // Test helper: does exactly what the monitor extension does when the limit is hit,
                // so the flow can be shown where usage tracking doesn't run (the Simulator).
                Button("Simulate Reaching Limit (test)") {
                    markLimitReached()
                }
                .font(.footnote)
                .disabled(!hasSelection)
                #endif
            }
        } header: {
            Text("Daily limit")
        }
    }

    /// Counts the user's own calendars automatically (skips Birthdays, holidays and other
    /// subscriptions), so there's nothing to choose.
    private func useOwnCalendars() {
        guard busyTime.access.canRead else { return }
        let ids = Set(busyTime.availableCalendars.filter(\.isPersonal).map(\.id))
        if !busyTime.settings.useCalendars { busyTime.settings.useCalendars = true }
        if busyTime.settings.selectedCalendarIDs != ids { busyTime.settings.selectedCalendarIDs = ids }
    }

    private var savedShieldSummary: String {
        let apps = store.shield.applications?.count ?? 0
        let categories = store.shield.applicationCategories == nil ? 0 : selection.categoryTokens.count
        let sites = store.shield.webDomains?.count ?? 0
        return "Saved in Screen Time: \(apps) apps, \(categories) categories, \(sites) websites"
    }

    private func applyShield(_ newSelection: FamilyActivitySelection) {
        store.shield.applications = newSelection.applicationTokens.isEmpty ? nil : newSelection.applicationTokens
        store.shield.applicationCategories = newSelection.categoryTokens.isEmpty ? nil : .specific(newSelection.categoryTokens)
        store.shield.webDomains = newSelection.webDomainTokens.isEmpty ? nil : newSelection.webDomainTokens
        store.shield.webDomainCategories = newSelection.categoryTokens.isEmpty ? nil : .specific(newSelection.categoryTokens)
    }

    /// Turns the block on now, or (with a time limit) starts counting usage instead.
    private func updateBlocking() {
        // During an emergency override, keep everything paused until it ends.
        if let overrideUntil, overrideUntil > .now {
            clearShield()
            return
        }
        guard timeLimitOn else {
            applyShield(selection)
            return
        }
        if limitReachedAt == nil {
            clearShield()
        } else {
            applyShield(selection)
        }
        guard hasSelection else {
            TimeLimit.stopMonitoring()
            return
        }
        do {
            try TimeLimit.startMonitoring(selection: selection, minutes: todaysLimit)
            statusMessage = ""
        } catch {
            statusMessage = "Couldn't start the time limit: \(error.localizedDescription)"
        }
    }

    /// With "Set limit from my schedule" on, copies today's allowance into the daily limit.
    /// Changing `limitMinutes` changes `todaysLimit`, whose onChange restarts monitoring via updateBlocking().
    private func applyScheduleLimit() {
        guard timeLimitOn, useSchedule else { return }
        let minutes = min(240, max(1, busyTime.allowanceMinutes))
        if limitMinutes != minutes { limitMinutes = minutes }
    }

    /// Picks up a limit that the monitor extension reached while the app was closed,
    /// and shows the limit screen once.
    private func checkLimitReached() {
        limitReachedAt = timeLimitOn ? TimeLimit.reachedToday : nil
        if let reached = limitReachedAt, shownLimitFor != reached, !overrideActive {
            shownLimitFor = reached
            showLimitScreen = true
        }
    }

    #if DEBUG
    private func markLimitReached() {
        TimeLimit.shared.set(Date(), forKey: TimeLimit.reachedAtKey)
        applyShield(selection)
        checkLimitReached()
    }
    #endif

    private func clearShield() {
        store.shield.applications = nil
        store.shield.applicationCategories = nil
        store.shield.webDomains = nil
        store.shield.webDomainCategories = nil
    }

    // Emergency override: lift the shield for a few minutes, then put it back.
    // The blocking itself (applyShield) is unchanged; this only pauses it.
    private func startOverride() {
        OverrideSettings.recordOverride()
        let until = Date.now.addingTimeInterval(TimeInterval(OverrideSettings.minutes * 60))
        overrideUntil = until
        UserDefaults.standard.set(until, forKey: ContentView.overrideKey)
        clearShield()
        // A block set by the time limit lives in the monitor extension's own settings store,
        // which the app can't edit. Stopping monitoring makes the extension lift it
        // (intervalDidEnd); monitoring restarts when the override ends.
        if timeLimitOn { TimeLimit.stopMonitoring() }
        Task {
            try? await Task.sleep(for: .seconds(until.timeIntervalSinceNow))
            endOverrideIfExpired()
        }
    }

    // Note: this only runs while the app is open or when it's reopened, so the block
    // comes back the next time DataLife is opened after the override ends.
    private func endOverrideIfExpired() {
        guard let until = overrideUntil, until <= .now else { return }
        endOverrideNow()
    }

    /// Ends the emergency override (early or on time) and puts the block back.
    private func endOverrideNow() {
        overrideUntil = nil
        UserDefaults.standard.removeObject(forKey: ContentView.overrideKey)
        checkLimitReached()
        // Puts the block back if needed and restarts the time limit monitoring.
        updateBlocking()
    }

    // Persist the picker selection so the UI matches the saved shield after a relaunch.
    private static func loadSelection() -> FamilyActivitySelection {
        // Stored in the shared App Group so the monitor extension can read it.
        guard let data = TimeLimit.shared.data(forKey: selectionKey)
                ?? UserDefaults.standard.data(forKey: selectionKey),
              let saved = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data)
        else { return FamilyActivitySelection() }
        return saved
    }

    private static func saveSelection(_ selection: FamilyActivitySelection) {
        if let data = try? JSONEncoder().encode(selection) {
            TimeLimit.shared.set(data, forKey: selectionKey)
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(BusyTimeModel())
}
