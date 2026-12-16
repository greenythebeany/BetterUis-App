import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart' as web;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'updater.dart';

/// Notifications without a server: every 5 minutes an Android alarm
/// (CheckScheduler.kt) starts a short background service (CheckService.kt)
/// that runs [checkEntrypoint]; WorkManager every ~30 minutes is the
/// fallback when the alarm doesn't come. The check loads the UIS pages with the
/// WebView's own sign-in cookies (the 30-day "secure device" login) and
/// compares them with the last run: new messages in Pošta, new documents,
/// changed evaluation sheets in the Zápisník. Nothing leaves the phone
/// except those UIS requests; the password is never seen. Signed out, the
/// check does nothing until the next sign-in.

const kHost = 'is.stuba.sk';
/// Desktop Chrome on Linux: UIS sends any "Android" user agent its Android
/// markup (a "Stiahnuť" button that POSTs a form instead of the file link
/// with its type icon), which BetterUis doesn't lay out and the WebView
/// can't download; the page is laid out for the phone by width anyway.
const kChromeUserAgent =
    'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

const kNotifyPref = 'notify';
const _task = 'uis-check';
const _seenMail = 'notify.mail';
const _seenDocs = 'notify.docs';
const _sheets = 'notify.sheets';
const _sheetsAt = 'notify.sheetsAt';
const _logKey = 'notify.log';
const _lockKey = 'notify.lock';
const _nativeKey = 'notify.native';

/// The Zápisník costs one request per subject: every 15 minutes, the rest
/// on every 5-minute run.
const kSheetsEvery = Duration(minutes: 15);

/// betteruis/check (MainActivity.kt, CheckService.kt).
const _native = MethodChannel('betteruis/check');

final _plugin = FlutterLocalNotificationsPlugin();

const _channels = {
  'mail': 'Pošta',
  'docs': 'Nové dokumenty',
  'grades': 'Zápisník',
  'update': 'Aktualizácie aplikácie',
};

@pragma('vm:entry-point')
void notifierDispatcher() {
  Workmanager().executeTask((task, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    await _run('WorkManager');
    return true;
  });
}

/// Run by CheckService.kt in its own engine; args[0] says who started it.
@pragma('vm:entry-point')
Future<void> checkEntrypoint(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    await _run(args.isEmpty ? 'budík' : args.first);
  } finally {
    try {
      await _native.invokeMethod('done');
    } catch (_) {}
  }
}

/// One check, logged. A lock keeps the alarm and WorkManager from checking
/// (and notifying) at the same time.
Future<void> _run(String source) async {
  final start = DateTime.now();
  SharedPreferences prefs;
  try {
    prefs = await SharedPreferences.getInstance();
    await prefs.reload();
  } catch (_) {
    return;
  }
  final lock = prefs.getInt(_lockKey) ?? 0;
  if (start.millisecondsSinceEpoch - lock < const Duration(minutes: 2).inMilliseconds) {
    await _log(prefs, source, start, 'preskočené: beží iná kontrola');
    return;
  }
  await prefs.setInt(_lockKey, start.millisecondsSinceEpoch);
  String result;
  try {
    await _plugin.initialize(settings: _initSettings);
    result = (prefs.getBool(kNotifyPref) ?? true) ? await _checkUis(prefs) : 'upozornenia vypnuté';
    await backgroundUpdateCheck(prefs, showUpdate);
  } catch (e) {
    result = 'chyba: $e';
  } finally {
    await prefs.remove(_lockKey);
  }
  await _log(prefs, source, start, result);
}

// ---- log ---------------------------------------------------------------------

class CheckLogEntry {
  CheckLogEntry(this.time, this.source, this.ms, this.result);
  final DateTime time;
  final String source;
  final int ms;
  final String result;

  @override
  String toString() {
    String two(int n) => n.toString().padLeft(2, '0');
    final t = time;
    return '${two(t.day)}.${two(t.month)}. ${two(t.hour)}:${two(t.minute)}:${two(t.second)}'
        ' · $source${ms > 0 ? ' · ${(ms / 1000).toStringAsFixed(1)} s' : ''} · $result';
  }
}

