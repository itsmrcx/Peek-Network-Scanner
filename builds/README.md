# Prebuilt builds

| File | Platform | Notes |
|---|---|---|
| `Peek-1.3-unsigned.ipa` | iOS 17+ | Unsigned; re-sign with Sideloadly, AltStore or a similar tool using your own Apple ID. |
| `Peek-1.3-android.apk` | Android 8.0+ (API 26+) | Signed with a local sideload key for direct installation. Not a Google Play build. |
| `Peek-1.3-android-project.zip` | Android project | Complete Gradle project with sources, tests and the local sideload keystore, for rebuilding and signing updates. |

All are version **1.3 (10)**.

SHA-256:

```text
ed3bf0f5d614e530ca776554b24ce2a02158da7cc32e9c5f84ed1c06914ce149  Peek-1.3-android.apk
9e77f0f370b306c34cddd35dabe1463a40f6a8702e8f82346d745d0734fd0ea2  Peek-1.3-android-project.zip
367d2e431f15a4d2d3eb16aecf449f58420127816bb18d1bcba5a020ba654e76  Peek-1.3-unsigned.ipa
```

The plain `android/` source folder in the repository does **not** contain a private signing key.
The standalone `Peek-1.3-android-project.zip` does: it includes `android/keystore/peek-sideload.jks`
(alias `peek`, store and key password `peek-sideload`), the local key used for the prebuilt APK.
Anyone with the archive can sign APKs that Android accepts as updates to that installation. It is
not a Google Play key; delete the keystore and create your own key if you publish your own builds
(see `android/README.md`).

Rebuilding the Android APK from the plain source folder produces a debug-signed APK; install it
after uninstalling the prebuilt one, or sign it with your own release key.

The iOS IPA on the repo's `main` branch can also be rebuilt through
`.github/workflows/build-ipa.yml`; the Android workflow builds and tests a debug APK.
