import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'notifier.dart';

/// The last ~100 background checks (notifier.dart): when, what started it,
/// how long it took and what it found, or why it couldn't look.
class CheckLogPage extends StatefulWidget {
  const CheckLogPage({super.key});

  @override
  State<CheckLogPage> createState() => _CheckLogPageState();
}

class _CheckLogPageState extends State<CheckLogPage> {
  List<CheckLogEntry>? _entries;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final entries = await checkLog();
    if (mounted) setState(() => _entries = entries);
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: (_entries ?? const []).join('\n')));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Denník skopírovaný')));
    }
  }

  Future<void> _runNow() async {
    await runCheckNow();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kontrola beží, o chvíľu sa objaví v denníku')));
    await Future.delayed(const Duration(seconds: 8));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    final small = Theme.of(context).textTheme.bodySmall;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Denník kontrol'),
        actions: [
          IconButton(tooltip: 'Obnoviť', icon: const Icon(Icons.refresh), onPressed: _load),
          IconButton(tooltip: 'Kopírovať', icon: const Icon(Icons.copy), onPressed: _copy),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _runNow,
        icon: const Icon(Icons.play_arrow),
        label: const Text('Skontrolovať teraz'),
      ),
      body: entries == null
          ? const Center(child: CircularProgressIndicator())
          : entries.isEmpty
              ? const Center(child: Text('Zatiaľ žiadna kontrola'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final e = entries[i];
                      final gap = i + 1 < entries.length ? e.time.difference(entries[i + 1].time) : null;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(e.result),
                        subtitle: Text(
                          '${_time(e.time)} · ${e.source}'
                          '${e.ms > 0 ? ' · ${(e.ms / 1000).toStringAsFixed(1)} s' : ''}'
                          '${gap != null ? ' · ${_gap(gap)} po predošlej' : ''}',
                          style: small,
                        ),
                      );
                    },
                  ),
                ),
    );
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _time(DateTime t) =>
      '${_two(t.day)}.${_two(t.month)}. ${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

  static String _gap(Duration d) =>
      d.inMinutes >= 60 ? '${d.inHours} h ${d.inMinutes % 60} min' : '${d.inMinutes} min';
}
