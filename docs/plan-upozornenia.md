# Plán: spoľahlivé upozornenia (app 0.5.0)

Cieľ: upozornenie najneskôr do 5 min od zmeny v UIS (Android).

## Príčina dnešného stavu
- WorkManager periodic 30 min (`notifier.dart`) – Android ho odkladá podľa
  standby bucketu (hodiny, až 1× za deň) a Doze; nahromadené zmeny potom
  prídu naraz ("8 naraz").
- Nové dokumenty obsahujú aj cudzie priečinky (PhD hodnotenia, Kolégium
  dekana SvF) – hromadné vkladanie = dávka upozornení.
- Pošta: maintainer má v UIS preposielanie na STU mail → UIS priečinok
  ostáva prázdny (posledná správa 2023), appka nič nevidí. Kontrola ostáva
  pre iných, maintainer si ju vypne prepínačom.

## Fáza 0 – denník kontrol
- Posledných ~100 behov: čas, trvanie, zdroj (budík/WorkManager), výsledok
  po kategóriách, dôvod neprebehnutia (offline, odhlásený, chyba).
- "O aplikácii" → Denník kontrol, tlačidlo Kopírovať.

## Fáza 1 – kontrola každých 5 min
- Kotlin: AlarmManager.setExactAndAllowWhileIdle +5 min (bez povolenia
  fallback setAndAllowWhileIdle) → receiver → krátka foreground služba
  (shortService na 14+, tichý kanál "Kontrola na pozadí") → background
  FlutterEngine s Dart entrypointom → MethodChannel "done" → stop.
  Timeout 2 min. Receiver na BOOT_COMPLETED a MY_PACKAGE_REPLACED.
- Povolenia: SCHEDULE_EXACT_ALARM, REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
  FOREGROUND_SERVICE (+ _SHORT_SERVICE?).
- Karta "Spoľahlivé upozornenia" v O aplikácii: stav ✓/✗ + tlačidlá
  (Batéria bez obmedzení, Budíky a pripomienky).
- Zámok (pref s expiráciou 2 min) proti súbehu budíka a WorkManagera;
  WorkManager 30 min ostáva ako záloha.
- Intervaly: Pošta, Dokumenty, Termíny každých 5 min; Zápisník a
  E-index každých 15 min.
- Poistka: nikdy neotvárať email.pl ani URL s email_on / menu_akce / nastavenie
  (GET odkazy v UIS, ktoré menia stav).

## Fáza 2 – obsah
- Zápisník: parse `<b>Hárok</b>` + tabuľka (thead stĺpce, 1 riadok
  hodnôt) → mapa "hárok › stĺpec" = hodnota; text
  "I-IDS · Priebežné hodnotenie · Písomka: 2.5 (súčet 54.5)".
- E-index (pruchod_studiem.pl): riadok Kód|Predmet|…|Výsledok|Zadané|
  Zadal|Kredity → zmena Výsledku = "Známka: I-IDS – B".
- Termíny (terminy_seznam.pl): nový termín (moje predmety), uvoľnené
  miesto na plnom termíne (predmet, kde nie som prihlásený), zmena/zrušenie
  termínu, na ktorom som; pripomienka deň vopred (18:00) a 1 h pred.
- Pošta: ostáva (pre iných), BEZ náhľadu textu – email.pl označí správu
  ako prečítanú (potvrdil maintainer). Kontrola nikdy neotvára email.pl.
- Dokumenty: všetky, zoskupené.
- Zoskupenie (Android group + summary) per kategória, >3 → súhrn.
- Tichý režim 22:00–7:00: bez zvuku, o 7:00 súhrn.
- Prepínač per kategória.

## Fáza 3 – overenie
- CI build, inštalácia, denník; test s reálnou zmenou. Push/release len
  po OK maintainera.
