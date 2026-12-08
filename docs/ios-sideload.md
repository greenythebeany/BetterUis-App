# BetterUis na iPhone (sideload)

BetterUis zatiaľ nie je v App Store. Na iPhone si ho nainštaluješ zo súboru `BetterUis-…-unsigned.ipa` z [Releases](https://github.com/greenythebeany/BetterUis-App/releases). Podpíšeš ho vlastným Apple ID, zadarmo.

> **Na čo myslieť**
> - S bezplatným Apple ID appka funguje **7 dní**, potom ju treba znova podpísať. Údaje v appke ostanú.
> - Naraz môžeš mať takto nainštalované najviac 3 appky.
> - `.ipa` sťahuj len z GitHubu BetterUis, nikdy z odkazu v maile alebo inde.
> - Apple ID zadávaš do programu tretej strany (Sideloadly, AltStore). Ak nechceš použiť svoje hlavné, založ si na to druhé Apple ID.

## Možnosť A: Sideloadly (najjednoduchšie, Windows aj Mac)

**Čo potrebuješ**
- Počítač s Windows 10/11 (funguje aj Windows 7 SP1 s doplnkami) alebo Mac s macOS 10.12 a novším
- iPhone alebo iPad a USB kábel
- Apple ID (bezplatné stačí)
- **Iba Windows:** iTunes a iCloud vo **webovej** verzii od Apple. Verzie z Microsoft Store Sideloadly nevidí, ak ich máš, najprv ich odinštaluj.
  - iTunes 64-bit: https://www.apple.com/itunes/download/win64
  - iTunes 32-bit: https://www.apple.com/itunes/download/win32
  - iCloud (odkaz, ktorý uvádza Sideloadly): https://updates.cdn-apple.com/2020/windows/001-39935-20200911-1A70AA56-F448-11EA-8CC0-99D41950005E/iCloudSetup.exe
  - Pri inštalácii cez Wi-Fi namiesto kábla môže Windows potrebovať aj službu Bonjour od Apple.

**Sideloadly** (iba z oficiálnej stránky https://sideloadly.io):
- Windows 64-bit: https://sideloadly.io/SideloadlySetup64.exe
- Windows 32-bit: https://sideloadly.io/SideloadlySetup32.exe
- macOS: https://sideloadly.io/SideloadlySetup.dmg
- Pomoc pri chybách: https://sideloadly.io/faq

**Postup**
1. **Windows:** nainštaluj iTunes a iCloud z odkazov vyššie a reštartuj počítač.
2. Nainštaluj Sideloadly.
3. Pripoj iPhone káblom, odomkni ho a potvrď **Dôverovať tomuto počítaču**.
4. Spusti Sideloadly a pretiahni do neho súbor `.ipa`.
5. Zadaj Apple ID a klikni **Start**. Ak sa pýta na heslo alebo dvojfaktorový kód, zadaj ich.
6. Na iPhone otvor **Nastavenia → Všeobecné → Správa VPN a zariadení**, vyber svoje Apple ID a daj **Dôverovať**.
7. **iOS 16 a novší:** zapni **Nastavenia → Súkromie a bezpečnosť → Režim pre vývojárov**. iPhone sa reštartuje, potom potvrď **Zapnúť**.
8. Otvor BetterUis.

Ak Sideloadly iPhone nevidí: preinštaluj webovú verziu iTunes a iCloud, reštartuj počítač, iPhone nechaj odomknutý a znova potvrď **Dôverovať**.

**Po 7 dňoch:** pripoj iPhone a v Sideloadly zopakuj krok 4 a 5 s rovnakým súborom. Novú verziu nainštaluješ rovnako, len s novým `.ipa`.

## Možnosť B: AltStore (vie podpis obnovovať sám)

1. **Windows:** nainštaluj **iTunes** a **iCloud** z webu Apple (nie z Microsoft Store).
2. Stiahni **AltServer** z **altstore.io** a spusti ho. Objaví sa ikona v lište pri hodinách.
3. Pripoj iPhone káblom a potvrď **Dôverovať tomuto počítaču**.
4. V iTunes pri iPhone zapni **Synchronizovať s týmto iPhonom cez Wi-Fi**.
5. Klikni na ikonu AltServer → **Install AltStore** → vyber iPhone a zadaj Apple ID.
6. Na iPhone povoľ dôveru (**Nastavenia → Všeobecné → Správa VPN a zariadení**) a na iOS 16+ zapni **Režim pre vývojárov**, ako v možnosti A.
7. Ulož súbor `.ipa` do iPhonu (napr. do **Súborov** cez iCloud Drive alebo AirDrop).
8. Otvor **AltStore → My Apps → +** a vyber `.ipa`.

**Po 7 dňoch:** AltStore obnoví podpis sám, keď je počítač s AltServerom zapnutý a iPhone na tej istej Wi-Fi. Inak v AltStore klikni **My Apps → Refresh All**.

## Čo v iPhone verzii zatiaľ nie je

- **Upozornenia** na novú poštu a dokumenty. iOS takéto kontroly na pozadí nedovolí. Zatiaľ len na Androide.
- **Kontrola aktualizácií.** Novú verziu stiahni z Releases a nainštaluj cez Sideloadly alebo AltStore.
- **Sťahovanie súborov:** súbor z UIS (napr. PDF) sa otvorí priamo v appke a odtiaľ ho môžeš zdieľať alebo uložiť.
