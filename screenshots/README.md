# Screenshots

The files under `android/` are real captures of Peek 1.3 (10) running on an Android 15 (API 35)
emulator. They show the emulator's virtual Wi-Fi (`10.0.2.0/24`) and host-side test services, not a
real home network. The first device was renamed **Home Router** inside the app for the capture.

- `android-wifi-overview.png` – Wi-Fi card, scan result and signal chart.
- `android-wifi-devices.png` – filters and the "On this Wi-Fi" list.
- `android-device-details.png` – device details, confirm state, open ports and notes.
- `android-security.png` – security score and findings.
- `android-speed-test.png` – a completed Cloudflare speed test and saved history.
- `android-bluetooth.png` – live BLE scanning; the emulator has no advertisers, so the list is empty.
- `android-settings.png` / `android-settings-limits.png` – appearance, alerts, known devices and Android limits.
- `android-dark-mode.png` – dark theme.
- `android-launcher-icon.png` – the adaptive radar icon as rendered by the Pixel launcher.

`banner.png` is repository artwork built from the app icon and the bundled Inter font; it is not a
screenshot.

The iOS target implements the same screens in SwiftUI (`Peek/Features/`). iPhone captures are not
included in this package; add them under `screenshots/ios/` if you want a separate iOS gallery.
