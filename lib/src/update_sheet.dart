import 'package:flutter/material.dart';

import 'updater.dart';

/// "New version" sheet in the BetterUis look: a version badge, a big title,
/// the release's notes with accent dots, and a pill button that opens the
/// release page. Pops true for "open", false for "later".
class UpdateSheet extends StatelessWidget {
  const UpdateSheet({super.key, required this.release, required this.accent, required this.dark});

  final Release release;
  final Color accent;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final surface = dark ? const Color(0xFF1B191A) : Colors.white;
    final ink = dark ? const Color(0xFFF3F1F2) : const Color(0xFF1A1718);
    final mute = dark ? const Color(0xFFA8A1A5) : const Color(0xFF6B6468);
    final line = dark ? const Color(0xFF2E2A2C) : const Color(0xFFE7E2E4);
    final notesBg = Color.alphaBlend(accent.withValues(alpha: dark ? .12 : .06), surface);
    final maxNotes = MediaQuery.sizeOf(context).height * .38;

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: line)),
        ),
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.system_update_alt_rounded, color: Colors.white, size: 27),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Color.alphaBlend(accent.withValues(alpha: .14), surface),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'v${release.version}',
                          style: TextStyle(
                            color: accent,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Nová verzia BetterUis',
                        style: TextStyle(
                          color: ink,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                          letterSpacing: -.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Pozri si, čo je nové, a stiahni si ju zo stránky vydania.',
              style: TextStyle(color: mute, fontSize: 15, height: 1.4),
            ),
            if (release.notes.isNotEmpty) ...[
              const SizedBox(height: 18),
              Container(
                constraints: BoxConstraints(maxHeight: maxNotes),
                decoration: BoxDecoration(color: notesBg, borderRadius: BorderRadius.circular(18)),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (lead, text) in release.notes)
                        Padding(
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
                                      if (lead.isNotEmpty)
                                        TextSpan(
                                          text: '$lead ',
                                          style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                                        ),
                                      TextSpan(text: text),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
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
              child: const Text('Zobraziť a stiahnuť'),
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
              child: const Text('Neskôr'),
            ),
          ],
        ),
      ),
    );
  }
}
