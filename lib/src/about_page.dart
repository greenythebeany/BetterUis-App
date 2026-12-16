import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'check_log_page.dart';
import 'injection.dart';
import 'notifier.dart';
import 'updater.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key, required this.onDataCleared});

  final VoidCallback onDataCleared;

  Future<void> _clear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Odhlásiť a vymazať údaje?'),
        content: const Text(
            'Vymaže cookies (prihlásenie) a uložené nastavenia stránky v aplikácii.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Zrušiť')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Vymazať')),
        ],
      ),
    );
    if (ok != true) return;
    await CookieManager.instance().deleteAllCookies();
    await WebStorageManager.instance().deleteAllData();
    await clearStoredSettings();
    onDataCleared();
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('O aplikácii')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('BetterUis', style: text.headlineSmall),
          const SizedBox(height: 4),
          FutureBuilder<String>(
            future: extensionVersion(),
            builder: (_, s) => Text(
              'Aplikácia $kAppVersion · štýly z rozšírenia ${s.data ?? '…'}',
              style: text.bodySmall,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Neoficiálna aplikácia. Nie je spojená so STU ani s prevádzkovateľom '
            'či dodávateľom UIS, nie je nimi schválená ani podporovaná.',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          const Text(
            'Aplikácia zobrazuje stránku is.stuba.sk s dizajnom rozšírenia BetterUis. '
            'Prihlasuješ sa priamo na prihlasovacej stránke UIS; aplikácia heslo '
            'nevidí, nespracúva ani neukladá. Ako bežný prehliadač si pamätá len '
            'cookies a nastavenia stránky, a to iba v tomto zariadení.',
          ),
          const SizedBox(height: 16),
          const _Toggles(),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.logout),
            label: const Text('Odhlásiť a vymazať údaje'),
            onPressed: () => _clear(context),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            icon: const Icon(Icons.code),
            label: const Text('Zdrojový kód'),
            onPressed: () => launchUrl(
              Uri.parse('https://github.com/greenythebeany/BetterUis-App'),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ],
      ),
    );
  }
}

/// Notifications (notifier.dart) and the update check (updater.dart), both
/// on by default.
class _Toggles extends StatefulWidget {
  const _Toggles();

  @override
  State<_Toggles> createState() => _TogglesState();
}

class _TogglesState extends State<_Toggles> {
  bool _notify = true;
  bool _updates = true;
  bool _quiet = true;
  Map<String, bool> _categories = {for (final c in kCategories.keys) c: true};

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _notify = prefs.getBool(kNotifyPref) ?? true;
        _updates = prefs.getBool(kUpdateCheckPref) ?? true;
        _quiet = prefs.getBool(kQuietPref) ?? true;
      });
    });
    notifyCategories().then((c) {
      if (mounted) setState(() => _categories = c);
    });
  }

  @override
  Widget build(BuildContext context) {
    // notifications and APK updates are Android only (home_page.dart)
    if (Platform.isIOS) return const SizedBox.shrink();
    return Column(
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Upozornenia'),
          subtitle: const Text(
              'Pošta, nové dokumenty a termíny každých 5 minút, Zápisník a E-index každých '
              '15 minút, kým si prihlásený.'),
          value: _notify,
          onChanged: (v) {
            setState(() => _notify = v);
            setNotifications(v);
          },
        ),
        if (_notify) ...[
          for (final c in kCategories.entries)
            CheckboxListTile(
              contentPadding: const EdgeInsets.only(left: 16),
              dense: true,
              title: Text(c.value),
              value: _categories[c.key] ?? true,
              onChanged: (v) {
                setState(() => _categories = {..._categories, c.key: v ?? true});
                setNotifyCategory(c.key, v ?? true);
              },
            ),
          SwitchListTile(
            contentPadding: const EdgeInsets.only(left: 16),
            dense: true,
            title: const Text('Tichá noc'),
            subtitle: const Text('22:00–7:00 bez zvuku, ráno jeden súhrn. Pripomienky skúšok zaznejú vždy.'),
            value: _quiet,
            onChanged: (v) {
              setState(() => _quiet = v);
              setQuietNights(v);
            },
          ),
          const _Reliability(),
        ],
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.history),
          title: const Text('Denník kontrol'),
          subtitle: const Text('Kedy appka naposledy kontrolovala UIS a čo našla.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CheckLogPage())),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Kontrolovať aktualizácie'),
          subtitle: const Text('Ponúkne novú verziu aplikácie z GitHubu.'),
          value: _updates,
          onChanged: (v) {
            setState(() => _updates = v);
            setUpdateCheck(v);
          },
        ),
      ],
    );
  }
}

/// The two system settings the 5-minute check needs to come on time
/// (notifier.dart reliability()); read again whenever the app comes back
/// from the settings screen.
class _Reliability extends StatefulWidget {
  const _Reliability();

  @override
  State<_Reliability> createState() => _ReliabilityState();
}

class _ReliabilityState extends State<_Reliability> with WidgetsBindingObserver {
  Reliability? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final s = await reliability();
    if (mounted) setState(() => _status = s);
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    if (s == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final ok = s.exactAlarms && s.batteryUnrestricted;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      elevation: 0,
      color: ok ? scheme.surfaceContainerHighest : scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Spoľahlivé upozornenia', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              ok
                  ? 'Všetko povolené: kontrola beží každých 5 minút aj pri zamknutom telefóne.'
                  : 'Bez týchto povolení Android kontrolu odkladá, niekedy aj o hodiny.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            _row('Batéria: Bez obmedzení', s.batteryUnrestricted, openBatterySettings),
            _row('Budíky a pripomienky', s.exactAlarms, openExactAlarmSettings),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, bool granted, Future<void> Function() open) => Row(
        children: [
          Icon(granted ? Icons.check_circle : Icons.error_outline, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
          if (!granted) TextButton(onPressed: open, child: const Text('Povoliť')),
          if (granted) const SizedBox(height: 48),
        ],
      );
}
