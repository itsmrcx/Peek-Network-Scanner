# Peek

**Vezi cine e pe Wi-Fi-ul tău — și ce emite prin jur.**

[English](README.md)

Peek este un scanner nativ de rețea locală pentru **iOS și Android**. Găsește dispozitivele din Wi-Fi, citește numele și serviciile pe care le împărtășesc, verifică porturi deschise cunoscute, caută gadgeturi Bluetooth Low Energy din apropiere, rulează un test de viteză Cloudflare și transformă rezultatele într-un scor simplu de securitate.

Ambele aplicații sunt scrise de la zero: SwiftUI pe iOS și Kotlin + Jetpack Compose pe Android. Fără cont, fără reclame, fără urmărire. Etichetele, notițele, confirmările și istoricul speed test rămân pe telefon; singurele cereri în afară sunt verificarea IP-ului public și speed test-ul Cloudflare.

![Peek banner](screenshots/banner.png)

## Capturi de ecran

Capturi reale ale aplicației Android pe un emulator Android 15 (API 35):

| Wi-Fi | Detalii dispozitiv | Security |
|:---:|:---:|:---:|
| [![Wi-Fi](screenshots/android/android-wifi-overview.png)](screenshots/android/android-wifi-overview.png) | [![Detalii dispozitiv](screenshots/android/android-device-details.png)](screenshots/android/android-device-details.png) | [![Security](screenshots/android/android-security.png)](screenshots/android/android-security.png) |
| **Speed test** | **Bluetooth LE** | **Settings** |
| [![Speed test](screenshots/android/android-speed-test.png)](screenshots/android/android-speed-test.png) | [![Bluetooth](screenshots/android/android-bluetooth.png)](screenshots/android/android-bluetooth.png) | [![Settings](screenshots/android/android-settings.png)](screenshots/android/android-settings.png) |
| **Lista de dispozitive** | **Limitările Android, explicate în aplicație** | **Iconița din launcher** |
| [![Dispozitive Wi-Fi](screenshots/android/android-wifi-devices.png)](screenshots/android/android-wifi-devices.png) | [![Limitări Android](screenshots/android/android-settings-limits.png)](screenshots/android/android-settings-limits.png) | [![Iconița din launcher](screenshots/android/android-launcher-icon.png)](screenshots/android/android-launcher-icon.png) |

Capturile arată rețeaua virtuală a emulatorului (`10.0.2.0/24`) și serviciile de test de pe host, nu o rețea reală de acasă. „Home Router” este o etichetă pusă în aplicație pentru captură. Emulatorul nu are dispozitive BLE care să emită, așa că imaginea Bluetooth arată scanarea activă cu listă goală. Aplicația iOS are aceleași ecrane în SwiftUI (`Peek/Features/`); în pachet nu există încă o galerie de capturi de pe iPhone — vezi [`screenshots/README.md`](screenshots/README.md).

## Ambele aplicații

| | iOS | Android |
|---|---|---|
| Tehnologie | SwiftUI, iOS 17+ | Kotlin 2.0 + Jetpack Compose, Android 8.0+ (API 26+) |
| Build instalabil | [`builds/Peek-1.3-unsigned.ipa`](builds/Peek-1.3-unsigned.ipa) | [`builds/Peek-1.3-android.apk`](builds/Peek-1.3-android.apk) |
| Sursă | `Peek/`, `PeekTests/`, `Peek.xcodeproj/` | `android/` |
| Teste | 98 verificări în `PeekTests/` | 23 teste JVM în `android/app/src/test/` |
| Versiune | 1.3 (10) | 1.3 (10) |

APK-ul Android din `builds/` folosește un **adaptive launcher icon**: desenul radar umple curat cercul, squircle-ul sau pătratul rotunjit al launcherului, fără pătrat în interior.

## Funcții

- **Scan Wi-Fi:** descoperire prin TCP și inspectarea porturilor, ping ICMP acolo unde sistemul permite, Bonjour/mDNS, SSDP/UPnP, NetBIOS, SNMP și DNS invers. Ambele platforme folosesc același catalog de porturi și aceeași logică de descoperire.
- **Pe acest Wi-Fi:** căutare, filtre (All, New, Confirmed, To check, Favourites), detalii pentru fiecare dispozitiv, porturi deschise, servicii, notițe, Confirm, Favourite, Rename și Forget.
- **Dispozitive cunoscute:** primul scan stabilește baza; ce apare nou după aceea este marcat New. Confirmă dispozitivele pe care le recunoști ca să observi mai ușor străinii.
- **Security:** scor 0–100, constatări și explicații. Este doar o evaluare prietenoasă pe baza a ce arată dispozitivele, nu un penetration test.
- **Speed test:** download, upload și latență către Cloudflare, cu ultimele 12 rezultate salvate local.
- **Bluetooth LE:** scanare live cu RSSI netezit, sortare, filtre, etichete de semnal, distanță aproximativă, servicii și date de producător.
- **Aspect:** carduri glass, tema deschisă sage-grey, tema întunecată charcoal, marca cu ochiul de pe peekmyip.com și pictograma radar.

## Instalare

**iOS (IPA nesemnat):** folosește Sideloadly, AltStore sau alt instrument de sideload cu propriul Apple ID. IPA-ul nu are certificat de distribuție; un certificat gratuit expiră după 7 zile și trebuie reînnoit.

**Android:** copiază `builds/Peek-1.3-android.apk` pe telefon și deschide-l. Permite instalarea din sursa respectivă dacă Android întreabă. La prima pornire acordă **Locație** și **Dispozitive din apropiere** pentru Wi-Fi; Bluetooth mai cere o dată **Dispozitive din apropiere** când intri în tab. Permisiunea de notificări este cerută doar când activezi **New device alerts**. Este nevoie de Android 8.0 sau mai nou.

