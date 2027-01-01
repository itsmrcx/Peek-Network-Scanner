# Peek

**See who's on your Wi-Fi — and what's broadcasting around you.**

Peek is a native local-network scanner for **iOS and Android**. It discovers the devices on your Wi-Fi, reads the names and services they share, checks well-known open ports, finds nearby Bluetooth Low Energy gadgets, runs a Cloudflare speed test and turns the results into a simple security score.

Both apps are written from scratch: SwiftUI on iOS and Kotlin + Jetpack Compose on Android. No account, no ads, no tracking. Device labels, notes, confirmations and speed-test history stay on the phone; the only outbound requests are the public-IP lookup and the Cloudflare speed test.

![Peek banner](screenshots/banner.png)

## Download

**[Open the latest release →](../../releases/latest)** to download the files as release assets, the same way as a normal app release. Every file listed below is attached to **Peek 1.3** (alongside the install guide), and GitHub also adds automatic **Source code (zip / tar.gz)** archives for the whole repository.

| What | File | For |
|---|---|---|
| Android app, ready to install | [`builds/Peek-1.3-android.apk`](builds/Peek-1.3-android.apk) | Direct install on Android 8.0+ |
| Android project, clean source | [`builds/Peek-1.3-android-project.zip`](builds/Peek-1.3-android-project.zip) | Opening the full Gradle project in Android Studio and building your own release |
| iOS app, unsigned | [`builds/Peek-1.3-unsigned.ipa`](builds/Peek-1.3-unsigned.ipa) | Re-signing with Sideloadly, AltStore or a similar tool |