Future<void> _log(SharedPreferences prefs, String source, DateTime start, String result) async {
  final list = prefs.getStringList(_logKey) ?? [];
  // CheckScheduler.kt leaves "millis|message" when it couldn't start a check
  final native = prefs.getString(_nativeKey);
  if (native != null) {
    final i = native.indexOf('|');
    list.insert(0, jsonEncode({'t': int.tryParse(native.substring(0, i < 0 ? 0 : i)) ?? 0, 's': 'systém', 'ms': 0,
        'r': native.substring(i + 1)}));
    await prefs.remove(_nativeKey);
  }
  list.insert(0, jsonEncode({'t': start.millisecondsSinceEpoch, 's': source,
      'ms': DateTime.now().difference(start).inMilliseconds, 'r': result}));
  await prefs.setStringList(_logKey, list.take(100).toList());
}

/// Newest first.
Future<List<CheckLogEntry>> checkLog() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final out = <CheckLogEntry>[];
  for (final line in prefs.getStringList(_logKey) ?? const <String>[]) {
    try {
      final m = jsonDecode(line) as Map;
      out.add(CheckLogEntry(DateTime.fromMillisecondsSinceEpoch(m['t'] as int), '${m['s']}', m['ms'] as int, '${m['r']}'));
    } catch (_) {}
  }
  return out;
}

// ---- the alarm (Android) -------------------------------------------------------

/// What the 5-minute alarm needs to come on time: exact alarms (Android 12+
/// asks) and no battery optimisation (without it Doze holds the network).
class Reliability {
  Reliability(this.exactAlarms, this.batteryUnrestricted);
  final bool exactAlarms;
  final bool batteryUnrestricted;
}

Future<Reliability> reliability() async {
  try {
    final m = await _native.invokeMapMethod<String, bool>('status') ?? const {};
    return Reliability(m['exact'] ?? false, m['battery'] ?? false);
  } catch (_) {
    return Reliability(false, false);
  }
}

Future<void> _call(String method) async {
  try {
    await _native.invokeMethod(method);
  } catch (_) {}
}

Future<void> openExactAlarmSettings() => _call('requestExact');
Future<void> openBatterySettings() => _call('requestBattery');

/// Starts a check right away (the log shows it as "ručne").
Future<void> runCheckNow() => _call('runNow');

const _initSettings = InitializationSettings(
  android: AndroidInitializationSettings('ic_notification'),
);

/// App start: the notification plugin (taps open the page in the WebView)
/// and the periodic check. Returns the path of the notification the app
/// was opened from, if any.
Future<String?> initNotifier(void Function(String payload) onTap) async {
  await _plugin.initialize(
    settings: _initSettings,
    onDidReceiveNotificationResponse: (r) {
      if (r.payload != null) onTap(r.payload!);
    },
  );
  await Workmanager().initialize(notifierDispatcher);
  await Workmanager().registerPeriodicTask(
    _task,
    _task,
    frequency: const Duration(minutes: 30),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(kNotifyPref) ?? true) await _call('schedule');
  final launch = await _plugin.getNotificationAppLaunchDetails();
  return launch?.didNotificationLaunchApp == true ? launch!.notificationResponse?.payload : null;
}

/// Android 13+: the system asks once; later calls return the answer.
Future<bool> requestNotificationPermission() async =>
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission() ??
    false;

Future<void> setNotifications(bool on) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(kNotifyPref, on);
  await _call(on ? 'schedule' : 'cancel');
  if (on) await requestNotificationPermission();
}

Future<void> showUpdate(String version, String url) =>
    _show('update', 4, 0, 'BetterUis $version', 'Nová verzia aplikácie je pripravená na stiahnutie.', url);