APK-ul este semnat cu o cheie locală de sideload (`CN=Peek`) și nu este un build pentru Google Play. Play Protect poate afișa avertismentul obișnuit pentru aplicațiile instalate manual.

## Ce lasă fiecare platformă să se vadă

Android și iOS expun date diferite despre rețea, iar Peek spune asta în aplicație la **Settings → What Android lets Peek see** și în notele de permisiuni iOS.

- **Permisiunea Local Network pe iOS:** dacă este oprită, aplicația nu poate ajunge la dispozitivele locale. Pornește-o din Settings → Privacy & Security → Local Network (sau Settings → Apps → Peek → Local Network).
- **MAC-uri și producători:** iOS de obicei nu expune tabela ARP aplicațiilor. Android poate citi `/proc/net/arp` pe unele telefoane, dar Android 10+ ascunde sau randomizează frecvent adresele hardware. Producătorii sunt deduce și din Bonjour/UPnP și din nume.
- **Bonjour și multicast:** iOS navighează doar tipurile de servicii declarate și este mai strict cu multicastul; Android folosește un `MulticastLock`. Unele routere sau rețele de oaspeți blochează multicastul pentru toată lumea.
- **Detalii Wi-Fi pe Android:** Android dă aplicațiilor doar rețeaua la care ești conectat, nu lista rețelelor vecine. SSID/BSSID pot lipsi pe unele versiuni chiar cu Location și Nearby Wi-Fi devices acordate.
- **Bluetooth:** ambele aplicații scanează doar dispozitive BLE care emit reclame. Bluetooth clasic, detaliile de pairing și gadgeturile care nu emit rămân invizibile. Scanarea se oprește când aplicația trece în fundal.
- **Alerte:** alertele Android sunt notificări locale după un scan Wi-Fi terminat cât Peek este deschis; nu există monitorizare în fundal.
- **Ping și dispozitive tăcute:** dispozitivele din spatele izolării de clienți, al unui firewall sau în sleep profund pot să nu răspundă niciodată. Rezultatele sunt euristice și pot varia de la scan la scan.

## Structura proiectului

```text
Peek/                  sursa SwiftUI (iOS)
PeekTests/             verificările Core iOS
Peek.xcodeproj/        proiect Xcode inclus în repo
project.yml            specificația XcodeGen pentru Peek.xcodeproj
Tools/                 scripturi build/test iOS, generatoare brand și iconiță Android
Design/                desenele originale ale iconiței și mărcii
android/               proiect Kotlin + Jetpack Compose
builds/                IPA + APK precompilate și SHA-256
screenshots/           capturi și banner
.github/workflows/     workflow-uri pentru IPA nesemnat și APK debug Android
```

## Build din surse

### iOS

Necesită macOS cu Xcode complet și iOS SDK. `Peek.xcodeproj` este deja generat; `project.yml` este sursa XcodeGen.

```bash
bash Tools/build-ipa.sh            # IPA nesemnat -> build/ipa/Peek-unsigned.ipa
arch -arm64 /bin/bash Tools/run-tests.sh
```

Există și o variantă fără Xcode, cu Command Line Tools plus un iPhoneOS SDK separat, în `Tools/build-ipa-local.sh` (setează `PEEK_IOS_SDK`; detalii în antetul scriptului). Workflow-ul GitHub construiește IPA-ul nesemnat pe un runner macOS și îl încarcă drept artifact.

### Android

Necesită JDK 17+ și Android SDK platform 35 cu build-tools 35.0.0. Din `android/`:

```bash
./gradlew :app:testDebugUnitTest
./gradlew :app:assembleDebug
./gradlew :app:assembleRelease
```

Debug-ul este semnat automat. Release-ul iese nesemnat; `android/README.md` explică alinierea, semnarea și faptul că repo-ul nu conține o cheie privată. Iconițele Android pot fi regenerate din desenul radar cu:

```bash
python3 Tools/generate-android-icons.py
```

Workflow-ul GitHub rulează cele 23 de teste JVM și încarcă un APK debug ca artifact.

## Stare verificări

- iOS: 1.3 (10) a fost construit și împachetat ca IPA nesemnat; 98 de verificări trec; ownerul a testat aplicația pe iPhone.
- Android: build debug și release trec; 23 de teste JVM trec; 1.3 (10) a fost instalat pe emulator Android 15 pentru permisiuni, scan Wi-Fi, detalii dispozitiv, redenumire, notițe, Confirm, Favourite, Forget, Security, Speed test (rulare reală Cloudflare), Settings, resetare, dark mode și scanare/oprire Bluetooth.
- Netestat pe telefon Android fizic: dialogurile de permisiuni specifice fiecărui producător, reclame BLE de la gadgeturi reale, livrarea notificărilor, vizibilitatea SSID/BSSID pe anumite telefoane, izolarea de clienți pe router real și comportamentul ARP/MAC.
- Emulatorul Android nu avea dispozitive BLE care să emită, așa că lista BLE și ecranul de detalii BLE au fost verificate doar la compilare, nu vizual cu un dispozitiv.

## Credite și licență

Datele publice, proveniența designului și asseturile terțe sunt listate în [`CREDITS.md`](CREDITS.md): registrul IEEE OUI, numerele atribuite Bluetooth SIG, numele de servicii IANA/Bonjour, paleta și marca cu ochiul de pe peekmyip.com, desenul radar al ownerului și fontul Inter (SIL Open Font License).

Nu a fost adăugat încă un fișier de licență. Dacă ownerul nu adaugă unul, sursa este publicată doar pentru vizualizare și build-uri personale; adaugă un `LICENSE` înainte de a invita reutilizarea.
