import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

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

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _notify = prefs.getBool(kNotifyPref) ?? true;
        _updates = prefs.getBool(kUpdateCheckPref) ?? true;
      });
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
              'Nová pošta, nové dokumenty a zmeny v Zápisníku. Aplikácia ich kontroluje '
              'približne každých 30 minút, kým si prihlásený.'),
          value: _notify,
          onChanged: (v) {
            setState(() => _notify = v);
            setNotifications(v);
          },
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
