# Peek pentru Android 1.3 (10)

Aceeași aplicație Peek ca pe iOS, rescrisă nativ în Kotlin și Jetpack Compose: Wi-Fi, Bluetooth Low Energy, Security, Settings, aspect glass în temă deschisă sau întunecată, marca cu ochiul în antet și pictograma radar.

## Instalare pe telefon

1. Copiază `builds/Peek-1.3-android.apk` pe telefon (cablu, Google Drive, Telegram către tine etc.).
2. Deschide fișierul. Dacă Android întreabă, permite instalarea din această sursă.
3. La prima pornire acordă **Locație** („Cât timp folosești aplicația”) și **Dispozitive din apropiere** pentru Wi-Fi. Când intri prima dată în tabul **Bluetooth**, Android mai cere o dată **Dispozitive din apropiere**.
4. Permisiunea de notificări este cerută doar când activezi **New device alerts** în Settings.

APK-ul este semnat cu o cheie locală de sideload, suficientă pentru instalare directă pe telefon. Nu este pregătit pentru Google Play. Dacă Play Protect afișează un avertisment pentru aplicații instalate manual, alege „Install anyway”. Telefonul trebuie să aibă Android 8.0 sau mai nou.

## Ce este la fel ca pe iOS

- **Wi-Fi:** cardul conexiunii, cardul de scanare, lista „On this Wi-Fi”, filtre, căutare, istoricul estompat „Not answering now”, detalii pentru fiecare dispozitiv, porturi deschise, servicii Bonjour, note, Confirm, Favourite, Rename și Forget.
- **Iconiță:** pictograma radar este un adaptive icon Android, așa că umple curat cercul, squircle-ul sau pătratul rotunjit al launcherului, fără pătrat în interior.
- **Speed test:** Cloudflare, download, upload, latency, istoricul ultimelor 12 teste, salvat local.
- **Bluetooth:** scanare BLE live cu RSSI netezit, căutare, filtre, sortare, marcaje pentru semnal, distanță aproximativă, servicii, date de producător și ecran de detalii.
- **Security:** scor 0–100, explicații, constatări, verificări și disclaimere.
- **Settings:** temă White/Dark reținută, alerte, dispozitive cunoscute, resetare completă, despre Peek, limitările Android și surse.
- Fără cont, fără reclame, fără urmărire. Tot ce ține de dispozitive și teste rămâne pe telefon.

## Diferențe reale față de iOS

Android nu oferă aplicațiilor aceleași date ca iOS, așa că unele lucruri arată și funcționează abordate explicit:

- **Doar rețeaua Wi-Fi curentă.** Android nu dă aplicațiilor lista rețelelor vecine. Peek arată SSID, BSSID și semnalul rețelei la care ești conectat; numele sau BSSID-ul pot lipsi pe unele telefoane.
- **MAC-uri adesea ascunse.** Peek încearcă tabla ARP a telefonului (`/proc/net/arp`) și adresele publicate prin Bonjour. Multe telefoane Android 10+ nu expun MAC-ul, iar gadgeturile folosesc adrese aleatorii.
- **Ping limitat.** `InetAddress.isReachable` poate fi blocat de Android; descoperirea se bazează mai mult pe TCP, mDNS, SSDP/UPnP, NetBIOS și SNMP.
- **Multicast filtrat.** Unele rețele sau telefoane opresc mDNS/SSDP; gadgeturile care nu răspund rămân invizibile.
- **Bluetooth doar BLE.** Fără Bluetooth clasic, fără împerechere și fără detalii de pairing. Scanarea merge doar cu aplicația deschisă și ecranul pornit; adresa dispozitivului este de obicei una aleatorie.
- **Alerte locale, nu monitorizare în fundal.** Notificarea apare după un scan Wi-Fi terminat, cât aplicația este deschisă. Android oprește scanările când Peek trece în fundal.
- **Fără vibrații sau hapticile iOS** și fără gesturile specifice iOS; navigarea este cea Android (buton Back, sheet-uri Compose).

