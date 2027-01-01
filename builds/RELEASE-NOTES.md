# Peek 1.3

**See who's on your Wi-Fi — and what's broadcasting around you.**

Peek is a native local-network scanner for **iOS and Android**. It lists the devices on your Wi-Fi, reads the names and services they share, checks well-known open ports, finds nearby Bluetooth LE gadgets, runs a Cloudflare speed test and turns the results into a simple security score. No account, no ads, no tracking.

## Download

| File | What it is | Use it for |
|---|---|---|
| [`Peek-1.3-android.apk`](https://github.com/itsmrcx/Peek-Network-Scanner/releases/download/v1.3/Peek-1.3-android.apk) | Android app, signed for sideloading | Direct install on Android 8.0+ (API 26+) |
| [`Peek-1.3-unsigned.ipa`](https://github.com/itsmrcx/Peek-Network-Scanner/releases/download/v1.3/Peek-1.3-unsigned.ipa) | iOS app, unsigned | Re-sign with Sideloadly, AltStore or a similar tool using your own Apple ID |
| [`Peek-1.3-android-project.zip`](https://github.com/itsmrcx/Peek-Network-Scanner/releases/download/v1.3/Peek-1.3-android-project.zip) | Clean Android Studio / Gradle project | Building your own APK. **No signing key inside.** |
| [`Peek-1.3-install-guide.md`](https://github.com/itsmrcx/Peek-Network-Scanner/releases/download/v1.3/Peek-1.3-install-guide.md) | Step-by-step install notes | Phone install, permissions, troubleshooting |

GitHub also adds **Source code (zip)** and **Source code (tar.gz)** for the full repository, including the SwiftUI iOS source, the Kotlin/Compose Android source, tests, tools and screenshots.

## Install in short

### Android

1. Download `Peek-1.3-android.apk` on the phone and open it.
2. Allow **Install unknown apps** for your browser or file manager if asked.
3. If Play Protect warns about an app from outside the store, tap **More details → Install anyway**.
4. On first launch allow **Location** ("While using the app") and **Nearby devices** (worded *Nearby Wi-Fi devices* on some versions). Open the **Bluetooth** tab and allow **Nearby devices** there too.
5. Wi-Fi tab → **Scan**. Notification permission is asked only if you enable **New device alerts** in Settings.

### iOS

1. Download `Peek-1.3-unsigned.ipa` on a computer.
2. Install **Sideloadly** or **AltStore**, connect the iPhone by cable and sign the IPA with your own Apple ID. A free Apple ID works and must be refreshed every 7 days.
3. Trust the developer profile in **Settings → General → VPN & Device Management**; on iOS 16+ you may also need **Developer Mode** in **Settings → Privacy & Security**.
4. On first launch allow **Local Network**. Without it Peek cannot see devices on the Wi-Fi.

## What is in 1.3

- **Wi-Fi scan:** TCP host discovery and port inspection, ICMP ping where the OS allows it, Bonjour/mDNS, SSDP/UPnP, NetBIOS, SNMP and reverse DNS.
- **Devices:** search and filters (All, New, Confirmed, To check, Favourites), device details, open ports, services, notes, rename, confirm, favourite and forget.
- **Security score:** a 0–100 friendly heads-up based only on what devices expose; it is not a penetration test.
- **Speed test:** download, upload and latency against Cloudflare, with the last 12 results saved on the phone.
- **Bluetooth LE:** live scanning with smoothed RSSI, sorting, filtering, signal labels, approximate distance, advertised services and manufacturer data.
- **Look and feel:** glass cards, sage-grey light theme, charcoal dark theme and an adaptive Android launcher icon that fits round, squircle and rounded-square masks.
- **Transparency:** the Android build explains its platform limits right in **Settings**, and both platforms list permission notes.

## Platform limits (please read)

- **Android Wi-Fi details:** Android exposes only the currently joined network, not a list of nearby Wi-Fi networks. SSID/BSSID can be missing on some releases even with permissions granted.
- **MAC addresses and makers:** Android 10+ often hides or randomises hardware addresses; iOS usually does not expose the ARP table to apps. Makers are also inferred from Bonjour/UPnP data and device names.
- **Bluetooth:** BLE advertisers only. Classic Bluetooth and devices that do not advertise are invisible. Scanning pauses in the background.
- **Alerts on Android:** local notifications produced after a finished scan while Peek is open; there is no background monitoring service.
- **Ping and quiet gadgets:** devices behind client isolation, firewalls or deep sleep may never answer. Results are heuristic.

## Honest verification status

- **Android:** the APK is signed with the owner's private sideload key (not published) and was tested on an **Android 15 (API 35) emulator**. The 23 JVM unit tests pass, and the Android GitHub Actions workflow builds the debug APK and runs the tests on every push to `main`. It has **not yet been tested on a physical Android phone**; real-phone results and permissions may vary.
- **iOS:** the SwiftUI source builds on the hosted macOS runner in the **Build unsigned IPA** GitHub Actions workflow. There is no signed App Store build and no real iPhone screenshot gallery in this release; the device-facing code could not be exercised on a physical iPhone by the maintainer.
- **Screenshots:** Android screenshots are real captures from the Android 15 emulator (virtual network `10.0.2.0/24` and host-side test services).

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

## Signing notes

- The prebuilt APK is signed with the owner's private sideload key. It is **not** a Google Play build and the key is **not** published.
- `Peek-1.3-android-project.zip` and the `android/` source folder contain **no signing key**. Rebuilding with `./gradlew :app:assembleDebug` gives a debug-signed APK with a different signature: uninstall the prebuilt Peek first (this removes local labels, notes and history), or sign your own release with your own key as described in `android/README.md`.
- The IPA has no distribution certificate. Sideloading tools re-sign it with your own Apple ID.

Full documentation, screenshots and build instructions: <https://github.com/itsmrcx/Peek-Network-Scanner#readme>