Future<void> _show(String channel, int kind, int id, String title, String body, String payload) =>
    _plugin.show(
      id: kind * 100000000 + id % 100000000,
      title: title,
      body: body,
      payload: payload,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel,
          _channels[channel]!,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          color: const Color(0xFF7A1030),
          styleInformation: BigTextStyleInformation(body),
        ),
      ),
    );

// ---- the check ---------------------------------------------------------------

/// One line for the log: what each part found, or why it couldn't look.
Future<String> _checkUis(SharedPreferences prefs) async {
  final lang = prefs.getString('lang') ?? 'sk';
  final parts = <String>[];
  final mail = await _get('/auth/posta/slozka.pl?lang=$lang');
  if (mail == null) return _fail ?? 'chyba'; // offline or signed out
  final newMail = await _diffRows(prefs, _seenMail, _mailRows(mail), (row) {
    final who = row.cells.length > 3 ? row.cells[3] : '';
    return _show('mail', 1, row.id, who.isEmpty ? 'Nová správa' : who,
        row.title, '/auth/posta/email.pl?eid=${row.id};lang=$lang');
  }, (n) => _show('mail', 1, 0, 'Pošta', '$n nových správ', '/auth/posta/slozka.pl?lang=$lang'));
  parts.add('Pošta $newMail');

  final docs = await _get('/auth/dok_server/nove_dok.pl?lang=$lang');
  if (docs == null) {
    parts.add('Dokumenty: ${_fail ?? 'chyba'}');
  } else {
    final newDocs = await _diffRows(prefs, _seenDocs, _docRows(docs), (row) {
      final folder = row.cells.length > 1 ? row.cells[1] : '';
      final who = row.cells.length > 4 ? row.cells[4] : '';
      return _show('docs', 2, row.id, row.title,
          [folder, who].where((s) => s.isNotEmpty).join(' · '),
          '/auth/dok_server/nove_dok.pl?lang=$lang');
    }, (n) => _show('docs', 2, 0, 'Dokumenty', '$n nových dokumentov',
        '/auth/dok_server/nove_dok.pl?lang=$lang'));
    parts.add('Dokumenty $newDocs');
  }

  final now = DateTime.now().millisecondsSinceEpoch;
  final due = (prefs.getInt(_sheetsAt) ?? 0) + kSheetsEvery.inMilliseconds - const Duration(minutes: 1).inMilliseconds;
  if (now >= due) {
    await prefs.setInt(_sheetsAt, now);
    final changed = await _checkSheets(prefs, lang);
    parts.add(changed == null ? 'Zápisník: ${_fail ?? 'chyba'}' : 'Zápisník $changed');
  }
  return parts.join(' · ');
}

class _Row {
  _Row(this.id, this.title, this.cells);
  final int id;
  final String title;
  final List<String> cells;
}

/// New rows since the last run: one notification each, a single summary
/// above three. The first run only remembers what is there. Only the first
/// page is read, so an older row that moves up onto it (the ones above it
/// were read or downloaded) isn't new: UIS numbers messages and documents
/// in order, and a new one has a higher id than any seen before.
Future<int> _diffRows(SharedPreferences prefs, String key, List<_Row> rows,
    Future<void> Function(_Row) one, Future<void> Function(int) many) async {
  if (rows.isEmpty) return 0;
  var count = 0;
  final seen = prefs.getStringList(key);
  final ids = rows.map((r) => '${r.id}').toList();
  if (seen != null) {
    final known = seen.toSet();
    final newest = seen.map(int.tryParse).whereType<int>().fold(0, (a, b) => a > b ? a : b);
    final fresh = rows.where((r) => !known.contains('${r.id}') && r.id > newest).toList();
    count = fresh.length;
    if (fresh.length > 3) {
      await many(fresh.length);
    } else {
      for (final r in fresh) {
        await one(r);
      }
    }
  }
  // keep the ids still listed plus recent history, so a row that leaves
  // the first page and comes back doesn't count as new
  final keep = {...ids, ...?seen}.take(400).toList();
  await prefs.setStringList(key, keep);
  return count;
}

