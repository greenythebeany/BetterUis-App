# BetterUis na iPhone (sideload)

BetterUis zatiaľ nie je v App Store. Na iPhone si ho nainštaluješ zo súboru `BetterUis-…-unsigned.ipa` z [Releases](https://github.com/greenythebeany/BetterUis-App/releases). Podpíšeš ho vlastným Apple ID, zadarmo.

> **Na čo myslieť**
> - S bezplatným Apple ID appka funguje **7 dní**, potom ju treba znova podpísať. Údaje v appke ostanú.
> - Naraz môžeš mať takto nainštalované najviac 3 appky.
> - `.ipa` sťahuj len z GitHubu BetterUis, nikdy z odkazu v maile alebo inde.
> - Apple ID zadávaš do programu tretej strany (Sideloadly, AltStore). Ak nechceš použiť svoje hlavné, založ si na to druhé Apple ID.

## Možnosť A: Sideloadly (najjednoduchšie, Windows aj Mac)

1. **Windows:** nainštaluj **iTunes** a **iCloud** z webu Apple (verzie „mimo Microsoft Store“). Sideloadly ich potrebuje na spojenie s iPhonom.
2. Stiahni Sideloadly z oficiálnej stránky **sideloadly.io** a nainštaluj ho.
3. Pripoj iPhone káblom. Na iPhone potvrď **Dôverovať tomuto počítaču**.
4. Spusti Sideloadly a pretiahni do neho súbor `.ipa`.
5. Zadaj Apple ID a klikni **Start**. Ak sa pýta na heslo alebo dvojfaktorový kód, zadaj ich.
6. Na iPhone otvor **Nastavenia → Všeobecné → Správa VPN a zariadení**, vyber svoje Apple ID a daj **Dôverovať**.
7. **iOS 16 a novší:** zapni **Nastavenia → Súkromie a bezpečnosť → Režim pre vývojárov**. iPhone sa reštartuje, potom potvrď **Zapnúť**.
8. Otvor BetterUis.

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
