import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../main.dart' show kBrand;

/// Shown over the WebView until the first page has painted (home_page.dart):
/// the native splash's maroon with the BetterUis icon, which breathes, and
/// an arc running round it. It covers the status and navigation bars too,
/// so nothing flashes black or white while UIS loads.
class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key});

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: kBrand,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 132,
              height: 132,
              child: AnimatedBuilder(
                animation: _spin,
                builder: (context, child) {
                  final t = _spin.value;
                  final breathe = 1 + .04 * math.sin(t * 2 * math.pi);
                  return CustomPaint(
                    painter: _ArcPainter(t),
                    child: Center(child: Transform.scale(scale: breathe, child: child)),
                  );
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Image.asset('assets/ext/icon128.png', width: 88, height: 88,
                      errorBuilder: (_, __, ___) => const SizedBox(width: 88, height: 88)),
                ),
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'BetterUis',
              style: TextStyle(
                  color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: .2),
            ),
            const SizedBox(height: 6),
            Text(
              'Načítava sa UIS…',
              style: TextStyle(color: Colors.white.withValues(alpha: .72), fontSize: 14.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.white.withValues(alpha: .14);
    canvas.drawArc(rect.deflate(2), 0, 2 * math.pi, false, track);
    // the arc grows and shrinks while it turns
    final sweep = math.pi * (.35 + .45 * (1 - math.cos(t * 2 * math.pi)) / 2);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = Colors.white;
    canvas.drawArc(rect.deflate(2), t * 2 * math.pi - math.pi / 2, sweep, false, arc);
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.t != t;
}