## Ce a fost verificat

- Build debug și release Gradle, fără erori de compilare.
- 23 de teste unitare pentru IPv4, cataloage OUI/BLE, parsere de banner, clasificare, scor de securitate și formatare: toate trec.
- Instalare curată pe emulator Android 15 (API 35), fluxul de permisiuni, scan Wi-Fi (4 dispozitive pe rețeaua emulatorului), căutare, detalii, Confirm, Favourite, notițe, redenumire, Forget, Security, Settings, Dark mode, permisiunea de notificări și resetarea.
- Bluetooth: permisiunea Nearby devices, pornirea scanării automate, oprirea la trecerea în fundal, reluarea manuală cu Scan și oprirea cu Stop.
- Speed test real către Cloudflare din emulator: rulare completă și istoric salvat.
- `apksigner verify` și `zipalign -c 4` trec pe APK-ul precompilat din `builds/`.

## Ce nu a fost verificat

- Instalarea și comportamentul pe un telefon Android fizic.
- Router real, rețea de acasă cu izolare de clienți sau Wi-Fi public.
- Un gadget BLE real care emite reclame (emulatorul nu are astfel de dispozitive).
- Livrarea efectivă a unei notificări pe telefon și comportamentul producătorilor (Samsung, Xiaomi, OnePlus etc.) cu permisiunile în fundal.

## Checklist pentru telefon

1. Instalează APK-ul și acordă permisiunile cerute.
2. Intră pe Wi-Fi: verifică SSID-ul, semnalul, IP-ul local, subnetul, gateway-ul și IP-ul public.
3. Apasă **Scan** și confirmă că apar telefonul tău, routerul și măcar alte câteva dispozitive.
4. Deschide un dispozitiv: Confirm, stea, redenumire, notiță, Save note, Forget.
5. Rulează un **Speed test** și verifică valorile și intrarea din Recent tests.
6. Intră pe **Bluetooth**: acordă permisiunea și vezi dacă apar căștile, ceasul sau trackerul din apropiere.
7. Intră pe **Security** și verifică scorul și lista de constatări.
8. În **Settings**: comută Dark/White, pornește alertele și verifică dialogul de notificări, apoi testează „Clear known devices & reset”.

## Build din surse

Necesită Android SDK cu platforma 35 și JDK 17 sau mai nou. În folderul `android/`:

```bash
./gradlew :app:testDebugUnitTest
./gradlew :app:assembleDebug
./gradlew :app:assembleRelease
```

Debug-ul iese semnat automat. Release-ul Gradle iese nesemnat; APK-ul din `builds/` a fost aliniat și semnat cu o cheie locală de sideload, care **nu** este inclusă în repo. Pentru propriul tău release:

```bash
BT="$ANDROID_HOME/build-tools/35.0.0"
$BT/zipalign -f -p 4 app/build/outputs/apk/release/app-release-unsigned.apk aligned.apk
keytool -genkeypair -keystore keystore/peek-release.jks -alias peek \
  -keyalg RSA -keysize 2048 -validity 10000
$BT/apksigner sign --ks keystore/peek-release.jks --ks-key-alias peek \
  --out Peek-1.3-android.apk aligned.apk
```

Păstrează cheia ta într-un loc privat: Android acceptă o actualizare peste o aplicație instalată doar dacă este semnată cu aceeași cheie. Nu folosi cheia de sideload pentru magazine de aplicații.

## Structură

- `app/src/main/java/com/peekmyip/peek/` – codul Kotlin (modele, scanare, rețea, BLE, ecrane Compose).
- `app/src/main/res/` – fonturile Inter, marca, pictogramele lansatorului, iconița de notificare.
- `app/src/test/` – testele unitare.

Pachet: `com.peekmyip.peek` · versiune: `1.3 (10)` · compile/target SDK 35 · min SDK 26.
