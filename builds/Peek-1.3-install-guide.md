# Peek 1.3 — install guide

This is the standalone copy of the install instructions that ship with the **Peek 1.3** GitHub Release. It applies to both apps.

## Files in the release

| File | Platform | Notes |
|---|---|---|
| `Peek-1.3-android.apk` | Android 8.0+ (API 26+) | Signed with the owner's private sideload key for direct installation. Not a Google Play build. |
| `Peek-1.3-unsigned.ipa` | iOS 17+ | Unsigned; re-sign with Sideloadly, AltStore or a similar tool using your own Apple ID. |
| `Peek-1.3-android-project.zip` | Android project | Clean Gradle project with sources, resources, tests and README. No signing key inside. |
| `Peek-1.3-install-guide.md` | This guide | Install steps, permissions, limitations and hashes |

All builds are version **1.3 (10)**. GitHub's **Source code (zip)** and **Source code (tar.gz)** contain the whole repository: iOS SwiftUI source, Android Kotlin/Compose source, tests, tools, screenshots and docs.

## Android (APK)

1. **Download** `Peek-1.3-android.apk` on the phone (or copy it from the computer by cable, Drive, Telegram, etc.).
2. **Open the file** from Downloads or your file manager and tap **Install**. If Android asks, allow *Install unknown apps* for the browser or file manager you are using.
3. If **Play Protect** shows the standard warning for apps installed outside the store, tap **More details → Install anyway**. This is not a Google Play build; it is installed manually.
4. **First launch — permissions:** allow **Location** ("While using the app") and **Nearby devices** when asked, so Peek can scan the Wi-Fi. On some Android versions the prompt is worded *Nearby Wi-Fi devices*.
5. Open the **Bluetooth** tab and allow **Nearby devices** there too; Android asks separately for Bluetooth scanning.
6. Notification permission is requested only when you turn on **New device alerts** in **Settings**.
7. **Try it:** Wi-Fi tab → **Scan** → tap a device for details → **Confirm**, **Rename**, notes or **Favourite** → **Security** and **Speed test**.

Android **8.0 or newer** is required. The APK is signed with a local sideload key (`CN=Peek`) and is version **1.3 (10)**; it can be installed over an earlier build made with the same key.

## iOS (unsigned IPA)

1. **Download** `Peek-1.3-unsigned.ipa` on a computer.
2. Install **Sideloadly** or **AltStore** and connect the iPhone by cable. Drag the IPA into the tool and sign it with your own Apple ID. A free Apple ID works; the certificate expires after 7 days and must be refreshed.
3. On the iPhone, trust the developer profile in **Settings → General → VPN & Device Management**. On iOS 16 and newer you may also have to turn on **Developer Mode** in **Settings → Privacy & Security**, then reconnect the phone.
4. **First launch:** allow **Local Network** when asked. If you missed it, enable it in **Settings → Privacy & Security → Local Network → Peek**; without it the app cannot reach devices on your Wi-Fi.

The IPA has no distribution certificate and is not an App Store build.

## Android project archive

`Peek-1.3-android-project.zip` is the complete Android project: Kotlin/Compose sources, resources, Gradle wrapper, README and unit tests. Unzip it, open the `android/` folder in Android Studio, or build it from a terminal:

```bash
cd android
./gradlew :app:testDebugUnitTest :app:assembleDebug
```

The archive contains **no signing key**. The prebuilt APK was signed with the owner's private sideload key, which is not published. To sign your own release, generate your own key with `keytool` as described in `android/README.md`. An APK signed with a different key cannot be installed over the prebuilt one — uninstall Peek first (this removes its local device labels, notes and history), or simply install the APK you built with your own key on a clean phone.

## What each platform lets Peek see

- **iOS Local Network permission:** if it is off, the app cannot reach local devices. Enable it from Settings → Privacy & Security → Local Network.
- **MAC addresses and makers:** iOS usually does not expose the ARP table to apps. Android can read `/proc/net/arp` on some phones, but Android 10+ often hides or randomises hardware addresses too. Makers are also inferred from Bonjour/UPnP data and from names.
- **Bonjour and multicast:** iOS only browses declared service types and is stricter about multicast; Android uses a `MulticastLock`. Some routers or guest networks block multicast for everyone.
- **Android Wi-Fi details:** Android gives apps only the currently joined network, not a list of nearby Wi-Fi networks. SSID/BSSID can be missing on some releases even with Location and Nearby Wi-Fi devices granted.
- **Bluetooth:** both apps scan BLE advertisers only. Classic Bluetooth, pairing details and devices that do not advertise are invisible. Scanning is paused when the app goes to the background.
- **Alerts (Android):** local notifications produced after a finished Wi-Fi scan while Peek is open; there is no background monitoring service.
- **Ping and quiet gadgets:** devices behind client isolation, firewalls or deep sleep may never answer. Results are heuristic and can change from scan to scan.

## SHA-256

```text
ed3bf0f5d614e530ca776554b24ce2a02158da7cc32e9c5f84ed1c06914ce149  Peek-1.3-android.apk
367d2e431f15a4d2d3eb16aecf449f58420127816bb18d1bcba5a020ba654e76  Peek-1.3-unsigned.ipa
46a79974f1bf3ec724837122f1b86893d3c6c54aecc79b81aceb28022e7edfba  Peek-1.3-android-project.zip
```

Verify after download:

```bash
shasum -a 256 Peek-1.3-android.apk Peek-1.3-unsigned.ipa Peek-1.3-android-project.zip
```

## Verification status

- **Android:** tested on an Android 15 (API 35) emulator; 23 JVM unit tests pass; the GitHub Actions workflow builds the debug APK and runs the tests. Not yet tested on a physical Android phone.
- **iOS:** the source builds in the **Build unsigned IPA** GitHub Actions workflow on a hosted macOS runner. No signed App Store build and no real iPhone screenshot gallery; not exercised on a physical iPhone by the maintainer.
- **Screenshots:** Android screenshots are real captures from the Android 15 emulator (virtual network `10.0.2.0/24` and host-side test services).
