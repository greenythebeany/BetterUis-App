# BetterUis – Android aplikácia

> **Neoficiálna aplikácia.** Nie je spojená so STU ani s prevádzkovateľom či dodávateľom UIS a nie je nimi schválená ani podporovaná.

Aplikácia otvorí [is.stuba.sk](https://is.stuba.sk/?lang=sk) v zabudovanom prehliadači a použije naň dizajn rozšírenia [BetterUis](https://github.com/greenythebeany/BetterUis): témy, ikony, tabuľky ako karty, mobilné rozloženie, prepracovaný E-index a Kontrolu plánu. Body a známky vidíš rovnako ako na webe – zadarmo.

## Stiahnuť

**[BetterUis-v0.3.3.apk](https://github.com/greenythebeany/BetterUis-App/releases/download/v0.3.3/BetterUis-v0.3.3.apk)** (pre-release) · [všetky verzie](https://github.com/greenythebeany/BetterUis-App/releases) · [web](https://betteruis.greenybeany.dev)

## Čo vie

- UIS s dizajnom BetterUis a rozložením pre telefón: horná lišta s názvom stránky, spodné záložky (Domov, Rozvrh, Portál, Záznamník, Dokumenty), bočné menu, karty namiesto tabuliek.
- Nastavenia BetterUis (téma, akcent, jazyk) v bočnom menu → *Nastavenia*.
- Sťahovanie súborov do *Stiahnuté*; dokončené sťahovanie otvoríš z notifikácie.
- Notifikácie na pozadí: nová pošta, nové dokumenty, nové hodnotenia v Zápisníku.
- Ponuka novej verzie s poznámkami k vydaniu (vypnúť sa dá v *O aplikácii*).
- Potiahnutím nadol obnovíš stránku, tlačidlo Späť ide na predchádzajúcu stránku.
- V aplikácii sa otvára len is.stuba.sk, ostatné odkazy idú do prehliadača.
- Adaptívna ikona s monochrome vrstvou (tematické ikony Android 13+, Nothing OS).

Neskôr: offline rozvrh, widget.

## Súkromie a prihlásenie

Prihlasuješ sa priamo na prihlasovacej stránke UIS. Aplikácia heslo **nevidí, nespracúva ani neukladá** – ako bežný prehliadač si pamätá len cookies a nastavenia stránky, iba v tvojom zariadení. V menu → *O aplikácii* → *Odhlásiť a vymazať údaje* ich zmažeš.

## Inštalácia APK

1. V telefóne stiahni [najnovšie APK](https://github.com/greenythebeany/BetterUis-App/releases) (súbor `BetterUis-v….apk` pri vydaní).
2. Otvor ho a povoľ inštaláciu z neznámych zdrojov pre prehliadač / správcu súborov.
3. Novšiu verziu ti aplikácia ponúkne sama; nové APK sa nainštaluje cez staré a prihlásenie ostane.

Všetky vydania sú podpísané rovnakým kľúčom BetterUis.

## Ako to funguje

- Flutter + [`flutter_inappwebview`](https://pub.dev/packages/flutter_inappwebview).
- Súbory rozšírenia (CSS, content skripty, fonty) sa **nekopírujú do tohto repa** – pri builde ich `tool/sync_extension.sh` skopíruje z repa rozšírenia do `assets/ext/`, takže rozšírenie ostáva jediným zdrojom.
- Skripty sa vkladajú pri štarte dokumentu v rovnakom poradí a na rovnakých cestách ako v `manifest.json` rozšírenia (`lib/src/injection.dart`).
- `assets/js/chrome_shim.js` nahrádza `chrome.storage.local` / `chrome.runtime` / `chrome.i18n` cez `localStorage` stránky.
- Android projekt (gradle) generuje CI cez `flutter create`; v repe je len vlastný `AndroidManifest.xml`, `MainActivity.kt` (sťahovanie cez systémový správca sťahovania) a ikona notifikácií.
- Aplikácia sa hlási ako desktopový Chrome: UIS by inak (podľa „Android“ v user agentovi) posielal dokumenty ako tlačidlo „Stiahnuť“ namiesto odkazu na súbor. Rozloženie pre telefón určuje šírka obrazovky.
- Vrstvy ikony vyrobí `tool/make_icon_layers.py` z `icons/icon.jpg` rozšírenia.

## Build

Build beží na GitHub Actions (`.github/workflows/build.yml`): každý push vyrobí APK ako artefakt, tag `v*` ho priloží k releasu.

Lokálne (ak máš Flutter):

```bash
bash tool/sync_extension.sh ../BetterAis
flutter create --platforms=android --org sk.greenybeany --project-name betteruis .
flutter pub get
dart run flutter_launcher_icons
flutter build apk --release
```
