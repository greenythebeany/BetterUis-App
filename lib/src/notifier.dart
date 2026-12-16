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
const _sheets2 = 'notify.sheets2';
const _eindexKey = 'notify.eindex';
const _termsKey = 'notify.terms';
const _remindedKey = 'notify.reminded';
const _nightKey = 'notify.night';

/// Night: 22:00–7:00 notifications come silently, and the first check after
/// 7:00 sums them up in one.
const kQuietPref = 'notify.quiet';

/// What can be turned off on its own; turned off, it isn't even loaded.
const kCategories = {
  'mail': 'Pošta',
  'docs': 'Nové dokumenty',
  'terms': 'Termíny skúšok',
  'grades': 'Zápisník',
  'eindex': 'E-index',
};

/// Each category's remembered state, forgotten when it is turned off so that
/// turning it back on starts quietly instead of reporting everything since.
const _categoryState = {
  'mail': [_seenMail],
  'docs': [_seenDocs],
  'terms': [_termsKey, _remindedKey],
  'grades': [_sheets, _sheets2],
  'eindex': [_eindexKey],
};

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
  'eindex': 'E-index',
  'terms': 'Termíny skúšok',
  'night': 'Súhrn noci',
  'update': 'Aktualizácie aplikácie',
};

/// Notification id ranges, one per channel.
const _kinds = {'mail': 1, 'docs': 2, 'grades': 3, 'update': 4, 'eindex': 5, 'terms': 6, 'night': 7};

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
    _show('update', 0, 'BetterUis $version', 'Nová verzia aplikácie je pripravená na stiahnutie.', url);

Future<Map<String, bool>> notifyCategories() async {
  final prefs = await SharedPreferences.getInstance();
  return {for (final c in kCategories.keys) c: prefs.getBool('notify.cat.$c') ?? true};
}

Future<void> setNotifyCategory(String category, bool on) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('notify.cat.$category', on);
  if (!on) {
    for (final key in _categoryState[category] ?? const <String>[]) {
      await prefs.remove(key);
    }
  }
}

Future<bool> quietNights() async => (await SharedPreferences.getInstance()).getBool(kQuietPref) ?? true;

Future<void> setQuietNights(bool on) async => (await SharedPreferences.getInstance()).setBool(kQuietPref, on);

/// Set at the start of each check: night (silent notifications) and what
/// came silently, for the morning summary.
bool _quiet = false;
final _nightLines = <String>[];

/// One notification. Same-channel notifications stack in one group (Android
/// shows a group header once there are two); at night they come silently
/// unless [loud] (exam reminders).
Future<void> _show(String channel, int id, String title, String body, String payload,
    {bool loud = false}) async {
  final kind = _kinds[channel]!;
  final silent = _quiet && !loud && channel != 'night';
  final group = 'betteruis.$channel';
  await _plugin.show(
    id: kind * 100000000 + id.abs() % 99999999,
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
        groupKey: group,
        silent: silent,
      ),
    ),
  );
  if (silent) _nightLines.add('$title: ${body.split('\n').first}');
  if (channel == 'update' || channel == 'night') return;
  try {
    final active = await _plugin
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
            ?.getActiveNotifications() ??
        const <ActiveNotification>[];
    final inGroup = active.where((n) => n.channelId == channel && n.id != kind * 100000000 + 99999999).length;
    if (inGroup < 2) return;
    await _plugin.show(
      id: kind * 100000000 + 99999999,
      title: _channels[channel]!,
      body: '$inGroup upozornení',
      payload: payload,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel,
          _channels[channel]!,
          color: const Color(0xFF7A1030),
          groupKey: group,
          setAsGroupSummary: true,
          onlyAlertOnce: true,
          silent: true,
        ),
      ),
    );
  } catch (_) {}
}

// ---- the check ---------------------------------------------------------------