The same files are in [`builds/`](builds/) (click a file, then **Download raw file**). SHA-256 hashes for every build are in [`builds/README.md`](builds/README.md). Step-by-step instructions are below in [Install on a phone](#install-on-a-phone) and in [`builds/Peek-1.3-install-guide.md`](builds/Peek-1.3-install-guide.md), which is also attached to the release.

## Screenshots

Real captures of the Android app on an Android 15 (API 35) emulator:

| Wi-Fi overview | Device details | Security |
|:---:|:---:|:---:|
| [![Wi-Fi overview](screenshots/android/android-wifi-overview.png)](screenshots/android/android-wifi-overview.png) | [![Device details](screenshots/android/android-device-details.png)](screenshots/android/android-device-details.png) | [![Security](screenshots/android/android-security.png)](screenshots/android/android-security.png) |
| **Speed test** | **Bluetooth LE** | **Settings** |
| [![Speed test](screenshots/android/android-speed-test.png)](screenshots/android/android-speed-test.png) | [![Bluetooth](screenshots/android/android-bluetooth.png)](screenshots/android/android-bluetooth.png) | [![Settings](screenshots/android/android-settings.png)](screenshots/android/android-settings.png) |
| **Device list** | **Android limits explained in-app** | **Launcher icon** |
| [![Wi-Fi devices](screenshots/android/android-wifi-devices.png)](screenshots/android/android-wifi-devices.png) | [![Settings limits](screenshots/android/android-settings-limits.png)](screenshots/android/android-settings-limits.png) | [![Launcher icon](screenshots/android/android-launcher-icon.png)](screenshots/android/android-launcher-icon.png) |

The captures show the emulator's virtual network (`10.0.2.0/24`) and host-side test services, not a real home network. "Home Router" is a label set inside the app for the capture. The emulator has no BLE advertisers, so the Bluetooth capture shows live scanning with an empty list. The iOS app implements the same screens in SwiftUI (`Peek/Features/`); an iPhone gallery is not included in this package — see [`screenshots/README.md`](screenshots/README.md).

## Both apps

| | iOS | Android |
|---|---|---|
| Runtime | SwiftUI, iOS 17+ | Kotlin 2.0 + Jetpack Compose, Android 8.0+ (API 26+) |
| Installable build | [`builds/Peek-1.3-unsigned.ipa`](builds/Peek-1.3-unsigned.ipa) | [`builds/Peek-1.3-android.apk`](builds/Peek-1.3-android.apk) |
| Android project archive | — | [`builds/Peek-1.3-android-project.zip`](builds/Peek-1.3-android-project.zip) (clean source, no signing key) |
| Source | `Peek/`, `PeekTests/`, `Peek.xcodeproj/` | `android/` |
| Tests | 98 logic checks in `PeekTests/` | 23 JVM unit tests in `android/app/src/test/` |
| Version | 1.3 (10) | 1.3 (10) |

The Android APK in `builds/` uses an **adaptive launcher icon**, so the radar artwork fills circular, squircle and rounded-square launcher masks cleanly.

## Features

- **Wi-Fi scan:** TCP host discovery and port inspection, ICMP ping where the OS allows it, Bonjour/mDNS, SSDP/UPnP, NetBIOS, SNMP and reverse DNS. Both platforms use the same port catalog and discovery logic.
- **On this Wi-Fi:** search, filters (All, New, Confirmed, To check, Favourites), per-device details, open ports, services, notes, Confirm, Favourite, Rename and Forget.
- **Remembered devices:** the first scan is the baseline; later newcomers are marked New. Confirm the devices you recognise so strangers stand out.
- **Security:** a 0–100 score with findings and explanations. It is a friendly heads-up based only on what devices reveal — not a penetration test.
- **Speed test:** download, upload and latency against Cloudflare, with the last 12 results saved locally.
- **Bluetooth LE:** live scanning with smoothed RSSI, sorting, filtering, signal labels, approximate distance, advertised services and manufacturer data.
- **Look and feel:** glass cards, sage-grey light theme, charcoal dark theme, the peekmyip.com eye mark and the owner's radar artwork.

## Install on a phone

### Android (APK)

1. **Download** [`builds/Peek-1.3-android.apk`](builds/Peek-1.3-android.apk) on the phone (or copy it from the computer by cable, Drive, Telegram, etc.).
2. **Open the file** from Downloads or your file manager and tap **Install**. If Android asks, allow *Install unknown apps* for the browser or file manager you are using.
3. If **Play Protect** shows the standard warning for apps installed outside the store, tap **More details → Install anyway**. This is not a Google Play build; it is installed manually.
4. **First launch — permissions:** allow **Location** ("While using the app") and **Nearby devices** when asked, so Peek can scan the Wi-Fi. On some Android versions the prompt is worded *Nearby Wi-Fi devices*.
5. Open the **Bluetooth** tab and allow **Nearby devices** there too; Android asks separately for Bluetooth scanning.
6. Notification permission is requested only when you turn on **New device alerts** in **Settings**.
7. **Try it:** Wi-Fi tab → **Scan** → tap a device for details → **Confirm**, **Rename**, notes or **Favourite** → **Security** and **Speed test**.

Android **8.0 or newer** is required. The APK is signed with a local sideload key (`CN=Peek`) and is version **1.3 (10)**; it can be installed over an earlier build made with the same key.

### iOS (unsigned IPA)

1. **Download** [`builds/Peek-1.3-unsigned.ipa`](builds/Peek-1.3-unsigned.ipa) on a computer.
2. Install **Sideloadly** or **AltStore** and connect the iPhone by cable. Drag the IPA into the tool and sign it with your own Apple ID. A free Apple ID works; the certificate expires after 7 days and must be refreshed.
3. On the iPhone, trust the developer profile in **Settings → General → VPN & Device Management**. On iOS 16 and newer you may also have to turn on **Developer Mode** in **Settings → Privacy & Security**, then reconnect the phone.
4. **First launch:** allow **Local Network** when asked. If you missed it, enable it in **Settings → Privacy & Security → Local Network → Peek**; without it the app cannot reach devices on your Wi-Fi.

The IPA has no distribution certificate and is not an App Store build.

### Android project archive

[`builds/Peek-1.3-android-project.zip`](builds/Peek-1.3-android-project.zip) is the complete Android project: Kotlin/Compose sources, resources, Gradle wrapper, README and unit tests. Unzip it, open the `android/` folder in Android Studio, or build it from a terminal:

```bash
cd android
./gradlew :app:testDebugUnitTest :app:assembleDebug
```

The archive contains **no signing key**. The prebuilt APK was signed with the owner's private sideload key, which is not published. To sign your own release, generate your own key with `keytool` as described in [`android/README.md`](android/README.md). An APK signed with a different key cannot be installed over the prebuilt one — uninstall Peek first (this removes its local device labels, notes and history), or simply install the APK you built with your own key on a clean phone.

## What each platform lets Peek see

Android and iOS expose different network data, and Peek says so in-app under **Settings → What Android lets Peek see** / iOS permission notes.

- **iOS Local Network permission:** if it is off, the app cannot reach local devices. Enable it from Settings → Privacy & Security → Local Network (or Settings → Apps → Peek → Local Network).
- **MAC addresses and makers:** iOS usually does not expose the ARP table to apps. Android can read `/proc/net/arp` on some phones, but Android 10+ often hides or randomises hardware addresses too. Makers are also inferred from Bonjour/UPnP data and from names.
- **Bonjour and multicast:** iOS only browses declared service types and is stricter about multicast; Android uses a `MulticastLock`. Some routers or guest networks block multicast for everyone.
- **Android Wi-Fi details:** Android gives apps only the currently joined network, not a list of nearby Wi-Fi networks. SSID/BSSID can be missing on some releases even with Location and Nearby Wi-Fi devices granted.
- **Bluetooth:** both apps scan BLE advertisers only. Classic Bluetooth, pairing details and devices that do not advertise are invisible. Scanning is paused when the app goes to the background.
- **Alerts:** Android alerts are local notifications produced after a finished Wi-Fi scan while Peek is open; there is no background monitoring service.
- **Ping and quiet gadgets:** devices behind client isolation, firewalls or deep sleep may never answer. Results are heuristic and can change from scan to scan.

## Project layout

```text
Peek/                  SwiftUI app source (iOS)
PeekTests/             iOS Core checks
Peek.xcodeproj/        Checked-in Xcode project
project.yml            XcodeGen spec for Peek.xcodeproj
Tools/                 iOS build/test scripts, brand and Android icon generators
Design/                Owner-supplied icon and mark artwork
android/               Kotlin + Jetpack Compose Gradle project
builds/                Prebuilt IPA + APK, Android project archive, install guide, release notes and hashes
screenshots/           Captures and repository banner
.github/workflows/     Unsigned IPA, Android debug APK and GitHub Release workflows
```

## Build from source

### iOS

Requires macOS with a full Xcode and the iOS SDK. `Peek.xcodeproj` is checked in; `project.yml` is the XcodeGen source.

```bash
bash Tools/build-ipa.sh            # unsigned IPA -> build/ipa/Peek-unsigned.ipa
arch -arm64 /bin/bash Tools/run-tests.sh
```

A no-Xcode route using the Command Line Tools plus a standalone iPhoneOS SDK is available in `Tools/build-ipa-local.sh` (set `PEEK_IOS_SDK`; see the header of that script). The GitHub workflow builds the unsigned IPA on a hosted macOS runner and uploads it as an artifact.

### Android

Requires JDK 17+ and Android SDK platform 35 with build-tools 35.0.0. From `android/`:

```bash
./gradlew :app:testDebugUnitTest
./gradlew :app:assembleDebug
./gradlew :app:assembleRelease
```

The debug APK is signed automatically. The release APK is unsigned; `android/README.md` explains alignment and signing with your own key. Neither the `android/` source folder nor [`builds/Peek-1.3-android-project.zip`](builds/Peek-1.3-android-project.zip) contains the owner's private signing key. The Android launcher icons can be regenerated from the radar artwork with:

```bash
python3 Tools/generate-android-icons.py
```

The GitHub workflow runs the 23 JVM tests and uploads a debug APK artifact.

### Publishing a release

The **Publish release** workflow (`.github/workflows/release.yml`) creates the GitHub Release `v1.3` and attaches `Peek-1.3-android.apk`, `Peek-1.3-unsigned.ipa`, `Peek-1.3-android-project.zip` and `Peek-1.3-install-guide.md`, using `builds/RELEASE-NOTES.md` as the release description.

It runs automatically when a commit on `main` changes any file in `builds/` used by the release (or this workflow file), so a normal push from GitHub Desktop is enough. You can also run it by hand from **Actions → Publish release → Run workflow**. Re-running the workflow updates the existing release and replaces its assets; no git tag or terminal login is required.

## Verification status

- iOS: 1.3 (10) was built and packaged as an unsigned IPA; 98 logic checks pass; the owner tested the app on iPhone.
- Android: debug and release builds pass; 23 JVM tests pass; 1.3 (10) was installed on an Android 15 emulator for permissions, Wi-Fi scanning, device details, rename, notes, Confirm, Favourite, Forget, Security, Speed test (real Cloudflare run), Settings, reset, dark mode and Bluetooth scanning/lifecycle.
- Not verified on a physical Android phone: per-OEM permission prompts, BLE advertisements from real gadgets, notification delivery, Wi-Fi/BSSID visibility on specific phones, real-router client isolation and ARP/MAC behaviour.
- The Android emulator had no BLE advertisers, so the BLE list and BLE detail screens were only compile-checked, not exercised visually with a device.

## Credits and license

Public data, design provenance and third-party assets are listed in [`CREDITS.md`](CREDITS.md). In short: IEEE OUI registry, Bluetooth SIG assigned numbers, IANA/Bonjour service names, the owner's peekmyip.com palette and eye mark, the owner's radar artwork, and the Inter typeface under the SIL Open Font License.

No license file has been added yet. Unless the owner adds one, the source is published for viewing and personal builds only; add a `LICENSE` before inviting reuse.