List<_Row> _mailRows(String html) {
  final out = <_Row>[];
  for (final tr in _trs(html)) {
    final m = RegExp(r'email\.pl\?eid=(\d+)[^"]*"(?:\s+title="([^"]*)")?').firstMatch(tr);
    if (m == null) continue;
    final cells = _tds(tr);
    out.add(_Row(int.parse(m.group(1)!), _text(m.group(2) ?? (cells.length > 4 ? cells[4] : '')), cells));
  }
  return out;
}

List<_Row> _docRows(String html) {
  final out = <_Row>[];
  for (final tr in _trs(html)) {
    final m = RegExp(r'name="oznacene"[^>]*value="(\d+)"|value="(\d+)"[^>]*name="oznacene"').firstMatch(tr);
    if (m == null) continue;
    final cells = _tds(tr);
    out.add(_Row(int.parse(m.group(1) ?? m.group(2)!), cells.length > 2 ? cells[2] : '', cells));
  }
  return out;
}

/// Zápisník: each subject's evaluation sheets (list.pl … prubezne=1). A
/// changed sheet - new points, a new column, a published grade - gives one
/// notification per subject.
/// Changed subjects, or null when the list couldn't be loaded.
Future<int?> _checkSheets(SharedPreferences prefs, String lang) async {
  final list = await _get('/auth/student/list.pl?lang=$lang');
  if (list == null) return null;
  var count = 0;
  final names = <String, String>{
    for (final m in RegExp(r'syllabus\.pl\?predmet=(\d+)[^"]*"[^>]*>(.*?)</a>', dotAll: true).allMatches(list))
      m.group(1)!: _text(m.group(2)!),
  };
  final sheets = <String, String>{
    for (final m in RegExp(r'href="([^"]*list\.pl\?[^"]*predmet=(\d+);prubezne=1[^"]*)"').allMatches(list))
      m.group(2)!: _decode(m.group(1)!),
  };
  if (sheets.isEmpty) return 0;
  final before = _readMap(prefs.getString(_sheets));
  final after = <String, String>{};
  for (final entry in sheets.entries) {
    final page = await _get(entry.value.startsWith('/') ? entry.value : '/auth/student/${entry.value}');
    if (page == null) {
      if (before[entry.key] != null) after[entry.key] = before[entry.key]!;
      continue;
    }
    final hash = _fnv(_text(_main(page)));
    after[entry.key] = hash;
    final old = before[entry.key];
    if (old != null && old != hash) {
      count++;
      final name = names[entry.key] ?? 'Predmet';
      await _show('grades', 3, int.parse(entry.key), 'Zápisník: $name',
          'Zmena v hodnotení predmetu', entry.value.startsWith('/') ? entry.value : '/auth/student/${entry.value}');
    }
  }
  await prefs.setString(_sheets, jsonEncode(after));
  return count;
}

Map<String, String> _readMap(String? json) {
  try {
    return (jsonDecode(json ?? '{}') as Map).map((k, v) => MapEntry('$k', '$v'));
  } catch (_) {
    return {};
  }
}

// ---- UIS requests ------------------------------------------------------------

/// Why the last [_get] returned null, for the log.
String? _fail;

/// GET links in UIS that change something (open a message = mark it read,
/// e-mail settings, delete): never requested by the check.
final _unsafe = RegExp(r'email\.pl|email_on=|menu_akce=|nastaveni', caseSensitive: false);

