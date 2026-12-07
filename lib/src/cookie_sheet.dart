import 'package:flutter/material.dart';

/// UIS's cookie question in the BetterUis look, asked once instead of the
/// site's own bar. Allowed, UIS keeps the page storage BetterUis remembers
/// page layouts in (the loading skeleton) - declined, its cookie bar wipes
/// that storage on every page. Pops true for "allow", false for "essential
/// only".
class CookieSheet extends StatelessWidget {
  const CookieSheet({super.key, required this.accent, required this.dark});

  final Color accent;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final surface = dark ? const Color(0xFF1B191A) : Colors.white;
    final ink = dark ? const Color(0xFFF3F1F2) : const Color(0xFF1A1718);
    final mute = dark ? const Color(0xFFA8A1A5) : const Color(0xFF6B6468);
    final line = dark ? const Color(0xFF2E2A2C) : const Color(0xFFE7E2E4);
    final notesBg = Color.alphaBlend(accent.withValues(alpha: dark ? .12 : .06), surface);

    Widget point(String lead, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 7, right: 12),
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(color: mute, fontSize: 14.5, height: 1.45),
                    children: [
                      TextSpan(text: '$lead ', style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                      TextSpan(text: text),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: line)),
        ),
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.cookie_outlined, color: Colors.white, size: 27),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Cookies na UIS',
                    style: TextStyle(
                      color: ink,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                      letterSpacing: -.4,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'UIS sa pýta na súhlas s cookies. Odpoveď si aplikácia zapamätá a lištu UIS už neuvidíš.',
              style: TextStyle(color: mute, fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 18),
            Container(
              decoration: BoxDecoration(color: notesBg, borderRadius: BorderRadius.circular(18)),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  point('Povolené:', 'stránky sa načítavajú s kostrou v ich vlastnom rozložení a UIS si pamätá tvoje voľby.'),
                  point('Len nevyhnutné:', 'UIS pri každej stránke zmaže, čo si stránka uložila, takže kostra ostane všeobecná.'),
                  point('Súkromie:', 'nič z toho neodchádza mimo is.stuba.sk a tohto zariadenia.'),
                ],
              ),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              child: const Text('Povoliť cookies'),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              style: TextButton.styleFrom(
                foregroundColor: mute,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              child: const Text('Len nevyhnutné'),
            ),
          ],
        ),
      ),
    );
  }
}
