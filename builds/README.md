# Prebuilt builds

| File | Platform | Notes |
|---|---|---|
| `Peek-1.3-unsigned.ipa` | iOS 17+ | Unsigned; re-sign with Sideloadly, AltStore or a similar tool using your own Apple ID. |
| `Peek-1.3-android.apk` | Android 8.0+ (API 26+) | Signed with a local sideload key for direct installation. Not a Google Play build. |

Both are version **1.3 (10)**.

SHA-256:

```text
ed3bf0f5d614e530ca776554b24ce2a02158da7cc32e9c5f84ed1c06914ce149  Peek-1.3-android.apk
367d2e431f15a4d2d3eb16aecf449f58420127816bb18d1bcba5a020ba654e76  Peek-1.3-unsigned.ipa
```

The Android signing key is not included in this repository. Rebuilding the Android APK from source
produces a debug-signed APK; install it after uninstalling the prebuilt one, or sign it with your
own release key (see `android/README.md`).

The iOS IPA on the repo's `main` branch can also be rebuilt through
`.github/workflows/build-ipa.yml`; the Android workflow builds and tests a debug APK.