/// A signed-in UIS page, or null when offline or signed out. Redirects are
/// followed by hand so every Set-Cookie on the way reaches the WebView's
/// cookie store, the way a browser would keep them.
Future<String?> _get(String path) async {
  var uri = Uri.parse('https://$kHost$path');
  _fail = null;
  final client = HttpClient()
    ..userAgent = kChromeUserAgent
    ..connectionTimeout = const Duration(seconds: 20);
  try {
    for (var hop = 0; hop < 5; hop++) {
      if (uri.host != kHost || uri.scheme != 'https') {
        _fail = 'presmerovanie mimo UIS';
        return null;
      }
      if (_unsafe.hasMatch(uri.toString())) {
        _fail = 'zablokovaná adresa';
        return null;
      }
      final req = await client.getUrl(uri);
      req.followRedirects = false;
      final cookies = await _cookieHeader(uri);
      if (cookies.isEmpty) {
        _fail = 'neprihlásené';
        return null;
      }
      req.headers.set(HttpHeaders.cookieHeader, cookies);
      final res = await req.close().timeout(const Duration(seconds: 40));
      await _keepCookies(res);
      if (res.isRedirect) {
        final to = res.headers.value(HttpHeaders.locationHeader);
        await res.drain<void>();
        if (to == null) {
          _fail = 'presmerovanie bez adresy';
          return null;
        }
        uri = uri.resolve(to);
        continue;
      }
      if (res.statusCode != 200) {
        await res.drain<void>();
        _fail = 'HTTP ${res.statusCode}';
        return null;
      }
      final body = await res.transform(const Utf8Decoder(allowMalformed: true)).join();
      if (uri.path.startsWith('/system/login.pl') || body.contains('id="loginform"')) {
        _fail = 'neprihlásené';
        return null;
      }
      return body;
    }
    _fail = 'priveľa presmerovaní';
  } on SocketException {
    _fail = 'offline';
    return null;
  } on TimeoutException {
    _fail = 'UIS neodpovedá';
    return null;
  } on HandshakeException {
    _fail = 'offline';
    return null;
  } catch (e) {
    _fail = 'chyba: ${e.runtimeType}';
    return null;
  } finally {
    client.close(force: true);
  }
  return null;
}

Future<String> _cookieHeader(Uri uri) async {
  final list = await web.CookieManager.instance().getCookies(url: web.WebUri(uri.toString()));
  return list.map((c) => '${c.name}=${c.value}').join('; ');
}

Future<void> _keepCookies(HttpClientResponse res) async {
  List<Cookie> cookies;
  try {
    cookies = res.cookies;
  } catch (_) {
    return;
  }
  for (final c in cookies) {
    await web.CookieManager.instance().setCookie(
      url: web.WebUri('https://$kHost/'),
      name: c.name,
      value: c.value,
      path: c.path ?? '/',
      domain: c.domain,
      expiresDate: c.expires?.millisecondsSinceEpoch,
      maxAge: c.maxAge,
      isSecure: c.secure,
      isHttpOnly: c.httpOnly,
    );
  }
}

// ---- HTML --------------------------------------------------------------------

Iterable<String> _trs(String html) =>
    RegExp(r'<tr\b[^>]*>(.*?)</tr>', dotAll: true).allMatches(html).map((m) => m.group(1)!);

List<String> _tds(String tr) =>
    RegExp(r'<td\b[^>]*>(.*?)</td>', dotAll: true).allMatches(tr).map((m) => _text(m.group(1)!)).toList();

String _main(String html) {
  final a = html.indexOf('<main');
  final b = html.lastIndexOf('</main>');
  return a >= 0 && b > a ? html.substring(a, b) : html;
}

String _text(String html) => _decode(html
        .replaceAll(RegExp(r'<(script|style)\b.*?</\1>', dotAll: true), ' ')
        .replaceAll(RegExp(r'<[^>]*>'), ' '))
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String _decode(String s) => s
    .replaceAllMapped(RegExp(r'&#(x?)([0-9a-fA-F]+);'),
        (m) => String.fromCharCode(int.parse(m.group(2)!, radix: m.group(1)!.isEmpty ? 10 : 16)))
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&amp;', '&');

/// FNV-1a, 64 bit: the same on every run and app version (String.hashCode
/// isn't promised to be).
String _fnv(String s) {
  var h = 0xcbf29ce484222325;
  for (final b in utf8.encode(s)) {
    h ^= b;
    h *= 0x100000001b3;
  }
  return h.toUnsigned(64).toRadixString(16);
}
