# datalife

![screenshot](datalife_logo.png)

DataLife is an iOS app (Swift / SwiftUI) that helps students cut down on recreational phone use. It blocks the apps you pick once you've used up a daily time limit that shrinks on busy days, then shows what's next on your calendar. If you really need in, there's an Emergency Override, but you have to finish a short breathing pause, say why you need in, and borrow the minutes from tomorrow's daily limit.

**Final submission:** branch `main`, commit `<HASH>`

# Requirements

| | |
|---|---|
| Mac | Apple silicon Mac (M1 or newer) with at least ~40 GB free disk space (Xcode + iOS Simulator) |
| macOS | macOS 27 or newer |
| Xcode | Xcode 27.2 or newer (free) |
| Simulator | iPhone 17, iOS 27.2 |

## Setup

1. Install **Xcode** from the Mac App Store, open it once, and choose **iOS** when it asks which platforms to install.

2. Clone the repo:
   ```bash
   git clone https://github.com/ucla-cs188-fall26/datalife.git
   cd datalife
   open datalife.xcodeproj
   ```
3. At the top of Xcode, choose the **datalife** scheme and the **iPhone 17** simulator.
4. Press **Run (▶)** or **Cmd+R**.

### Optional: add test calendar events
With the app running in the Simulator:
```bash
xcrun simctl launch --terminate-running-process booted devplaceholder.H9GAG3Q7.datalife -seedTestEvents
```
This adds sample events for today, so the schedule-based limit and the limit screen have events to use. Then run the app again from Xcode.

## First run

1. On the **Welcome to DataLife** screen, tap **Allow** next to **Screen Time**, then **Allow** once more. If asked for Face ID, use **Features → Face ID → Matching Face** in the Simulator menu.
2. Tap **Allow** next to **Calendar** and choose **Allow Full Access**.

The app then opens on three tabs:

- **Today:** today's limit and busy time, whether apps are blocked right now, and what's next on your calendar.
- **Calendar:** your phone's calendar inside the app. Tap any day to see its events, which ones count as busy, and the screen time limit that day gets. The button at the top right opens the busy-time settings (manual busy times, allowance numbers, what counts as busy).
- **Limits:** which apps are blocked, the daily limit, the emergency override and the breathing timer.

## Demo scenarios

### 1. A smaller limit on busy days
1. On **Today**, tap **Select Apps to Block**, choose some categories, then tap **Done**.
2. Open **Calendar** and tap different days. Busier days show more busy time and a smaller limit; each event says whether it counts as busy. To add a busy time by hand, tap the settings button (top right) › **Add Busy Time**.
3. Open **Limits** and turn on **Block only after a daily time limit**, then **Set limit from my schedule**. **Today's limit** now comes from your schedule.
4. Tap **Simulate Reaching Limit (test)**. The apps are blocked and the **Limit Reached** screen shows time used today and your upcoming tasks.

### 2. Emergency override
1. On the **Limit Reached** screen, tap **Emergency Override** (top left).
2. Finish the breathing pause and tap **Continue**, pick or type why you need in and tap **Continue**, then see how much shorter tomorrow's limit will be and tap **Borrow … min** (or **Never mind** at any step).
3. **Today** shows when the override ends. Tap **Re-block Apps Now** to lock the apps early.
4. To change the override length, the daily override cap or the breathing pause, open **Limits**.

## Notes

- **Time-based blocking in the Simulator:** apps are not blocked automatically after the daily limit, because the iPhone Simulator doesn't record real app usage. Running DataLife on a real iPhone, where usage is counted, needs Apple's Family Controls permission, which requires a paid ($99/year) Apple Developer account; free accounts can't get it. We discussed this with our TA, Isaac Vanegas, who told us to implement what we could. The time-limit code is done (`TimeLimit.swift` and the `DataLifeMonitor` extension), and **Simulate Reaching Limit (test)** triggers the same block so the rest of the app can be tested. Blocking itself (picking apps and shielding them) works in the Simulator.
- **Real iPhone:** with a paid account, set that team under **Signing & Capabilities** for both the **datalife** and **DataLifeMonitor** targets.
- **App picker looks empty:** on some Macs the app picker shows empty categories and icons don't grey out; updating macOS fixed this for us.
- **Privacy:** DataLife only reads when calendar events start and end. Nothing leaves the phone.

## Troubleshooting

| Problem | Fix |
|---|---|
| "Cannot find … in scope" but the file exists | **Product → Clean Build Folder** (Shift+Cmd+K), then run again |
| "unavailable in macOS" errors | Choose **iPhone 17** as the run device, not *My Mac* |
| Simulator screen stays black | Quit Xcode and the Simulator, reopen, and run again |
| Screen Time permission says "canceled" or "only one application" | Tap **Allow** once and wait; set up Face ID (**Features → Face ID → Enrolled**) before granting |
| "Calendar access is off" | Simulator **Settings → Privacy & Security → Calendars → DataLife → Full Access** |
