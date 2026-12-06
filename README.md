# Galaxy Watch for iPhone: an open-source Wear OS to iOS bridge

Use a **Samsung Galaxy Watch (Wear OS)** with an **iPhone**. A Wear OS app on the watch and an iOS app on the phone talk over Bluetooth LE. You get iPhone notifications (with real app names), music control, call answering on the watch, and the watch's heart rate, HRV, sleep and step data synced to the iPhone and written to **Apple Health**. No Samsung phone is needed day to day, nothing goes to the cloud, and it is free.

> **Project status: early but working.** It is developed and tested on a single watch and iPhone (Galaxy Watch6 Classic LTE SM-R945F on Wear OS 6, with an iPhone 17). The table below says exactly what has been verified on that pair, what is built but not yet tested, and what is impossible on iOS.
>
> The working title of the apps is **OpenFit**. It is a placeholder name and may change (other products use "OpenFit").

---

## Contents

- [Why](#why)
- [What works](#what-works)
- [How it works](#how-it-works)
- [Requirements](#requirements)
- [Build & install](#build--install)
- [First-run pairing](#first-run-pairing)
- [Limitations & honest caveats](#limitations--honest-caveats)
- [Privacy](#privacy)
- [Repository layout](#repository-layout)
- [Roadmap](#roadmap)
- [Contributing](#contributing)
- [Disclaimers](#disclaimers)
- [License](#license)

## Why

Galaxy Watches are built to work with an Android phone, and in practice with a Samsung one: Samsung's companion apps don't exist for iOS, and some health features check for a Samsung phone and its region before they turn on. If your phone is an iPhone, the watch ends up as a standalone gadget. Notifications, music and calls stop working, and the health data never reaches Apple Health.

This project closes most of that gap with **public, documented interfaces only**:

- **Apple's own Bluetooth services** that iOS exposes to any bonded accessory: ANCS for notifications and calls, and AMS for media.
- The **Bluetooth hands-free profile**, so the watch can answer and place cellular calls.
- Samsung's official **Health Sensor SDK** on the watch (developer mode) for raw sensor data.
- A small **custom BLE GATT service** for syncing recordings to the iPhone, which computes the metrics and writes them to Apple Health.

## What works

Legend: **Verified** = tested on a real Galaxy Watch6 Classic (SM-R945F, Wear OS 6) + iPhone 17. **Built, untested** = the code exists but has not been checked on a device. **Not possible** = blocked by iOS or Samsung, not by this project.

### Phone features

| Feature | Status | Notes |
|---|---|---|
| BLE link with bonding (encrypted characteristics) | Verified | The iPhone pairs on first use; the link reconnects automatically. |
| iPhone notifications on the watch (ANCS) | Verified | Real app names (from iOS "Get App Attributes"), title, subtitle and message. Silent iPhone notifications arrive silently. |
| Notification actions (the iPhone's positive/negative action, e.g. Dismiss) | Verified | Only the two actions iOS offers through ANCS. |
| App icons on notifications | Verified | Looked up once per app from Apple's public iTunes lookup API, then cached on the watch. A letter badge is shown until then. |
| Music: track title/artist, play/pause, next/previous, volume (AMS) | Verified | Watch screen, notification controls, and a Music tile. |
| Incoming call screen with Answer / Decline | Verified | Full-screen, wakes the watch. |
| Answering a **cellular** call on the watch with audio on the watch | Verified | The watch answers through its own hands-free (HFP) connection, so iOS moves the call audio to the watch. If the watch's phone system doesn't see the call, Answer falls back to the ANCS action, which answers on the iPhone and keeps the audio there. |
| Calling back from a missed-call notification on the watch | Verified | Uses a name-to-number list that the iPhone app sends to the watch (only if you allow Contacts access). The call is placed through hands-free with audio on the watch. |
| Replying to WhatsApp / Messages from the watch | **Not possible** | ANCS only exposes the positive/negative action, not text replies. |
| WhatsApp / VoIP call audio on the watch | **Not possible** | iOS shows VoIP calls to a hands-free device for only a split second, so the watch can't take the audio. The notification still appears. |

### Health and sync

| Feature | Status | Notes |
|---|---|---|
| Recording heart rate (1 Hz) and beat-to-beat intervals (IBI) | Verified | Samsung Health Sensor SDK, `HEART_RATE_CONTINUOUS`. |
| Motion recording (accelerometer summarised every 10 s) | Verified | Raw 25 Hz acceleration is available behind a flag (about 60 MB a day). |
| Steps (watch step counter) | Verified | |
| Skin temperature (continuous) | Built, untested | On-demand skin temperature works on this watch; the continuous tracker gave no data in a short probe (may be sleep-only). |
| Raw PPG (green/red/IR, 25 Hz), optional | Built, untested in the app | Delivered by the SDK in the sensor probe. Off by default (battery). |
| Store-and-forward sync over BLE with CRC-32 and resume | Verified | About 110-120 KB/s measured. Syncs automatically, and both devices show "last synced". |
| HRV (RMSSD / SDNN) with strict quality gating | Verified | 5-minute windows, reported only if at least 80% of beats are usable. Wrist HRV is only trustworthy at rest or asleep. |
| Sleep estimate (asleep vs awake) | Verified (heuristic) | From motion and heart rate. **Not** validated against a sleep lab, and it makes no claim about light, deep or REM stages. |
| Apple Health: heart rate and HRV (SDNN) | Verified | De-duplicated with HealthKit sync identifiers. |
| Data retention / cleanup on watch and phone | Verified | The watch deletes a file only after the iPhone confirms it holds every byte. Safety caps: 10 days and 150 MB. The phone keeps raw files for 14 days and the daily numbers permanently. |
| Watch app self-update over your LAN (OTA) | Verified | Developer convenience: the watch downloads a new APK from your computer. Off until you set a host. |
| Watch tiles (Music, Today) | Built, untested | Music tile works with AMS. The Today tile shows numbers the iPhone pushes over the link. |
| iPhone widget, morning-summary notification | Built, untested | |
| iPhone Live Activities | Built, untested | Driven by sample data for now. |
| Wi-Fi "fast lane" for large files | Partial | Only tested with a synthetic test file. Real recordings sync over BLE only. |

### Samsung's computed metrics, ECG and blood pressure

| Feature | Status | Notes |
|---|---|---|
| Samsung's own sleep stages, VO2 max, stress, blood pressure, energy score | **Not available** | They live inside Samsung Health. On the watch, Health Connect can't be used by third-party apps (`getSdkStatus` = unavailable; the client throws "SDK version too low or running in a profile"). The Sensor SDK only exposes raw signals. This project never fakes these values: the app shows "not available". |
| Workouts recorded in Samsung's own watch app | **Not available** | Stored in Samsung Health, which is only reachable from a Samsung/Android phone. Your own workouts are on the roadmap (Google Health Services supports 82 exercise types on this watch). |
| ECG / SpO2 / body composition in this app | Not implemented | The SDK delivers ECG (~500 Hz) in developer mode (verified in the probe). SpO2 and BIA were not completed in testing. Apple Health doesn't accept ECGs from third-party apps. |
| Blood pressure | Not implemented | Samsung's regional "Samsung phone only" check lives in Samsung's phone app, so it doesn't affect your own app using the SDK. But wrist BP needs **cuff calibration**: published calibration-free models are off by about ±13 mmHg SBP (see [docs/RESEARCH.md](docs/RESEARCH.md)). |

## How it works

```mermaid
flowchart LR
  subgraph Watch["Galaxy Watch (Wear OS) - link/ app"]
    REC["RecorderService<br/>Samsung Health Sensor SDK<br/>HR+IBI, motion, skin temp, steps, PPG"]
    FILES[("files/rec/&lt;session&gt;/*.csv")]
    LS["LinkServer<br/>GATT server (sync)"]
    ANCS["AncsClient<br/>GATT client: ANCS + AMS"]
    CALL["CallControl<br/>TelecomManager (HFP)"]
    UI["Watch UI, tiles,<br/>notifications, call screens"]
    REC --> FILES --> LS
    ANCS --> UI
    CALL --> UI
  end
  subgraph Phone["iPhone - ios/ app"]
    SYNC["SyncClient<br/>CoreBluetooth central"]
    AN["Analysis<br/>HRV, sleep, daily metrics"]
    HK["HealthWriter"]
    W["Widgets, Live Activities,<br/>morning summary"]
    SYNC --> AN --> HK
    AN --> W
  end
  IOS["iOS system services<br/>ANCS, AMS, Hands-Free"]
  AH[("Apple Health")]
  LS <-->|"BLE GATT: custom sync service<br/>(bonded, encrypted)"| SYNC
  ANCS <-->|"BLE GATT: ANCS + AMS"| IOS
  CALL <-->|"Bluetooth HFP"| IOS
  HK --> AH
```

One bonded Bluetooth connection carries both directions. The **watch is the GATT server** for the sync service, and the iPhone app connects to it as a central. Over the same bond, the **watch is a GATT client** of the iPhone's ANCS and AMS services, which iOS provides itself, with no app involved. Calls use the watch's hands-free connection to the iPhone through Android's `TelecomManager`.

### Sync protocol (OpenFit Link v1)

Service `0b1f5c3a-7d2e-4a96-8c41-5e3a9d0f1a00`. Characteristics: Control `…1a01` (write, encrypted), Data `…1a02` (notify), Status `…1a03` (read, `"openfit-link/1"`). All integers are little-endian.

| Direction | Code | Name | Payload |
|---|---|---|---|
| iPhone → watch | `0x01` | LIST | `[chunk u16]` (optional) |
| iPhone → watch | `0x02` | GET | `[nameLen u8][name][offset u32][length u32, 0 = to end][chunk u16]` |
| iPhone → watch | `0x04` | WIFI? | asks for the watch's `ip:port` |
| iPhone → watch | `0x40` | SUMMARY | JSON for the watch's Today tile |
| iPhone → watch | `0x41` | SYNCED | `[epoch seconds u32]`: the watch shows "Synced n min ago" |
| iPhone → watch | `0x42` | CONTACTS | `[flag u8][text]`, `name<TAB>number` lines, chunked (bit 0 = start, bit 1 = end) |
| iPhone → watch | `0x43` | ACK | `[flag u8][text]`, `session/file.csv,bytes` lines. The watch deletes fully confirmed files. |
| watch → iPhone | `0x10` | DATA | `[type][seq u16][file bytes]` |
| watch → iPhone | `0x11` | END | `[total u32][crc32 u32]` of the bytes sent |
| watch → iPhone | `0x12` | LIST | `name,size\n` lines |
| watch → iPhone | `0x13` | WIFI | `"ip:port"` or `"none"` |
| watch → iPhone | `0x14` | HINT | "there may be new data" (every 10 min; also wakes the iPhone app) |
| watch → iPhone | `0x1F` | ERROR | text |

Transfers are offset-based and idempotent. The iPhone asks for at most 128 KB at a time, verifies the CRC, appends to its local copy, and after a dropped link continues from the bytes it already has. More detail, including the ANCS/AMS and hands-free findings, is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Requirements

- **Galaxy Watch on Wear OS.** Tested only on a Galaxy Watch6 Classic LTE (SM-R945F), Wear OS 6 / One UI Watch 8. Other Wear OS Galaxy Watches (Watch4 and later) will probably work but are untested.
- **An Android phone, once**, for the watch's initial setup. Samsung's out-of-box setup needs one. After that the watch runs with the iPhone only.
- **iPhone on iOS 18 or later** (tested on an iPhone 17).
- **A Mac with Xcode** to build and sign the iOS app (a free Apple ID "Personal Team" works). The Mac isn't needed at runtime.
- **JDK 21**, the **Android SDK** (platform 35, build-tools 35) and **adb** (platform-tools) to build and install the watch app.
- **Samsung Health Sensor SDK 1.4.1** (`.aar`), downloaded by you from Samsung (see below).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

## Build & install

### 1. Watch app (`link/`)

1. **Get the Samsung Health Sensor SDK.** Samsung's licence does not allow redistributing it, so it isn't in this repository. Download **"Samsung Health Sensor SDK"** from the Samsung Developers site (developer.samsung.com, Health section), accept the licence, and copy the `.aar` to exactly:

   ```
   link/app/libs/samsung-health-sensor-api-1.4.1.aar
   ```

   This is the path and file name `link/app/build.gradle.kts` expects. If you download a newer version, either rename it or update the `implementation(files("libs/..."))` line. (The optional `probe/` app expects the same file in `probe/app/libs/`.)

2. **Point Gradle at your Android SDK.** Create `link/local.properties` containing `sdk.dir=/path/to/Android/sdk`, or set `ANDROID_HOME`.

3. **Build** with JDK 21:

   ```sh
   cd link
   ./gradlew assembleDebug
   # -> app/build/outputs/apk/debug/app-debug.apk
   ```

4. **Enable debugging on the watch.** Settings > About watch > Software information > tap *Software version* until developer mode is on. Then, in Settings > Developer options, turn on **ADB debugging** and **Wireless debugging**.

5. **Install over Wi-Fi with adb.** The pairing port and the connect port are different; both are shown on the watch.

   ```sh
   adb pair <watch-ip>:<pairing-port>      # enter the code shown on the watch
   adb connect <watch-ip>:<debug-port>
   adb install -r app/build/outputs/apk/debug/app-debug.apk
   ```

6. **Turn on Health Platform developer mode** so the Sensor SDK delivers data to your own app. In the watch's *Health Platform* app (`com.samsung.android.service.health`), tap the title "Health Platform" 10 times within 10 seconds until **[Dev mode]** appears under it. Samsung's Sensor SDK documentation describes this too. Without it, the recorder's trackers report errors and no health data is recorded.

7. Open **OpenFit** on the watch and grant the permissions it asks for: phone and calls (to answer and place calls), body sensors, physical activity, and notifications.

**Optional: self-update and Wi-Fi upload from your computer.** Run `python3 algo/receiver.py` on your computer, then tell the watch your computer's LAN address once:

```sh
adb shell am start -n app.openfit.link/.MainActivity --es host <your-computer-ip>
```

To publish an update, put the APK at `recordings/ota/link.apk` and its `versionCode` (minutes since the epoch, also in `app/build/outputs/apk/debug/output-metadata.json`) in `recordings/ota/version`. Then tap **Update from Mac** on the watch. The APK must be signed with the same key as the installed app. With no host set, both features are off.

### 2. iPhone app (`ios/`)

1. Install XcodeGen: `brew install xcodegen`.
2. **Use your own identifiers.** Each one must be unique to your Apple ID. Edit:
   - `ios/project.yml`: set `DEVELOPMENT_TEAM: YOUR_TEAM_ID` to your Team ID (Xcode > Settings > Accounts shows it; a free Personal Team works). Change `PRODUCT_BUNDLE_IDENTIFIER` for both targets (`app.openfit.OpenFit` and `app.openfit.OpenFit.Widgets`) to your own, keeping the `.Widgets` suffix for the extension.
   - The app group `group.app.openfit.OpenFit`. It appears in `ios/project.yml` (both targets), `ios/OpenFit/OpenFit.entitlements`, `ios/OpenFitWidgets/OpenFitWidgets.entitlements` and `ios/Shared/DailySnapshot.swift` (`SnapshotStore.group`). Use the same new value everywhere.
3. Generate the project and run it:

   ```sh
   cd ios
   xcodegen generate
   open OpenFit.xcodeproj    # select your iPhone, then Run
   ```

   Enable Developer Mode on the iPhone if iOS asks (Settings > Privacy & Security > Developer Mode).
4. **Free Personal Team caveat:** apps signed with a free account **expire after 7 days**. Run from Xcode again to reinstall; your data on the phone stays. With a free team, the HealthKit and App Group entitlements worked in testing.

**Analysis harness (no device needed).** Runs the same HRV and sleep code on a folder of recordings (`<root>/<session>/*.csv`) on a Mac:

```sh
cd ios
swiftc -O -o /tmp/analysis analysis-test/main.swift OpenFit/Analysis/{Recordings,HRV,SleepEstimator,DailyMetrics}.swift OpenFit/Models/{Metric,MetricStore}.swift
/tmp/analysis /path/to/recordings
```

## First-run pairing

1. On the watch, open **OpenFit**. It starts the link service and the recorder, and the screen says "Looking for your iPhone…".
2. On the iPhone, open **OpenFit** > Settings > **Test watch link** > **Keep Link Open for Notifications**. iOS asks to **pair** with the watch: accept it, and confirm on the watch if asked.
3. On the iPhone, go to **Settings > Bluetooth**, tap **(i)** next to the watch, and turn on **Share System Notifications**. Without it, iOS hides ANCS from the watch, and the watch log says the service is not available.
4. Optional, in the same iPhone screen: **Send Contacts to Watch**, so you can call people back from the watch by name.
5. In the iPhone app's Settings, tap **Connect Apple Health** and choose what to share.
6. Recordings now sync on their own: when the app opens (if the last sync is more than 5 minutes old), when the watch signals new data, and when the watch reconnects. You can also tap **Sync Recordings from Watch**.

To start over, use **Forget iPhone** on the watch and forget the watch in the iPhone's Bluetooth settings, then pair again.

## Limitations & honest caveats

- **Tested on one watch and one iPhone.** Expect rough edges on other models and firmware.
- **Sideloaded apps.** Neither app is in a store. The iOS app needs reinstalling every 7 days with a free Apple account.
- **The watch app must keep running.** It uses foreground services (a "phone link" and a "recording" notification). The link service restarts after a reboot or update. Android only lets a health recorder start from a visible screen, so open the app once after a reboot to resume recording.
- **Battery impact has not been measured systematically.** The recorder holds a partial wake lock and logs battery level every ~5 minutes; raw PPG is off by default because it is power hungry.
- **Sleep is a heuristic** (still + low heart rate in the usual sleeping hours), and HRV from the wrist is only meaningful at rest or asleep. Neither is validated against clinical equipment.
- **The Apple Health permission sheet lists more types than are written today.** The writer contains code for sleep, resting heart rate, workouts, VO2 max and blood pressure, but only heart rate and HRV are wired up. Unused permissions stay unused.
- The Samsung **Sensor SDK is a developer-mode feature.** Samsung could change or restrict it in a future Health Platform update.
- ANCS **cannot reply** to messages, and VoIP calls (WhatsApp, etc.) **cannot route audio** to the watch. Those are iOS limits.

## Privacy

- **No accounts, no cloud, no analytics.** Recordings live in the watch app's private storage and in the iPhone app's Documents folder. They go to Apple Health only if you allow it.
- **The only internet lookup** is for app icons: when an iPhone app first notifies, the watch asks Apple's public iTunes lookup API (`itunes.apple.com/lookup?bundleId=…`) for that app's icon. Only the app's bundle identifier is sent; no account or key is used. The icon is cached on the watch.
- **Contacts** are read only after you turn on "Send Contacts to Watch". Names and numbers go over the bonded Bluetooth link to the watch and nowhere else.
- **Developer features are off by default.** Wi-Fi upload and self-update talk only to a computer on your LAN, and only after you set its address. The Wi-Fi fast-lane test server on the watch serves only a synthetic test pattern.
- The watch keeps a local debug log (`files/link.log`, rotated at 500 KB) that includes notification titles and snippets. It never leaves the watch unless you pull it with adb.

## Repository layout

| Path | What it is |
|---|---|
| `link/` | Wear OS watch app (Kotlin, package `app.openfit.link`): BLE sync server, ANCS/AMS client, calls, recorder, retention, OTA, tiles. |
| `ios/` | iPhone app (SwiftUI, XcodeGen `project.yml`): sync client, analysis (HRV, sleep, daily metrics), HealthKit writer, widgets, Live Activities. `ios/analysis-test/` is a command-line harness. |
| `algo/` | Python helpers: `hrv.py` (reference HRV cleaning/metrics), `receiver.py` (dev upload + OTA server), `linktest.py` (Mac BLE test client using `bleak`). |
| `probe/` | Small Wear OS app that probes Google Health Services and Samsung Sensor SDK capabilities on a watch. |
| `design/` | Early HTML design mockups with **sample data**. Several metrics shown there (recovery, strain, sleep stages, BP, VO2 max) are design concepts, not implemented features. |
| `docs/` | [ARCHITECTURE.md](docs/ARCHITECTURE.md) (protocol, ANCS/AMS, hands-free findings) and [RESEARCH.md](docs/RESEARCH.md) (papers and verified/unverified findings). |

## Roadmap

- **Live heart rate and Gym Mode**: workouts recorded on the watch with Google Health Services (one session across several activities), shown live on the iPhone.
- **Wi-Fi fast lane for real recordings**, not just the synthetic test file.
- **Smart alarm** based on the sleep estimate.
- **Sleep staging research**: a validated approach from wrist PPG + motion (see [docs/RESEARCH.md](docs/RESEARCH.md)).
- Wire the remaining Apple Health types (sleep, resting heart rate, workouts) once they are computed reliably.
- Testing on more watch models.

## Contributing

Issues and pull requests are welcome, especially test reports from other Galaxy Watch models. Please read [CONTRIBUTING.md](CONTRIBUTING.md) first. The main rule: never commit personal health data or Samsung binaries.

## Disclaimers

**Not a medical device.** This software is for personal, informational and research use only. It does not diagnose, treat or prevent any condition, and its numbers are estimates that can be wrong. Don't use it for medical decisions; talk to a clinician.

**Trademarks.** Samsung, Galaxy and Galaxy Watch are trademarks of Samsung Electronics Co., Ltd. Apple, iPhone, Apple Health, HealthKit and iOS are trademarks of Apple Inc. Wear OS and Android are trademarks of Google LLC. WhatsApp is a trademark of WhatsApp LLC. Bluetooth is a trademark of Bluetooth SIG, Inc. This project is independent and is not affiliated with, endorsed by or sponsored by any of them.

**Third-party SDK.** The Samsung Health Sensor SDK is subject to Samsung's own licence terms, which you accept when you download it. It is not part of this repository and not covered by this project's licence.

## License

[MIT](LICENSE) © 2026 Abhijeet Shashwat. Author on GitHub: [asp616848](https://github.com/asp616848).