/// One line for the log: what each part found, or why it couldn't look.
/// Every run: Pošta, Dokumenty, Termíny; every [kSheetsEvery]: Zápisník and
/// E-index.
Future<String> _checkUis(SharedPreferences prefs) async {
  final lang = prefs.getString('lang') ?? 'sk';
  final now = DateTime.now();
  _quiet = (prefs.getBool(kQuietPref) ?? true) && (now.hour >= 22 || now.hour < 7);
  _nightLines
    ..clear()
    ..addAll(prefs.getStringList(_nightKey) ?? const []);
  bool on(String c) => prefs.getBool('notify.cat.$c') ?? true;

  final parts = <String>[];
  String? stop; // signed out or offline: no point asking UIS again
  Future<void> part(String category, Future<int?> Function() check) async {
    if (stop != null || !on(category)) return;
    final n = await check();
    final label = kCategories[category]!;
    if (n != null) {
      parts.add('$label $n');
    } else {
      if (_fail == 'neprihlásené' || _fail == 'offline') stop = _fail;
      parts.add('$label: ${_fail ?? 'chyba'}');
    }
  }

  await part('mail', () => _checkMail(prefs, lang));
  await part('docs', () => _checkDocs(prefs, lang));
  await part('terms', () => _checkTerms(prefs, lang, now));
  final due = (prefs.getInt(_sheetsAt) ?? 0) + kSheetsEvery.inMilliseconds - const Duration(minutes: 1).inMilliseconds;
  if (stop == null && now.millisecondsSinceEpoch >= due) {
    await prefs.setInt(_sheetsAt, now.millisecondsSinceEpoch);
    await part('grades', () => _checkSheets(prefs, lang));
    await part('eindex', () => _checkEindex(prefs, lang));
  }

  // morning: what came silently during the night, in one
  if (!_quiet && _nightLines.isNotEmpty) {
    final lines = List.of(_nightLines);
    _nightLines.clear();
    await _show('night', 0, 'Cez noc: ${lines.length} upozornení',
        lines.take(10).join('\n') + (lines.length > 10 ? '\n…' : ''), '/auth/?lang=$lang');
  }
  await prefs.setStringList(_nightKey, _nightLines.take(50).toList());

  if (parts.isEmpty) return stop ?? 'všetky kategórie vypnuté';
  return parts.join(' · ');
}

Future<int?> _checkMail(SharedPreferences prefs, String lang) async {
  final mail = await _get('/auth/posta/slozka.pl?lang=$lang');
  if (mail == null) return null;
  return _diffRows(prefs, _seenMail, _mailRows(mail), (row) {
    final who = row.cells.length > 3 ? row.cells[3] : '';
    // tapping opens (and so marks read) the message; the check itself never does
    return _show('mail', row.id, who.isEmpty ? 'Nová správa' : who, row.title,
        '/auth/posta/email.pl?eid=${row.id};lang=$lang');
  }, (n) => _show('mail', 0, 'Pošta', '$n nových správ', '/auth/posta/slozka.pl?lang=$lang'));
}

