# BetterUis – Android aplikácia (prototyp)

> **Neoficiálna aplikácia.** Nie je spojená so STU ani s prevádzkovateľom či dodávateľom UIS a nie je nimi schválená ani podporovaná.

Aplikácia otvorí [is.stuba.sk](https://is.stuba.sk/?lang=sk) v zabudovanom prehliadači a použije naň dizajn rozšírenia [BetterUis](https://github.com/greenythebeany/BetterUis): témy, ikony, tabuľky ako karty, mobilné rozloženie, prepracovaný E-index a Kontrolu plánu. Body a známky vidíš rovnako ako na webe – zadarmo.

## Čo vie

- UIS v aplikácii s dizajnom BetterUis (svetlá téma, predvolený akcent).
- Potiahnutím nadol obnovíš stránku.
- V aplikácii sa otvára len is.stuba.sk, ostatné odkazy idú do prehliadača.
- Tlačidlo Späť = späť na predchádzajúcu stránku.
- Adaptívna ikona s monochrome vrstvou (tematické ikony Android 13+, Nothing OS).

Neskôr: offline uložené stránky, offline rozvrh, widget.

## Súkromie a prihlásenie

Prihlasuješ sa priamo na prihlasovacej stránke UIS. Aplikácia heslo **nevidí, nespracúva ani neukladá** – ako bežný prehliadač si pamätá len cookies a nastavenia stránky, iba v tvojom zariadení. V menu → *O aplikácii* → *Odhlásiť a vymazať údaje* ich zmažeš.

## Inštalácia APK

1. Otvor [Releases](../../releases) (alebo záložku *Actions* → posledný úspešný beh → artefakt `BetterUis-apk`, ten je zabalený v ZIP).
2. Stiahni `BetterUis-….apk` do telefónu.
3. Otvor ho a povoľ inštaláciu z neznámych zdrojov pre prehliadač / správcu súborov.

APK je zatiaľ podpísané ladiacim kľúčom – pri prechode na vlastný kľúč bude treba starú verziu odinštalovať.

## Ako to funguje

- Flutter + [`flutter_inappwebview`](https://pub.dev/packages/flutter_inappwebview).
- Súbory rozšírenia (CSS, content skripty, fonty) sa **nekopírujú do tohto repa** – pri builde ich `tool/sync_extension.sh` skopíruje z repa rozšírenia do `assets/ext/`, takže rozšírenie ostáva jediným zdrojom.
- Skripty sa vkladajú pri štarte dokumentu v rovnakom poradí a na rovnakých cestách ako v `manifest.json` rozšírenia (`lib/src/injection.dart`).
- `assets/js/chrome_shim.js` nahrádza `chrome.storage.local` / `chrome.runtime` / `chrome.i18n` cez `localStorage` stránky.
- Android projekt (gradle, MainActivity) generuje CI cez `flutter create`; v repe je len vlastný `AndroidManifest.xml`.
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
