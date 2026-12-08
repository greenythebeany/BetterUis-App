import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// Update check, the way Triptych does it on Android: ask GitHub for the
/// newest release of the app and compare it with the installed version. The
/// app opens the release page, whose APK installs over this one (same
/// signing key); nothing is downloaded or installed on its own.

// keep equal to pubspec.yaml's version (CI checks it)
const kAppVersion = '0.4.2';
const kUpdateCheckPref = 'updateCheck';
const _releases = 'https://api.github.com/repos/greenythebeany/BetterUis-App/releases?per_page=5';
const _lastCheck = 'update.lastCheck';
const _notified = 'update.notified';
const _dismissed = 'update.dismissed';

/// notes: the release's "- **Lead:** text" items, for the update sheet.
typedef Release = ({String version, String url, List<(String, String)> notes});

/// GitHub release markdown -> (lead, text) items; stops at the changelog link.
List<(String, String)> releaseNotes(String? body) {
  final out = <(String, String)>[];
  for (final raw in (body ?? '').split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (RegExp(r'^##\s+install', caseSensitive: false).hasMatch(line) || line.startsWith('**Full Changelog')) break;
    final item = RegExp(r'^[-*]\s+(.*)').firstMatch(line);
    if (item == null) continue;
    final text = item.group(1)!.replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1)!).replaceAll('`', '');
    final bold = RegExp(r'^\*\*(.+?)\*\*:?\s*(.*)').firstMatch(text);
    if (bold != null) {
      out.add((bold.group(1)!.replaceAll(RegExp(r':$'), ''), bold.group(2)!.replaceAll('**', '')));
    } else {
      out.add(('', text.replaceAll('**', '')));
    }
  }
  return out;
}

List<int>? parseSemver(String? s) {
  final m = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(s ?? '');
  return m == null ? null : [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
}

bool isNewerVersion(List<int> a, List<int> b) {
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

/// The newest published release (pre-releases count: every app build so
/// far is one) when it's newer than this app, else null.
Future<Release?> newerRelease() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.getUrl(Uri.parse(_releases));
    req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
    req.headers.set(HttpHeaders.userAgentHeader, 'BetterUis-App');
    final res = await req.close().timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      await res.drain<void>();
      return null;
    }
    final list = jsonDecode(await res.transform(utf8.decoder).join()) as List;
    final current = parseSemver(kAppVersion)!;
    for (final r in list.cast<Map<String, dynamic>>()) {
      if (r['draft'] == true) continue;
      final latest = parseSemver(r['tag_name'] as String?) ?? parseSemver(r['name'] as String?);
      if (latest == null) continue;
      if (!isNewerVersion(latest, current)) return null;
      // the release page, not the APK itself: it shows what's new, and a
      // browser that holds back the APK download can still be pointed at it
      return (
        version: latest.join('.'),
        url: r['html_url'] as String,
        notes: releaseNotes(r['body'] as String?),
      );
    }
    return null;
  } catch (_) {
    return null; // best effort: no update check this time
  } finally {
    client.close(force: true);
  }
}

Future<bool> updateCheckEnabled() async =>
    (await SharedPreferences.getInstance()).getBool(kUpdateCheckPref) ?? true;

Future<void> setUpdateCheck(bool on) async =>
    (await SharedPreferences.getInstance()).setBool(kUpdateCheckPref, on);

/// App start: a newer release the user hasn't dismissed.
Future<Release?> updateForBanner() async {
  if (!await updateCheckEnabled()) return null;
  final r = await newerRelease();
  if (r == null) return null;
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString(_dismissed) == r.version ? null : r;
}

Future<void> dismissUpdate(String version) async =>
    (await SharedPreferences.getInstance()).setString(_dismissed, version);

/// Background (notifier.dart): at most once a day, one notification per
/// new version.
Future<void> backgroundUpdateCheck(
    SharedPreferences prefs, Future<void> Function(String version, String url) notify) async {
  if (!(prefs.getBool(kUpdateCheckPref) ?? true)) return;
  final now = DateTime.now().millisecondsSinceEpoch;
  if (now - (prefs.getInt(_lastCheck) ?? 0) < const Duration(hours: 24).inMilliseconds) return;
  await prefs.setInt(_lastCheck, now);
  final r = await newerRelease();
  if (r == null || prefs.getString(_notified) == r.version) return;
  await prefs.setString(_notified, r.version);
  await notify(r.version, r.url);
}
