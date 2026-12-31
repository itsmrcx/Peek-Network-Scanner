# Peek — credits and inspiration

Peek is written from scratch. The notes below record the ideas and public data it builds on.

## Public data already in the app

- **IEEE MA-L / OUI registry** — Wi-Fi maker lookup (`Peek/Core/OUILookup.swift`).
- **Bluetooth SIG assigned numbers** — company identifiers (`Peek/Core/BLECompanyLookup.swift`) and
  service UUIDs (`Peek/Core/BLEServiceLookup.swift`), as mirrored by the open
  `reelyactive/bluetooth-assigned-numbers` lists.
- **Bonjour / mDNS service types and IANA ports** — the service names Peek listens for and the ports it probes.

## Visual direction

- Colours and design language take their cue from [peekmyip.com](https://peekmyip.com): its soft
  sage-grey radial backdrop (`#e2e6e3` to `#cdd2cf`), translucent white glass cards with generous
  Apple-style continuous corners, near-black ink, black pill buttons and black rounded-square icon
  tiles. Dark mode is our own charcoal translation of the same palette. No text, code, imagery or
  other content from that site is included.
- In-app mark: the eye-with-location-pin logo from the owner's own site, peekmyip.com
  (`Design/peek-eye-mark.png`, extracted from the site's `og-image.png`). `PeekEyeMark` tints it
  for the dark header badge, the Settings title and the About tile. The older black Wi-Fi + eye
  vector in `Design/peek-glyph.svg` is no longer shown in the app.
- App icon: the owner-supplied radar artwork `Design/AppIcon-artwork.png` (a network-scanner dial
  with Wi-Fi arcs, an eye and "NETWORK SCANNER" lettering). The build and
  `Tools/generate-brand-art.py` derive every home-screen icon size from that file.
- Typeface: [Inter](https://rsms.me/inter/) by Rasmus Andersson (SIL Open Font License 1.1), bundled in `Peek/Fonts`.
- Icons: SF Symbols (Apple), used through SwiftUI.