Future<int?> _checkDocs(SharedPreferences prefs, String lang) async {
  final docs = await _get('/auth/dok_server/nove_dok.pl?lang=$lang');
  if (docs == null) return null;
  return _diffRows(prefs, _seenDocs, _docRows(docs), (row) {
    final folder = row.cells.length > 1 ? row.cells[1] : '';
    final who = row.cells.length > 4 ? row.cells[4] : '';
    return _show('docs', row.id, row.title, [folder, who].where((s) => s.isNotEmpty).join(' · '),
        '/auth/dok_server/nove_dok.pl?lang=$lang');
  }, (n) => _show('docs', 0, 'Dokumenty', '$n nových dokumentov', '/auth/dok_server/nove_dok.pl?lang=$lang'));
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

// ---- Zápisník ------------------------------------------------------------------

/// Zápisník: each subject's evaluation sheets (list.pl … prubezne=1). The
/// values are compared cell by cell, so the notification says what changed
/// ("Priebežné hodnotenie › Písomka: 2.5") and a change elsewhere on the
/// page (texts, layout) says nothing. Above three subjects: one summary.
/// Changed subjects, or null when the list couldn't be loaded.
Future<int?> _checkSheets(SharedPreferences prefs, String lang) async {
  final list = await _get('/auth/student/list.pl?lang=$lang');
  if (list == null) return null;
  final names = <String, String>{
    for (final m in RegExp(r'syllabus\.pl\?predmet=(\d+)[^"]*"[^>]*>(.*?)</a>', dotAll: true).allMatches(list))
      m.group(1)!: _text(m.group(2)!),
  };
  final sheets = <String, String>{
    for (final m in RegExp(r'href="([^"]*list\.pl\?[^"]*predmet=(\d+);prubezne=1[^"]*)"').allMatches(list))
      m.group(2)!: _decode(m.group(1)!),
  };
  if (sheets.isEmpty) return 0;
  final before = _readJson(prefs.getString(_sheets2));
  final after = <String, Object>{};
  final changes = <(String, String, String)>[]; // subject id, name, lines
  for (final entry in sheets.entries) {
    final path = entry.value.startsWith('/') ? entry.value : '/auth/student/${entry.value}';
    final page = await _get(path);
    if (page == null) {
      if (before[entry.key] != null) after[entry.key] = before[entry.key]!;
      continue;
    }
    final values = _sheetValues(page);
    after[entry.key] = values;
    final old = before[entry.key];
    if (old is! Map) continue; // first look at this subject
    final lines = <String>[
      for (final v in values.entries)
        if (old[v.key] != v.value)
          '${v.key}: ${_short(v.value)}${old[v.key] == null ? '' : ' (predtým ${_short('${old[v.key]}')})'}',
    ];
    if (lines.isNotEmpty) changes.add((entry.key, names[entry.key] ?? 'Predmet', lines.join('\n')));
  }
  await prefs.setString(_sheets2, jsonEncode(after));
  await prefs.remove(_sheets); // the old page hashes (0.4.x)
  final link = '/auth/student/list.pl?lang=$lang';
  if (changes.length > 3) {
    await _show('grades', 0, 'Zápisník: zmeny v ${changes.length} predmetoch',
        changes.map((c) => c.$2).join('\n'), link);
  } else {
    for (final c in changes) {
      await _show('grades', int.parse(c.$1), 'Zápisník: ${c.$2}', c.$3,
          sheets[c.$1]!.startsWith('/') ? sheets[c.$1]! : '/auth/student/${sheets[c.$1]!}');
    }
  }
  return changes.length;
}

/// One sheet page: "Hárok › Stĺpec" → value, for every sheet that has a
/// table (a sheet with no values yet is a line of text instead).
Map<String, String> _sheetValues(String html) {
  final out = <String, String>{};
  final sheet = RegExp(r'<b>([^<]{1,160})</b>\s*(?:<br\s*/?>\s*)?<table\b[^>]*>(.*?)</table>', dotAll: true);
  for (final m in sheet.allMatches(_main(html))) {
    final name = _text(m.group(1)!);
    final table = m.group(2)!;
    final heads = RegExp(r'<th\b[^>]*>(.*?)</th>', dotAll: true).allMatches(table).map((h) => _text(h.group(1)!)).toList();
    final rows = _trs(table).where((tr) => tr.contains('<td')).toList();
    for (var r = 0; r < rows.length; r++) {
      final cells = _tds(rows[r]);
      for (var c = 0; c < cells.length; c++) {
        if (cells[c].isEmpty) continue;
        final col = c < heads.length && heads[c].isNotEmpty ? heads[c] : '${c + 1}';
        out['$name › $col${rows.length > 1 ? ' (${r + 1})' : ''}'] = cells[c];
      }
    }
  }
  return out;
}

String _short(String s) => s.length > 60 ? '${s.substring(0, 57)}…' : s;

// ---- E-index -------------------------------------------------------------------

/// E-index: a grade written for a subject this term ("Výsledok" column).
Future<int?> _checkEindex(SharedPreferences prefs, String lang) async {
  // parsed by the Slovak column names, so always asked in Slovak
  final page = await _get('/auth/student/pruchod_studiem.pl?lang=sk');
  if (page == null) return null;
  final rows = _tableByHeader(_main(page), ['Kód', 'Výsledok']);
  if (rows.isEmpty) return 0; // nothing recognisable: keep what we know
  final now = <String, String>{};
  final names = <String, String>{};
  final dates = <String, String>{};
  for (final r in rows) {
    final code = r['Kód'] ?? '';
    if (code.isEmpty) continue;
    now[code] = r['Výsledok'] ?? '';
    names[code] = r['Predmet'] ?? '';
    dates[code] = r['Zadané'] ?? '';
  }
  final before = _readJson(prefs.getString(_eindexKey));
  var count = 0;
  if (before.isNotEmpty) {
    for (final e in now.entries) {
      final old = before[e.key];
      if (e.value.isEmpty || old == null || old == e.value) continue;
      count++;
      await _show('eindex', _fnvInt(e.key), 'E-index: ${e.key} ${names[e.key]}',
          'Výsledok: ${e.value}${dates[e.key]!.isEmpty ? '' : ' · ${dates[e.key]}'}',
          '/auth/student/pruchod_studiem.pl?lang=$lang');
    }
  }
  await prefs.setString(_eindexKey, jsonEncode(now));
  return count;
}

// ---- Termíny -------------------------------------------------------------------

class _Term {
  _Term(this.id, this.section, this.cells, this.places, this.capacity);
  final String id;

  /// 'reg' (Kde som prihlásený), 'can' (Kde sa môžem prihlásiť),
  /// 'cannot' (Kde sa nemôžem prihlásiť).
  final String section;
  final Map<String, String> cells;
  final int? places;
  final int? capacity;

  String get code => cells['Kód'] ?? '';
  String get subject => cells['Predmet'] ?? '';
  String get date => cells['Dátum termínu'] ?? '';
  String get room => cells['Kde'] ?? '';
  bool get full => places != null && capacity != null && places! >= capacity!;

  Map<String, Object?> toJson() => {
        's': section, 'k': code, 'p': subject, 'd': date, 'r': room, 'n': places, 'c': capacity,
      };
}

/// Prihlasovanie na skúšky: a new term, a place freed on a full one, a
/// change or cancellation of a term I'm signed up for, and reminders the
/// day before (18:00) and an hour before.
Future<int?> _checkTerms(SharedPreferences prefs, String lang, DateTime now) async {
  // parsed by the Slovak headings and column names, so always asked in Slovak
  final page = await _get('/auth/student/terminy_seznam.pl?lang=sk');
  if (page == null) return null;
  final html = _main(page).replaceAll('&nbsp;', ' ');
  final reg = html.indexOf('Kde som prihlásen');
  final can = html.indexOf('Kde sa môžem prihlásiť');
  final cannot = html.indexOf('Kde sa nemôžem prihlásiť');
  if (reg < 0 || can < 0 || cannot < 0) return 0; // not the page we know
  final terms = <String, _Term>{};
  for (final (section, from, to) in [('reg', reg, can), ('can', can, cannot), ('cannot', cannot, html.length)]) {
    for (final r in _tableByHeader(html.substring(from, to), ['Kód', 'Dátum termínu'], withRaw: true)) {
      final raw = r['_raw'] ?? '';
      final id = RegExp(r'termin=(\d+)').firstMatch(raw)?.group(1) ?? _fnv('${r['Kód']}|${r['Dátum termínu']}');
      final m = RegExp(r'(\d+)\s*/\s*(\d+)').firstMatch(r['Prihlásených'] ?? '');
      terms[id] = _Term(id, section, r, m == null ? null : int.parse(m.group(1)!), m == null ? null : int.parse(m.group(2)!));
    }
  }
  final link = '/auth/student/terminy_seznam.pl?lang=$lang';
  final before = _readJson(prefs.getString(_termsKey));
  final firstLook = prefs.getString(_termsKey) == null;
  final signedUpFor = {for (final t in terms.values) if (t.section == 'reg') t.code};
  var count = 0;
  Future<void> say(String id, String title, String body, {bool loud = false}) async {
    count++;
    await _show('terms', _fnvInt(id + title), title, body, link, loud: loud);
  }

  if (!firstLook) {
    for (final t in terms.values) {
      final old = before[t.id];
      final where = [t.date, t.room].where((s) => s.isNotEmpty).join(' · ');
      if (old is! Map) {
        // a new term I can't sign up for (passed already, wrong type) is noise
        if (t.section != 'cannot') await say(t.id, 'Nový termín: ${t.code} ${t.subject}', [where, t.cells['Typ termínu'] ?? ''].where((s) => s.isNotEmpty).join(' · '));
        continue;
      }
      final wasFull = old['n'] is int && old['c'] is int && (old['n'] as int) >= (old['c'] as int);
      if (t.section != 'reg' && !signedUpFor.contains(t.code) && wasFull && !t.full && t.places != null) {
        await say(t.id, 'Uvoľnené miesto: ${t.code} ${t.subject}', '$where · ${t.places}/${t.capacity}');
      }
      if (t.section == 'reg' && old['s'] == 'reg' && (old['d'] != t.date || old['r'] != t.room)) {
        await say(t.id, 'Zmena termínu: ${t.code} ${t.subject}', '$where (predtým ${old['d']} · ${old['r']})', loud: true);
      }
    }
    for (final e in before.entries) {
      final old = e.value;
      if (terms.containsKey(e.key) || old is! Map || old['s'] != 'reg') continue;
      final start = _parseDate('${old['d']}');
      if (start != null && start.isAfter(now)) {
        await say(e.key, 'Termín zrušený: ${old['k']} ${old['p']}', '${old['d']} · ${old['r']}', loud: true);
      }
    }
  }

  // reminders for the terms I'm signed up for
  final reminded = (prefs.getStringList(_remindedKey) ?? const <String>[]).toSet();
  final keep = <String>{};
  for (final t in terms.values.where((t) => t.section == 'reg')) {
    final start = _parseDate(t.date);
    if (start == null || !start.isAfter(now)) continue;
    final dayBefore = DateTime(start.year, start.month, start.day - 1, 18);
    final hourBefore = start.subtract(const Duration(hours: 1));
    final time = '${start.hour}:${start.minute.toString().padLeft(2, '0')}';
    final kd = '${t.id}@${t.date}:d', kh = '${t.id}@${t.date}:h';
    keep.addAll([kd, kh]);
    if (now.isAfter(hourBefore)) {
      if (!reminded.contains(kh)) {
        reminded.addAll([kh, kd]);
        await say(kh, 'O hodinu: ${t.code} ${t.subject}', '$time · ${t.room}', loud: true);
      }
    } else if (now.isAfter(dayBefore) && !reminded.contains(kd)) {
      reminded.add(kd);
      await say(kd, 'Zajtra: ${t.code} ${t.subject}', '$time · ${t.room}', loud: true);
    }
  }
  await prefs.setStringList(_remindedKey, reminded.where(keep.contains).toList());
  await prefs.setString(_termsKey, jsonEncode({for (final t in terms.values) t.id: t.toJson()}));
  return count;
}

/// "20. 01. 2027 08:00", "20.01.2027 8:00", "20.1.2027".
DateTime? _parseDate(String s) {
  final m = RegExp(r'(\d{1,2})\.\s*(\d{1,2})\.\s*(\d{4})(?:\D+(\d{1,2}):(\d{2}))?').firstMatch(s);
  if (m == null) return null;
  return DateTime(int.parse(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!),
      int.parse(m.group(4) ?? '0'), int.parse(m.group(5) ?? '0'));
}

// ---- tables --------------------------------------------------------------------

/// The data rows under a header row that has all of [needed] (th or td),
/// as column name → text; rows with another cell count (notes, "no data")
/// are skipped. [withRaw] adds the row's HTML under '_raw'.
List<Map<String, String>> _tableByHeader(String html, List<String> needed, {bool withRaw = false}) {
  final out = <Map<String, String>>[];
  List<String>? head;
  for (final tr in _trs(html)) {
    final cells = RegExp(r'<t[dh]\b[^>]*>(.*?)</t[dh]>', dotAll: true).allMatches(tr).map((m) => _text(m.group(1)!)).toList();
    if (needed.every(cells.contains)) {
      head = cells;
      continue;
    }
    if (head == null || cells.length != head.length || !tr.contains('<td')) continue;
    out.add({
      for (var i = 0; i < head.length; i++) head[i]: cells[i],
      if (withRaw) '_raw': tr,
    });
  }
  return out;
}

Map<String, Object?> _readJson(String? json) {
  try {
    return (jsonDecode(json ?? '{}') as Map).map((k, v) => MapEntry('$k', v));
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
int _fnvInt(String s) => int.parse(_fnv(s).substring(0, 7), radix: 16);

String _fnv(String s) {
  var h = 0xcbf29ce484222325;
  for (final b in utf8.encode(s)) {
    h ^= b;
    h *= 0x100000001b3;
  }
  return h.toUnsigned(64).toRadixString(16);
}
