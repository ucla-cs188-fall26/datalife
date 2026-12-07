# datalife

DataLife is an iOS app (Swift / SwiftUI) that helps students cut down on recreational phone use. It blocks the apps you pick once you've used up a daily time limit that shrinks on busy days, then shows what's next on your calendar. If you really need in, there's an Emergency Override, but you have to finish a short breathing pause first.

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

1. Tap **1. Grant Screen Time Permission** and tap **Allow** once. If asked for Face ID, use **Features → Face ID → Matching Face** in the Simulator menu.
2. Tap **2. Select App to Block**, choose some categories, then tap **Done**.
3. Allow calendar access when asked.

## Notes

- **Time-based blocking in the Simulator:** apps are not blocked automatically after the daily limit, because the iPhone Simulator doesn't record real app usage. Running DataLife on a real iPhone, where usage is counted, needs Apple's Family Controls permission, which requires a paid ($99/year) Apple Developer account; free accounts can't get it. We discussed this with our TA, who told us to implement what we could. The time-limit code is done (`TimeLimit.swift` and the `DataLifeMonitor` extension), and **Simulate Reaching Limit (test)** triggers the same block so the rest of the app can be tested. Blocking itself (picking apps and shielding them) works in the Simulator.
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
