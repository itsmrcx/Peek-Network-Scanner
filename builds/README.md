# Prebuilt builds

| File | Platform | Notes |
|---|---|---|
| `Peek-1.3-unsigned.ipa` | iOS 17+ | Unsigned; re-sign with Sideloadly, AltStore or a similar tool using your own Apple ID. |
| `Peek-1.3-android.apk` | Android 8.0+ (API 26+) | Signed with the owner's private sideload key for direct installation. Not a Google Play build. |
| `Peek-1.3-android-project.zip` | Android project | Clean Gradle project with sources, resources, tests and README. No signing key inside. |
| `Peek-1.3-install-guide.md` | Install guide | Standalone copy of the install steps, platform limits and hashes; attached to the GitHub Release. |

All are version **1.3 (10)**. The three build files and the install guide are attached to the [GitHub Release `v1.3`](../../releases/tag/v1.3) by `.github/workflows/release.yml`; `RELEASE-NOTES.md` is the release description.

SHA-256:

```text
ed3bf0f5d614e530ca776554b24ce2a02158da7cc32e9c5f84ed1c06914ce149  Peek-1.3-android.apk
46a79974f1bf3ec724837122f1b86893d3c6c54aecc79b81aceb28022e7edfba  Peek-1.3-android-project.zip
367d2e431f15a4d2d3eb16aecf449f58420127816bb18d1bcba5a020ba654e76  Peek-1.3-unsigned.ipa
```

Neither the `android/` source folder nor `Peek-1.3-android-project.zip` contains the private signing key
used for the prebuilt APK. Rebuilding from source with `./gradlew :app:assembleDebug` produces a
debug-signed APK that Android treats as a different app signature: uninstall the prebuilt Peek first
(this removes its local labels, notes and history), or sign your own release with your own key as
described in `android/README.md` and install that on a clean phone.

The iOS IPA can be rebuilt through `.github/workflows/build-ipa.yml`; the Android workflow runs the
23 JVM tests and uploads a debug APK artifact.
